extends SceneTree

# Whole runs without the engine's physics, thousands of times faster than a computer player's. The spawn director, the
# parks, the crews, the machines' health and pay, the jobs and the prices are the game's own. Only the ball's way and how
# soon a machine near it falls are a model, with its numbers from real runs (pace_log.gd, scripts/pace-sim.mjs --fit).
#   godot --headless --path . --script res://tools/pace_sim.gd -- --players=<json> --policy=skipper --luck=average
#     --seeds=1-50 --out=<dir> [--director=credit] [--job-pay=1/1/1/1/1/1] [--price=1/1/1/1/1/1]
# Writes minutes-<policy>-<luck>.csv, stages-<policy>-<luck>.csv.

const Director := preload("res://src/world/director.gd")
const Cards := preload("res://src/world/director_cards.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Activities := preload("res://src/world/activities.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const Roster := preload("res://src/combat/roster.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const Flow := preload("res://src/core/flow.gd")

const DT := 0.1
const CLOSE_M := 40.0
const STAND_M := 8.0
const OTHERS_M := 50.0
const CLASS_AT := preload("res://src/core/run_state.gd").HEFT_CLASS_AT
const MINUTE_KEYS := ["seed", "minute", "stage", "phase", "alive", "near", "close", "cap", "groups", "arrived", "kills",
	"kill_s", "still_s", "longest_still_s", "cap_full_s", "cogs", "earned", "price", "parts"]
const STAGE_KEYS := ["seed", "stage", "seconds", "seek_s", "fight_s", "out_s", "boss_s", "groups", "groups_seek", "groups_fight", "arrived", "kills", "left",
	"elites", "kill_s", "alive_mean", "close_mean", "close_most", "still_s", "longest_still_s", "first_near_s", "cap_full_s",
	"cap_full_out_s", "earned_kills", "earned_jobs", "earned", "bought", "jobs", "parts_in", "parts_out", "longest_wait_s", "price"]

var _fleet := Fleet.new()
var _stats := {}
var _paths := {}
var _maps := {}
var _players := {}
var _set := {}
var _rng := RandomNumberGenerator.new()
var _minutes: FileAccess
var _stages: FileAccess


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			_set[arg.substr(2, arg.find("=") - 2)] = arg.substr(arg.find("=") + 1)
	for key in ["players", "policy", "luck", "out"]:
		if not _set.has(key):
			printerr("pace_sim: --%s is missing" % key)
			quit(2)
			return
	var read = JSON.parse_string(FileAccess.get_file_as_string(_set["players"]))
	if not read is Dictionary or not read.get("policies", {}).has(_set["policy"]):
		printerr("pace_sim: %s has no player %s" % [_set["players"], _set["policy"]])
		quit(2)
		return
	_players = read["policies"][_set["policy"]]
	DirAccess.make_dir_recursive_absolute(_set["out"])
	var name := "%s-%s.csv" % [_set["policy"], _set["luck"]]
	_minutes = FileAccess.open(String(_set["out"]).path_join("minutes-" + name), FileAccess.WRITE)
	_stages = FileAccess.open(String(_set["out"]).path_join("stages-" + name), FileAccess.WRITE)
	_minutes.store_csv_line(PackedStringArray(MINUTE_KEYS))
	_stages.store_csv_line(PackedStringArray(STAGE_KEYS))
	await process_frame
	var span := String(_set.get("seeds", "1-50")).split("-")
	for seed_value in range(int(span[0]), int(span[-1]) + 1):
		_run(seed_value)
	_minutes.close()
	_stages.close()
	Director.release_parks()
	_fleet.free()
	print("pace_sim: %s, seeds %s, written to %s" % [name, _set.get("seeds", "1-50"), _set["out"]])
	quit(0)


func _by_stage(key: String, stage: int) -> float:
	var list := String(_set.get(key, "1")).split("/")
	return float(list[mini(stage, list.size()) - 1])


# Health, pay and pace of a machine as the game sets it up in this stage, before its rank in the pack.
func _stat(kind: String, threat: float) -> Dictionary:
	var key := "%s %s" % [kind, threat]
	if not _stats.has(key):
		var unit: Node3D = Chaser.new() if kind == "chaser" else Lobber.new() if kind == "lobber" else _fleet.make(kind)
		var yard := Node3D.new()
		root.add_child(yard)
		yard.add_child(unit)
		var spec := {"kind": kind, "fleet": _fleet}
		if kind == "swarm_remnant":
			spec["swarm"] = Fleet.Swarm.new(_fleet)
		unit.setup(null, null, yard, Callable(), threat, spec)
		var walk = unit.get("walk_speed")
		_stats[key] = {"hp": float(unit.max_hp), "pay": int(unit.scrap_value), "walk": 0.0
			if String(Roster.CHASSIS.get(kind, {}).get("move_class", "")) == "fixed" else float(walk) if walk != null else 5.0}
		yard.free()
	return _stats[key]


# The road from the landing past the jobs this player does to the Warden, along the park's own ground graph.
func _way(map, jobs: Array) -> PackedVector2Array:
	var park: Dictionary = map.park
	var key := str(park["map"], jobs)
	if _paths.has(key):
		return _paths[key]
	var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % park["map"])
	var here := Vector2(park["spawn"]["at"][0], park["spawn"]["at"][1])
	var stops: Array[Vector2] = []
	for job in jobs:
		stops.append(Vector2(job["at"][0], job["at"][1]))
	var out := PackedVector2Array([here])
	while true:
		var node: int = graph.nearest(here)
		var found: Dictionary = graph.search_prev(node)
		var goal: Vector2 = Vector2(park["landmark"]["at"][0], park["landmark"]["at"][1])
		var next := -1
		var best := INF
		for i in stops.size():
			var d: float = found["dist"][graph.nearest(stops[i])]
			if d < best:
				best = d
				next = i
		if next >= 0:
			goal = stops.pop_at(next)
		elif not stops.is_empty():
			stops.clear()
		var back := PackedVector2Array([goal])
		var at: int = graph.nearest(goal)
		if is_finite(found["dist"][at]):
			while at != node and at >= 0:
				var p: Vector3 = graph.position(at)
				back.append(Vector2(p.x, p.z))
				at = found["prev"][at]
		back.reverse()
		out.append_array(back)
		here = goal
		if next < 0:
			break
	_paths[key] = out
	return out


# A value between the real runs' smallest and largest, as often as they had it.
func _draw(real: Array) -> float:
	return _along(real, _rng.randf()) if real.size() > 1 else float(real[0])


func _run(seed_value: int) -> void:
	_rng.seed = hash([seed_value, _set["policy"]])
	var run := {"t": 0.0, "cogs": 0.0, "earned": 0.0, "parts": 0, "power_t": 0.0, "row": {}, "minute": -1}
	for stage in range(1, ParkDefs.COUNT + 1):
		# No real run got this player through this park.
		if not _players["stages"].has(str(stage)):
			break
		_stage(run, seed_value, stage)
	_minute(run, seed_value, true)


func _gain(run: Dictionary, tally: Dictionary, parts: int) -> void:
	tally["longest_wait_s"] = maxf(tally["longest_wait_s"], run["t"] - run["power_t"])
	run["power_t"] = run["t"]
	run["parts"] += parts


func _pay(run: Dictionary, tally: Dictionary, amount: float, of: String) -> void:
	run["cogs"] += amount
	run["earned"] += amount
	tally["earned"] += amount
	if tally.has("earned_" + of):
		tally["earned_" + of] += amount
	run["row"]["earned"] = float(run["row"].get("earned", 0.0)) + amount


func _minute(run: Dictionary, seed_value: int, last := false) -> void:
	var now := int(run["t"] / 60.0)
	if now == run["minute"] and not last:
		return
	var row: Dictionary = run["row"]
	if not row.is_empty() and row.get("n", 0) > 0:
		for key in ["alive", "near", "close", "cap"]:
			row[key] = snappedf(float(row.get(key, 0.0)) / row["n"], 0.01)
		row["kill_s"] = snappedf(float(row.get("kill_s", 0.0)) / maxi(1, row.get("kills", 0)), 0.01)
		row["seed"] = seed_value
		row["minute"] = run["minute"]
		row["cogs"] = roundi(run["cogs"])
		row["parts"] = run["parts"]
		_write(_minutes, MINUTE_KEYS, row)
	run["row"] = {"n": 0, "kills": 0, "groups": 0, "arrived": 0}
	run["minute"] = now


static func _write(file: FileAccess, keys: Array, row: Dictionary) -> void:
	var out := PackedStringArray()
	for key in keys:
		var v = row.get(key, 0)
		out.append(str(snappedf(v, 0.01)) if v is float else str(v))
	file.store_csv_line(out)


func _stage(run: Dictionary, seed_value: int, stage: int) -> void:
	var def: Dictionary = ParkDefs.of(stage)
	var player: Dictionary = _players["stages"][str(stage)]
	var luck: Dictionary = _players["luck"][_set["luck"]]
	var map_id := String(def["map"])
	if not _maps.has(map_id):
		_maps[map_id] = Director.read_park(map_id)["map"]
	var map = _maps[map_id]
	var director = Director.new(hash([seed_value, stage]))
	director.author(def, ParkDefs)
	director.use_row(def)
	director.threat = def["threat"]
	director.play_rect = map.play_rect
	director.mode = String(_set.get("director", "interval"))
	var rows: Array = map.park["activity_rows"].duplicate()
	var jobs := []
	var want := clampi(roundi(_rng.randfn(float(player["jobs"][0]), float(player["jobs"][1]))), 0, rows.size())
	while jobs.size() < want:
		jobs.append(rows.pop_at(_rng.randi_range(0, rows.size() - 1)))
	jobs.sort_custom(func(a, b): return a["id"] < b["id"])
	var way := _way(map, jobs)
	var length := 0.0
	for i in range(1, way.size()):
		length += way[i - 1].distance_to(way[i])
	var seek := _draw(player["seek_s"])
	var fight := _draw(player["fight_s"])
	var leave := _draw(player["out_s"])
	var spike_s := float(player["beacon_s"])
	var pace := length / maxf(1.0, seek)
	var beacon := Vector2(map.park["landmark"]["at"][0], map.park["landmark"]["at"][1])
	var paid := jobs.map(func(job): return {"at": Vector2(job["at"][0], job["at"][1]), "row": job})
	var tally := {"seed": seed_value, "stage": stage, "seek_s": seek, "fight_s": fight, "out_s": leave, "groups": 0, "groups_seek": 0, "groups_fight": 0,
		"arrived": 0, "kills": 0, "left": 0, "elites": 0, "kill_s": 0.0, "alive_mean": 0.0, "close_mean": 0.0,
		"close_most": 0, "still_s": 0.0, "longest_still_s": 0.0, "first_near_s": -1.0, "cap_full_s": 0.0, "cap_full_out_s": 0.0, "earned_kills": 0.0,
		"earned_jobs": 0.0, "earned": 0.0, "bought": 0, "jobs": jobs.size(), "parts_in": run["parts"], "longest_wait_s": 0.0,
		"price": roundi(RingRows.base_price(stage, "line") * _by_stage("price", stage))}
	var machines: Array[Dictionary] = []
	# Machines that do not come from the director: posts, guards, job crews. One real park's list, at its share of the way.
	var others: Array = player["others"][_rng.randi_range(0, player["others"].size() - 1)].duplicate()
	var ball := way[0]
	var leg := 1
	var still := 0.0
	var clock := 0.0
	var steps := 0
	while clock < seek + fight + leave:
		_minute(run, seed_value)
		var row: Dictionary = run["row"]
		var phase := "seek" if clock < seek else "fight" if clock < seek + fight else "out"
		if stage == 1 and run["parts"] == 0 and clock >= float(_players["start_part_s"]):
			_gain(run, tally, 1)
		var before := ball
		if phase == "seek":
			var left := pace * DT
			while left > 0.0 and leg < way.size():
				var d := ball.distance_to(way[leg])
				if d <= left:
					ball = way[leg]
					left -= d
					leg += 1
				else:
					ball = ball.move_toward(way[leg], left)
					left = 0.0
		elif phase == "fight":
			ball = beacon + Vector2.from_angle(clock * 0.5) * 30.0
		var going := (ball - before) / DT
		while not others.is_empty() and clock >= float(others[0][0]) * (seek + fight):
			var other: Array = others.pop_front()
			machines.append({"kind": "", "at": ball + (going.normalized() if going.length() > 0.1 else Vector2(0, 1)) * OTHERS_M,
				"hp": float(other[1]), "pay": float(other[2]) / float(def["kill_scrap"]), "walk": 3.0, "home": "", "met": -1.0,
				"elite": true, "pack": -1})
			tally["arrived"] += 1
			row["arrived"] += 1
		var alive := 0
		var held := 0
		director.yard_packs.clear()
		director.close_packs.clear()
		var limited: bool = director.limits_at(ball)
		var home_alive := {}
		for m in machines:
			alive += 1
			held += int(Director.holds(m["kind"], m["at"], ball))
			if limited and m["pack"] >= 0:
				if director.counts_at(m["kind"], m["at"], ball) and not director.yard_packs.has(m["pack"]):
					director.yard_packs.append(m["pack"])
				if m["at"].distance_to(ball) <= Director.STRIKE_M and not director.close_packs.has(m["pack"]):
					director.close_packs.append(m["pack"])
			if m["home"] != "":
				home_alive[m["home"]] = int(home_alive.get(m["home"], 0)) + 1
		director.strike_near = not director.close_packs.is_empty()
		var near := Director.held_count(held, alive, director.total_cap())
		director.charging = phase == "fight" and clock > seek + fight - spike_s
		director.spike = director.charging
		director.heft_class = _heft_class(_along(player["heft"], clock / (seek + fight)) * float(luck["heft"]))
		director.paused = phase != "out" and _rng.randf() >= float(player["sends"][phase])
		var due: Array = director.advance(DT, near, ball, going, going if going.length() > 0.1 else Vector2(0, 1), home_alive) if phase != "out" else []
		var packs := {}
		for spawn in due:
			var kind: String = Director.KIND_NAMES[spawn["kind"]]
			var stat := _stat(kind, float(def["threat"]))
			var share := float(spawn.get("rank", {}).get("share", 1.0))
			machines.append({"kind": kind, "at": spawn["at"], "hp": stat["hp"] * share, "pay": maxi(1, roundi(stat["pay"] * share)),
				"walk": stat["walk"], "home": String(spawn.get("home", "")), "met": -1.0, "elite": spawn.get("elite", false),
				"pack": int(spawn["pack"])})
			packs[spawn["pack"]] = true
			tally["arrived"] += 1
			row["arrived"] += 1
			tally["elites"] += int(bool(spawn.get("elite", false)))
		tally["groups"] += packs.size()
		if phase != "out":
			tally["groups_" + phase] += packs.size()
		row["groups"] += packs.size()
		var close := 0
		for i in range(machines.size() - 1, -1, -1):
			var m: Dictionary = machines[i]
			var off: float = m["at"].distance_to(ball)
			if off > STAND_M and m["walk"] > 0.0 and off < Director.HOLD_M:
				m["at"] = m["at"].move_toward(ball, minf(m["walk"] * float(player["chase"]) * DT, off - STAND_M))
			if not m["elite"] and Director.leaves(m["at"], ball):
				machines.remove_at(i)
				tally["left"] += 1
				continue
			if off > CLOSE_M:
				continue
			close += 1
			if m["met"] < 0.0:
				m["met"] = clock
			var rate: float = float(player["rate"][phase]) * float(luck["power"]) * pow(float(player["hp_ref"]) / maxf(1.0, m["hp"]), float(_players["hp_power"]))
			if _rng.randf() < 1.0 - exp(-rate * DT):
				machines.remove_at(i)
				tally["kills"] += 1
				tally["kill_s"] += clock - m["met"]
				row["kills"] += 1
				row["kill_s"] = float(row.get("kill_s", 0.0)) + clock - m["met"]
				_pay(run, tally, m["pay"] * float(def["kill_scrap"]) * float(_players["picked_up"]) * float(luck["pay"]), "kills")
		for i in range(paid.size() - 1, -1, -1):
			if phase == "seek" and ball.distance_to(paid[i]["at"]) < 15.0 or phase != "seek":
				var rule: Dictionary = Activities.RULES[paid[i]["row"]["activity"]]["pay"]
				_pay(run, tally, float(rule.get("cogs", rule["scrap"])) * _by_stage("job-pay", stage), "jobs")
				_gain(run, tally, 1)
				paid.remove_at(i)
		var price: float = RingRows.part_price(stage, 1, tally["bought"]) * _by_stage("price", stage)
		if phase == "seek" and run["cogs"] >= price and tally["bought"] < int(_players["buys_most"]):
			run["cogs"] -= price
			tally["bought"] += 1
			_gain(run, tally, 1)
		var quiet := close == 0 and phase != "out"
		still = still + DT if quiet else 0.0
		tally["longest_still_s"] = maxf(tally["longest_still_s"], still)
		row["longest_still_s"] = maxf(float(row.get("longest_still_s", 0.0)), still)
		if quiet:
			tally["still_s"] += DT
			row["still_s"] = float(row.get("still_s", 0.0)) + DT
		elif tally["first_near_s"] < 0.0 and close > 0:
			tally["first_near_s"] = clock
		if near + director.arrivals.size() >= director.cap():
			tally["cap_full_s"] += DT
			tally["cap_full_out_s"] += DT if phase == "out" else 0.0
			row["cap_full_s"] = float(row.get("cap_full_s", 0.0)) + DT
		tally["close_most"] = maxi(tally["close_most"], close)
		tally["close_mean"] += close
		tally["alive_mean"] += alive
		row["n"] += 1
		row["alive"] = float(row.get("alive", 0.0)) + alive
		row["near"] = float(row.get("near", 0.0)) + near
		row["close"] = float(row.get("close", 0.0)) + close
		row["cap"] = float(row.get("cap", 0.0)) + director.cap()
		row["stage"] = stage
		row["phase"] = phase
		row["price"] = roundi(price)
		clock += DT
		run["t"] += DT
		steps += 1
	_pay(run, tally, float(Flow.BURST_PER_STAGE * stage) + float(player["warden_cogs"]), "other")
	_gain(run, tally, roundi(float(player["gate_parts"])))
	var boss := _draw(player["boss_s"])
	run["t"] += boss
	tally["boss_s"] = boss
	tally["seconds"] = clock + boss
	tally["kill_s"] /= maxi(1, tally["kills"])
	tally["alive_mean"] /= steps
	tally["close_mean"] /= steps
	tally["parts_out"] = run["parts"]
	_write(_stages, STAGE_KEYS, tally)


# The value at a share of the way from a list of values that lie evenly along it.
static func _along(list: Array, share: float) -> float:
	var at := clampf(share, 0.0, 1.0) * (list.size() - 1)
	var i := mini(int(at), list.size() - 2)
	return lerpf(float(list[i]), float(list[i + 1]), at - i)


static func _heft_class(heft: float) -> int:
	var out := 1
	for i in CLASS_AT.size():
		if heft >= CLASS_AT[i]:
			out = i + 1
	return out
