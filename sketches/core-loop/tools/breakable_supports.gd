# Read-only audit: which things a ball can break hold something up, or look as if they do, and does anything
# change above or around them when they go? It boots the parks as the game does, waits for every deferred build,
# lists what is breakable in the running scene, then really rolls a ball into each one and compares the scene
# before with the scene WATCH_S later.
#
#   godot --headless --audio-driver Dummy --fixed-fps 60 --path sketches/core-loop -s res://tools/breakable_supports.gd -- \
#     [--park=5,6] [--do=registry,sweep,events] [--only=text] [--shard=0/2] [--list] [--call] [--plant] [--out=/abs/file.json]
#
# --do=registry breaks what the park's breakables list holds, sweep throws a ball at solid things outside that list,
# events calls the park's timed events and breaks what they bring. A shard takes whole groups (name_1, name_2 ...),
# because a group may change something only when enough of it is gone.
# --call breaks each thing through the breakables list while the ball stands still beside it. What a rolled ball and a
# call have in common comes from the break; what only the rolled ball changes comes from its passing.
#
# --plant stands one more support that does nothing under a beam that hangs on nothing: it has to come out as
# exactly one more object without a result.
#
# How a change is told from the park's own life:
# - The ball first stands WATCH_S beside the object without touching it. What moves by itself then never counts.
# - Three crates planted high in the open air are broken first. What changes for them (loot, chips, counters)
#   changes for every break and never counts.
# - What lies inside the broken object's own box, and its own picture, never counts.
# - Sound, effects of the ball itself and loot picked up on the way never count.
# - It looks several times (LOOKS_S), so a load that rolls off and is gone again counts too.
# - Another breakable that goes with the same hit is named, but is no result. One that goes later by itself is.
#
# The verdict: "result" when something is seen or known to move, fall, open or start; "with its group" when it does
# nothing alone but another of its group (name_1, name_2 ...) does; "nothing" otherwise. For "nothing" everything else
# that was different is printed, so that a reader can check it.
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PropKicks := preload("res://src/presentation/prop_kicks.gd")

const WATCH_S := 5.0
const LOOKS_S := [0.5, 1.5, 3.0, 5.0]
const RUN_UP_M := 6.0
const SWEEP_SPEED := 30.0
# Fast enough for every bar, and slow enough that a light ball does not break the neighbours along with it.
const PER_CRUISE := 1.15
const ROLLS := 14
const ROLL_TICKS := 60
const MOVED_M := 0.15
const TURNED := 0.05
const TOUCH_M := 0.35
const OVER_M := 3.0
const BIG_M := 60.0
const SWEEP_PER_KIND := 2
const BUILD_TICKS := 3600
const EVENT_TICKS := 2400
const CRATES := "calibration_crate"
const PLANT := "planted_support"
# A thing so much taller than it is wide reads as a post.
const SLENDER := 1.4
const SUPPORT_WORDS := ["post", "peg", "rope", "mast", "stand", "wheel", "housing", "trestle", "crib", "prop", "leg", "pier", "column",
	"chock", "strut", "brace", "capstan", "bitts", "windlass", "bulkhead", "frame", "tie", "anchor", "stack", "support", "basket"]
# Bookkeeping of the run, never something a player sees stand or fall.
const SKIP_OBJECTS := ["ctx", "_ctx", "player", "_player", "run", "flow", "tuning", "spawner", "build", "events_bus", "presentation"]
const SKIP_FACTS := ["_audio", "audio", "arrivals", "_scratch", "usec", "_sound", "_voice", "_next_pack", "_spawner_cached", "near_lens"]
const SKIP_PARTS := ["PresentationFx", "PanelFx", "PlayerFxRoot", "AmbientLife", "Scrap", "SiteMarkers", "WorldFx", "MachineEffects", "StrikeGlow",
	"GrappleRig", "GroundTraces", "TargetSetDressing", "CompanionBody", "LineView", "StoneMarks", "Sky"]
# Facts and signals that a player would see as something falling, opening, stopping or starting.
const TELLING_FACTS := ["[broken]", ".open", "._standing", "[falls]", ".glazes.size", ".spent", ".done", "strike.carried"]
const TELLING_SIGNALS := ["works_stopped", "camp_broken", "wall_crumbled", "route_opened", "rescue_completed", "activity_done"]
const LOOT_WORDS := ["panel_", "scrap_", "heft_", "part_", "pickup", "cog", "achievement", "line_state"]
const FACT_DEPTH := 5
const FACT_ITEMS := 80

var game
var _parks := [5, 6]
var _only := ""
var _shard := Vector2i(0, 1)
var _list_only := false
var _do := ["registry", "sweep", "events"]
var _paths := {}
var _unread := {}
var _began := 0
var _plant := false
var _call := false
var _out_path := ""
var _heard: Array[String] = []
var _common_nodes := {}
var _common_facts := {}
var _common_heard := {}
var _restless := {}
var _report := {}
var _faces := {}
# What an earlier break brought: its moving on or going away is no result of the next one.
var _fresh := {}
# What a break took along: the neighbour, the one that was hit, and whether it went by itself afterwards.
var _taken := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--park": _parks = Array(value.split(",")).map(func(p: String) -> int: return int(p))
			"--only": _only = value
			"--shard": _shard = Vector2i(int(value.get_slice("/", 0)), int(value.get_slice("/", 1)))
			"--list": _list_only = true
			"--do": _do = Array(value.split(","))
			"--plant": _plant = true
			"--call": _call = true
			"--out": _out_path = value
	_run.call_deferred()


func _run() -> void:
	seed(731)
	_began = Time.get_ticks_msec()
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	_listen()
	for stage: int in _parks:
		await _audit(stage)
	if _out_path != "":
		var file := FileAccess.open(_out_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(_report, "  "))
		file.close()
	print("BREAKABLE_SUPPORTS done")
	game.queue_free()
	await process_frame
	quit(0)


# ---- the park ----

func _audit(stage: int) -> void:
	# Camps and their machines are left out of a calm park, so it is entered awake and calmed once it stands.
	game.ctx.calm = false
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	if not await _built(stage):
		printerr("breakable_supports: stage %d was not built in %d ticks" % [stage, BUILD_TICKS])
		quit(1)
		return
	game.ctx.calm = true
	_clock("built")
	_still_life()
	var park := String(game.ctx.terrain.map().park.map)
	var rows := []
	_report[park] = rows
	if not _list_only:
		await _calibrate()
	var tried := {}
	if _plant:
		_raise_plant()
	var standing := _registered(tried)
	if "registry" in _do:
		await _try_all(park, standing, rows)
	if "sweep" in _do:
		await _try_all(park, _outside_registry(tried), rows)
	if "events" in _do:
		await _call_events()
		await _try_all(park, _registered(tried), rows)
	_judge(rows)
	_clock("tried")
	_print(park, rows)


# A shard holds whole groups, so what a group does is known here.
func _judge(rows: Array) -> void:
	var does := {}
	for row: Dictionary in rows:
		if row.get("result", false) and row.source == "registry":
			does[_plain(row.id)] = row.id
	for row: Dictionary in rows:
		if row.status == "gone before its turn" and row.source == "sweep":
			row["verdict"] = "not tried"
		elif row.get("status") in ["broken", "gone before its turn"]:
			var group := _plain(row.id)
			row["verdict"] = "result" if row.get("result", false) or row.get("later", false) else "with its group" if does.has(group) else "nothing"
			row["group_does_at"] = does.get(group, "")


func _built(stage: int) -> bool:
	var ctx = game.ctx
	var quiet := 0
	for tick in BUILD_TICKS:
		await physics_frame
		await process_frame
		var stage_root: Node3D = ctx.terrain.geometry_root(stage)
		var waits: Array = [ctx.terrain.park_rows(stage), stage_root.get_node_or_null("GroundScatter") if stage_root != null else null,
			ctx.destructibles, game.world.contraptions.get(stage), game.world.neutral_works, game.world.activities,
			game.world.rescue, game.presentation.park_props, game.presentation.work_machines]
		var ready: bool = ctx.terrain.is_ready(stage) and game.flow.in_play() and waits.all(_is_done)
		quiet = quiet + 1 if ready else 0
		if quiet >= 120:
			if game.flow.start_card != null:
				game.flow.start_card.hide_card()
			return true
	return false


func _clock(word: String) -> void:
	print("CLOCK %s at %.1f s" % [word, (Time.get_ticks_msec() - _began) / 1000.0])


static func _is_done(part: Variant) -> bool:
	if part == null or not is_instance_valid(part):
		return true
	if part.has_method("is_ready"):
		return part.is_ready()
	return not part.has_method("is_built") or part.is_built()


# The clock of the park would bring its own events and machines into the watch.
func _still_life() -> void:
	game.world.director.stage_time = 0.0
	game.run.set_max_hp(99999.0)
	game.run.hp = 99999.0
	for enemy in get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and enemy != game.flow.warden:
			enemy.queue_free()


func _call_events() -> void:
	for row: Dictionary in game.ctx.terrain.map().park.get("event_rows", []):
		if row.trigger.on == "clock_tier":
			print("EVENT %s called: %s" % [row.id, game.world.events.trigger_event(row.id)])
	for tick in EVENT_TICKS:
		_hold(game.ctx.terrain.spawn_point(game.run.stage) + Vector3.UP * 60.0)
		await physics_frame
	_still_life()


# ---- what can be broken ----

func _registered(tried: Dictionary) -> Array:
	var out := []
	var pieces = game.ctx.destructibles
	for id: String in pieces.ids():
		if tried.has(id) or id.begins_with(CRATES):
			continue
		tried[id] = true
		out.append(_entry(id))
	return out


func _entry(id: String) -> Dictionary:
	var pieces = game.ctx.destructibles
	var body: Node3D = pieces.body_of(id)
	var box: AABB = pieces.bounds_of(id)
	var frame := body.global_transform if body != null else Transform3D(Basis.IDENTITY, box.get_center())
	var size := box.size
	if body != null:
		size = (body.get_child(0) as CollisionShape3D).shape.size
	return {"id": id, "source": "registry", "frame": frame, "size": size, "tier": pieces.tier_of(id), "hp": pieces.max_hp_of(id),
		"by": pieces.break_by_of(id), "body": body, "gone": func() -> bool: return pieces.state_of(id) != "intact"}


# Solid things that are not in the registry: a ball is thrown at a few of every kind, and what then is no longer solid is
# breakable too. Of a kind that breaks, all are tried.
func _outside_registry(tried: Dictionary) -> Array:
	var kinds := {}
	for node: Node in _walk():
		var body := node as StaticBody3D
		if body == null or body.collision_layer & 1 == 0 or body.has_meta("destructible_id"):
			continue
		var box := _solid_box(body)
		if box.size == Vector3.ZERO or box.size[box.size.max_axis_index()] > 40.0:
			continue
		# Two of the same make and size stand for all of them, a wall always for itself.
		var make: Node = body
		while make.get_script() == null and make != game:
			make = make.get_parent()
		var key := "%s %s %.0f %.0f %.0f" % [make.get_script().resource_path, _plain(String(body.name)), box.size.x, box.size.y, box.size.z]
		if not kinds.has(key):
			kinds[key] = []
		kinds[key].append(body)
	var out := []
	# Walls first: putting the ball somewhere else can count as a way through them.
	var order := kinds.keys()
	var rank := func(key: String) -> int: return 0 if "contraptions" in key else 1 if "cracked_cache" in key else 2
	order.sort_custom(func(a: String, b: String) -> bool: return rank.call(a) < rank.call(b))
	for key: String in order:
		var bodies: Array = kinds[key]
		for body: StaticBody3D in bodies if "wall" in key.to_lower() else bodies.slice(0, SWEEP_PER_KIND):
			var entry := _solid_entry(body)
			if not tried.has(entry.id):
				tried[entry.id] = true
				out.append(entry)
	print("SWEEP %d kinds of solid things outside the registry, %d balls" % [kinds.size(), out.size()])
	return out


func _solid_entry(body: StaticBody3D) -> Dictionary:
	var box := _solid_box(body)
	var home := body.global_position
	return {"id": "%s@%d,%d" % [body.name, roundi(home.x), roundi(home.z)], "source": "sweep", "made_by": _maker(body), "frame": Transform3D(Basis.IDENTITY, box.get_center()),
		"size": box.size, "tier": 0, "hp": 0.0, "by": "", "body": body,
		"gone": func() -> bool: return not is_instance_valid(body) or body.collision_layer & 1 == 0 or body.global_position.distance_to(home) > 20.0 \
			or body.find_children("*", "CollisionShape3D", true, false).all(func(s: Node) -> bool: return s.disabled)}


func _maker(body: Node) -> String:
	var make := body
	while make.get_script() == null and make != game:
		make = make.get_parent()
	return "%s: %s" % [String(make.get_script().resource_path).get_file(), _path(body)]


static func _solid_box(body: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
		if shape.shape == null or shape.disabled:
			continue
		var box: AABB = shape.global_transform * shape.shape.get_debug_mesh().get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


# ---- a break ----

func _try_all(park: String, entries: Array, rows: Array) -> void:
	var share := {}
	var load := []
	load.resize(_shard.y)
	load.fill(0)
	for entry: Dictionary in entries:
		var group := _plain(entry.id)
		if not share.has(group):
			share[group] = load.find(load.min())
		load[share[group]] += 1
		if share[group] != _shard.x or (_only != "" and not _only in entry.id):
			continue
		if entry.gone.call():
			var with: Dictionary = _taken.get(entry.id, {})
			rows.append({"id": entry.id, "park": park, "source": entry.source, "made_by": entry.get("made_by", ""), "status": "gone before its turn", "with": with.get("with", ""), "later": with.get("later", false),
				"tier": entry.tier, "at": _list(entry.frame.origin), "size": _list(entry.size), "looks": _looks(entry)})
			continue
		var row := {"id": entry.id, "park": park, "source": entry.source, "made_by": entry.get("made_by", ""), "tier": entry.tier, "hp": entry.hp, "by": entry.by,
			"at": _list(entry.frame.origin), "size": _list(entry.size)}
		var stands := _stands_on(entry)
		row.merge(stands)
		row["looks"] = _looks(entry)
		if _list_only:
			rows.append(row)
			continue
		row.merge(await _break(entry, stands))
		if row.status != "solid" or entry.source == "registry":
			rows.append(row)


func _break(entry: Dictionary, stands: Dictionary) -> Dictionary:
	var ways := _ways_in(entry)
	if ways.is_empty():
		return {"status": "no way in"}
	var from: Vector3 = ways[0].from
	var pace: float = game.ctx.tuning.f("cruise") * PER_CRUISE if entry.source == "registry" else SWEEP_SPEED
	var out := {"status": "solid", "rolls": 0, "how": "", "speed": 0.0}
	_still_life()
	if entry.source == "registry":
		var a := _shot(entry)
		for tick in roundi(WATCH_S * Engine.physics_ticks_per_second):
			_hold(from)
			await physics_frame
		_note_restless(a, _shot(entry))
	_hold(from)
	await physics_frame
	_heard.clear()
	var before := _shot(entry)
	var facts := _facts()
	var whole := _intact()
	for roll in 2 if entry.source == "sweep" else 0 if _call else ROLLS:
		var way: Dictionary = ways[roll % ways.size()]
		# From the third roll on the ball is as heavy as this one needs.
		var tier: int = clampi(entry.tier, 1, 5) if roll < 2 else 5
		_weigh(tier)
		# In the air it is thrown a little up, so that it comes by at the height it set out from.
		var rise: float = game.ctx.tuning.f("gravity") * RUN_UP_M / pace * 0.5 if way.airborne else 0.0
		game.player.reset_to(way.from, way.dir * pace + Vector3.UP * rise)
		out.rolls += 1
		for tick in ROLL_TICKS:
			var speed: float = game.player.state.velocity.length()
			await physics_frame
			if entry.gone.call():
				out.merge({"status": "broken", "how": "rolled", "speed": snappedf(speed, 0.1), "weight": tier}, true)
				break
		if out.status == "broken":
			break
	if out.status != "broken" and entry.source == "registry":
		# A ball did not get at it: it is hit through the registry's own door, and the report says so.
		var move := String(entry.by) if entry.by != "" else "ram"
		game.ctx.destructibles.hit_piece(entry.id, move, INF, entry.frame.origin, ways[0].dir, pace, false, move)
		if entry.gone.call():
			out.merge({"status": "broken", "how": "called: " + move}, true)
	if out.status != "broken":
		return out
	for tick in 3:
		_hold(from)
		await physics_frame
	out["took_along"] = _went(entry, whole, false)
	var seen := {}
	var early := {}
	for tick in roundi(WATCH_S * Engine.physics_ticks_per_second):
		_hold(from)
		await physics_frame
		var now := (tick + 1.0) / Engine.physics_ticks_per_second
		if LOOKS_S.any(func(look: float) -> bool: return is_equal_approx(look, now)):
			if early.is_empty():
				early = _facts()
			for change: Dictionary in _changes(entry, before, _shot(entry)):
				var key: String = change.path + change.what.get_slice(" ", 0)
				if not seen.has(key) or now > WATCH_S - 0.01:
					change["after_s"] = seen[key].after_s if seen.has(key) else now
					seen[key] = change
	out["took_later"] = _went(entry, whole, true)
	out["changed"] = seen.values()
	var known := _fact_changes(facts, _facts())
	out["facts"] = known.filter(_is_telling)
	for fact: String in _fact_changes(facts, early).filter(_is_telling):
		if not fact in out.facts:
			out.facts.append(fact)
	out["other"] = known.filter(func(fact: String) -> bool: return not _is_telling(fact))
	var words := _news()
	out["heard"] = words.filter(func(word: String) -> bool: return TELLING_SIGNALS.any(func(t: String) -> bool: return t in word))
	out["other"].append_array(words.filter(func(word: String) -> bool: return not word in out.heard))
	var touched: Array = stands.touches.map(func(t: Dictionary) -> String: return t.path)
	out["above_changed"] = out.changed.any(func(c: Dictionary) -> bool:
		return touched.any(func(path: String) -> bool: return (path + "/").begins_with(c.path + "/")))
	out["result"] = not (out.changed.is_empty() and out.facts.is_empty() and out.heard.is_empty() and out.took_later.is_empty())
	return out


# The counter of a group that reaches its end says nothing by itself: what the group then does shows elsewhere.
static func _is_telling(fact: String) -> bool:
	var path := fact.get_slice(": ", 0)
	return not "smash_groups._groups" in path and TELLING_FACTS.any(func(end: String) -> bool: return path.ends_with(end))


func _intact() -> Array:
	return game.ctx.destructibles.ids().filter(func(id: String) -> bool: return game.ctx.destructibles.state_of(id) == "intact")


func _went(entry: Dictionary, whole: Array, later: bool) -> Array:
	var out := []
	for id: String in whole:
		if id != entry.id and not _taken.has(id) and game.ctx.destructibles.state_of(id) != "intact":
			_taken[id] = {"with": entry.id, "later": later}
			out.append(id)
	return out


# The ball waits in the air or on the ground beside the object, out of every mover's hands.
func _hold(at: Vector3) -> void:
	game.world.director.stage_time = 0.0
	game.player.reset_to(at)


func _weigh(tier: int) -> void:
	var heft_at: float = game.run.HEFT_CLASS_AT[clampi(tier, 1, game.run.HEFT_CLASS_AT.size()) - 1]
	game.run.mass = maxf(0.0, (heft_at - 1.0) / game.run.HEFT_PER_MASS + 1.0)
	var guard := 0
	while game.run.heft_class() < tier and guard < 200:
		game.run.mass += 10.0
		guard += 1


# Straight ways to its middle from sixteen sides, the clear ones first.
func _ways_in(entry: Dictionary) -> Array:
	var out := []
	var centre: Vector3 = entry.frame.origin
	var reach: float = maxf(entry.size.x, entry.size.z) * 0.5 + RUN_UP_M
	var space := root.world_3d.direct_space_state
	var own: Array[RID] = [game.player.body().get_rid()]
	if entry.body != null:
		own.append(entry.body.get_rid())
	for i in 16:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		var from := centre - dir * reach
		var low: float = centre.y - entry.size.y * 0.5 + 1.1
		var ground: float = game.ctx.terrain.height(from.x, from.z)
		from.y = maxf(low, ground + 1.2)
		var to := Vector3(centre.x, clampf(from.y, low, centre.y + entry.size.y * 0.5), centre.z)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = SphereShape3D.new()
		query.shape.radius = 0.9
		query.transform.origin = from
		query.motion = to - from
		query.collision_mask = 1
		query.exclude = own
		var free: float = space.cast_motion(query)[0]
		var climb := absf(to.y - from.y)
		# A side of a flat thing is met full on.
		var face: float = absf(dir.dot(entry.frame.basis.z.normalized())) * entry.size.x + absf(dir.dot(entry.frame.basis.x.normalized())) * entry.size.z
		if from.y - centre.y < entry.size.y + 6.0:
			out.append({"from": from, "dir": (to - from).normalized(), "airborne": from.y > ground + 2.0, "score": free * 100.0 + face - climb})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	return out.slice(0, 4)


# ---- what stands on it ----

func _stands_on(entry: Dictionary) -> Dictionary:
	var touches := []
	var over := []
	var house := []
	var frame: Transform3D = entry.frame
	var half: Vector3 = entry.size * 0.5
	var top: float = frame.origin.y + half.y
	for part: Dictionary in _parts_near(entry, 40.0):
		var world_box: AABB = part.frame * part.box
		if _own_node(part.node, part.node.global_transform, entry):
			continue
		var local: Vector3 = (part.box as AABB).size
		if local[local.max_axis_index()] > BIG_M and local[local.min_axis_index()] > OVER_M:
			continue
		var gap := world_box.position.y - top
		var bottom_near := gap > -0.8
		if world_box.encloses(entry.frame * AABB(entry.size * -0.5, entry.size)) and not _surface_meets(part, frame, half + Vector3.ONE * TOUCH_M):
			house.append(part.path)
		elif world_box.end.y > top + 0.3 and _surface_meets(part, frame, half + Vector3.ONE * TOUCH_M):
			touches.append({"path": part.path, "from_top_m": snappedf(gap, 0.1), "to_top_m": snappedf(world_box.end.y - top, 0.1)})
		elif bottom_near and gap < OVER_M and absf(world_box.get_center().x - frame.origin.x) < half.x + world_box.size.x * 0.5 \
				and absf(world_box.get_center().z - frame.origin.z) < half.z + world_box.size.z * 0.5:
			over.append({"path": part.path, "gap_m": snappedf(gap, 0.1)})
	var ray := PhysicsRayQueryParameters3D.create(Vector3(frame.origin.x, top - 0.05, frame.origin.z), Vector3(frame.origin.x, top + 25.0, frame.origin.z), 1)
	ray.exclude = [entry.body.get_rid()] if entry.body != null else []
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	var roof := {} if hit.is_empty() else {"path": _path(hit.collider), "gap_m": snappedf(hit.position.y - top, 0.1)}
	return {"touches": touches, "over": over, "roof": roof, "house": house}


func _looks(entry: Dictionary) -> Array:
	var out := []
	if entry.size.y > SLENDER * maxf(entry.size.x, entry.size.z) or entry.size.y > SLENDER * 2.0 * minf(entry.size.x, entry.size.z):
		out.append("tall")
	for word: String in SUPPORT_WORDS:
		if word in String(entry.id).to_lower():
			out.append(word)
	return out


# Every drawn or solid part near it: its own box, where it is, and where it hangs in the tree.
func _parts_near(entry: Dictionary, reach: float) -> Array:
	var out := []
	var at: Vector3 = entry.frame.origin
	for node: Node in _walk():
		if node is MeshInstance3D and node.mesh != null and node.is_visible_in_tree():
			_add_part(out, node, node.global_transform, node.mesh.get_aabb(), at, reach)
		elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null and node.is_visible_in_tree():
			for place: Transform3D in _places(node):
				_add_part(out, node, node.global_transform * place, node.multimesh.mesh.get_aabb(), at, reach)
		elif node is CollisionShape3D and node.shape != null and not node.disabled and node.get_parent() is StaticBody3D \
				and not node.shape is HeightMapShape3D and not node.shape is ConcavePolygonShape3D:
			if node.get_parent() != entry.body:
				_add_part(out, node, node.global_transform, node.shape.get_debug_mesh().get_aabb(), at, reach)
	return out


# Without a graphics card the engine forgets where the copies of a mesh stand, unless their maker wrote it down.
func _places(node: MultiMeshInstance3D) -> Array:
	if node.has_meta("placements"):
		return node.get_meta("placements")
	if node.has_meta("dress_members"):
		return node.get_meta("dress_members").map(PropKicks.place_of)
	var out := []
	for i in node.multimesh.instance_count:
		out.append(node.multimesh.get_instance_transform(i))
	if out.is_empty() or not out.all(func(place: Transform3D) -> bool: return place == Transform3D.IDENTITY):
		return out
	_unread[_kind(node)] = true
	return []


# A drawn mesh meets a box where one of its edges runs through it. A plain or very heavy mesh is taken as its own box.
func _surface_meets(part: Dictionary, frame: Transform3D, half: Vector3) -> bool:
	var mesh: Mesh = part.node.mesh if part.node is MeshInstance3D else part.node.multimesh.mesh if part.node is MultiMeshInstance3D else null
	if mesh == null:
		return _boxes_meet(frame, half, part.frame, part.box)
	if not _faces.has(mesh):
		_faces[mesh] = mesh.get_faces()
	var faces: PackedVector3Array = _faces[mesh]
	if faces.size() <= 36 or faces.size() > 200000:
		return _boxes_meet(frame, half, part.frame, part.box)
	var into: Transform3D = frame.affine_inverse() * part.frame
	var near: AABB = into.affine_inverse() * AABB(-half, half * 2.0)
	var own := AABB(-half, half * 2.0)
	for i in range(0, faces.size() - 2, 3):
		var tri := AABB(faces[i], Vector3.ZERO).expand(faces[i + 1]).expand(faces[i + 2])
		if not tri.grow(0.01).intersects(near):
			continue
		var a: Vector3 = into * faces[i]
		var b: Vector3 = into * faces[i + 1]
		var c: Vector3 = into * faces[i + 2]
		if own.has_point(a) or own.intersects_segment(a, b) != null or own.intersects_segment(b, c) != null or own.intersects_segment(c, a) != null:
			return true
	return false


func _add_part(out: Array, node: Node3D, frame: Transform3D, box: AABB, at: Vector3, reach: float) -> void:
	if (frame * box).grow(reach).has_point(at) and box.size.length() > 0.05:
		out.append({"path": _path(node), "node": node, "frame": frame, "box": box})


# Whether either box has one of its own points in the other. Thin ropes are sampled along their length.
static func _boxes_meet(frame: Transform3D, half: Vector3, other: Transform3D, box: AABB) -> bool:
	var into := frame.affine_inverse() * other
	var steps := [clampi(ceili((other.basis.x * box.size.x).length()), 1, 60), clampi(ceili((other.basis.y * box.size.y).length()), 1, 60),
		clampi(ceili((other.basis.z * box.size.z).length()), 1, 60)]
	if steps[0] * steps[1] * steps[2] > 4000:
		steps = steps.map(func(s: int) -> int: return mini(s, 14))
	for x in steps[0] + 1:
		for y in steps[1] + 1:
			for z in steps[2] + 1:
				var p: Vector3 = into * (box.position + box.size * Vector3(float(x) / steps[0], float(y) / steps[1], float(z) / steps[2]))
				if absf(p.x) <= half.x and absf(p.y) <= half.y and absf(p.z) <= half.z:
					return true
	return false


static func _is_inside(world_box: AABB, entry: Dictionary) -> bool:
	var own: AABB = entry.frame * AABB(entry.size * -0.5, entry.size)
	return own.grow(0.7).encloses(world_box)


# ---- before and after ----

func _walk() -> Array[Node]:
	var out: Array[Node] = []
	var skip := [game.player, game.camera, game.ctx.spawner]
	var stack: Array[Node] = [game]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node in skip or String(node.name) in SKIP_PARTS or node is CanvasLayer or node is Control or node.is_in_group("enemy") or node.is_queued_for_deletion():
			continue
		if node is Node3D:
			out.append(node)
		stack.append_array(node.get_children())
	return out


func _shot(_entry_of: Dictionary) -> Dictionary:
	var out := {}
	for node: Node3D in _walk():
		var solid := -1
		if node is CollisionObject3D:
			solid = node.collision_layer
		elif node is CollisionShape3D:
			solid = 0 if node.disabled else 1
		var id := node.get_instance_id()
		if not _paths.has(id):
			_paths[id] = _path(node)
		out[id] = [node.global_transform, node.is_visible_in_tree(), solid, node]
	return out


static func _differs(a: Array, b: Array) -> String:
	if a[2] != b[2]:
		return "is no longer solid" if b[2] == 0 else "is solid now"
	if a[1] != b[1]:
		return "is shown" if b[1] else "is gone from sight"
	var from: Transform3D = a[0]
	var to: Transform3D = b[0]
	var moved := from.origin.distance_to(to.origin)
	if moved > MOVED_M:
		return "moved %.1f m (%+.1f up)" % [moved, to.origin.y - from.origin.y]
	if from.basis.x.distance_to(to.basis.x) + from.basis.y.distance_to(to.basis.y) + from.basis.z.distance_to(to.basis.z) > TURNED:
		return "turned or changed its size"
	return ""


# How far a thing goes by itself. One that only sways still counts when it falls.
func _note_restless(a: Dictionary, b: Dictionary) -> void:
	for id: int in b:
		if not a.has(id):
			_restless[_plain(_paths[id])] = true
		elif a[id][1] != b[id][1] or a[id][2] != b[id][2]:
			_restless[id] = INF
		elif _differs(a[id], b[id]) != "":
			_restless[id] = maxf(_restless.get(id, 0.0), a[id][0].origin.distance_to(b[id][0].origin))


func _by_itself(id: int, a: Array, b: Array) -> bool:
	if not _restless.has(id):
		return false
	return a[1] == b[1] and a[2] == b[2] and a[0].origin.distance_to(b[0].origin) < 2.0 + 4.0 * _restless[id] or _restless[id] == INF


# The topmost parts that changed, nearest first. What only follows a changed parent is not named again.
func _changes(entry: Dictionary, before: Dictionary, after: Dictionary) -> Array:
	var said := {}
	var out := []
	for id: int in after:
		var node: Node3D = after[id][3]
		if not before.has(id):
			_fresh[id] = true
		elif _fresh.has(id):
			continue
		if _common_nodes.has(_plain(_paths[id])) or (before.has(id) and _by_itself(id, before[id], after[id])):
			continue
		var what := ""
		if before.has(id):
			what = _differs(before[id], after[id])
		elif after[id][1] and not _restless.has(_plain(_paths[id])):
			what = "is new"
		if what == "":
			continue
		said[id] = true
		if node.get_parent() != null and said.has(node.get_parent().get_instance_id()):
			continue
		var was: Transform3D = before[id][0] if before.has(id) else after[id][0]
		if _own_node(node, was, entry) or _is_other_piece(_paths[id]) or _is_busy(_paths[id], what):
			continue
		out.append({"path": _path(node), "what": what, "far_m": snappedf(was.origin.distance_to(entry.frame.origin), 0.1)})
	for id: int in before:
		if after.has(id) or not before[id][1] or _common_nodes.has(_plain(_paths[id])) or _restless.has(_plain(_paths[id])):
			continue
		if _is_other_piece(_paths[id]) or _fresh.has(id):
			continue
		var was: Transform3D = before[id][0]
		var gap := was.origin.distance_to(entry.frame.origin)
		out.append({"path": _paths[id], "what": "is gone", "far_m": snappedf(gap, 0.1)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.far_m < b.far_m)
	var short := []
	var count := {}
	for change: Dictionary in out:
		var key: String = _plain(change.path) + change.what.get_slice(" ", 0)
		count[key] = int(count.get(key, 0)) + 1
		if count[key] <= 3 and short.size() < 40:
			short.append(change)
	return short


# The body or the picture of another breakable. That one going is told by name, its machine at work is no result.
func _is_other_piece(path: String) -> bool:
	var home := _path(game.ctx.destructibles) + "/"
	if not path.begins_with(home):
		return false
	var top: Node = game.ctx.destructibles.get_node_or_null(path.trim_prefix(home).get_slice("/", 0))
	return top == null or top.get_script() == null


# Loot that drops by chance, prompts that turn to the ball and rooms that load as it comes near.
static func _is_busy(path: String, what: String) -> bool:
	return ["ConsumableDrop", "WindLouvres", "SalvageSignal", "FieldSocket", "Impostor_"].any(func(word: String) -> bool: return word in path) \
		or ("/Lean/" in path and what.begins_with("turned")) or ("Interact/find_" in path and what.begins_with("moved"))


func _own_node(node: Node3D, was: Transform3D, entry: Dictionary) -> bool:
	if entry.body != null and (node == entry.body or entry.body.is_ancestor_of(node)):
		return true
	# What it looks like whole and broken hangs beside its body, at its very middle.
	var pieces: Node = game.ctx.destructibles
	var top: Node = node
	while top != null and top.get_parent() != pieces:
		top = top.get_parent()
	if entry.source == "registry" and top is Node3D and top.get_script() == null and top.global_position.distance_to(entry.frame.origin) < 0.02:
		return true
	return node is MeshInstance3D and node.mesh != null and _is_inside(was * node.mesh.get_aabb(), entry)


# Everything the park's own scripts remember in whole numbers, words and switches.
func _facts() -> Dictionary:
	var out := {}
	var seen := {game.ctx.get_instance_id(): true, game.player.get_instance_id(): true, game.run.get_instance_id(): true,
		game.flow.get_instance_id(): true, game.ctx.events.get_instance_id(): true, game.ctx.terrain.get_instance_id(): true}
	if is_instance_valid(game.ctx.destructibles):
		seen[game.ctx.destructibles.get_instance_id()] = true
	_recall(game.world, "world", out, seen, 0)
	var strikes = game.world.strike_field()
	if strikes != null:
		out["strike.carried"] = strikes.carry.seconds_left() > 0.0
	if is_instance_valid(game.ctx.destructibles):
		for child in game.ctx.destructibles.get_children():
			if child.get_script() != null:
				_recall(child, String(child.name), out, seen, 0)
	return out


func _recall(thing: Variant, path: String, out: Dictionary, seen: Dictionary, depth: int) -> void:
	match typeof(thing):
		TYPE_BOOL, TYPE_INT, TYPE_STRING, TYPE_STRING_NAME:
			out[path] = thing
		TYPE_ARRAY:
			out[path + ".size"] = thing.size()
			if depth < FACT_DEPTH and thing.size() <= FACT_ITEMS:
				for i in thing.size():
					_recall(thing[i], "%s[%d]" % [path, i], out, seen, depth + 1)
		TYPE_DICTIONARY:
			out[path + ".size"] = thing.size()
			if depth < FACT_DEPTH and thing.size() <= FACT_ITEMS:
				for key in thing:
					_recall(thing[key], "%s[%s]" % [path, key], out, seen, depth + 1)
		TYPE_OBJECT:
			if not is_instance_valid(thing) or depth >= FACT_DEPTH or thing.get_script() == null or seen.has(thing.get_instance_id()):
				return
			if thing is Resource or (thing is Node and thing.is_in_group("enemy")):
				return
			seen[thing.get_instance_id()] = true
			for property: Dictionary in thing.get_property_list():
				if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not property.name in SKIP_OBJECTS \
						and not SKIP_FACTS.any(func(word: String) -> bool: return word in property.name):
					_recall(thing.get(property.name), path + "." + property.name, out, seen, depth + 1)


func _fact_changes(before: Dictionary, after: Dictionary) -> Array:
	var out := []
	for path: String in after:
		if _common_facts.has(_plain(path)) or (before.has(path) and before[path] == after[path] and typeof(before[path]) == typeof(after[path])):
			continue
		out.append("%s: %s -> %s" % [path, before.get(path, "-"), after[path]])
	for path: String in before:
		if not after.has(path) and not _common_facts.has(_plain(path)):
			out.append("%s: %s -> -" % [path, before[path]])
	return out.slice(0, 40)


# Every signal of the game's own bus, with its first word.
func _listen() -> void:
	for told: Dictionary in game.ctx.events.get_signal_list():
		if not told.args is Array or String(told.name) in ["ready", "tree_entered", "tree_exiting", "tree_exited", "renamed", "child_entered_tree", "child_exiting_tree",
				"child_order_changed", "replacing_by", "script_changed", "property_list_changed", "editor_description_changed", "editor_state_changed"]:
			continue
		var label := String(told.name)
		game.ctx.events.connect(label, func(...words: Array) -> void:
			_heard.append(label + ("" if words.is_empty() or not words[0] is String else ":" + words[0])))


func _news() -> Array:
	var out := []
	for word: String in _heard:
		if not _common_heard.has(word) and not word in out and not LOOT_WORDS.any(func(loot: String) -> bool: return loot in word):
			out.append(word)
	return out


# ---- the crates that say what every break changes ----

func _calibrate() -> void:
	_common_nodes.clear()
	_common_facts.clear()
	_common_heard.clear()
	_restless.clear()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(game.run.stage) + Vector3(0.0, 70.0, 0.0)
	var made := [
		{"tier": 1, "size": Vector3(2.0, 2.0, 2.0)}, {"tier": 4, "size": Vector3(2.5, 2.5, 2.5)},
		{"tier": 2, "size": Vector3(2.0, 2.0, 2.0), "hp": 60.0},
	]
	for i in made.size():
		var row: Dictionary = made[i]
		row.merge({"id": "%s_%d" % [CRATES, i], "at": spawn + Vector3.RIGHT * 30.0 * i})
		game.ctx.destructibles.add_piece(row)
	for tick in 30:
		_hold(spawn + Vector3.BACK * 20.0)
		await physics_frame
	for i in made.size():
		var entry := _entry("%s_%d" % [CRATES, i])
		var facts := _facts()
		_heard.clear()
		var got := await _break(entry, {"touches": []})
		if got.status != "broken":
			printerr("breakable_supports: calibration crate %d did not break" % i)
			quit(1)
			return
		for change: Dictionary in got.changed:
			_common_nodes[_plain(change.path)] = true
		_learn(facts, _facts())
	_clock("calibrated")
	print("CALIBRATED common nodes=%d facts=%d signals=%d restless=%d" % [_common_nodes.size(), _common_facts.size(), _common_heard.size(), _restless.size()])


func _learn(before: Dictionary, after: Dictionary) -> void:
	for path: String in after:
		if not before.has(path) or typeof(before[path]) != typeof(after[path]) or before[path] != after[path]:
			_common_facts[_plain(path)] = true
	for path: String in before:
		if not after.has(path):
			_common_facts[_plain(path)] = true
	for word in _heard:
		_common_heard[word] = true


# A support that does nothing: a beam lies on it and stays in the air when it goes.
func _raise_plant() -> void:
	var foot: Vector3 = game.ctx.terrain.spawn_point(game.run.stage) + Vector3(0.0, 40.0, 0.0)
	game.ctx.destructibles.add_piece({"id": PLANT, "tier": 1, "family": "wood", "at": foot, "size": Vector3(1.2, 6.0, 1.2)})
	var beam := StaticBody3D.new()
	beam.name = "PlantedBeam"
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(8.0, 0.8, 2.0)
	beam.add_child(shape)
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	view.mesh.size = Vector3(8.0, 0.8, 2.0)
	beam.add_child(view)
	game.world.add_child(beam)
	beam.global_position = foot + Vector3.UP * 3.4


# ---- words ----

func _path(node: Node) -> String:
	return String(game.get_path_to(node))


func _kind(node: Node) -> String:
	return _plain(_path(node))


static func _plain(path: String) -> String:
	var out := ""
	for letter in path:
		if not letter.is_valid_int():
			out += letter
	return out


static func _list(v: Vector3) -> Array:
	return [snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1)]


func _print(park: String, rows: Array) -> void:
	print("=== %s: %d breakable things, %d kinds of mesh copies whose places cannot be read here" % [park, rows.size(), _unread.size()])
	for kind: String in _unread:
		print("UNREAD ", kind)
	for row: Dictionary in rows:
		var holds: bool = not (row.get("touches", []).is_empty() and row.get("over", []).is_empty() and row.get("roof", {}).is_empty())
		print("%s | %s | at %s | %s | holds=%s looks=%s | %s %s" % [String(row.get("verdict", "?")).to_upper(),
			row.id, row.get("at", ""), row.get("status"), holds, row.get("looks", []), row.get("how", ""), row.get("speed", "")])
		if row.get("verdict") == "nothing" and row.has("other"):
			print("    also different: ", row.other)
