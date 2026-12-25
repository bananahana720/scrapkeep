# smoke: solo timeout=900s fixed-fps=60
extends SceneTree

# No ball is ever caught in a fight, and no fight goes quiet around a ball.
#   landing   Every place where the game itself sets the ball down is free, has ground under it, and a ball rolls 10 m
#             away from it by pushing alone. A park keeps the place itself while the ball rolls: where such a place
#             could lie inside something, the player's ball is rolled over it and the park is asked what it kept.
#   pockets   The solid ground of every phase is searched for spots with a low ceiling, a narrow gap or no way back up.
#             Loose balls are rolled into each at three speeds from eight sides; where one stays, the player's own ball
#             is put there and tries every stick direction, boost and jump.
#   silence   A standing ball, in the open, at the edge, beside and on top of things, is attacked within QUIET_S.
# Without arguments the three boss halls are asked for their landings. `-- --long` runs all rows and all three parts.
# `-- --rows=dam,mind` and `-- --parts=landing,silence` pick, `--phases=4` one phase.
# Plants, each must turn its part red: --plant-block, --plant-pocket, --plant-silence; at the hoist --plant-shut (known, also leaf)
# --plant-through (pockets: rides start under the ground), --plant-above (climb: slammed balls start in the room)
# --plant-perch (perch: the ball is set on top), --plant-hut (hut: rides start in the room)
# and --plant-sunk (again), --plant-snap (again: the cage jumps, SolidWatch ends the run).
#
# Evidence limit: headless Jolt, no other crews in the park, one class. Each search sees moving machines where they
# stand at that moment. What answers a ball is a mark, a named attack or a hit, not how it looks.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Ground := preload("res://tests/support/fight_ground.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const BackPlaces := preload("res://src/world/back_places.gd")
const Activities := preload("res://src/world/activities.gd")
const Secrets := preload("res://src/core/secrets.gd")
const RunState := preload("res://src/core/run_state.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

# world: a boss hall at the end of that world. stage: the Warden fight of that park, whose ground is the circle of
# `radius` round `at`. `tells` are numbers of the fight's own that rise when it answers the ball and lays no mark.
const ROWS := [
	{"id": "mind", "world": 3, "phases": 4, "radius": 46.0, "above": 14.0, "below": 6.0, "tells": []},
	{"id": "brindle", "world": 1, "phases": 4, "radius": 60.0, "above": 14.0, "below": 6.0, "tells": []},
	{"id": "waking", "world": 2, "phases": 4, "radius": 36.0, "above": 14.0, "below": 4.0, "tells": [],
		"rim": {"start": 24.0, "over": 29.0, "up": 7.0, "back": 27.0, "beyond": 40.0}},
	# Its bowl is far too wide to search: only the places it sets a ball down are asked, while the stone rolls about.
	{"id": "great", "world": 4, "table": "beyond", "phases": 4, "radius": 60.0, "tells": [], "only": ["landing"]},
	{"id": "dam", "stage": 1, "at": Vector2(0, 548), "radius": 42.0, "above": 30.0, "below": 20.0,
		"tells": ["vent.remaining"], "perch": Vector3(-21.75, 7.77, 576.5), "hut": "Find_dam_shift_radio"},
	{"id": "flume", "stage": 2, "at": Vector2(230, 480), "radius": 46.0, "above": 30.0, "below": 20.0,
		"tells": ["pressure.warning", "pressure.spray"], "asked": [Vector2(264.0, 488.7)],
		"hut": "Find_flume_crew_radio", "strips": ["place_0", "place_1"], "places": [Vector3(-512.0, 110.6, -530.0), Vector3(-487.0, 110.8, -608.0)]},
	{"id": "pit", "stage": 3, "at": Vector2(0, 255), "radius": 60.0, "above": 20.0, "below": 20.0, "tells": [],
		"known": [Vector3(0.0, -99.0, 217.0), Vector3(12.5, -98.2, 216.1), Vector3(-13.0, -98.2, 216.3)]},
	{"id": "sinkhole", "stage": 4, "at": Vector2(0, 388), "radius": 46.0, "above": 20.0, "below": 20.0, "tells": [],
		"strips": ["ring_tube_1", "ring_tube_2", "ring_tube_3", "corkscrew_1"], "asked": [Vector2(-44.9, 367.4), Vector2(-36.6, 366.4)],
		"holes": ["ring_tube_1", "ring_tube_2", "ring_tube_3"], "in_holes": [Vector2(-38.8, 345.1), Vector2(-36.9, 365.0), Vector2(-33.9, 368.0),
			Vector2(-36.6, 366.4), Vector2(-39.0, 348.0), Vector2(-40.1, 319.4), Vector2(-37.1, 328.4), Vector2(-28.1, 308.4), Vector2(-23.1, 313.4),
			Vector2(-19.1, 312.4), Vector2(41.4, 312.1), Vector2(42.4, 308.1), Vector2(38.4, 309.1), Vector2(23.4, 314.1), Vector2(26.4, 311.1),
			Vector2(27.4, 315.1), Vector2(30.4, 308.1), Vector2(30.4, 312.1), Vector2(33.4, 315.1), Vector2(34.4, 305.1), Vector2(34.4, 309.1),
			Vector2(38.4, 304.1), Vector2(38.4, 337.1), Vector2(41.4, 334.1)]},
	{"id": "islands", "stage": 5, "at": Vector2(0, 530), "radius": 80.0, "above": 24.0, "below": 24.0, "tells": []},
	{"id": "crown", "stage": 6, "at": Vector2(0, 470), "radius": 58.0, "above": 24.0, "below": 24.0, "tells": []},
]
const PARTS := ["landing", "pockets", "silence", "rim", "net", "known", "falls", "again", "doors", "strips", "climb", "holes", "leaf", "perch", "hut"]
const SHORT_PARTS := ["landing"]
const DIRECTIONS := 36
const STRIP_APART_M := 5.0
const PLACE_M := 14.0
# Where the falling plate pushed the player's ball or a loose one through the ground.
const AGAIN := [{"skip": "Skip90", "at": Vector2(34.0, 257.0)}, {"skip": "Skip90", "at": Vector2(36.0, 267.0)}, {"skip": "Skip0", "at": Vector2(-14.0, 217.0)},
	{"skip": "Skip0", "at": Vector2(12.0, 219.0)}]
const AGAIN_TURNS := 8
const IRON_TRIES := 12
const THROW_FROM_M := 18.0
const THROWS := 60
const CROSSINGS := 6
const HUT_SPEEDS := [4.0, 8.0, 15.0, 30.0, 50.0, 70.0]
const HUT_FROM_M := 12.0
# The room of a pump hut in its find's own frame: its front stands at z = 0 and the room lies behind it.
const HUT_ROOM := AABB(Vector3(-4.8, -1.5, -9.0), Vector3(9.6, 8.0, 8.0))
const DOOR_TURNS := 4
const HOLE_STEP_M := 1.5
const HOLE_ROLLS := 32
const HOLE_TRIES := 2
const HOLDS_M := 3.0
# How far a leaf of the Flume's gate is up when the ball is set down on it.
const LEAF_UP := [0.05, 0.25, 0.5, 0.75, 1.0]
const LEAF_S := 15.0
const DOOR_SPEEDS := [5.0, 15.0, 30.0, 50.0, 70.0]
# A lane of the Pit's hoist, plate and ramp with their banks, measured from the hoist.
const LANE_FROM_M := 24.0
const LANE_TO_M := 80.0
const LANE_HALF_M := 20.0
const FELL_AT := 1.6
const QUIET_S := 10.0
const SETTLE_S := 6.0
const SPEEDS := [5.0, 15.0, 30.0]
const RUN_UP := 8.0
const HELD_M := 3.0
const PARK_LANDINGS := 160
const GREAT_EVERY_S := 0.5
const HEIGHTS_M := 3.0
# No ball rolls this far in one step.
const CARRIED_M := 2.0
# Every stick direction with each of the four ways to press the other keys.
const LEFT_S := 8.0
const PERCH_QUIET_S := 30.0
const PERCH_FROM_M := [16.0, 30.0]
const PERCH_SPEEDS := [15.0, 35.0]
const PERCH_HEFTS := [1.0, 2.3]
const PERCH_UP_M := 4.0
const RIDES := [15.0, 40.0, 70.0]
# A place fewer of the eight pushed balls leave than this is named, each on a line of its own.
const TIGHT_WAYS := 7
const NET_STEP_M := 2.0
# So many of a park's spots that keep every loose ball are tried with the player's own.
const NET_TRIES := 16
const NET_ROLLS := 40
const RIM_WAYS := 12
const RIM_S := 4.0
# A ball set this far into a slope is pushed out of it by the first step. Deeper counts as inside.
const GRAZE_M := 0.25
# A search that finds this share of its columns empty has looked past the floor and proves nothing.
const EMPTY_AT_MOST := 0.5

var t := T.new("no_pockets_test")
var game
var player
var source := Intent.Scripted.new()
var ground: Ground
var heard := ""
var findings := {}
var _hung: Array[RigidBody3D] = []
var _hung_at := []
# The hoist, which of its skips, and "up", "down" or "moving": how a known place wants the plate over it.
var _hold_skip := []
# The physics frame at which the moving plate last came down.
var _skip_from := 0


func _initialize() -> void:
	_run.call_deferred()


func _physics_process(_delta: float) -> bool:
	# The ball outlives whatever it stands in. It is asked where it can be, not how long it lives.
	if game != null and game.run != null and game.run.hp > 0.0:
		game.run.hp = game.run.max_hp
	if not _hold_skip.is_empty():
		_drive_skip()
	return false


func _run() -> void:
	if t.refused:
		return
	var args := OS.get_cmdline_user_args()
	var long := "--long" in args
	var every := ROWS.filter(func(row): return not row.has("table")).map(func(row): return row["id"])
	var ids := _list(args, "--rows=", every if long else ["mind", "brindle", "waking"])
	var parts := _list(args, "--parts=", PARTS if long else SHORT_PARTS)
	var only := _list(args, "--phases=", [])
	game = Game.new()
	game.test_mode = true
	var table := _table_of(ids)
	game.table = table
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	Engine.physics_ticks_per_second = int(_list(args, "--hz=", [Engine.physics_ticks_per_second])[0])
	game.flow.force_warden = true
	player = game.player
	player.source = source
	game.events.boss_attack_telegraphed.connect(func(id: String, _s: float): _hear("attack " + id))
	game.events.attack_cued.connect(func(_fight: String, id: String, _s: float): _hear("cue " + id))
	game.events.player_hit.connect(func(_amount: float, by: String): _hear("hit by " + by))
	node_added.connect(_on_node)
	# A run draws which of its places a find stands at. "--hut=SITE" takes a run that draws this one.
	var site: String = _list(args, "--hut=", [""])[0]
	if site != "":
		var named: String = ROWS.filter(func(row): return row["id"] in ids and row.has("hut"))[0]["hut"].trim_prefix("Find_")
		var number := 1
		while number < 1000 and Secrets.find_spot(named, hash([Game.SEED, hash("bot-%d" % number), "field_finds"]), Secrets.FINDS)["site"] != site:
			number += 1
		game.run.run_seed_override = number
	game.flow.press_start()
	game.flow.choose_class(0)
	for row in ROWS:
		if row["id"] in ids and t.check("%s is on the table %s" % [row["id"], table], row.get("table", "park") == table):
			await _row(row, parts.filter(func(part): return part in row.get("only", PARTS)), only)
	print("FINDINGS %d" % findings.size())
	for key in findings:
		print("FINDING %s | in %s" % [findings[key]["line"], ", ".join(findings[key]["when"])])
	game.free()
	quit(t.verdict())


# One game knows one table of stages, so the first row asked for decides.
static func _table_of(ids: Array) -> String:
	for row in ROWS:
		if row["id"] in ids:
			return row.get("table", "park")
	return "park"


static func _list(args: PackedStringArray, flag: String, otherwise: Array) -> Array:
	for arg in args:
		if arg.begins_with(flag):
			return Array(arg.trim_prefix(flag).split(","))
	return otherwise


func _hear(what: String) -> void:
	if heard.is_empty():
		heard = what


func _on_node(node: Node) -> void:
	_ask_mark.call_deferred(node)


func _ask_mark(node) -> void:
	if is_instance_valid(node) and node.is_in_group(Threat.GROUP):
		_hear("mark " + String(node.name))


func _seconds(s: float) -> void:
	for tick in roundi(s * Engine.physics_ticks_per_second):
		await physics_frame


# --- the fights ---


func _row(row: Dictionary, parts: Array, only: Array) -> void:
	var boss := row.has("world")
	var stage: int = game.ctx.stages.last_of(row["world"]) if boss else row["stage"]
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for tick in 4000:
		await physics_frame
		if tick > 40 and game.ctx.terrain.is_ready(stage):
			break
	if "hut" in parts and row.has("hut"):
		await _seconds(SETTLE_S)
		await _hut(row["hut"])
		if parts.size() == 1:
			return
	var arrival: Vector3 = game.run.snapshot_value("entry_position")
	if boss:
		game.flow.enter_boss(Vector3.ZERO)
		arrival = player.ball_position()
	else:
		game.flow.open_warden_fight()
	var phases: int = row["phases"] if boss else game.flow.warden.chunk_count()
	for phase in range(1, phases + 1):
		var wanted: bool = only.is_empty() or str(phase) in only
		if phase > 1:
			if row["id"] == "waking" and phase == 4 and "climb" in parts:
				ground = Ground.new(self, _fight(row).arena_center(), row["radius"])
				_hang(row)
			await _next_phase(row, phase)
		# Parts of the new phase are still coming down, and in the first one a park's gates still close: a place can be
		# free now and taken a second later.
		if wanted and "landing" in parts:
			await _look(row, phase, ["landing"], arrival, "just begun")
		# A floor built in this frame answers no ray until physics has stepped.
		await _seconds(SETTLE_S)
		if not wanted:
			continue
		if boss:
			t.eq("%s stands in phase %d" % [row["id"], phase], int(_fight(row).phase), phase)
		else:
			t.eq("%s has lost %d pieces" % [row["id"], phase - 1], phases - game.flow.warden.chunks_left(), phase - 1)
		await _look(row, phase, parts, arrival)
	if "strips" in parts and row.has("strips"):
		await _win(row)
		for named: String in _list(OS.get_cmdline_user_args(), "--strips=", row["strips"]):
			await _strip(row, named)


# The last piece off a park's Warden, and what falls after it has come down.
func _win(row: Dictionary) -> void:
	for blow in 40:
		if not is_instance_valid(game.flow.warden) or game.flow.warden.is_dead():
			break
		if not game.flow.warden.receive_strike():
			_take_piece(game.flow.warden)
		await _seconds(1.0)
	t.check("%s is won" % row["id"], not is_instance_valid(game.flow.warden) or game.flow.warden.is_dead(), game.flow.state_name())
	await _seconds(10.0)


func _fight(row: Dictionary) -> Node:
	return Harness.module(game, row["world"]) if row.has("world") else game.flow.warden


func _next_phase(row: Dictionary, phase: int) -> void:
	if row["id"] == "great":
		_fight(row).fight.begin(phase - 1)
	elif row.has("world"):
		_fight(row).jump_to_phase(phase)
	else:
		var w = game.flow.warden
		if not w.receive_strike():
			_take_piece(w)
		player.reset_to(game.ctx.terrain.drop_point(row["at"].x + 14.0, row["at"].y))
	await _seconds(0.3)


# One piece off the Warden, told to its own guard in the words that guard takes.
func _take_piece(w) -> void:
	var worth: float = w.hp if w.chunks_left() == 1 else w.max_hp / w.chunk_count()
	var guard = w.posture_model()
	if "contact" in guard:
		guard.contact = true
		w.apply_posture_hit({"shatter": true, "dealt": worth})
	elif "gone" in w.mount_driver:
		w.mount_driver.gone[w.mount_driver.hits] = true
		w.mount_driver.hits += 1
		w.apply_posture_hit({"knot": true, "dealt": worth})
	else:
		w.open_guard(4.0)
		w.apply_posture_hit({"shatter": true, "take": 1, "dealt": worth})
		w.close_guard()
	# A blow takes the piece's health in a second call, and the Warden itself knows how much that is.
	w.take_damage(worth)


# The ground's heights over a park's fight, lowest first. Its middle can be the bottom of a shaft.
func _heights(row: Dictionary) -> Array[float]:
	var out: Array[float] = []
	var n := ceili(row["radius"] / HEIGHTS_M)
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			var off := Vector2(ix, iz) * HEIGHTS_M
			if off.length() <= row["radius"]:
				out.append(game.ctx.terrain.height(row["at"].x + off.x, row["at"].y + off.y))
	out.sort()
	return out


func _scan(row: Dictionary, middle: Vector3) -> void:
	var top := middle.y
	var bottom := middle.y
	if not row.has("world"):
		var heights := _heights(row)
		top = heights[-1]
		bottom = heights[0]
	ground.scan(top + row["above"], bottom - row["below"])


func _floor_middle(row: Dictionary) -> Vector3:
	if not row.has("world"):
		var heights := _heights(row)
		return Vector3(row["at"].x, heights[heights.size() / 2], row["at"].y)
	var module = _fight(row)
	if row["id"] == "brindle":
		return module.arena.global_position
	if row["id"] == "great":
		return module.fight.global_position
	var at: Vector3 = module.arena_center() if module.has_method("arena_center") else module.pad.global_position
	at.y = module.floor_y() + module.RESCUE_DEPTH
	return at


func _look(row: Dictionary, phase: int, parts: Array, arrival: Vector3, when := "") -> void:
	var middle := _floor_middle(row)
	ground = Ground.new(self, middle, row["radius"])
	if row.has("stage"):
		ground.sunk = _under_ground
	ground.ignore([player.body().get_rid()] as Array[RID])
	var where := "%s phase %d %s" % [row["id"], phase, when]
	if "landing" in parts:
		await _landings(row, where, phase, arrival, middle)
	if "pockets" in parts:
		await _pockets(row, where, middle)
	if "silence" in parts:
		await _silence(row, where, middle)
	if "climb" in parts and row["id"] == "waking" and phase == 4:
		await _climb(row, where)
	if "known" in parts and row.has("known"):
		await _known(row, where)
	if "falls" in parts and row.has("known"):
		await _falls(where)
	if "again" in parts and row.has("known"):
		await _again(where)
	if "doors" in parts and row.has("known"):
		await _doors(where)
	if "net" in parts and row.has("stage") and phase == 1:
		await _net(row, where)
	if "holes" in parts and row.has("holes"):
		await _holes(row, where)
	if "leaf" in parts and row["id"] == "flume":
		await _leaf(row, where)
	if "perch" in parts and row.has("perch"):
		await _perch(row, where)
	if "rim" in parts and row.has("rim"):
		await _rim(row["rim"], where, middle)


func _find(kind: String, where: String, at: Vector3, more: String) -> void:
	var fight := where.get_slice(" ", 0)
	# One line for one place, but a place that keeps the ball never hides behind a neighbour that lets it go.
	var key := "%s %s %s %s" % [kind, fight, (at / 2.0).round(), "STAYS CAUGHT" in more]
	if not findings.has(key):
		findings[key] = {"line": "%s | %s | (%.2f, %.2f, %.2f) | %s" % [kind, fight, at.x, at.y, at.z, more], "when": []}
		# At once, for a run that is cut off never reaches the list at the end.
		print("FINDING NEW %s | in %s" % [findings[key]["line"], where])
	findings[key]["when"].append(where.get_slice(" ", 2) + where.get_slice(" ", 3))


# --- where the game puts the ball ---


func _landings(row: Dictionary, where: String, phase: int, arrival: Vector3, middle: Vector3) -> void:
	var places: Array = await _returns(row, middle) if row.has("world") else await _net_returns(row, where, middle)
	if phase == 1:
		places.append({"at": arrival, "by": "arrival and retry"})
	if T.plant_active("--plant-block") and not places.is_empty():
		_block(places[0]["at"])
	var bad := 0
	# A gate that lay flat when the list was made can stand up by now. A net that asks for room at that moment says no.
	var terrain = game.ctx.terrain
	if row.has("stage") and terrain.has_method("has_room"):
		var shut := places.filter(func(p): return p["by"] == "the park's net" and not ground.has_room(p["at"], Ground.R - GRAZE_M) \
			and not terrain.has_room(Vector2(p["at"].x, p["at"].z)))
		if not shut.is_empty():
			print("[refused] %s: something moved into %d places since, and the net refuses them now: %s" % [where, shut.size(), shut.map(func(p): return p["at"])])
		places = places.filter(func(p): return p not in shut)
	var out := await ground.can_leave(places.map(func(p): return p["at"]))
	for i in places.size():
		var at: Vector3 = places[i]["at"]
		var free: bool = places[i].get("free", ground.has_room(at, Ground.R - (Ground.SLACK if row.has("world") else GRAZE_M)))
		var stands := ground.under(at).is_finite()
		var good: bool = free and stands and out[i]["ways"] >= 1
		if good and out[i]["ways"] >= TIGHT_WAYS:
			continue
		var tries: Dictionary = await _player_leaves(at)
		if out[i]["ways"] < TIGHT_WAYS:
			print("[tight] %s | (%.2f, %.2f, %.2f) | %d of %d pushed balls get away | the player %s | %s | beside %s" % [where, at.x, at.y, at.z,
				out[i]["ways"], Ground.WAYS, "gets out" if tries["out"] else "STAYS CAUGHT", places[i]["by"], ground.bodies_at(at, Ground.R + 0.15)])
		if good and tries["out"]:
			continue
		bad += 1
		_find("landing", where, at, "%s: the player %s, free %s %s, ground under it %s, %d of %d ways lead 10 m off, best %.1f m, a ball came to rest at %s"
			% [places[i]["by"], "gets out" if tries["out"] else "STAYS CAUGHT", free, "" if free else ground.names_at(at), stands, out[i]["ways"], Ground.WAYS, out[i]["best"], out[i]["rest"]])
	var fewest: int = out.reduce(func(least, one): return mini(least, one["ways"]), Ground.WAYS)
	t.check("%s: the game sets the ball down where it can roll off" % where, bad == 0 and not places.is_empty(),
		"%d places, %d bad, fewest open ways %d" % [places.size(), bad, fewest])


# Every return from outside: a boss is asked for a ball that fell past its rim.
func _returns(row: Dictionary, middle: Vector3) -> Array:
	var out := []
	var module = _fight(row)
	if row["id"] == "great":
		for k in DIRECTIONS:
			var back: Vector3 = module.rescue_point()
			out.append({"at": back, "free": ground.fits(back), "by": "return, %.1f s on" % (k * GREAT_EVERY_S)})
			await _seconds(GREAT_EVERY_S)
		return out
	for k in DIRECTIONS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / DIRECTIONS)
		out.append({"at": module.rescue_point(middle + way * row["radius"] * FELL_AT), "by": "return, fell out at %d deg" % (k * 360 / DIRECTIONS)})
	out.append({"at": module.rescue_point(middle + Vector3.DOWN * 12.0), "by": "return, fell through the middle"})
	return out


# What a park's net may keep: every place its rule calls good. The free ones are asked as they are. Over the others the
# player's ball rolls, and only what the park then really gives back is asked.
func _net_returns(row: Dictionary, where: String, middle: Vector3) -> Array:
	var out := []
	var map = game.ctx.terrain.map()
	var park := String(map.park["map"])
	var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % park)
	var free := []
	var taken := []
	var may := []
	for node in graph.disc_nodes(row["at"], row["radius"]):
		if SafeGround.good(graph, map.play_rect, node):
			may.append(Vector2(graph.px[node], graph.pz[node]))
	for named in BackPlaces.of(park):
		if named["at"].distance_to(row["at"]) < row["radius"]:
			may.append(named["at"])
	for spot: Vector2 in may:
		var at: Vector3 = game.ctx.terrain.drop_point(spot.x, spot.y)
		(free if ground.has_room(at) else taken).append(at)
	var every := maxi(1, ceili(float(free.size()) / PARK_LANDINGS))
	for i in range(0, free.size(), every):
		out.append({"at": free[i], "by": "the park's net"})
	var kept := await _rolled_over(taken)
	print("[net] %s: %d places it may keep, %d of them in something, %d different ones kept in rolls over those"
		% [where, may.size(), taken.size(), kept.size()])
	out.append_array(kept)
	if map.has_method("net_deck_height"):
		for k in DIRECTIONS:
			var at: Vector3 = middle + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / DIRECTIONS) * row["radius"] * 0.5
			out.append({"at": Vector3(at.x, map.net_deck_height() + Ground.R, at.z), "by": "the net's deck"})
	return out


# The player's ball over the top of each place from four sides, and every place in something the park gives back for it.
func _rolled_over(places: Array) -> Array:
	var kept := []
	for at: Vector3 in places:
		for k in 4:
			var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 4.0)
			var top := ground.under(at - way * 12.0 + Vector3.UP * 8.0)
			if not top.is_finite():
				continue
			player.reset_to(top + Vector3.UP * (Ground.R + 0.1), way * 18.0)
			for tick in roundi(1.8 * Engine.physics_ticks_per_second):
				await physics_frame
				if tick % 9 != 0:
					continue
				var ball: Vector3 = player.ball_position()
				var back: Vector3 = game.ctx.terrain.way_back(ball, player.body().linear_velocity)["at"]
				if T.plant_active("--plant-net"):
					back = game.ctx.terrain.drop_point(ball.x, ball.z)
				if ground.has_room(back) or kept.any(func(other): return other["at"].distance_to(back) < 1.0):
					continue
				kept.append({"at": back, "by": "the park's net, kept while the ball rolled at (%.1f, %.1f, %.1f)" % [ball.x, ball.y, ball.z]})
	return kept


# --- where a ball stays ---


func _pockets(row: Dictionary, where: String, middle: Vector3) -> void:
	if T.plant_active("--plant-pocket"):
		_plant_pocket(middle)
		await _seconds(0.1)
	_scan(row, middle)
	var found := ground.suspects(middle + Vector3(14.0, 1.0, 0.0))
	var counts := {}
	for row_found in found:
		counts[row_found["why"]] = counts.get(row_found["why"], 0) + 1
	print("[scan] %s: %d spots, suspects %s, no spot under %s" % [where, ground.spots.size(), counts, ground.bare])
	for row_found in found:
		print("SUSPECT %s | %s | %s | %d spots | %s" % [where, row_found["why"], row_found["at"], row_found["in"], ground.names_at(row_found["at"])])
	var columns := ground.columns()
	t.check("%s: the search saw the floor" % where, ground.bare.get("nothing", 0) < columns * EMPTY_AT_MOST,
		"%d of %d columns hold nothing at all" % [ground.bare.get("nothing", 0), columns])
	# Several machines can share one search: "--share=1/3" takes every third suspect, from the second on.
	var share: PackedStringArray = _list(OS.get_cmdline_user_args(), "--share=", ["0/1"])[0].split("/")
	found = found.filter(func(one): return found.find(one) % int(share[1]) == int(share[0]))
	await _shut_in(where, found)
	var held: Array = await _roll_in(found)
	var caught := 0
	var below := 0
	var ridden := []
	for one in held:
		var tries: Dictionary = await _player_leaves(one["rest"])
		if tries["out"]:
			print("[left] %s: the player got out of %s by %s" % [where, one["rest"], tries["by"]])
			continue
		var deep: float = game.ctx.terrain.floor_height(one["rest"].x, one["rest"].z) - one["rest"].y
		# A place under the ground's surface counts as caught only if a ball gets there from above it. One ride for each group.
		if deep > Ground.R - GRAZE_M and _under_ground(one["from"] + Vector3.DOWN * GRAZE_M):
			var group := ridden.filter(func(other): return other["at"].distance_to(one["rest"]) < STRIP_APART_M)
			if group.is_empty():
				group = [{"at": one["rest"], "in": await _through_ground(where, one["rest"])}]
				ridden.append(group[0])
			if group[0]["in"] == 0:
				below += 1
				print("[below] %s | %s lies %.1f m under the ground's surface, its ball started under it too, no ride from above came there" % [where, one["rest"], deep])
				continue
		caught += 1
		_find("pocket", where, one["rest"], "%s, rolled in from %s at %.0f m/s, between %s; the farthest try moved it %.1f m, %s, the ground's surface %.1f m above it"
			% [one["why"], one["from"], one["speed"], ground.names_at(one["rest"]), tries["best"], tries["by"], deep])
	t.check("%s: no ball stays caught" % where, caught == 0 and not ground.spots.is_empty(),
		"%d suspects, %d held a loose ball, %d held the player, %d more lie under the ground where no ride from above came, in %d groups" % [found.size(), held.size(), caught, below, ridden.size()])


# The player's ball at a place under the ground: how long the game leaves it there, and how many rides over that place and
# falls onto it end under the ground. "--plant-through" starts them under it, and each has to count.
func _through_ground(where: String, at: Vector3) -> int:
	player.reset_to(at)
	var last := at
	var fetched := "the game leaves the ball there for %.0f s" % LEFT_S
	for tick in roundi(LEFT_S * Engine.physics_ticks_per_second):
		await physics_frame
		var here: Vector3 = player.ball_position()
		if here.distance_to(last) > CARRIED_M:
			fetched = "the game fetches the ball after %.1f s, to %s" % [tick / float(Engine.physics_ticks_per_second), here]
			break
		last = here
	var rides := []
	for speed: float in RIDES:
		for k in Ground.WAYS:
			var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / Ground.WAYS)
			rides.append({"off": -way * RUN_UP, "up": 0.2, "velocity": way * speed})
		rides.append({"off": Vector3.ZERO, "up": RUN_UP, "velocity": Vector3.DOWN * speed})
	var came := 0
	var near := 0
	var first := ""
	for ride in rides:
		var from: Vector3 = at + ride["off"]
		from.y = game.ctx.terrain.floor_height(from.x, from.z) + Ground.R + ride["up"]
		if T.plant_active("--plant-through"):
			from = at
			ride["velocity"] = Vector3.ZERO
		player.reset_to(from, ride["velocity"])
		var over := false
		var under := false
		var deepest := ""
		for tick in roundi(1.5 * Engine.physics_ticks_per_second):
			await physics_frame
			var here: Vector3 = player.ball_position()
			over = over or Vector2(here.x - at.x, here.z - at.z).length() < Ground.R
			if not under and here.y < game.ctx.terrain.floor_height(here.x, here.z) - Ground.R + GRAZE_M and here.distance_to(at) < RUN_UP:
				under = true
				deepest = ", first at %s from %s with %s" % [here, from, ride["velocity"]]
		near += int(over)
		came += int(under)
		first = deepest if first == "" else first
	print("[ride] %s | %s | %s | %d rides and falls from above, %d of them over the place, %d came under the ground%s" % [where, at, fetched, rides.size(), near, came, first])
	return came


# Ground no roll or hop leads to. A ball is laid there, and what keeps it fails even with no way in known: a net, a throw
# or a moving plate can still put a ball in it.
func _shut_in(where: String, found: Array[Dictionary]) -> void:
	var shut := found.filter(func(one): return one["why"] == "shut")
	var out := await ground.can_leave(shut.map(func(one): return one["at"]))
	var kept := 0
	for i in shut.size():
		if out[i]["ways"] > 0:
			continue
		var tries: Dictionary = await _player_leaves(shut[i]["at"])
		if not tries["out"]:
			kept += 1
			_find("shut in", where, shut[i]["at"], "STAYS CAUGHT, between %s; no way in is known" % [ground.names_at(shut[i]["at"])])
	t.check("%s: no closed room keeps the ball" % where, kept == 0, "%d places no roll leads to, %d keep the player's ball" % [shut.size(), kept])


# Loose balls into each suspect from eight sides at each speed. Gives one row for each place where one stayed.
func _roll_in(found: Array[Dictionary]) -> Array:
	var starts := []
	for one in found:
		if one["why"] == "shut":
			continue
		var at: Vector3 = one["at"]
		if one["rim"].is_finite():
			for speed: float in SPEEDS:
				starts.append({"from": one["rim"], "to": at, "speed": speed, "why": one["why"]})
		for k in Ground.WAYS:
			var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / Ground.WAYS)
			var near := ground.nearest(at - way * RUN_UP)
			if near < 0 or ground.spots[near].distance_to(at) > RUN_UP * 1.6:
				continue
			for speed: float in SPEEDS:
				starts.append({"from": ground.spots[near], "to": at, "speed": speed, "why": one["why"]})
	var rests := []
	var rate := Engine.physics_ticks_per_second
	for from in range(0, starts.size(), 600):
		var some := starts.slice(from, from + 600)
		var balls := []
		for start in some:
			var way: Vector3 = (start["to"] - start["from"]) * Vector3(1, 0, 1)
			balls.append(ground.loose_ball(start["from"], way.normalized() * start["speed"]))
		for tick in 2 * rate:
			for i in balls.size():
				var way: Vector3 = (some[i]["to"] - some[i]["from"]) * Vector3(1, 0, 1)
				if balls[i].linear_velocity.length() < Ground.PUSH_TOP and tick < rate:
					balls[i].apply_central_force(way.normalized() * Ground.PUSH * balls[i].mass)
			await physics_frame
		for i in balls.size():
			var at: Vector3 = balls[i].global_position
			if balls[i].linear_velocity.length() < 1.0 and at.distance_to(some[i]["to"]) < RUN_UP:
				var known := rests.any(func(r): return r["rest"].distance_to(at) < 1.0)
				if not known:
					rests.append(some[i].merged({"rest": at}))
			balls[i].free()
	var ways := await ground.can_leave(rests.map(func(r): return r["rest"]), 2.0)
	var held := []
	for i in rests.size():
		if ways[i]["ways"] == 0:
			held.append(rests[i])
	return held


# The player's own ball with the player's own keys: every stick direction, then boost, then jump with each.
func _player_leaves(at: Vector3, goal := Callable()) -> Dictionary:
	var best := 0.0
	var out := false
	var roofed := goal.is_valid() or ground.covered(at)
	var sunk := []
	for keys in [[], ["shift_pressed"], ["jump_pressed"], ["jump_pressed", "shift_pressed"]]:
		for k in Ground.WAYS:
			player.reset_to(at)
			await _seconds(0.2)
			var last: Vector3 = player.ball_position()
			source.hold = {"move": Vector2.UP.rotated(k * TAU / Ground.WAYS)}
			for key in keys:
				source.press[key] = true
				source.hold[key.replace("pressed", "held")] = true
			for tick in roundi((3.0 if roofed else 1.6) * Engine.physics_ticks_per_second):
				await physics_frame
				var here: Vector3 = player.ball_position()
				# Pushed through the ground, or set down elsewhere by the game: no way out.
				if here.distance_to(last) > CARRIED_M or ground.sunk.is_valid() and _under_ground(here):
					sunk.append("stick %d %s at %s, then %s" % [k, keys, last, here])
					break
				last = here
				# Over the ground only: a high hop between four walls is not a way out.
				var gone := Vector2(here.x - at.x, here.z - at.z).length()
				best = maxf(best, gone)
				out = goal.call(here) if goal.is_valid() else ground.got_away(gone, HELD_M * 2.0, here)
				if out:
					break
			source.hold = {}
			if out:
				return {"out": true, "best": best, "by": "stick %d %s to %s" % [k, keys, last], "sunk": sunk}
	return {"out": false, "best": best, "by": "%d tries ended with the game's own rescue or under the ground" % sunk.size(), "sunk": sunk}


func _under_ground(at: Vector3) -> bool:
	return at.y < game.ctx.terrain.floor_height(at.x, at.z) - Ground.R


# --- what the net of a whole park can remember ---


# Every spot of the park the net's rule takes, where a ball set back at the ground's height stands in something solid and
# where a ball can roll: on top of that body, low enough for the rule, or under it. Computed, so no roll has to find it.
# Then loose balls and the player's own say which of them keep a ball, and rolls over them what this build's net does.
func _net(row: Dictionary, where: String) -> void:
	var map = game.ctx.terrain.map()
	var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % String(map.park["map"]))
	var rect: Rect2 = map.play_rect
	var good := {}
	var spots := []
	var asked := 0
	var refused := 0
	var asks: bool = game.ctx.terrain.has_method("has_room")
	for ix in ceili(rect.size.x / NET_STEP_M):
		for iz in ceili(rect.size.y / NET_STEP_M):
			var x := rect.position.x + ix * NET_STEP_M
			var z := rect.position.y + iz * NET_STEP_M
			var node: int = ParkGraph.lattice_index(x, z)
			if not good.has(node):
				good[node] = SafeGround.good(graph, rect, node)
			if not good[node]:
				continue
			asked += 1
			# A net that asks for room itself refuses these before it ever uses them.
			if asks and not game.ctx.terrain.has_room(Vector2(x, z)):
				refused += 1
				continue
			var at: Vector3 = game.ctx.terrain.drop_point(x, z)
			var roomy := ground.has_room(at, Ground.R - GRAZE_M)
			if roomy and not ground.covered(at):
				continue
			var how: String = "under it" if roomy else _rolls_there(at, graph.py[node])
			if how != "":
				spots.append({"at": at, "how": how, "in": ground.bodies_at(at)})
	t.check("%s: the net's rule takes ground here" % where, asked > 0, "%d spots asked, %d refused by the net itself, %d left in or under something" % [asked, refused, spots.size()])
	var out := await ground.can_leave(spots.map(func(spot): return spot["at"]))
	var tried := 0
	var void_starts := 0
	for i in spots.size():
		var word := "%d of 8 pushed balls get away" % out[i]["ways"]
		if out[i]["ways"] == 0 and tried < NET_TRIES:
			tried += 1
			var tries: Dictionary = await _player_leaves(spots[i]["at"])
			word += ", the player %s" % ("gets out" if tries["out"] else "STAYS CAUGHT")
		if not ground.has_room(spots[i]["at"], Ground.R - GRAZE_M):
			void_starts += 1
			word += " | VOID as a trap, it was set into a body"
		print("[net spot] %s | (%.1f, %.1f, %.1f) | rolls %s | in %s | %s" % [row["id"], spots[i]["at"].x, spots[i]["at"].y, spots[i]["at"].z, spots[i]["how"], spots[i]["in"], word])
	print("[net spots] %s | %d asked, %d void because the ball was set into a body" % [where, spots.size(), void_starts])
	spots.sort_custom(func(a, b): return hash(a["at"]) < hash(b["at"]))
	var some := spots.slice(0, NET_ROLLS).map(func(spot): return spot["at"])
	for named: Vector2 in row.get("asked", []):
		some.append(game.ctx.terrain.drop_point(named.x, named.y))
	var kept := (await _rolled_over(some)).filter(func(one): return not ground.has_room(one["at"], Ground.R - GRAZE_M))
	for one in kept:
		_find("net", where, one["at"], "%s: in %s" % [one["by"], ground.bodies_at(one["at"])])
	t.check("%s: the park's net sets no ball into something solid" % where, kept.is_empty(), "%d places rolled over, %d given back in something" % [some.size(), kept.size()])


# "over" or "under" when a ball can lie above that spot within the net's reach of the graph's ground, or under what is there.
# Rooms under the tubes that no way leads into: only the game itself could set a ball in there. The player's ball is rolled
# over and beside them, and the park is asked again and again where it would bring that ball back to.
func _holes(row: Dictionary, where: String) -> void:
	var terrain = game.ctx.terrain
	var spots: Array = row["in_holes"].map(func(at): return _on_land(Vector3(at.x, 0.0, at.y)))
	var named := spots.size()
	for tube_name: String in row["holes"]:
		var tube: Node = game.find_child(tube_name, true, false)
		if not t.check("%s: %s stands" % [where, tube_name], tube != null):
			return
		var box := _box_of(tube).grow(2.0)
		for ix in ceili(box.size.x / HOLE_STEP_M):
			for iz in ceili(box.size.z / HOLE_STEP_M):
				var at := _on_land(box.position + Vector3(ix, 0.0, iz) * HOLE_STEP_M)
				if ground.covered(at) and ground.fits(at):
					spots.append(at)
	var out := await ground.can_leave(spots)
	var shut := range(spots.size()).filter(func(i): return out[i]["ways"] == 0)
	var closed := shut.map(func(i): return spots[i])
	var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % String(terrain.map().park["map"]))
	var may := closed.filter(func(at):
		return SafeGround.good(graph, terrain.map().play_rect, ParkGraph.lattice_index(at.x, at.z)) \
			and (not terrain.has_method("has_room") or terrain.has_room(Vector2(at.x, at.z))))
	print("[holes] %s | %d spots under the tubes, a ball gets away from none of %d of them, %d of the %d named ones among these | the rule would take %d of them if a ball had rolled there: %s" % [where,
		spots.size(), closed.size(), shut.filter(func(i): return i < named).size(), named, may.size(), may.slice(0, 12)])
	t.check("%s: there are rooms to ask about" % where, not closed.is_empty())
	var over := []
	for at: Vector3 in closed:
		if over.size() < HOLE_ROLLS and over.all(func(other): return other.distance_to(at) > 3.0):
			over.append(at)
	var rolls := 0
	var asks := 0
	var lost := 0
	var backs := []
	for at: Vector3 in over:
		for k in 8:
			var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 4.0)
			var beside := way.cross(Vector3.UP) * (0.0 if k < 4 else 5.0)
			var top := ground.under(at + beside - way * 12.0 + Vector3.UP * 14.0)
			if not top.is_finite():
				continue
			rolls += 1
			player.reset_to(top + Vector3.UP * (Ground.R + 0.1), way * 18.0)
			for tick in roundi(1.8 * Engine.physics_ticks_per_second):
				await physics_frame
				if tick % 9 != 0:
					continue
				asks += 1
				var ball: Vector3 = player.ball_position()
				var back: Vector3 = terrain.way_back(ball, player.body().linear_velocity)["at"]
				if T.plant_active("--plant-net"):
					back = terrain.drop_point(ball.x, ball.z)
				if not backs.any(func(other): return other["at"].distance_to(back) < 0.5):
					backs.append({"at": back, "by": ball})
			# And lost for good: far under the ground, until the game itself has set the ball back.
			var lost_at: Vector3 = player.ball_position()
			player.reset_to(Vector3(lost_at.x, terrain.floor_height(lost_at.x, lost_at.z) - 80.0, lost_at.z))
			for tick in roundi(0.5 * Engine.physics_ticks_per_second):
				await physics_frame
				var set_back: Vector3 = player.ball_position()
				if _under_ground(set_back):
					continue
				lost += 1
				if not backs.any(func(other): return other["at"].distance_to(set_back) < 0.5):
					backs.append({"at": set_back, "by": lost_at})
				break
	var ways := await ground.can_leave(backs.map(func(one): return one["at"]))
	var in_hole := 0
	var caught := 0
	var near := INF
	for i in backs.size():
		var back: Vector3 = backs[i]["at"]
		var next: float = closed.reduce(func(least, at): return minf(least, Vector2(at.x - back.x, at.z - back.z).length()), INF)
		near = minf(near, next)
		var under := ground.covered(back)
		var inside := under and next < HOLE_STEP_M
		if not inside and ways[i]["ways"] > 0 and ground.has_room(back):
			continue
		var word := "not asked"
		if caught < HOLE_TRIES:
			word = "gets out" if (await _player_leaves(back))["out"] else "STAYS CAUGHT"
		in_hole += int(inside)
		caught += int(word == "STAYS CAUGHT")
		_find("hole", where, back, "the park gives the ball back here, asked while it rolled at %s: %s, %d of 8 pushed balls get away, room %s, the player's ball %s"
			% [backs[i]["by"], "in a closed room" if inside else "outside the closed rooms", ways[i]["ways"], ground.has_room(back), word])
	t.check("%s: the park gives no ball back into a closed room" % where, in_hole == 0 and caught == 0 and asks > 0 and lost == rolls,
		"%d rooms' spots rolled over and beside, %d rolls, each lost at its end and %d set back by the game, asked %d times, %d different places given back, %d in a closed room, %d keep the player's ball, the nearest %.1f m from a closed spot"
		% [over.size(), rolls, lost, asks, backs.size(), in_hole, caught, near])


# The Flume's gate rises only while the ball is far off. So the player's ball is taken far off, and is set down at the
# hinge, as the game does it, while the leaf there swings up. It lies there for a second, then it has to get away.
func _leaf(row: Dictionary, where: String) -> void:
	var gate = game.flow.warden.mount_driver.gate
	if not t.check("%s: the gate is there" % where, gate != null):
		return
	var terrain = game.ctx.terrain
	for named: Vector2 in row["asked"]:
		var at: Vector3 = terrain.drop_point(named.x, named.y)
		var from: Vector3 = at - gate.global_position
		var near := 0
		for i in gate.COUNT:
			if gate.gap(i, from) < gate.gap(near, from):
				near = i
		if T.plant_active("--plant-shut"):
			_shut_room(ground.under(at))
		var kept := 0
		var met := 0
		for share: float in LEAF_UP:
			# Outside the drum all leaves drop, on its far side they rise again.
			player.reset_to(_on_land(gate.global_position + Vector3(gate.HINGE + gate.LENGTH + 12.0, 0.0, from.z)))
			await _seconds(1.5)
			var low: float = gate.flaps[near].up
			player.reset_to(_on_land(gate.global_position + Vector3(-14.0, 0.0, 0.0)))
			var risen := false
			for tick in roundi(LEAF_S * Engine.physics_ticks_per_second):
				await physics_frame
				if gate.flaps[near].up >= share:
					risen = true
					break
			var up: float = gate.flaps[near].up
			var inside := not ground.has_room(at, Ground.R - GRAZE_M)
			player.reset_to(at)
			await _seconds(1.0)
			var rest: Vector3 = player.ball_position()
			var tries: Dictionary = await _player_leaves(rest)
			met += int(low < 0.05 and risen)
			kept += int(not tries["out"])
			print("[leaf] %s | leaf %d was %.2f up, then %.2f as the ball came to %s, %s | after a second it lay at %s, leaf %.2f up | the player %s, %s, best %.1f m" % [where, near,
				low, up, at, "the leaf stood in it" if inside else "free", rest, gate.flaps[near].up, "gets out" if tries["out"] else "STAYS CAUGHT", tries["by"], tries["best"]])
			if not tries["out"]:
				_find("leaf", where, at, "a leaf %.2f up: the player STAYS CAUGHT at %s, beside %s" % [up, rest, ground.names_at(rest)])
		t.check("%s: the leaf was down and rose each time" % where, met == LEAF_UP.size(), "%d of %d" % [met, LEAF_UP.size()])
		t.check("%s: the player gets away from a rising leaf" % where, kept == 0, "%d of %d kept" % [kept, LEAF_UP.size()])


func _rolls_there(at: Vector3, level: float) -> String:
	var y := level + SafeGround.LEVEL_M + Ground.R
	for storey in 4:
		var top := ground.under(Vector3(at.x, y, at.z), 2.0 * SafeGround.LEVEL_M + 2.0 * Ground.R)
		if not top.is_finite():
			break
		var ball := top + Vector3.UP * (Ground.R + 0.1)
		if absf(ball.y - level) <= SafeGround.LEVEL_M and ground.fits(ball):
			return "over it" if ball.y > at.y else "under it"
		y = top.y - 0.05
	return ""


# --- places a ball was once found caught in ---


# The Pit: a ball under a skip, with the plate up, down and moving, the Warden awake. A ball is free when it is out of the
# whole lane, plate and ramp, for along the lane it can roll 30 m and still be shut in.
func _known(row: Dictionary, where: String) -> void:
	var pit = game.flow.warden.mount_driver.pit
	if not t.check("%s: the hoist stands" % where, pit != null):
		return
	var terrain = game.ctx.terrain
	if terrain.has_method("has_room"):
		for at: Vector3 in row["known"]:
			print("[net] %s | the net's own question has_room at (%.2f, %.2f): %s" % [where, at.x, at.z, terrain.has_room(Vector2(at.x, at.z))])
	game.ctx.calm = false
	for state in _list(OS.get_cmdline_user_args(), "--states=", ["up", "down", "moving"]):
		for skip in pit.rig.skips.size():
			_hold_skip = [pit.hoist, skip, state]
			await _seconds(1.5)
			await _under_skip(row, where, pit.rig, skip, state)
			if state == "up" and not T.plant_active("--plant-shut"):
				await _at_the_seam(where, pit.rig, skip)
	_hold_skip = []
	game.ctx.calm = true


func _under_skip(row: Dictionary, where: String, rig, skip: int, state: String) -> void:
	var hub: Vector3 = rig.global_position
	var out: Vector3 = rig.bearings[skip]
	var side := out.cross(Vector3.UP)
	var mood := "%s%s %s" % [where, rig.skips[skip].name, state]
	var free := func(at: Vector3) -> bool:
		var off := at - hub
		if _under_ground(at) or _in_iron(at, rig):
			return false
		return off.dot(out) < LANE_FROM_M or off.dot(out) > LANE_TO_M or absf(off.dot(side)) > LANE_HALF_M
	# The known places lie at the first skip. The others get the same ones, turned onto their own lane.
	var first: Vector3 = rig.bearings[0]
	var places := []
	for at: Vector3 in row["known"]:
		var off := at - hub
		places.append(at if skip == 0 else _on_land(hub + out * off.dot(first) + side * off.dot(first.cross(Vector3.UP))))
	if T.plant_active("--plant-shut"):
		_shut_room(places[0])
	# Where a repair filled the iron the ball starts inside it, and still has to come out.
	var filled := places.filter(func(at): return not ground.fits(at) and not ground.fits(_on_land(at)))
	if not filled.is_empty():
		print("[filled] %s | solid now, a ball set into it is asked all the same: %s" % [mood, filled])
	var named := places.size()
	for r in [29.0, 32.0, 35.0, 38.0]:
		for off in [-12.0, -6.0, 0.0, 6.0, 12.0]:
			places.append(_on_land(hub + out * r + side * off))
	places = places.filter(func(at): return places.find(at) < named or ground.fits(at))
	var lane := await ground.can_leave(places, 4.0, free)
	var plain := await ground.can_leave(places, 4.0)
	var kept := 0
	var sinks := 0
	for i in places.size():
		print("[under] %s | %s | %d of %d pushed balls leave the lane, %d by the common rule | under %s" % [mood, places[i], lane[i]["ways"],
			Ground.WAYS, plain[i]["ways"], ground.bodies_at(places[i] + Vector3.UP * 2.0, 2.0)])
	for i in named if state == "up" else mini(named, 1):
		var at: Vector3 = places[i]
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			player.reset_to(at)
			source.hold = {"move": way}
			await _seconds(1.5)
			var end: Vector3 = player.ball_position()
			source.hold = {}
			print("[stopped] %s | from %s, stick %s | lies at %s | touches %s" % [mood, at, way, end, ground.bodies_at(end, Ground.R + 0.15)])
		var tries: Dictionary = await _player_leaves(at, free)
		print("[known] %s | %s | the player %s, %.1f m at most, %s" % [mood, at, "gets out" if tries["out"] else "STAYS CAUGHT", tries["best"], tries["by"]])
		if not tries["sunk"].is_empty():
			print("[sunk] %s | %s | %d tries pushed the player's ball through the ground: %s" % [mood, at, tries["sunk"].size(), "; ".join(tries["sunk"].slice(0, 4))])
			_find("sunk", where, at, "%s: the plate pushes the ball through the ground" % mood)
		if not tries["out"]:
			kept += 1
			_find("known", where, at, "%s: STAYS CAUGHT, %d of %d pushed balls leave the lane" % [mood, lane[i]["ways"], Ground.WAYS])
		sinks += tries["sunk"].size()
	t.check("%s: no known place keeps the ball" % mood, kept == 0 and sinks == 0, "%d kept, %d tries went through the ground" % [kept, sinks])


# The skip's crest against the ramp's end wall: balls set into the iron there and dropped on it from above. Each has to
# come free of the seam, by itself or pushed.
func _at_the_seam(where: String, rig, skip: int) -> void:
	var hub: Vector3 = rig.global_position
	var out: Vector3 = rig.bearings[skip]
	var side := out.cross(Vector3.UP)
	# Over the seam a ball lies in a slot under open sky, so only the way it rolled counts there, and no iron over it.
	await _in_the_iron("%s%s up, at the seam" % [where, rig.skips[skip].name], where, rig, skip, range(8).map(func(k): return 37.5 + k), func(at: Vector3) -> bool:
		return absf((at - hub).dot(out) - 41.0) > 8.0 and not ground.covered(at))
	# Farther out the ramp is one long body: a ball in it has to come out from under it.
	await _in_the_iron("%s%s up, in the ramp" % [where, rig.skips[skip].name], where, rig, skip, range(47, 78, 3), func(at: Vector3) -> bool: return ground.in_the_open(at))


# Balls set into the iron at the ground's height, and on top of it, `reach` metres out from the hoist. None may stay.
func _in_the_iron(mood: String, where: String, rig, skip: int, reach: Array, is_out: Callable) -> void:
	var hub: Vector3 = rig.global_position
	var out: Vector3 = rig.bearings[skip]
	var side := out.cross(Vector3.UP)
	var places := []
	for r in reach:
		for off in range(-14, 15, 2):
			var low := _on_land(hub + out * r + side * off)
			places.append(low)
			var top := ground.under(low + Vector3.UP * 14.0)
			if top.is_finite() and top.y > low.y:
				places.append(top + Vector3.UP * (Ground.R + 0.1))
	var free := func(at: Vector3) -> bool:
		var off := at - hub
		return not _under_ground(at) and not _in_iron(at, rig) and (absf(off.dot(side)) > LANE_HALF_M or is_out.call(at))
	# Places deep in the iron, asked of the rule itself: none is a way out.
	var deep := [30.0, 35.0, 52.0, 58.0, 64.0].map(func(r): return _on_land(hub + out * r)).filter(func(at): return rig.surface(at.x, at.z) > at.y)
	t.check("%s: a ball in the iron or under the ground is not out" % mood, not deep.is_empty() and deep.all(func(at): return not free.call(at) and not free.call(at + Vector3.DOWN * 4.0)), "%d places" % deep.size())
	var gone := await ground.can_leave(places, 4.0, free)
	var kept := 0
	var shut := 0
	var sank := 0
	# Each takes the player's keys two minutes where nothing leads out, so only so many are asked, spread over all.
	var holds := range(places.size()).filter(func(i): return gone[i]["ways"] == 0)
	var most := int(_list(OS.get_cmdline_user_args(), "--tries=", [IRON_TRIES])[0])
	var asked := holds.filter(func(i): return holds.find(i) % maxi(1, ceili(float(holds.size()) / most)) == 0)
	for i in places.size():
		if gone[i]["ways"] == Ground.WAYS:
			continue
		sank += int(_under_ground(gone[i]["rest"]))
		kept += int(gone[i]["ways"] == 0)
		var tries := {"out": true, "by": "not asked"}
		if i in asked:
			tries = await _player_leaves(places[i], free)
			shut += int(not tries["out"])
			if not tries["out"]:
				_find("seam", where, places[i], "%s: STAYS CAUGHT, 0 of %d pushed balls leave" % [mood, Ground.WAYS])
		print("[seam] %s | from %s, came to rest at %s | %d of %d pushed balls leave | the player %s, %s" % [mood, places[i], gone[i]["rest"], gone[i]["ways"], Ground.WAYS,
			"was" if tries["by"] == "not asked" else "gets out" if tries["out"] else "STAYS CAUGHT", tries["by"]])
	t.check("%s: no place keeps the ball" % mood, shut == 0 and asked.size() == holds.size() and not places.is_empty(),
		"%d places, %d keep every loose ball, %d of these asked with the player's, %d keep it, from %d the first ball sank into the ground" % [places.size(), kept, asked.size(), shut, sank])


# The plate comes down on balls that lie at every free spot under and beside it: loose ones all at once, then the player's
# own one spot after the other, rolling at the plate. None may go through the ground.
func _falls(where: String) -> void:
	var pit = game.flow.warden.mount_driver.pit
	if not t.check("%s: the hoist stands" % where, pit != null):
		return
	game.ctx.calm = false
	for skip in pit.rig.skips.size():
		await _plate_falls(where, pit, skip)
	_hold_skip = []
	game.ctx.calm = true


func _plate_falls(where: String, pit, skip: int) -> void:
	var hub: Vector3 = pit.rig.global_position
	var out: Vector3 = pit.rig.bearings[skip]
	var side := out.cross(Vector3.UP)
	var mood := "%s%s falls" % [where, pit.rig.skips[skip].name]
	_hold_skip = [pit.hoist, skip, "up"]
	await _seconds(1.5)
	var spots := []
	for r in range(26, 45, 2):
		for off in range(-18, 19, 2):
			var at := _on_land(hub + out * r + side * off)
			if ground.fits(at):
				spots.append(at)
	var balls := spots.map(func(at): return ground.loose_ball(at))
	_hold_skip[2] = "moving"
	var sunk := {}
	for tick in 9 * Engine.physics_ticks_per_second:
		await physics_frame
		for i in balls.size():
			if not sunk.has(i) and _under_ground(balls[i].global_position):
				sunk[i] = balls[i].global_position
	for ball in balls:
		ball.free()
	print("[falls] %s | %d loose balls, %d pushed through the ground, from %s" % [mood, spots.size(), sunk.size(), sunk.keys().slice(0, 12).map(func(i): return spots[i])])
	var tried := 0
	var gone := 0
	for i in spots.size():
		var off: float = (spots[i] - hub).dot(side)
		# The spots that sank a loose ball, and some of the others.
		if not (sunk.has(i) and tried < 16 or i % 12 == 0):
			continue
		tried += 1
		_hold_skip[2] = "up"
		await _seconds(0.5)
		gone += int(await _pushed_through(mood, where, spots[i], side * -signf(off) * 6.0, pit.rig))
	t.check("%s: the plate pushes no ball through the ground" % mood, gone == 0 and tried > 0, "%d places tried with the player's ball, %d went through; of %d loose balls %d" % [tried, gone, spots.size(), sunk.size()])


# The player's ball under the moving plate for 5 s, or on it where the iron is filled.
func _pushed_through(mood: String, where: String, at: Vector3, velocity: Vector3, rig) -> bool:
	player.reset_to(at, velocity)
	var last: Vector3 = player.ball_position()
	_hold_skip[2] = "moving"
	for tick in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		var here: Vector3 = player.ball_position()
		if _under_ground(here) or here.distance_to(last) > CARRIED_M:
			_find("sunk", where, at, "%s: the plate pushes the player's ball through the ground, or the net sets it back: at %s, then %s" % [mood, last, here])
			return true
		last = here
	if T.plant_active("--plant-sunk"):
		print("[planted] %s | from %s, ends at %s: %s" % [mood, at, last, _iron_round(last, rig)])
	if _in_iron(last, rig):
		_find("sunk", where, at, "%s: the plate leaves the player's ball inside or under the iron, at %s" % [mood, last])
		return true
	return false


# The places where the plate once pushed a ball through, and all round them, each many times with the plate at another
# point of its way. A place that iron now fills is asked on top of that iron.
func _again(where: String) -> void:
	var pit = game.flow.warden.mount_driver.pit
	if not t.check("%s: the hoist stands" % where, pit != null):
		return
	var turns := int(_list(OS.get_cmdline_user_args(), "--turns=", [AGAIN_TURNS])[0])
	game.ctx.calm = false
	for k: String in _list(OS.get_cmdline_user_args(), "--places=", range(AGAIN.size()).map(func(one): return str(one))):
		var row: Dictionary = AGAIN[int(k)]
		var skip: int = range(pit.rig.skips.size()).filter(func(one): return pit.rig.skips[one].name == row["skip"])[0]
		var mood := "%s%s again" % [where, row["skip"]]
		_hold_skip = [pit.hoist, skip, "up"]
		await _seconds(1.5)
		var starts := []
		var on_top := 0
		for ix in range(-1, 2):
			for iz in range(-1, 2):
				var at := _on_land(Vector3(row["at"].x + ix, 0.0, row["at"].y + iz))
				if not ground.fits(at):
					var top := ground.under(at + Vector3.UP * 14.0, 20.0)
					if not top.is_finite() or not ground.fits(top + Vector3.UP * (Ground.R + 0.3)):
						continue
					at = top + Vector3.UP * (Ground.R + 0.3)
					on_top += 1
				starts.append(at)
		# One under the ground and one shut in the iron: both have to be told, on any hoist.
		if T.plant_active("--plant-sunk"):
			# Under the plate a ball ends on top of it, so the shut one lies in the ramp behind, whose iron never moves.
			var low := _on_land(pit.rig.global_position + pit.rig.bearings[skip] * 46.0)
			_shut_room(low, 2.0)
			starts = [_on_land(Vector3(row["at"].x, 0.0, row["at"].y)) + Vector3.DOWN * 4.0, low]
		var tries := 0
		var gone := 0
		for at: Vector3 in starts:
			for turn in turns:
				_hold_skip[2] = "up"
				await _seconds(0.3)
				_skip_from = Engine.get_physics_frames() - roundi(4.0 * Engine.physics_ticks_per_second * turn / turns)
				tries += 1
				gone += int(await _pushed_through(mood, where, at, Vector3.RIGHT.rotated(Vector3.UP, turn * TAU * 0.382) * 6.0, pit.rig))
		print("[again] %s round %s | %d places, %d of them on top of filled iron | %d tries, %d went through the ground or stayed in the iron" % [mood, row["at"], starts.size(), on_top, tries, gone])
		t.check("%s: no ball goes through the ground round %s" % [mood, row["at"]], gone == 0 and tries > 0, "%d of %d" % [gone, tries])
	_hold_skip = []
	_skip_from = 0
	game.ctx.calm = true


# Loose balls rolled at the hoist's iron from outside: along both edges of each lane, square and slanting, and at both
# ends. None may come to lie under a ramp or a skip.
func _doors(where: String) -> void:
	var pit = game.flow.warden.mount_driver.pit
	if not t.check("%s: the hoist stands" % where, pit != null):
		return
	var rig = pit.rig
	var iron: Array = rig.get_children().filter(func(body): return body is PhysicsBody3D and (String(body.name).begins_with("Ramp") or String(body.name).begins_with("Skip")))
	# A ball set under a plate that has room below it has to be seen as under the iron, or none rolled in would be.
	_hold_skip = [pit.hoist, 0, "up"]
	await _seconds(1.5)
	var under: Array = ROWS.filter(func(row): return row["id"] == "pit")[0]["known"]
	var seen := under.filter(func(at): return _under_iron(at, iron, rig))
	print("[door] %s | the look under the iron sees %d of %d places known to lie there | iron %s" % [where, seen.size(), under.size(), iron.map(func(body): return String(body.name))])
	t.check("%s: a place under the iron is seen as one" % where, seen.size() == under.size())
	for state: String in _list(OS.get_cmdline_user_args(), "--states=", ["up", "half", "down", "moving"]):
		for skip in rig.skips.size():
			# The moving plate meets the balls at another point of its way each time.
			for turn in (DOOR_TURNS if state == "moving" else 1):
				_hold_skip = [pit.hoist, skip, "up" if state == "moving" else state]
				await _seconds(1.5)
				_hold_skip[2] = state
				_skip_from = Engine.get_physics_frames() - roundi(4.0 * Engine.physics_ticks_per_second * turn / DOOR_TURNS)
				await _roll_at_iron("%s%s %s%s" % [where, rig.skips[skip].name, state, " %d" % turn if state == "moving" else ""], where, rig, skip, iron)
	_hold_skip = []
	_skip_from = 0


func _roll_at_iron(mood: String, where: String, rig, skip: int, iron: Array) -> void:
	var hub: Vector3 = rig.global_position
	var out: Vector3 = rig.bearings[skip]
	var side := out.cross(Vector3.UP)
	var starts := []
	for r in range(26, 79, 2):
		for hand: float in [-1.0, 1.0]:
			for slant: float in [-0.6, 0.0, 0.6]:
				starts.append([hub + out * (r - slant * 12.0) + side * hand * (rig.half_width(r) + 12.0), (out * slant - side * hand).normalized()])
	for off in range(-20, 21, 4):
		starts.append([hub + out * 88.0 + side * off, -out])
		starts.append([hub + out * 20.0 + side * off, out])
	starts = starts.map(func(start): return [_on_land(start[0]), start[1]]).filter(func(start): return ground.fits(start[0]) and not _under_iron(start[0], iron, rig))
	for speed: float in DOOR_SPEEDS:
		var balls := starts.map(func(start): return ground.loose_ball(start[0], start[1] * speed))
		var was_in := {}
		var sank := 0
		for tick in roundi(minf(4.0, 1.5 + 30.0 / speed) * Engine.physics_ticks_per_second):
			await physics_frame
			for i in balls.size():
				if (tick + i) % 4 == 0 and not was_in.has(i) and _under_iron(balls[i].global_position, iron, rig):
					was_in[i] = balls[i].global_position
		# One that only passes is gone two seconds later. One that lies there is then pushed all ways from where it lies.
		var there := range(balls.size()).filter(func(i): return _under_iron(balls[i].global_position, iron, rig))
		var was := there.map(func(i): return balls[i].global_position)
		if not there.is_empty():
			await _seconds(2.0)
		var stay := []
		var beneath := 0
		for i in balls.size():
			var at: Vector3 = balls[i].global_position
			var roof := ground.over(at)
			if roof in iron and not _under_iron(at, iron, rig) and beneath < 3:
				beneath += 1
				print("[door open] %s | %.0f m/s from %s along %s | at %s, not under it: %s" % [mood, speed, starts[i][0], starts[i][1], at, _iron_round(at, rig)])
			sank += int(_under_ground(at))
			if i in there and not _under_ground(at) and _under_iron(at, iron, rig) and at.distance_to(was[there.find(i)]) < 1.0:
				stay.append([starts[i][0], at, starts[i][1], _iron_round(at, rig)])
			balls[i].free()
		var tried := await ground.can_leave(stay.map(func(one): return one[1]), 4.0)
		print("[door] %s | %d balls at %.0f m/s | %d were under the iron, %d lie there 2 s after the end, %d under the ground" % [mood, starts.size(), speed, was_in.size(), stay.size(), sank])
		for i in was_in.keys().slice(0, 6):
			print("[door in] %s | %.0f m/s from %s along %s | under the iron at %s" % [mood, speed, starts[i][0], starts[i][1], was_in[i]])
		for i in stay.size():
			var one: Array = stay[i]
			_find("door", where, one[1], "%s: rolled in under the iron at %.0f m/s from %s along %s and lies there, %d of 8 ways lead out, %s%s" % [mood, speed, one[0], one[2], tried[i]["ways"], one[3], "" if tried[i]["ways"] > 0 else ", STAYS CAUGHT"])
		t.check("%s: no ball rolls in under the iron at %.0f m/s" % [mood, speed], stay.is_empty() and not starts.is_empty(), "%d of %d" % [stay.size(), starts.size()])


# Under the hoist's iron: the plate or ramp stands higher than the ball's middle there. That needs no iron seen overhead,
# for a ray out of solid iron meets nothing. A post that leans over a ball holds nothing; other iron counts from HOLDS_M down.
func _under_iron(at: Vector3, iron: Array, rig) -> bool:
	var roof: Dictionary = ground.roof(at)
	return rig.surface(at.x, at.z) > at.y or roof.get("collider") in iron and roof["position"].y - at.y < HOLDS_M


func _in_iron(at: Vector3, rig) -> bool:
	return rig.surface(at.x, at.z) > at.y or ground.in_solid(at)


func _iron_round(at: Vector3, rig) -> String:
	var roof: Dictionary = ground.roof(at)
	var above := "nothing above" if roof.is_empty() else "%s %.1f m above its middle" % [roof["collider"].name, roof["position"].y - at.y]
	return "%s, plate or ramp surface at %.1f, touches %s" % [above, rig.surface(at.x, at.z), ", ".join(ground.names_at(at))]


func _on_land(at: Vector3) -> Vector3:
	return Vector3(at.x, game.ctx.terrain.floor_height(at.x, at.z) + Ground.R + 0.1, at.z)


# A fight moves its own skip each step, so it is told again each step. Moving is a blow every four seconds: down with
# the cage's rise, back up as the cage sinks.
func _drive_skip() -> void:
	var hoist = _hold_skip[0]
	var at := fmod((Engine.get_physics_frames() - _skip_from) / float(Engine.physics_ticks_per_second), 4.0)
	var share: float = {"up": 0.0, "half": 0.5, "down": 1.0, "moving": clampf((4.0 - at) / 3.0, 0.0, 1.0)}[_hold_skip[2]]
	hoist.last_skip = _hold_skip[1]
	# The cage follows the height at once, so it is moved no faster than the hoist itself takes up a skip.
	var most: float = hoist.SKIP_TRAVEL * hoist.LEVEL / hoist.SKIP_DROP / Engine.physics_ticks_per_second
	hoist.height = move_toward(hoist.height, hoist.LEVEL * 0.99 * share, INF if T.plant_active("--plant-snap") else most)
	hoist.speed = 0.0
	hoist.idle = 0.0


# --- the whole length of a tube, once the fight is won ---


# Balls pushed from every spot on, in and under a tube and 4 m around it. One is free when it comes into the open, or to
# a spot from which another one does: that way a bent tube with an open end is no trap.
# A name like place_1 stands for the row's own place of that number and PLACE_M round it.
func _strip(row: Dictionary, named: String) -> void:
	var where := "%s won, %s" % [row["id"], named]
	var box: AABB
	if named.begins_with("place_"):
		var at: Vector3 = row["places"][int(named.get_slice("_", 1))]
		box = AABB(at, Vector3.ZERO).grow(PLACE_M)
		player.reset_to(at + Vector3.UP * PLACE_M)
		await _seconds(2.0)
	else:
		var tube: Node = game.find_child(named, true, false)
		if not t.check("%s: the tube stands" % where, tube != null):
			return
		box = _box_of(tube).grow(4.0)
	if T.plant_active("--plant-pocket"):
		box = _plant_two_rooms(box)
	ground = Ground.new(self, box.get_center(), Vector2(box.size.x, box.size.z).length() * 0.5)
	ground.sunk = _under_ground
	ground.ignore([player.body().get_rid()] as Array[RID])
	ground.scan(box.end.y, box.position.y - 6.0)
	var spots: Array = Array(ground.spots).filter(func(at): return at.x > box.position.x and at.x < box.end.x and at.z > box.position.z and at.z < box.end.z)
	var open := []
	for at: Vector3 in spots:
		if open.is_empty() and ground.in_the_open(at) and not _under_ground(at):
			var tries: Dictionary = await _player_leaves(at)
			if tries["out"]:
				open.append(at)
			break
	t.check("%s: the player's ball can be steered now" % where, not open.is_empty(), "%d spots, box %s" % [spots.size(), box])
	await _keepers(where, spots, true)


# Every spot from which no loose ball comes into the open, and the player's own ball at one of each group of them. With
# `rolled` a group only counts when a ball from outside gets there: the spots also lie in rooms no ball can enter.
func _keepers(where: String, spots: Array, rolled := false) -> void:
	var out := await ground.can_leave(spots, 4.0)
	var free := {}
	var cells := {}
	for i in spots.size():
		cells.get_or_add(Vector3i((spots[i] / 1.5).round()), []).append(i)
		if out[i]["ways"] > 0:
			free[i] = true
	var leads := out.map(func(one): return _spots_by(one["trail"], spots, cells))
	var grown := true
	while grown:
		grown = false
		for i in spots.size():
			if not free.has(i) and leads[i].any(func(k): return free.has(k)):
				free[i] = true
				grown = true
	var held := range(spots.size()).filter(func(i): return not free.has(i) and not _under_ground(spots[i]))
	var rooms := []
	for i in held:
		var room := rooms.filter(func(one): return spots[one[0]].distance_to(spots[i]) < STRIP_APART_M)
		if room.is_empty():
			rooms.append([i])
		else:
			room[0].append(i)
	print("[strip] %s | %d spots, %d keep every loose ball, in %d groups" % [where, spots.size(), held.size(), rooms.size()])
	for room in rooms:
		var lid = ground.over(spots[room[0]])
		print("[strip room] %s | %s and %d spots within %.0f m | a ball moves %.1f m at most | beside %s | under %s" % [where, spots[room[0]], room.size() - 1, STRIP_APART_M,
			out[room[0]]["best"], ground.bodies_at(spots[room[0]], Ground.R + 0.15), "nothing" if lid == null else _full_name(lid)])
		print("[strip room] %s | %s: %s" % [where, spots[room[0]], _by_the_return_rule(spots[room[0]])])
	var share: PackedStringArray = _list(OS.get_cmdline_user_args(), "--share=", ["0/1"])[0].split("/")
	var outside := range(spots.size()).filter(func(i): return free.has(i) and ground.in_the_open(spots[i]) and not _under_ground(spots[i])) if rolled else []
	var steps := _led_to(outside, leads)
	var kept := 0
	var only_set := 0
	for k in rooms.size():
		if k % int(share[1]) != int(share[0]):
			continue
		var at: Vector3 = spots[rooms[k][0]]
		var tries: Dictionary = await _player_leaves(at)
		if tries["out"]:
			continue
		var how := ""
		if rolled:
			how = await _thrown_in(rooms[k].map(func(i): return spots[i]), outside.map(func(i): return spots[i]))
			if how == "" and rooms[k].any(func(i): return steps.has(i)):
				how = "reached from outside in steps, by several balls one after the other"
				await _show_crossing(where, spots, held, steps, rooms[k])
			if how == "":
				how = await _slammed_in(where, rooms[k].map(func(i): return spots[i]))
		if rolled and how == "":
			only_set += 1
			how = "ONLY SET there, no ball from outside got in"
		else:
			kept += 1
		_find("strip" if how == "" or not how.begins_with("ONLY") else "set-only", where, at, "STAYS CAUGHT, %s, the player's ball moves %.1f m at most, %s, beside %s" % [how, tries["best"], tries["by"], ground.bodies_at(at, Ground.R + 0.15)])
	t.check("%s: no spot a ball gets to keeps it" % where, kept == 0 and not spots.is_empty() and (not rolled or not outside.is_empty()),
		"%d groups keep loose balls, %d keep the player's, %d more keep it but no ball from outside got in, %d spots outside" % [rooms.size(), kept, only_set, outside.size()])


# Where a body hangs in the game's tree, and which meshes stand beside it.
func _full_name(body: Node) -> String:
	var meshes := body.get_parent().find_children("*", "MeshInstance3D", true, false).filter(func(one): return one.mesh != null)
	return "%s, meshes %s" % [body.get_path(), meshes.slice(0, 4).map(func(one): return "%s (%s)" % [one.name, one.mesh.resource_path.get_file()])]


# Whether the park's return may keep a place: by its map, and by asking for room. It then still has to be rolled over.
func _by_the_return_rule(at: Vector3) -> String:
	var terrain = game.ctx.terrain
	var map = terrain.map()
	var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % String(map.park["map"]))
	var back: Vector3 = terrain.drop_point(at.x, at.z)
	return "the return rule's map %s it, its room check says %s, a ball set back lies %.1f m off this height, covered there %s" % [
		"takes" if SafeGround.good(graph, map.play_rect, ParkGraph.lattice_index(at.x, at.z)) else "refuses",
		terrain.has_room(Vector2(at.x, at.z)) if terrain.has_method("has_room") else "nothing", back.y - at.y, ground.covered(back)]


# Balls from open ground round a room, rolled and thrown at its spots, every other one hopping. How one came to lie in it, or "".
func _thrown_in(room: Array, outside: Array) -> String:
	var near := outside.filter(func(at): return at.distance_to(room[0]) > 3.0 and at.distance_to(room[0]) < THROW_FROM_M)
	near.sort_custom(func(a, b): return hash(a) < hash(b))
	near = near.slice(0, THROWS)
	for speed: float in DOOR_SPEEDS:
		var goals := range(near.size()).map(func(i): return room[i % room.size()])
		var balls := range(near.size()).map(func(i): return ground.loose_ball(near[i], (goals[i] - near[i]).normalized() * speed))
		var rate := Engine.physics_ticks_per_second
		for tick in 4 * rate:
			for i in balls.size():
				var way: Vector3 = ((goals[i] - balls[i].global_position) * Vector3(1, 0, 1)).normalized()
				if tick < 2 * rate and balls[i].linear_velocity.dot(way) < Ground.PUSH_TOP:
					balls[i].apply_central_force(way * Ground.PUSH * balls[i].mass)
				if i % 2 == 1 and tick % rate == rate / 4:
					balls[i].apply_central_impulse(Vector3.UP * Ground.JUMP * balls[i].mass)
			await physics_frame
		var how := ""
		for i in balls.size():
			var at: Vector3 = balls[i].global_position
			if how == "" and room.any(func(spot): return spot.distance_to(at) < 1.0 and ground.sees(spot, at)):
				how = "reached from outside at %.0f m/s from %s" % [speed, near[i]]
			balls[i].free()
		if how != "":
			return how
	return ""


# The player's ball and loose ones, straight down and aslant onto a room from above it. How one came to lie in it, or "".
func _slammed_in(where: String, room: Array) -> String:
	var starts := []
	for spot: Vector3 in room:
		for speed: float in RIDES:
			for lean: Vector3 in [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				var from := spot + (Vector3.UP - lean) * RUN_UP
				if T.plant_active("--plant-above"):
					starts.append({"from": spot, "velocity": Vector3.ZERO})
				elif ground.fits(from):
					starts.append({"from": from, "velocity": (spot - from).normalized() * speed})
	var inside := func(at: Vector3) -> bool: return room.any(func(spot): return spot.distance_to(at) < 1.0 and ground.sees(spot, at))
	var how := ""
	for first in range(0, starts.size(), 80):
		var some := starts.slice(first, first + 80)
		var balls := some.map(func(one): return ground.loose_ball(one["from"], one["velocity"]))
		await _seconds(2.0)
		for i in balls.size():
			if how == "" and inside.call(balls[i].global_position):
				how = "reached from above at %.0f m/s from %s" % [some[i]["velocity"].length(), some[i]["from"]]
			balls[i].free()
	var own := range(0, starts.size(), maxi(1, starts.size() / THROWS)).map(func(i): return starts[i])
	for one in own:
		player.reset_to(one["from"], one["velocity"])
		await _seconds(1.0)
		if how == "" and inside.call(player.ball_position()):
			how = "the player's ball came in from above at %.0f m/s from %s" % [one["velocity"].length(), one["from"]]
	print("[from above] %s | %s | %d loose balls and %d of the player's thrown down onto it: %s" % [where, room[0], starts.size(), own.size(), "none in" if how == "" else how])
	return how


# Every spot a pushed ball comes to from one of `from`, or from a spot reached that way.
func _led_to(from: Array, leads: Array) -> Dictionary:
	var out := {}
	var next := from.map(func(i): return [i, -1])
	while not next.is_empty():
		var step: Array = next.pop_back()
		if out.has(step[0]):
			continue
		out[step[0]] = step[1]
		next.append_array(leads[step[0]].map(func(k): return [k, step[0]]))
	return out


# Where the steps cross from free ground into a room that keeps the ball, and whether the player's ball makes that step too.
func _show_crossing(where: String, spots: Array, held: Array, steps: Dictionary, room: Array) -> void:
	var shown := {}
	for i: int in room:
		var to := i
		while steps.get(to, -1) >= 0 and steps[to] in held:
			to = steps[to]
		if steps.get(to, -1) < 0 or shown.has(steps[to]) or shown.size() >= CROSSINGS:
			continue
		var from: int = steps[to]
		shown[from] = true
		var inside := func(at: Vector3) -> bool: return held.any(func(k): return spots[k].distance_to(at) < 1.0 and ground.sees(spots[k], at))
		var came := ""
		var tried := 0
		for keys in [[], ["shift_pressed"], ["jump_pressed"]]:
			for k in Ground.WAYS:
				player.reset_to(spots[from])
				source.hold = {"move": Vector2.UP.rotated(k * TAU / Ground.WAYS)}
				for key in keys:
					source.press[key] = true
					source.hold[key.replace("pressed", "held")] = true
				await _seconds(2.0)
				source.hold = {}
				tried += 1
				if came == "" and inside.call(player.ball_position()):
					came = "the player's ball gets in too, stick %d %s, to %s" % [k, keys, player.ball_position()]
		print("[crossing] %s | from %s (stands in %s) to %s | %s" % [where, spots[from], ground.bodies_at(spots[from]), spots[to],
			came if came != "" else "the player's ball does not get in, %d tries" % tried])


# --- iron that appears round a ball ---


# The last floor of the Waking: its climb turns solid in one tick while the ball still falls from the floor above. Balls
# lie and hang everywhere as it does. None may be shut in or go through the floor, and none may stay under the climb.
func _climb(row: Dictionary, where: String) -> void:
	if T.plant_active("--plant-pocket"):
		_plant_pocket(_floor_middle(row))
	var fell := {}
	for i in _hung.size():
		var ball: RigidBody3D = _hung[i]
		var low := ground.under(ball.global_position, 6.0)
		var over := ground.over(ball.global_position)
		if not low.is_finite():
			fell[i] = ball.global_position
		elif over != null and ball.linear_velocity.length() < 1.0:
			_hung_at.append(ball.global_position)
	var lie := _hung_at.duplicate()
	var many := _hung.size()
	for ball in _hung:
		ball.free()
	_hung.clear()
	_hung_at.clear()
	var middle := _floor_middle(row)
	var inside: Array = fell.values().filter(func(at): return Vector2(at.x - middle.x, at.z - middle.z).length() < row["radius"])
	print("[climb] %s | %d balls hung there as the climb appeared | %d lie still under something, %d have no floor under them, %d of these inside the hall: %s" % [where, many,
		lie.size(), fell.size(), inside.size(), inside.slice(0, 6)])
	t.check("%s: the new climb pushes no ball through the floor" % where, inside.is_empty() and many > 0, "%d of %d" % [inside.size(), many])
	_scan(row, _floor_middle(row))
	var spots: Array = Array(ground.spots).filter(func(at): return ground.covered(at))
	print("[climb] %s | %d of %d spots have something over them" % [where, spots.size(), ground.spots.size()])
	# Every third open spot too: from there balls are rolled and thrown at each place that keeps a ball.
	var open := Array(ground.spots).filter(func(at): return not ground.covered(at))
	spots.append_array(range(0, open.size(), 3).map(func(i): return open[i]))
	await _keepers(where + ", as it stands", spots, true)
	if not lie.is_empty():
		await _keepers(where + ", where balls came to lie", lie)


# Before the last floor breaks: a ball every 2 m, under it as when one falls through an open plate, on it and above it.
func _hang(row: Dictionary) -> void:
	var middle := _floor_middle(row)
	for x in range(-32, 33, 2):
		for z in range(-32, 33, 2):
			var far := Vector2(x, z).length()
			if far < 12.0 or far > 32.0:
				continue
			for up in [-4.0, -2.0, 1.2, 5.0, 9.0]:
				var at := middle + Vector3(x, up, z)
				if ground.fits(at):
					_hung.append(ground.loose_ball(at))


func _spots_by(trail: Array, spots: Array, cells: Dictionary) -> Array:
	var out := {}
	for at: Vector3 in trail:
		for k: int in cells.get(Vector3i((at / 1.5).round()), []):
			if spots[k].distance_to(at) < 1.0 and ground.sees(spots[k], at):
				out[k] = true
	return out.keys()


func _box_of(node: Node) -> AABB:
	var box := AABB()
	var first := true
	for shape: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
		if not shape.shape is ConcavePolygonShape3D:
			continue
		for corner: Vector3 in shape.shape.get_faces():
			var at := shape.global_transform * corner
			box = AABB(at, Vector3.ZERO) if first else box.expand(at)
			first = false
	return box


# --- at the rim ---


# The player's own ball, for a hall may lead that one back and no other: rolled into the rim, and thrown out over it.
# One that is still out there after RIM_S has to get away by the player's keys. None may leave the hall.
func _rim(rim: Dictionary, where: String, middle: Vector3) -> void:
	var sent := 0
	var blocked := 0
	var stayed := 0
	var bad := 0
	for k in RIM_WAYS:
		var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / RIM_WAYS)
		for speed: float in SPEEDS:
			for thrown in [false, true]:
				var from: Vector3 = middle + out * (rim["over"] if thrown else rim["start"]) + Vector3.UP * (rim["up"] if thrown else Ground.R + 0.1)
				if not ground.fits(from):
					blocked += 1
					continue
				sent += 1
				var how := "%s at %d deg, %.0f m/s" % ["thrown over" if thrown else "rolled in", k * 360 / RIM_WAYS, speed]
				var end := await _to_rim(from, out * speed + (Vector3.UP * 4.0 if thrown else Vector3.ZERO), middle, rim)
				var off := end - middle
				var far := Vector2(off.x, off.z).length()
				if far > rim["beyond"] or off.y < -Ground.R:
					bad += 1
					_find("rim", where, end, "%s: the ball left the hall" % how)
					continue
				var planted := T.plant_active("--plant-rim") and sent == 1
				if far < rim["back"] and not planted:
					continue
				stayed += 1
				if planted:
					_pen(end)
					await _seconds(0.1)
				var tries: Dictionary = await _player_leaves(end)
				if not tries["out"]:
					bad += 1
					_find("rim", where, end, "%s: STAYS CAUGHT between %s, the farthest try moved it %.1f m" % [how, ground.names_at(end), tries["best"]])
	t.check("%s: every ball sent to the rim gets away from it" % where, bad == 0 and sent > blocked,
		"%d sent, %d starts blocked, %d still at the rim after %.0f s, %d bad" % [sent, blocked, stayed, RIM_S, bad])


func _to_rim(from: Vector3, velocity: Vector3, middle: Vector3, rim: Dictionary) -> Vector3:
	player.reset_to(from, velocity)
	var reached := false
	for tick in roundi(RIM_S * Engine.physics_ticks_per_second):
		await physics_frame
		var off: Vector3 = player.ball_position() - middle
		var far := Vector2(off.x, off.z).length()
		reached = reached or far > rim["back"]
		if far > rim["beyond"] or (reached and far < rim["back"] and off.y < Ground.R * 2.0):
			break
	return player.ball_position()


func _pen(at: Vector3) -> void:
	for side in [Vector3.RIGHT, Vector3.LEFT]:
		_solid(Vector3(1.0, 24.0, 6.0), at + side * 2.0)
		_solid(Vector3(3.0, 24.0, 1.0), at + side.rotated(Vector3.UP, PI * 0.5) * 2.0)


# --- where nothing answers ---


func _silence(row: Dictionary, where: String, middle: Vector3) -> void:
	if T.plant_active("--plant-silence"):
		_fight(row).process_mode = Node.PROCESS_MODE_DISABLED
	if ground.spots.is_empty():
		_scan(row, middle)
	var quiet := 0
	var longest := 0.0
	var places := _stands(row, middle)
	for place in places:
		var waited: float = await _until_heard(row, place["at"], QUIET_S)
		print("[stand] %s %s %s: %.1f s, %s" % [where, place["what"], place["at"], waited, heard])
		longest = maxf(longest, waited)
		if waited >= QUIET_S:
			quiet += 1
			_find("silence", where, place["at"], "standing %s: nothing for %.0f s" % [place["what"], QUIET_S])
	t.check("%s: a standing ball is answered within %.0f s" % [where, QUIET_S], quiet == 0 and not places.is_empty(),
		"%d places, %d quiet, longest %.1f s" % [places.size(), quiet, longest])


# A walled room behind a front that a ram breaks. The front is held up, and the player's ball goes at the hut from every side,
# at every speed, rolling, jumping, with the rope and down onto the roof. Which of them end in the room. Then the front may
# break again, and the ball rams it from the inside. "--plant-hut" starts every ride in the room, and each has to count.
func _hut(named: String) -> void:
	var site = game.find_child(named, true, false)
	if not t.check("%s stands in this run with its front up" % named, site != null and site.wall != null and site.wall.visible and not site.done):
		return
	var bar: float = site.get_parent().ram_bar(site) if site.get_parent().has_method("ram_bar") else -1.0
	print("[hut] %s at %s, its front looks along %s, a ram breaks it from %.1f m/s" % [named, site.global_position, site.global_basis.z, bar])
	ground = Ground.new(self, site.global_position, 14.0)
	ground.ignore([player.body().get_rid()] as Array[RID])
	game.run.set_max_hp(1000000.0)
	site.done = true
	var middle: Vector3 = site.to_global(HUT_ROOM.get_center())
	var counts := {}
	var came := []
	for how: String in ["rolls", "jumps", "ropes", "falls"]:
		counts[how] = [0, 0, 0]
		for speed: float in HUT_SPEEDS:
			for k in 16:
				var way := Vector3.RIGHT.rotated(Vector3.UP, (k + 0.5) * TAU / 16.0)
				var from: Vector3 = middle - way * HUT_FROM_M
				from.y = game.ctx.terrain.floor_height(from.x, from.z) + Ground.R + 0.1
				var velocity := way * speed
				if how == "falls":
					from = middle + Vector3.UP * 14.0 - way * (k % 4) * 2.0
					velocity = (way * (k % 3) * 0.5 + Vector3.DOWN).normalized() * speed
				if T.plant_active("--plant-hut"):
					from = middle
					velocity = Vector3.ZERO
				if not ground.fits(from):
					continue
				player.reset_to(from, velocity)
				game.camera.snap(way)
				counts[how][0] += 1
				source.hold = {} if how == "falls" else {"move": Vector2(0.0, 1.0)}
				if how == "ropes":
					source.press = {"line_pressed": true}
					source.hold["line_held"] = true
				var near := false
				for tick in roundi(2.5 * Engine.physics_ticks_per_second):
					if how == "jumps" and tick % 40 == 20:
						source.press["jump_pressed"] = true
					await physics_frame
					near = near or HUT_ROOM.grow(2.5).has_point(site.to_local(player.ball_position()))
				source.hold = {}
				await _seconds(0.3)
				counts[how][1] += int(near)
				var local: Vector3 = site.to_local(player.ball_position())
				if HUT_ROOM.has_point(local):
					counts[how][2] += 1
					came.append("%s at %.0f m/s from %s, toward the front %.1f m/s, lies at %s in the hut's frame" % [how, speed, from, -way.dot(site.global_basis.z) * speed, local])
	print("[hut] %s | rides, of them at the hut, of them in the room: %s" % [named, counts])
	for line in came.slice(0, 20):
		print("[hut] in: %s" % line)
	t.check("%s: no ball gets in while its front stands" % named, came.is_empty(), "%d got in" % came.size())
	site.done = false
	var best := 0.0
	var tries := 0
	for keys in [{}, {"shift_held": true}, {"jump_held": true}]:
		for aside in [-2.0, 0.0, 2.0]:
			if not site.wall.visible:
				break
			player.reset_to(site.to_global(Vector3(aside, 1.0, -7.0)))
			game.camera.snap(site.global_basis.z)
			for key in keys:
				source.press[key.replace("held", "pressed")] = true
			source.hold = keys.merged({"move": Vector2(0.0, 1.0)})
			tries += 1
			for tick in 3 * Engine.physics_ticks_per_second:
				await physics_frame
				best = maxf(best, player.body().linear_velocity.dot(site.global_basis.z))
			source.hold = {}
	var end: Vector3 = site.to_local(player.ball_position())
	print("[hut] %s | rammed from the inside %d times, at most %.1f m/s: the front %s, the ball %s" % [named, tries, best,
		"stands" if site.wall.visible else "breaks", "is still in the room" if HUT_ROOM.has_point(end) else "is out at %s" % end])


# A high place where the fight leaves the ball alone: for how long and what ends it, and whether a player comes to rest up
# there. Twenty rides from the yard for each weight, half of them boosted, with a jump before the wall and the brake on top.
# "--plant-perch" sets the ball on top instead, and each such try has to count.
func _perch(row: Dictionary, where: String) -> void:
	game.run.set_max_hp(1000000.0)
	var perch: Vector3 = row["perch"]
	var waited: float = await _until_heard(row, perch, PERCH_QUIET_S)
	print("[perch] %s | standing at %s: quiet for %.1f s, then %s; the ball ends at %s" % [where, perch, waited, heard if heard != "" else "still nothing", player.ball_position()])
	if ground.spots.is_empty():
		_scan(row, _floor_middle(row))
	var terrain = game.ctx.terrain
	var yard := Array(ground.spots).filter(func(at): return at.y - terrain.height(at.x, at.z) < 1.5 * Ground.R and not ground.covered(at))
	for heft: float in PERCH_HEFTS:
		game.run.mass = (heft - 1.0) / RunState.HEFT_PER_MASS
		var rests := []
		var tops := []
		for i in 20:
			var side := Vector3.FORWARD.rotated(Vector3.UP, TAU * (i / 4) / 5.0)
			var goal: Vector3 = perch + side * PERCH_FROM_M[i % 2]
			yard.sort_custom(func(a, b): return a.distance_squared_to(goal) < b.distance_squared_to(goal))
			var from: Vector3 = yard[0]
			var way := ((perch - from) * Vector3(1, 0, 1)).normalized()
			var fast := i % 4 >= 2
			if T.plant_active("--plant-perch"):
				from = perch
				way = Vector3.ZERO
			player.reset_to(from + Vector3.UP * 0.1, way * PERCH_SPEEDS[int(fast)])
			if way != Vector3.ZERO:
				game.camera.snap(way)
			var top := -INF
			var jumped := false
			for tick in roundi(6.0 * Engine.physics_ticks_per_second):
				var here: Vector3 = player.ball_position()
				var gone := Vector2(here.x - perch.x, here.z - perch.z).length()
				var up: float = here.y - terrain.height(here.x, here.z)
				top = maxf(top, up)
				if up > PERCH_UP_M or gone < 2.0 or T.plant_active("--plant-perch"):
					source.hold = {"brake_held": true}
				elif tick < 3 * Engine.physics_ticks_per_second:
					source.hold = {"move": Vector2(0.0, 1.0), "shift_held": fast, "jump_held": jumped}
					if not jumped and gone < 9.0:
						source.press["jump_pressed"] = true
						jumped = true
				await physics_frame
			source.hold = {}
			var rest: Vector3 = player.ball_position()
			var high: bool = rest.y - terrain.height(rest.x, rest.z) > PERCH_UP_M and player.body().linear_velocity.length() < 1.0 and ground.under(rest, 2.0).is_finite()
			tops.append(snappedf(top, 0.1))
			if high:
				rests.append("%s, %.1f m from the place, ridden from %s at %.0f m/s" % [rest, rest.distance_to(perch), from, PERCH_SPEEDS[int(fast)]])
		print("[perch] %s | heft %.1f: %d of 20 rides come to rest more than %.0f m up; highest above the ground %s; %s" % [where, game.run.heft(), rests.size(), PERCH_UP_M, tops, rests])
	game.run.mass = 0.0


# The middle ground, the edge, the highest spots and the most covered ones.
func _stands(row: Dictionary, middle: Vector3) -> Array:
	var out := []
	for share: Array in [["in the open", 0.35, 3], ["half way out", 0.65, 4], ["at the edge", 0.92, 4]]:
		for k in share[2]:
			var way := Vector3.FORWARD.rotated(Vector3.UP, (k + 0.5) * TAU / share[2])
			var i := ground.nearest(middle + way * row["radius"] * share[1])
			if i >= 0:
				out.append({"what": share[0], "at": ground.spots[i]})
	var high: Array = ground.spots.duplicate()
	high.sort_custom(func(a, b): return a.y > b.y)
	var tops := []
	for at in high:
		if tops.size() < 2 and tops.all(func(other): return other.distance_to(at) > 12.0):
			tops.append(at)
			out.append({"what": "on top", "at": at})
	var covered := []
	for at in ground.spots:
		if covered.size() < 3 and at.distance_to(middle) < row["radius"] * 0.9 and _is_covered(at) \
				and covered.all(func(other): return other.distance_to(at) > 12.0):
			covered.append(at)
			out.append({"what": "under something", "at": at})
	return out


func _is_covered(at: Vector3) -> bool:
	return ground.under(at + Vector3.UP * 7.0, 5.5).is_finite()


func _until_heard(row: Dictionary, at: Vector3, limit: float) -> float:
	source.hold = {}
	player.reset_to(at + Vector3.UP * 0.1)
	await _seconds(0.5)
	heard = ""
	var before := _tells(row)
	var rate := Engine.physics_ticks_per_second
	for tick in roundi(limit * rate):
		await physics_frame
		var now := _tells(row)
		for i in now.size():
			if now[i] > before[i] + 0.001:
				_hear(row["tells"][i])
		before = now
		if heard != "":
			return float(tick) / rate
	return limit


func _tells(row: Dictionary) -> Array:
	return row["tells"].map(func(path: String) -> float:
		var from = game.flow.warden.mount_driver
		for step in path.split("."):
			from = from.get(step)
		return float(from))


# --- plants ---


func _solid(size: Vector3, at: Vector3, tilt := 0.0) -> void:
	var body := StaticBody3D.new()
	body.name = "Planted"
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
	body.rotation.x = tilt


func _block(at: Vector3) -> void:
	_solid(Vector3(3, 6, 3), at)


# A pen with stairs up its outer side and a drop of 4 m inside: a ball gets in and no hop leads out.
func _plant_pocket(middle: Vector3) -> void:
	var at := middle + Vector3(-14.0, 0.0, 0.0)
	for side in [Vector3.RIGHT, Vector3.LEFT]:
		_solid(Vector3(3.0, 12.0, 10.0), at + side * 3.5)
		_solid(Vector3(4.0, 12.0, 3.0), at + side.rotated(Vector3.UP, PI * 0.5) * 3.5)
	_solid(Vector3(3.0, 8.0, 10.0), at + Vector3.LEFT * 6.5)
	_solid(Vector3(3.0, 4.0, 10.0), at + Vector3.LEFT * 9.5)


# Beside a tube: the pen a ball can get into, and a shut room it can only be set into. The box grown over both.
func _plant_two_rooms(box: AABB) -> AABB:
	var pen := _on_land(Vector3(box.position.x - 8.0, 0.0, box.get_center().z))
	_plant_pocket(pen + Vector3.RIGHT * 14.0)
	var shut := _on_land(Vector3(box.position.x - 8.0, 0.0, box.get_center().z + 20.0))
	_shut_room(shut)
	return box.expand(pen + Vector3(-16.0, 8.0, -10.0)).expand(shut + Vector3(-10.0, 8.0, 10.0))


func _shut_room(shut: Vector3, lid := 5.0) -> void:
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		_solid(Vector3(1.0, 12.0, 8.0) if side.z == 0.0 else Vector3(8.0, 12.0, 1.0), shut + side * 3.5)
	_solid(Vector3(8.0, 1.0, 8.0), shut + Vector3.UP * lid)
