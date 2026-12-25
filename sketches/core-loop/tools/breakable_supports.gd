# Read-only audit: which things a ball can break hold something up, or look as if they do, and does anything
# change above or around them when they go? It boots the parks as the game does, waits for every deferred build,
# lists what is breakable in the running scene, then really rolls a ball into each one and compares the scene
# before with the scene WATCH_S later.
#
#   godot --headless --audio-driver Dummy --fixed-fps 60 --path sketches/core-loop -s res://tools/breakable_supports.gd -- \
#     [--park=5,6] [--only=text] [--shard=0/2] [--list] [--no-events] [--no-sweep] [--plant] [--out=/abs/file.json]
#
# --plant stands one more support that does nothing under a beam that hangs on nothing: it has to come out as
# exactly one more object without a result.
#
# How a change is told from the park's own life:
# - The ball first stands WATCH_S beside the object without touching it. What moves by itself then never counts.
# - Three crates planted high in the open air are broken first. What changes for them (loot, chips, counters)
#   changes for every break and never counts.
# - What lies inside the broken object's own box is its own picture and never counts.
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const WATCH_S := 5.0
const RUN_UP_M := 9.0
const SPEED := 30.0
const ROLLS := 14
const ROLL_TICKS := 50
const REACH_M := 12.0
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
const FACT_DEPTH := 5
const FACT_ITEMS := 80

var game
var _parks := [5, 6]
var _only := ""
var _shard := Vector2i(0, 1)
var _list_only := false
var _with_events := true
var _with_sweep := true
var _plant := false
var _out_path := ""
var _heard: Array[String] = []
var _common_nodes := {}
var _common_facts := {}
var _common_heard := {}
var _restless := {}
var _report := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--park": _parks = Array(value.split(",")).map(func(p: String) -> int: return int(p))
			"--only": _only = value
			"--shard": _shard = Vector2i(int(value.get_slice("/", 0)), int(value.get_slice("/", 1)))
			"--list": _list_only = true
			"--no-events": _with_events = false
			"--no-sweep": _with_sweep = false
			"--plant": _plant = true
			"--out": _out_path = value
	_run.call_deferred()


func _run() -> void:
	seed(731)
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
	_still_life()
	var park := String(game.ctx.terrain.map().park.map)
	var rows := []
	_report[park] = rows
	await _calibrate()
	var tried := {}
	if _plant:
		_raise_plant()
	await _try_all(park, _registered(tried), rows)
	if _with_sweep:
		await _try_all(park, await _outside_registry(tried), rows)
	if _with_events:
		await _call_events()
		await _try_all(park, _registered(tried), rows)
	_print(park, rows)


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
		var key := _plain(String(body.name)) + " < " + _plain(String(body.get_parent().name))
		if not kinds.has(key):
			kinds[key] = []
		kinds[key].append(body)
	var out := []
	for key: String in kinds:
		var bodies: Array = kinds[key]
		for body: StaticBody3D in bodies.slice(0, maxi(SWEEP_PER_KIND, mini(bodies.size(), 6) if "wall" in key.to_lower() else 0)):
			var entry := _solid_entry(body)
			if tried.has(entry.id):
				continue
			tried[entry.id] = true
			out.append(entry)
	print("SWEEP %d kinds of solid things outside the registry, %d balls" % [kinds.size(), out.size()])
	return out


func _solid_entry(body: StaticBody3D) -> Dictionary:
	var box := _solid_box(body)
	var home := body.global_position
	return {"id": "%s@%d,%d" % [body.name, roundi(home.x), roundi(home.z)], "source": "sweep", "frame": Transform3D(Basis.IDENTITY, box.get_center()),
		"size": box.size, "tier": 0, "hp": 0.0, "by": "", "body": body,
		"gone": func() -> bool: return not is_instance_valid(body) or body.collision_layer & 1 == 0 or body.global_position.distance_to(home) > 20.0 \
			or body.find_children("*", "CollisionShape3D", true, false).all(func(s: Node) -> bool: return s.disabled)}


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
	for i in entries.size():
		var entry: Dictionary = entries[i]
		if i % _shard.y != _shard.x or (_only != "" and not _only in entry.id):
			continue
		if entry.gone.call():
			rows.append({"id": entry.id, "park": park, "status": "gone before its turn"})
			continue
		var row := {"id": entry.id, "park": park, "source": entry.source, "tier": entry.tier, "hp": entry.hp, "by": entry.by,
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
	var tiers := [1, 2, 3, 4, 5]
	for roll in ROLLS if entry.source == "registry" else 2:
		var way: Dictionary = ways[roll % ways.size()]
		# From the third roll on the ball is as heavy as this one needs.
		var tier: int = clampi(entry.tier, 1, 5) if roll < 2 else 5
		_weigh(tier)
		game.player.reset_to(way.from, way.dir * SPEED)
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
		game.ctx.destructibles.hit_piece(entry.id, move, INF, entry.frame.origin, ways[0].dir, SPEED, false, move)
		if entry.gone.call():
			out.merge({"status": "broken", "how": "called: " + move}, true)
	if out.status != "broken":
		return out
	for tick in roundi(WATCH_S * Engine.physics_ticks_per_second):
		_hold(from)
		await physics_frame
	out["changed"] = _changes(entry, before, _shot(entry))
	out["facts"] = _fact_changes(facts, _facts())
	out["heard"] = _news()
	var touched: Array = stands.touches.map(func(t: Dictionary) -> String: return t.path)
	out["above_changed"] = out.changed.any(func(c: Dictionary) -> bool: return c.path in touched)
	out["result"] = not (out.changed.is_empty() and out.facts.is_empty() and out.heard.is_empty())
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
		var low := centre.y - entry.size.y * 0.5 + 1.1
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
			out.append({"from": from, "dir": (to - from).normalized(), "score": free * 100.0 + face - climb})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	return out.slice(0, 4)


# ---- what stands on it ----

func _stands_on(entry: Dictionary) -> Dictionary:
	var touches := []
	var over := []
	var frame: Transform3D = entry.frame
	var half: Vector3 = entry.size * 0.5
	var top: float = frame.origin.y + half.y
	for part: Dictionary in _parts_near(entry, 40.0):
		var world_box: AABB = part.frame * part.box
		if _is_own(world_box, entry):
			continue
		var local: Vector3 = (part.box as AABB).size
		if local[local.max_axis_index()] > BIG_M and local[local.min_axis_index()] > OVER_M:
			continue
		var gap := world_box.position.y - top
		var bottom_near := gap > -0.8
		if _boxes_meet(frame, half + Vector3.ONE * TOUCH_M, part.frame, part.box) and world_box.end.y > top + 0.3:
			touches.append({"path": part.path, "from_top_m": snappedf(gap, 0.1), "to_top_m": snappedf(world_box.end.y - top, 0.1)})
		elif bottom_near and gap < OVER_M and absf(world_box.get_center().x - frame.origin.x) < half.x + world_box.size.x * 0.5 \
				and absf(world_box.get_center().z - frame.origin.z) < half.z + world_box.size.z * 0.5:
			over.append({"path": part.path, "gap_m": snappedf(gap, 0.1)})
	var ray := PhysicsRayQueryParameters3D.create(Vector3(frame.origin.x, top - 0.05, frame.origin.z), Vector3(frame.origin.x, top + 25.0, frame.origin.z), 1)
	ray.exclude = [entry.body.get_rid()] if entry.body != null else []
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	var roof := {} if hit.is_empty() else {"path": _path(hit.collider), "gap_m": snappedf(hit.position.y - top, 0.1)}
	return {"touches": touches, "over": over, "roof": roof}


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
			for place: Transform3D in node.get_meta("placements") if node.has_meta("placements") else []:
				_add_part(out, node, node.global_transform * place, node.multimesh.mesh.get_aabb(), at, reach)
		elif node is CollisionShape3D and node.shape != null and not node.disabled and node.get_parent() is StaticBody3D \
				and not node.shape is HeightMapShape3D and not node.shape is ConcavePolygonShape3D:
			if node.get_parent() != entry.body:
				_add_part(out, node, node.global_transform, node.shape.get_debug_mesh().get_aabb(), at, reach)
	return out


func _add_part(out: Array, node: Node3D, frame: Transform3D, box: AABB, at: Vector3, reach: float) -> void:
	if (frame * box).grow(reach).has_point(at) and box.size.length() > 0.05:
		out.append({"path": _path(node), "frame": frame, "box": box})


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


static func _is_own(world_box: AABB, entry: Dictionary) -> bool:
	var frame: Transform3D = entry.frame
	var at: Vector3 = frame.affine_inverse() * world_box.get_center()
	var half: Vector3 = entry.size * 0.5 + Vector3.ONE * 0.6
	return absf(at.x) <= half.x and absf(at.y) <= half.y and absf(at.z) <= half.z \
		and world_box.size.length() <= entry.size.length() * 1.7 + 1.0


# ---- before and after ----

func _walk() -> Array[Node]:
	var out: Array[Node] = []
	var skip := [game.player, game.camera, game.ctx.spawner]
	var stack: Array[Node] = [game]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node in skip or node is CanvasLayer or node is Control or node.is_in_group("enemy") or node.is_queued_for_deletion():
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
		out[node.get_instance_id()] = [node.global_transform, node.is_visible_in_tree(), solid, node]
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


func _note_restless(a: Dictionary, b: Dictionary) -> void:
	for id: int in b:
		if (not a.has(id) and is_instance_valid(b[id][3])) or (a.has(id) and _differs(a[id], b[id]) != ""):
			_restless[id] = true
			_restless[_kind(b[id][3])] = true


# The topmost parts that changed, nearest first. What only follows a changed parent is not named again.
func _changes(entry: Dictionary, before: Dictionary, after: Dictionary) -> Array:
	var said := {}
	var out := []
	for id: int in after:
		var node: Node3D = after[id][3]
		if _restless.has(id) or _common_nodes.has(_kind(node)):
			continue
		var what := ""
		if before.has(id):
			what = _differs(before[id], after[id])
		elif after[id][1] and not _restless.has(_kind(node)):
			what = "is new"
		if what == "":
			continue
		said[id] = true
		if node.get_parent() != null and said.has(node.get_parent().get_instance_id()):
			continue
		var was: Transform3D = before[id][0] if before.has(id) else after[id][0]
		if _own_node(node, was, entry):
			continue
		out.append({"path": _path(node), "what": what, "far_m": snappedf(was.origin.distance_to(entry.frame.origin), 0.1)})
	for id: int in before:
		if after.has(id) or _restless.has(id) or not before[id][1]:
			continue
		var was: Transform3D = before[id][0]
		var gap := was.origin.distance_to(entry.frame.origin)
		out.append({"path": "(freed)", "what": "is gone", "far_m": snappedf(gap, 0.1)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.far_m < b.far_m)
	var short := []
	var count := {}
	for change: Dictionary in out:
		var key := _plain(change.path) + change.what.get_slice(" ", 0)
		count[key] = int(count.get(key, 0)) + 1
		if count[key] <= 3 and short.size() < 40:
			short.append(change)
	return short


func _own_node(node: Node3D, was: Transform3D, entry: Dictionary) -> bool:
	if node == entry.body or (entry.body != null and entry.body.is_ancestor_of(node)):
		return true
	var box := AABB(was.origin, Vector3.ZERO)
	if node is MeshInstance3D and node.mesh != null:
		box = was * node.mesh.get_aabb()
	return _is_own(box, entry)


# Everything the park's own scripts remember in whole numbers, words and switches.
func _facts() -> Dictionary:
	var out := {}
	var seen := {game.ctx.get_instance_id(): true, game.player.get_instance_id(): true, game.run.get_instance_id(): true,
		game.flow.get_instance_id(): true, game.ctx.events.get_instance_id(): true, game.ctx.terrain.get_instance_id(): true}
	if is_instance_valid(game.ctx.destructibles):
		seen[game.ctx.destructibles.get_instance_id()] = true
	_recall(game.world, "world", out, seen, 0)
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
				if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not property.name in SKIP_OBJECTS:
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
		if not _common_heard.has(word) and not word in out:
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
		var idle := _shot(entry)
		var facts := _facts()
		_heard.clear()
		for tick in roundi(WATCH_S * Engine.physics_ticks_per_second):
			_hold(entry.frame.origin + Vector3.BACK * 12.0)
			await physics_frame
		_note_restless(idle, _shot(entry))
		_learn(facts, _facts())
		var before := _shot(entry)
		facts = _facts()
		var got := await _break(entry, {"touches": []})
		if got.status != "broken":
			printerr("breakable_supports: calibration crate %d did not break" % i)
			quit(1)
			return
		for change: Dictionary in _changes(entry, before, _shot(entry)):
			_common_nodes[change.kind if change.has("kind") else _plain(change.path)] = true
		_learn(facts, _facts())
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
	print("=== %s: %d breakable things" % [park, rows.size()])
	for row: Dictionary in rows:
		var holds: bool = not (row.get("touches", []).is_empty() and row.get("over", []).is_empty() and row.get("roof", {}).is_empty())
		print("%s | %s | at %s | %s | holds=%s looks=%s | %s %s" % ["RESULT" if row.get("result", false) else "NOTHING" if row.get("status") == "broken" else "?",
			row.id, row.get("at", ""), row.get("status"), holds, row.get("looks", []), row.get("how", ""), row.get("speed", "")])
