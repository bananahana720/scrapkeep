extends Node

const InPieces := preload("res://src/core/in_pieces.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const ShapeBounds := preload("res://src/core/shape_bounds.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Ultimate := preload("res://src/combat/ultimate.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Augments := preload("res://src/movement/augments.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const MovementTuning := preload("res://src/movement/tuning.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Palette := preload("res://src/core/palette.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const TerrainFaces := preload("res://src/combat/terrain_faces.gd")
const FaceSearch := preload("res://src/combat/face_search.gd")
const Winch := preload("res://src/combat/island_winch.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const CutWork := preload("res://src/combat/cut_work.gd")
const CutterBlade := preload("res://src/combat/cutter_blade.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const ChainState := preload("res://src/combat/chain.gd")
const MOVING_GROUP := "park_row_moving"

const SET_PIECES := ["foundry_cutter", "prism_cutter", "juggernaut_drive"]
const BEAM_PIECES := ["foundry_cutter", "prism_cutter"]
const SHAPE_DISPATCH := {
	"foundry_cutter": ["tech", "peak", "landing"],
	"prism_cutter": ["tech", "peak", "landing"],
	"juggernaut_drive": ["tech", "peak", "landing", "drive_step"],
}
const LINE_TRUE_PUNCHES := 10
const SHRUG_HITS := 30
const CUTTER_CARD_CUTS := 3
const PIN_WINDOW := 1.5
const ARROW_LENGTH := 6.0
const BLADE_RAYS := 32

class VolumeIndicator extends Indicator:
	var scar_mesh := ArrayMesh.new()
	var _drawn_shapes := {}
	var _built := {}
	static var _strip_unit := PackedVector3Array([Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 1), Vector3(-1, 0, 0)])
	static var _cap_unit := _cap_points(EDGE * 0.5)

	func _ready() -> void:
		super._ready()
		_mesh.mesh = scar_mesh
		_materials[0] = Indicator.material(false)
		_mesh.material_override = _materials[0]

	func _process(delta: float) -> void:
		if shapes == _drawn_shapes and _collapsing.is_empty():
			return
		_drawn_shapes = shapes.duplicate()
		for layer in _collapsing.keys():
			_collapsing[layer]["t"] += delta
			if _collapsing[layer]["t"] >= COLLAPSE:
				_collapsing.erase(layer)
		scar_mesh.clear_surfaces()
		if shapes.is_empty() and _collapsing.is_empty():
			return
		var now := SimClock.display_msec() / 1000.0
		var vertices := PackedVector3Array()
		var colors := PackedColorArray()
		var built := {}
		for layer in shapes:
			var cached: Dictionary = _built.get(layer, {})
			if cached.is_empty() or not is_same(cached["shape"], shapes[layer]):
				cached = _build(shapes[layer], now)
			built[layer] = cached
			vertices.append_array(_placed(cached, 1.0))
			colors.append_array(cached["colors"])
		_built = built
		for layer in _collapsing:
			var entry: Dictionary = _collapsing[layer]
			if not entry.has("drawn"):
				entry["drawn"] = _build(entry["shape"], now)
			var drawn: Dictionary = entry["drawn"]
			vertices.append_array(_placed(drawn, 1.0 - clampf(entry["t"] / COLLAPSE, 0.0, 1.0)))
			colors.append_array(drawn["colors"])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_COLOR] = colors
		scar_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		scar_mesh.surface_set_material(0, _materials[0])

	func set_shape(layer: String, shape: Dictionary) -> void:
		if (shape["cells"] as Array).all(func(cell): return (cell["faces"] as Array).is_empty()):
			clear(layer)
			last_shape[layer] = shape
			return
		super.set_shape(layer, shape)

	static func _placed(drawn: Dictionary, k: float) -> PackedVector3Array:
		var origin: Vector3 = drawn["shape"]["origin"]
		return Transform3D(Basis.from_scale(Vector3.ONE * k), origin * (1.0 - k) + Vector3.UP * LIFT) * (drawn["vertices"] as PackedVector3Array)

	static func _build(shape: Dictionary, now: float) -> Dictionary:
		var look := style(shape, now)
		var fill: Color = look["fill"]
		var keyline := PackedColorArray()
		keyline.resize(6)
		keyline.fill(Palette.CHARCOAL)
		var strip := PackedColorArray()
		strip.resize(6)
		strip.fill(look["edge"])
		var cap := PackedColorArray()
		cap.resize(_cap_unit.size())
		cap.fill(look["edge"])
		var vertices := PackedVector3Array()
		var colors := PackedColorArray()
		var keylines := PackedVector3Array()
		var keyline_colors := PackedColorArray()
		var edges := PackedVector3Array()
		var edge_colors := PackedColorArray()
		var edged := {}
		var capped := {}
		for cell in shape["cells"]:
			for face in cell["faces"]:
				for i in range(1, face.size() - 1):
					vertices.append(face[0])
					vertices.append(face[i])
					vertices.append(face[i + 1])
					colors.append(fill)
					colors.append(fill)
					colors.append(fill)
				for i in face.size():
					var a: Vector3 = face[i]
					var b: Vector3 = face[(i + 1) % face.size()]
					if (edged.get(a, {}) as Dictionary).has(b) or (edged.get(b, {}) as Dictionary).has(a):
						continue
					if not edged.has(a):
						edged[a] = {}
					edged[a][b] = true
					var along := b - a
					var flat := Vector3(along.x, 0.0, along.z)
					var side := flat.cross(Vector3.UP).normalized() if flat.length_squared() > 0.0001 else Vector3.RIGHT
					keylines.append_array(Transform3D(Basis(side * (EDGE * 0.5 + KEYLINE), Vector3.UP, along), a) * _strip_unit)
					keyline_colors.append_array(keyline)
					edges.append_array(Transform3D(Basis(side * (EDGE * 0.5), Vector3.UP, along), a) * _strip_unit)
					edge_colors.append_array(strip)
					for corner: Vector3 in [a, b]:
						if not capped.has(corner):
							capped[corner] = true
							edges.append_array(Transform3D(Basis.IDENTITY, corner) * _cap_unit)
							edge_colors.append_array(cap)
		vertices.append_array(keylines)
		vertices.append_array(edges)
		colors.append_array(keyline_colors)
		colors.append_array(edge_colors)
		return {"shape": shape, "vertices": vertices, "colors": colors}

	static func _cap_points(radius: float) -> PackedVector3Array:
		var points := PackedVector3Array()
		for i in 8:
			points.append(Vector3.ZERO)
			points.append(_around(TAU * float(i) / 8.0) * radius)
			points.append(_around(TAU * float(i + 1) / 8.0) * radius)
		return points


# A ride on a rail or along the taut line is over: where, which way, how fast, and how long it was.
signal ride_over(at: Vector3, way: Vector3, speed: float, seconds: float)

var volume_indicator: VolumeIndicator
var blade: CutterBlade
var combat
var ctx
var pulses: Array = []
var haul := {}
var rail_ride := {}
var last_rail_ride := {}
# Off a cable by a jump, or off one that something blocks. The sprint that still runs does not get on again, a new one does.
var _cables_wait := false
var _sprinted := false
var _was_on_cable := false
var _rail_regrab_cd := 0.0
var _cached_stage := -999
var _cached_rails: Array = []
var _extra_rails: Array = []
var last_cue := {}
var last_punch := {}
var beam_shapes: Array = []
var selected_shapes: Array = []
var terrain := TerrainFaces.new()
var ahead := FaceSearch.new()
var _warm_volume: Node3D = null
var _bodies: Dictionary[PhysicsBody3D, Geometry] = {}
var _watching := false
var _watched_root: Node = null
var _watched_rev := -1
var _watched_nodes: Dictionary[Node, bool] = {}
var _watch_scans := 0
var _stale_owner_walks := 0
var _unsearched: Array[PhysicsBody3D] = []


class Geometry:
	var pose: Transform3D
	var bounds := AABB()
	var shapes: Array = []
	var moving: bool
	var sealed: bool
	var rid: RID
	var shape_count := 0
	var shape_rids: Array[RID] = []
	var shape_xfs: Array[Transform3D] = []
	var dirty := false

	func invalidate() -> void:
		dirty = true


static func shape_paths() -> Array:
	var paths: Array = []
	for id in SHAPE_DISPATCH:
		for entry in SHAPE_DISPATCH[id]:
			paths.append({"id": id, "entry": entry})
	return paths


static func ultimate_row(owner, id: String) -> Dictionary:
	return {"tech": func(beat, ball, aim, mult): return owner.get_node("RivetKit").tech(id, beat, ball, aim, mult),
		"peak": func(at): owner.get_node("RivetKit").peak(id, at),
		"landing": func(at, heft, chain): return owner.get_node("RivetKit").landing(id, at, heft, chain)}
var _last_aim := Vector3.ZERO
var _clock := 0.0
var _piece := ""
var _cut := {}
var _rammed := {}
var _shoulder := 0.0
var _excepted: Array = []
var _scar_left := 0.0
var _punches := 0
var _shrugs := 0
var _entry_shrugs := 0
var _cards := {}
var _card_frame := -1


static func line_row(owner) -> Dictionary:
	var kit = load("res://src/combat/rivet_kit.gd").new()
	kit.name = "RivetKit"
	owner.add_child(kit)
	kit.setup(owner)
	return {"on_body": kit.on_body, "on_world": kit.on_world, "geometry": kit.geometry}


func setup(owner) -> void:
	combat = owner
	ctx = owner.ctx
	volume_indicator = VolumeIndicator.new()
	add_child(volume_indicator)
	blade = CutterBlade.new()
	blade.ball_at = func() -> Vector3: return ctx.player.shown_position()
	add_child(blade)
	process_physics_priority = 10
	if ctx.player != null:
		SignalWire.listen(ctx.player, "put_elsewhere", _leave_rail)
	ctx.events.run_started.connect(func(_pilot: String):
		_shrugs = 0
		_entry_shrugs = 0
		_punches = 0
		_cards.clear()
		_stop_watching()
		_clear())
	ctx.events.stage_entered.connect(func(_stage: int, retry: bool):
		_shrugs = _entry_shrugs if retry else _shrugs
		_entry_shrugs = _shrugs
		_punches = 0
		_cards.clear()
		_clear()
		_stop_watching()
		if _rivet():
			InPieces.last(_prepare_ground))
	ctx.events.stage_content_cleared.connect(func(_reason: String):
		_stop_watching()
		_clear())
	ctx.events.player_died.connect(_clear)
	ctx.events.rail_fell.connect(func(rail: Dictionary): _extra_rails.append(rail))
	ctx.events.ultimate_started.connect(func(id: String, _path: String, _from: Vector3, _to: Vector3, _seconds: float):
		_clear_piece()
		if id in SET_PIECES:
			_piece = id)
	ctx.events.ultimate_cancelled.connect(func(_id: String, _reason: String, _refund: bool): _clear_piece())
	ctx.events.enemy_pinned.connect(_on_pinned)
	ctx.events.cc_ignored.connect(_on_cc_ignored)
	ctx.events.synergy_discovered.connect(func(_id: String, _category: String, _first: bool):
		_card_frame = Engine.get_physics_frames())


func _rivet() -> bool:
	return ctx.player.class_def != null and ctx.player.class_def.id == "runner_gunner"


func _class() -> int:
	return clampi(int(ctx.run.heft_class()), 1, 5)


func _alive(enemy) -> bool:
	return not DamageDoor.dead(enemy)


func _warden(enemy: Node3D) -> bool:
	return enemy.has_method("_apply_posture") and enemy.has_method("staggered")


func _boss(enemy: Node3D) -> bool:
	return combat.target_class(enemy) == "boss"


func _enemies() -> Array:
	return get_tree().get_nodes_in_group("enemy").filter(func(enemy): return _alive(enemy))


func _knob(name: String, fallback) -> Variant:
	return combat.ultimate.knob(name, fallback) if combat.ultimate != null else fallback


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func ram_force(punch: float) -> float:
	var base: float = combat.punch_of("ram", 0.0)
	var per: float = combat.punch_of("ram", 1.0) - base
	return (punch - base) / per if per > 0.0001 else 0.0


func slam_force(punch: float) -> float:
	var base: float = combat.punch_of("slam", 0.0)
	var per: float = combat.punch_of("slam", 1.0) - base
	return (punch - base) / per if per > 0.0001 else 0.0


func punch_dir(target: Node3D) -> Vector3:
	var d := _flat(target.global_position - ctx.player.ball_position())
	return d.normalized() if d.length() > 0.01 else _flat(combat.flat_aim()).normalized()


func punch_force() -> float:
	return maxf(Weapons.LINE_PUNCH_FLOOR, Weapons.LINE_PUNCH_SHARE * ctx.player.planar_velocity().length())


func haul_stop(anchor: Vector3) -> Vector3:
	var ball: Vector3 = ctx.player.ball_position()
	var d := anchor - ball
	return anchor - d.normalized() * Augments.MIN_ROPE if d.length() > Augments.MIN_ROPE else ball


func geometry(_fraction: float) -> Dictionary:
	var kit = ctx.player.kit
	var ball: Vector3 = ctx.player.ball_position()
	if kit.hooked and kit.on_body and is_instance_valid(kit.anchor_body):
		var at: Vector3 = kit.anchor_body.global_position
		var to: Vector3 = at + punch_dir(kit.anchor_body) * ARROW_LENGTH
		return ctx.player.yours({"kind": "line", "from": at, "to": to, "full_to": to, "width": 1.0, "fill": 1.0})
	var anchor: Vector3 = kit.anchor if kit.hooked else ball + combat.flat_aim() * ctx.player.grapple_range()
	var stop := haul_stop(anchor)
	return ctx.player.yours({"kind": "line", "from": ball, "to": stop, "full_to": stop, "width": 1.0, "fill": 1.0})


func on_body(target: Node3D, _fraction: float, mult: float) -> void:
	last_cue = {"on": "body", "delay": 0.0}
	if not _alive(target):
		return
	combat.weapon_driver.top_up_cylinder()
	var delay: float = ctx.player.ball_position().distance_to(target.global_position) / Weapons.LINE_PULSE_SPEED
	pulses.append({"target": target, "force": punch_force(), "mult": mult, "dir": punch_dir(target), "left": delay})
	last_cue = {"on": "body", "delay": delay}
	combat.effects.arc(ctx.player.ball_position() + Vector3.UP * 0.5, target.global_position + Vector3.UP * 0.5, ctx.player.class_color())


func on_world(anchor: Vector3, _fraction: float, _mult: float) -> void:
	last_cue = {"on": "world", "seconds": 0.0}
	var player = ctx.player
	var ball: Vector3 = player.ball_position()
	var stop := haul_stop(anchor)
	var d := stop - ball
	var rail_hit := RideRail.find_nearest_rail(map_rails(), anchor, d, Weapons.RIVET_RAIL_SNAP_RADIUS)
	if not rail_hit.is_empty():
		combat.weapon_driver.top_up_cylinder()
		_start_rail_ride(rail_hit, "haul")
		last_cue = {"on": "world", "seconds": float(rail_ride["ride"].flight)}
		return
	if d.length() < 0.05:
		player.kit.drop_line("let_go")
		return
	combat.weapon_driver.top_up_cylinder()
	var speed := maxf(player.state.velocity.length(), Weapons.LINE_HAUL_SPEED)
	var ride = RideRail.new()
	ride.kind = "rivet_haul"
	ride.mode = RideRail.LINE
	ride.origin = ball
	ride.target = stop
	ride.velocity = d.normalized() * speed
	ride.flight = d.length() / speed + RideRail.LET_GO
	ride.release_speed = speed
	ride.heading = _flat(d).normalized() if _flat(d).length() > 0.01 else Vector3.FORWARD
	ride.allow_fire = true
	ride.active = true
	haul = {"ride": ride, "anchor": anchor, "seconds": ride.flight}
	last_cue = {"on": "world", "seconds": ride.flight}
	player.grant_immunity(ride.flight + Weapons.LINE_HAUL_GRACE)
	player.body().set_velocity_now(ride.velocity)
	player.indicator.set_shape("rivet_haul", player.yours({"kind": "line", "from": ball, "to": stop, "full_to": stop, "width": 1.0, "fill": 1.0}))


func map_rails() -> Array:
	var stage_idx := int(ctx.flow.stage()) if ctx != null and ctx.flow != null and ctx.flow.has_method("stage") else -1
	if stage_idx != _cached_stage:
		_cached_rails.clear()
		if stage_idx > 0 and ctx.terrain != null and ctx.terrain.has_method("map"):
			# What stands in the park comes in over several frames, and a rail can lie on it.
			if not ctx.terrain.rows_ready(stage_idx):
				return _extra_rails
			_cached_rails = RideRail.extract_map_rails(ctx.terrain.map(), _rail_surface.bind(ctx.terrain.park_rows(stage_idx)))
		_cached_stage = stage_idx
	if _extra_rails.is_empty():
		return _cached_rails
	return _cached_rails + _extra_rails.filter(func(rail: Dictionary) -> bool: return rail.get("clear", true))


# A ball so far beside the line it rides was put there.
const OFF_RAIL_M := 5.0
# How high a rail's bed may stand over the ground.
const RAIL_BED_M := 4.0


# The top of the ground, or of what the park has standing on it.
func _rail_surface(x: float, z: float, rows: Node) -> float:
	var ground: float = ctx.terrain.height(x, z)
	if rows == null:
		return ground
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, ground + RAIL_BED_M, z), Vector3(x, ground, z))
	var hit: Dictionary = ctx.player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit["position"].y if not hit.is_empty() and rows.is_ancestor_of(hit["collider"]) else ground


# The rail the ball rides now, "" for none. A pull along the taut line is one too, without a name.
func ridden_rail() -> String:
	return String(rail_ride["hit"].get("id", "")) if not rail_ride.is_empty() else ""


func _world() -> Node:
	return ctx.root.get_node_or_null("World") if ctx.root != null else null


func on_zip() -> bool:
	return not rail_ride.is_empty() and rail_ride["ride"].rail_kind == "zip"


func riding() -> bool:
	return not rail_ride.is_empty() or not haul.is_empty()


# A rail somebody lays while the park is played, and takes up again.
func lay_rail(rail: Dictionary) -> void:
	_extra_rails.append(rail)


func lift_rail(id: String) -> void:
	_extra_rails = _extra_rails.filter(func(rail: Dictionary) -> bool: return rail["id"] != id)


func _tell_over(ride) -> void:
	ride_over.emit(ctx.player.ball_position(), ride.heading, ride.release_speed, ride.time)


func set_extra_rails(rails: Array) -> void:
	_extra_rails = rails.duplicate(true)


func _start_rail_ride(hit: Dictionary, via: String) -> void:
	var player = ctx.player
	var ball: Vector3 = player.ball_position()
	var planar: float = player.planar_velocity().length()
	var sprint_top := float(player.tuning.f("cruise")) * Augments.SPRINT_CRUISE
	var top_base := maxf(Weapons.LINE_HAUL_SPEED, sprint_top) if via == "haul" else sprint_top
	var ride = RideRail.rivet_grind(hit, ball, planar, top_base)
	# One ride at a time: this one is never slower than the cable's own.
	var world: Node = _world()
	if world != null:
		if world.on_cable():
			world.let_ride_go()
		# The way the player took wins over every ring the ball is in, but the next wheel's still takes it on.
		world.shun_rings(ball, hit["target"])
	rail_ride = {"ride": ride, "hit": hit, "via": via, "spark_t": 0.0}
	last_rail_ride = {
		"id": String(hit.get("id", "")),
		"kind": String(hit.get("kind", "rail")),
		"via": via,
		"speed": float(ride.release_speed),
		"allow_fire": bool(ride.allow_fire),
		"chain_cap": ChainState.MAX_CHAINS_PER_PILOT,
	}
	player.grant_immunity(ride.flight + Weapons.LINE_HAUL_GRACE)
	player.body().set_velocity_now(ride.velocity)
	player.indicator.set_shape("rivet_rail", player.yours({
		"kind": "line",
		"from": ride.origin,
		"to": ride.target,
		"full_to": ride.target,
		"width": 1.0,
		"fill": 1.0,
	}))
	combat.effects.spark(hit["closest"], Palette.AMBER)
	ctx.events.emit_signal("world_fact", "ride_grapple_line", hit["closest"])


func _step_rail_grind(delta: float) -> void:
	_rail_regrab_cd = maxf(0.0, _rail_regrab_cd - delta)
	var player = ctx.player
	var on_cable: bool = _world() != null and _world().on_cable()
	if player.intent.jump_pressed and (on_cable or _was_on_cable or on_zip()):
		_cables_wait = true
	elif player.intent.movement_pressed or (player.kit.sprinting and not _sprinted):
		_cables_wait = false
	_was_on_cable = on_cable
	_sprinted = player.kit.sprinting
	if not rail_ride.is_empty():
		# High on a cable only a jump lets go, as for every pilot. A rail on the ground ends with the sprint.
		if not _rivet() or player.in_set_piece() or player.intent.jump_pressed \
				or (String(rail_ride.get("via", "")) == "sprint" and not player.kit.sprinting
					and not on_zip()):
			if player.intent.jump_pressed and _world() != null:
				_world().shun_cables()
			_end_rail_ride(false)
			return
		if _world() != null:
			# At a wheel the next cable takes the ball on, at the speed it has.
			if _world().on_cable():
				_end_rail_ride(false)
				return
			_world().shun_cables(ridden_rail())
		var ride = rail_ride["ride"]
		# A ball that was put elsewhere is no longer on the rail.
		var at: Vector3 = player.shown_position()
		if String(rail_ride["via"]) == "sprint" and at.distance_to(Geometry3D.get_closest_point_to_segment(at, ride.origin, ride.target)) > OFF_RAIL_M:
			_end_rail_ride(false)
			return
		if ride.jammed(at):
			_cables_wait = on_zip()
			_end_rail_ride(false)
			return
		var v = ride.step(delta)
		if v == null:
			_end_rail_ride(true)
			return
		player.body().set_velocity_now(v)
		rail_ride["spark_t"] = float(rail_ride.get("spark_t", 0.0)) + delta
		if float(rail_ride["spark_t"]) >= 0.08:
			rail_ride["spark_t"] = 0.0
			combat.effects.spark(player.ball_position() - Vector3.UP * 0.65, Palette.AMBER)
		return
	if not _rivet() or not player.kit.sprinting or not haul.is_empty() or player.in_set_piece() or _rail_regrab_cd > 0.0:
		return
	var ball: Vector3 = player.ball_position()
	var vel: Vector3 = player.planar_velocity()
	var heading := vel.normalized() if vel.length() > 0.5 else _flat(combat.flat_aim()).normalized()
	var hit := {}
	for rail: Dictionary in map_rails():
		if _cables_wait and rail["kind"] == "zip":
			continue
		# Never from a distance: the ball rolls onto the rail itself, and nothing turns it toward one.
		var near := RideRail.find_nearest_rail([rail], ball, heading, Weapons.RIVET_RAIL_SNAP_RADIUS)
		if RideRail.on_touch(near, ball, vel, MovementTuning.RADIUS) and (hit.is_empty() or near["dist"] < hit["dist"]):
			hit = near
	if not hit.is_empty():
		_start_rail_ride(hit, "sprint")


func _end_rail_ride(arrived: bool) -> void:
	if not rail_ride.is_empty():
		var ride = rail_ride["ride"]
		if arrived:
			ctx.player.body().set_velocity_now(ride.velocity)
			# The next wheel's cable takes the ball on, as after the cable's own ride.
			if ride.rail_kind == "zip" and _world() != null:
				_world().rode_cable(ride)
		if String(rail_ride.get("via", "")) == "haul" and ctx.player.kit.hooked:
			ctx.player.kit.drop_line("let_go")
		_tell_over(ride)
	rail_ride = {}
	_rail_regrab_cd = 0.45
	if ctx != null and ctx.player != null and ctx.player.indicator != null:
		ctx.player.indicator.clear("rivet_rail")


func _leave_rail() -> void:
	if not rail_ride.is_empty():
		_end_rail_ride(false)


func _step_pulses(delta: float) -> void:
	for rec in pulses.duplicate():
		rec["left"] = float(rec["left"]) - delta
		if float(rec["left"]) > 0.0:
			continue
		pulses.erase(rec)
		if not is_instance_valid(rec["target"]):
			continue
		var target: Node3D = rec["target"]
		var kit = ctx.player.kit
		if not _alive(target) or not kit.hooked or not kit.on_body or kit.anchor_body != target:
			continue
		_punch(target, float(rec["force"]), float(rec["mult"]), rec["dir"])


func _punch(target: Node3D, force: float, mult: float, dir: Vector3) -> void:
	var punch: float = combat.punch_of("ram", force) * mult
	if _warden(target):
		var result: Dictionary = target.judge_hit("ram", punch, false, 0)
		result["shatter"] = false
		if not target.staggered():
			result["gain"] = minf(float(result.get("gain", 0.0)), Weapons.LINE_WARDEN_POSTURE)
			result["crack"] = false
			ctx.events.strike_deflected.emit(target, "ram", float(result["punch"]), float(result["plating"]))
		target._apply_posture(result)
	elif _boss(target):
		combat.strike(target, "ram", ram_force(punch * Ultimate.BOSS_MULT), "", "special")
	else:
		combat.apply_kit_hit(target, "ram", ram_force(punch), dir, {"knock": Weapons.LINE_PUNCH_KNOCK, "source": "special", "impact": "overdrive"})
	last_punch = {"id": target.get_instance_id(), "clock": _clock, "punch": punch, "dir": dir}
	_punches += 1
	if _punches == LINE_TRUE_PUNCHES:
		_discover("rivet_line_true", "loaded_line", target.global_position)


func _on_pinned(victim: Node3D, _damage: float) -> void:
	if last_punch.is_empty() or _clock - float(last_punch["clock"]) > PIN_WINDOW:
		return
	if is_instance_valid(victim) and victim.get_instance_id() != int(last_punch["id"]):
		_discover("rivet_line_drive", "loaded_line", victim.global_position)


func _step_haul(_delta: float) -> void:
	if haul.is_empty():
		return
	var kit = ctx.player.kit
	if not kit.hooked or kit.on_body:
		_end_haul(false)
		return
	var ride = haul["ride"]
	var v = ride.step(_delta)
	if v != null:
		ctx.player.body().set_velocity_now(v)
		return
	_end_haul(true)


func _end_haul(arrived: bool) -> void:
	if arrived:
		ctx.player.body().set_velocity_now(haul["ride"].velocity)
		ctx.player.kit.drop_line("let_go")
	_tell_over(haul["ride"])
	haul = {}
	ctx.player.indicator.clear("rivet_haul")


func _step_preview() -> void:
	var player = ctx.player
	var kit = player.kit
	if _rivet() and haul.is_empty() and player.abilities.selected == AbilityState.LINE and kit.hooked \
			and player.abilities.id_of(AbilityState.LINE) in AbilityState.LINE_DRIVES:
		player.indicator.set_shape("rivet_line", geometry(1.0))
		if not kit.on_body:
			player.indicator.set_shape("rivet_arrival", player.yours({"kind": "ring", "centre": haul_stop(kit.anchor), "radius": player.tuning.RADIUS}))
		else:
			player.indicator.clear("rivet_arrival")
	else:
		player.indicator.clear("rivet_line")
		player.indicator.clear("rivet_arrival")


func _on_cc_ignored(_kind: String) -> void:
	if not _rivet():
		return
	_shrugs += 1
	if _shrugs == SHRUG_HITS:
		_discover("rivet_shrugged", "", ctx.player.ball_position())


func _heading() -> Vector3:
	var ult = combat.ultimate
	if ult != null and ult.flight_ride() != null:
		return ult.flight_ride().heading
	return combat.flat_aim()


func beam_dir(aim: Vector3, heading := Vector3.ZERO) -> Vector3:
	var h := _flat(heading if heading != Vector3.ZERO else _heading()).normalized()
	var flat := _flat(aim)
	if flat.length() < 0.001:
		return aim.normalized() if aim.length_squared() > 0.0001 else h
	var angle := h.signed_angle_to(flat.normalized(), Vector3.UP)
	var limit := deg_to_rad(Weapons.CUTTER_CLAMP_DEG)
	var unit := aim.normalized()
	return h.rotated(Vector3.UP, clampf(angle, -limit, limit)) * Vector2(unit.x, unit.z).length() + Vector3.UP * unit.y


func beam_width(id: String) -> float:
	if id == "prism_cutter":
		return Weapons.PRISM_WIDTH + Weapons.PRISM_WIDTH_STEP * float(_class() - 1)
	return float(Weapons.CUTTER_WIDTH[_class() - 1])


func _beam_aim(from: Vector3, aim: Vector3, reach: float) -> Vector3:
	@warning_ignore("unsafe_method_access")
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var resolved := Hitscan.aim(space, ctx.aim_origin(), aim, from, reach)
	var toward: Vector3 = resolved["point"] - from
	return beam_dir(toward if toward.length_squared() > 0.0001 else aim)


func _commit_beam(from: Vector3, dir: Vector3, length: float, width: float) -> Dictionary:
	var endpoint := from + dir * length
	@warning_ignore("unsafe_method_access")
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var cover := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, endpoint, Hitscan.WORLD))
	if not cover.is_empty():
		endpoint = cover["position"]
	return ctx.player.yours({"origin": from, "direction": dir, "endpoint": endpoint, "width": width,
		"kind": "line", "rivet_shape": true, "from": from, "to": endpoint, "full_to": endpoint, "fill": 1.0,
		"cover": [cover["position"], cover["normal"]]} if not cover.is_empty() else {"origin": from, "direction": dir, "endpoint": endpoint, "width": width,
		"kind": "line", "rivet_shape": true, "from": from, "to": endpoint, "full_to": endpoint, "fill": 1.0})


var carver := SectorCarver.new()


func select(shape: Dictionary) -> Array:
	selected_shapes.append(shape.duplicate())
	var picks: Array = []
	var boxes := SectorCarver.cell_boxes(shape)
	for enemy in _enemies():
		var r = enemy.get("radius")
		var hull := float(r) if r != null else 1.0
		if SectorCarver.in_shape(shape, enemy.global_position, hull, boxes):
			picks.append(enemy)
	var origin: Vector3 = shape["origin"]
	if shape["kind"] == "line":
		picks.sort_custom(func(a, b): return (a.global_position - origin).dot(shape["direction"]) < (b.global_position - origin).dot(shape["direction"]))
	else:
		picks.sort_custom(func(a, b): return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin))
	return picks


func _commit_terrain(origin: Vector3, cells: Array, shadows: Array, hull: Array = []) -> Array:
	return carver.carve(origin, cells, shadows, hull, _terrain_near(origin, cells))


func _terrain_near(origin: Vector3, cells: Array) -> Dictionary:
	var bounds := AABB(origin, Vector3.ZERO)
	for cell in cells:
		for face in cell["faces"]:
			for vertex in face:
				bounds = bounds.expand(vertex)
	var margin := 0.0
	for enemy in _enemies():
		margin = maxf(margin, combat.enemy_hull(enemy))
	bounds = bounds.grow(margin)
	var faces: Array = []
	var merged: Array = []
	var query := bounds.grow(0.0001)
	for item in world_shapes_in(bounds, false):
		var shape := item[0] as Shape3D
		var xf := item[1] as Transform3D
		var moving: bool = (item as Array).size() > 2 and bool((item as Array)[2])
		if moving and (shape is BoxShape3D or shape is CylinderShape3D or shape is SphereShape3D or (shape is ConvexPolygonShape3D and SectorCarver.convex_kept(shape.points))):
			var mlocal: Array = []
			for lf in SectorCarver.collider_faces(shape):
				var wf: Array = []
				var fb := AABB()
				var first := true
				for v: Vector3 in lf:
					var wv := xf * v
					wf.append(wv)
					fb = AABB(wv, Vector3.ZERO) if first else fb.expand(wv)
					first = false
				if not first and query.intersects(fb):
					faces.append(wf)
					mlocal.append(wf)
			if not mlocal.is_empty():
				merged.append_array(TerrainFaces.merge(mlocal))
			continue
		if shape is HeightMapShape3D:
			var hm_faces := SectorCarver.heightmap_faces_in(shape as HeightMapShape3D, xf, query)
			faces.append_array(hm_faces)
			merged.append_array(hm_faces)
			continue
		var entry := _terrain_entry(shape, xf)
		if entry.is_empty() or not terrain.readable(entry):
			return {"faces": faces, "merged": merged, "unreadable": true}
		faces.append_array(terrain.faces_near(entry, query))
		merged.append_array(terrain.merged_faces_near(entry, query))
	return {"faces": faces, "merged": merged}


func _terrain_entry(shape: Shape3D, transform: Transform3D) -> Dictionary:
	var entry := terrain.cached(shape, transform)
	if not entry.is_empty():
		return entry
	var local_faces = ShapeBounds.faces_of(shape)
	if local_faces.is_empty() and shape is ConvexPolygonShape3D and not SectorCarver.convex_kept(shape.points):
		return terrain.request(shape, transform, SectorCarver.convex_faces.bind(shape.points))
	if local_faces.is_empty() and not shape is ConcavePolygonShape3D:
		local_faces = SectorCarver.collider_faces(shape)
	if local_faces.is_empty():
		return {}
	return terrain.request(shape, transform, local_faces)


func _commit_sector(origin: Vector3, dir: Vector3, reach: float, half: float, width: float, inner := 0.0) -> Dictionary:
	var sector := _sector_cells(origin, dir, reach, half, width, inner)
	var shadows: Array = []
	var cells := _commit_terrain(origin, sector["cells"], shadows, sector["hull"])
	return _sector_shape(sector, cells, shadows)


func _sector_cells(origin: Vector3, dir: Vector3, reach: float, half: float, width: float, inner := 0.0) -> Dictionary:
	return SectorCarver.sector_cells({"origin": origin, "dir": dir, "reach": reach, "half": half, "width": width,
		"inner": inner, "segments": ctx.player.indicator.SEGMENTS})


func _sector_shape(sector: Dictionary, cells: Array, shadows: Array, centre := {}) -> Dictionary:
	if centre.is_empty():
		centre = _commit_beam(sector["origin"], sector["direction"], sector["length"], sector["width"])
	return ctx.player.yours({"kind": "rivet_volume", "rivet_shape": true, "origin": sector["origin"], "direction": sector["direction"],
		"length": sector["length"], "half_angle": sector["half_angle"], "width": sector["width"], "inner": sector["inner"], "up": sector["up"],
		"cells": cells, "shadows": shadows, "centre_endpoint": centre["endpoint"]})


func _draw_shape(layer: String, shape: Dictionary) -> void:
	volume_indicator.set_shape(layer, shape)


func _draw_beam(index: int, beam: Dictionary) -> void:
	beam_shapes.append(beam)
	blade.beam("rivet_beam_%d" % index, beam, index > 0)


# Where the blade ends on its way across a sector: at its reach, or on the world that stops it.
func _sweep_blade(layer: String, shape: Dictionary) -> void:
	var ends: Array = []
	for i in BLADE_RAYS + 1:
		var way := (shape["direction"] as Vector3).rotated(shape["up"], lerpf(-1.0, 1.0, float(i) / BLADE_RAYS) * float(shape["half_angle"]))
		var line := _commit_beam(shape["origin"], way, shape["length"], 0.0)
		ends.append({"to": line["endpoint"], "normal": line["cover"][1]} if line.has("cover") else {"to": line["endpoint"]})
	blade.sweep(layer, shape, ends)


func _clear_beams() -> void:
	for i in Weapons.PRISM_BEAMS:
		blade.release("rivet_beam_%d" % i)
	beam_shapes = []


func _beam_hit(enemy: Node3D, damage: float, from: Vector3) -> void:
	_cut[enemy.get_instance_id()] = true
	var toward := (from - enemy.global_position).normalized()
	blade.touch(enemy.global_position + toward * combat.enemy_hull(enemy), toward)
	if _warden(enemy):
		combat.apply_ult_hit(enemy, "runner", damage, from, false)
	elif _boss(enemy):
		combat.strike(enemy, "runner", damage * Ultimate.BOSS_MULT, "", "special")
	else:
		combat.apply_kit_hit(enemy, "runner", damage, enemy.global_position - from, {"source": "special"})


func _peak_beat(beat: int) -> bool:
	var ult = combat.ultimate
	return ult.is_peak_beat(beat)


func tech(id: String, beat: int, ball: Vector3, aim: Vector3, heft: float) -> int:
	selected_shapes.clear()
	_clear_beams()
	_last_aim = aim
	if id == "juggernaut_drive":
		return _bow_wave(ball)
	if _peak_beat(beat):
		return 0
	var extra := int(_knob("ult_volley", 0))
	var hits := 0
	if id == "prism_cutter":
		var centre := _beam_aim(ball, aim, Weapons.PRISM_LENGTH)
		for i in Weapons.PRISM_BEAMS:
			var dir := centre.rotated(Vector3.UP, deg_to_rad(Weapons.PRISM_SPREAD_DEG * float(i - 1)))
			var beam := _commit_beam(ball, dir, Weapons.PRISM_LENGTH, beam_width(id))
			_draw_beam(i, beam)
			for enemy in select(beam).slice(0, Weapons.PRISM_PIERCE + extra):
				_beam_hit(enemy, Weapons.PRISM_DAMAGE * heft, ball)
				hits += 1
		return hits
	var d := _beam_aim(ball, aim, Weapons.CUTTER_LENGTH)
	var beam := _commit_beam(ball, d, Weapons.CUTTER_LENGTH, beam_width(id))
	_draw_beam(0, beam)
	for enemy in select(beam).slice(0, Weapons.CUTTER_PIERCE + extra):
		_beam_hit(enemy, Weapons.CUTTER_DAMAGE * heft, ball)
		hits += 1
	return hits


func _bow_wave(ball: Vector3) -> int:
	var heading := _flat(_heading()).normalized()
	var side := Vector3(-heading.z, 0.0, heading.x)
	var cells: Array = []
	var shadows: Array = []
	for sign in [-1.0, 1.0]:
		var near: Vector3 = side * Weapons.DRIVE_WAVE_NEAR * sign
		var far: Vector3 = side * Weapons.DRIVE_WAVE_FAR * sign
		cells.append(SectorCarver.commit_cell([ball + near, ball + far, ball + far + heading * Weapons.DRIVE_WAVE_AHEAD, ball + near + heading * Weapons.DRIVE_WAVE_AHEAD], Vector3.UP, ctx.player.tuning.RADIUS))
	cells = _commit_terrain(ball, cells, shadows)
	var shape: Dictionary = ctx.player.yours({"kind": "rivet_volume", "rivet_shape": true, "origin": ball, "cells": cells, "shadows": shadows, "hull_forgiveness": false})
	_draw_shape("rivet_wave", shape)
	var thrown := 0
	for enemy in select(shape):
		if _warden(enemy) or _boss(enemy):
			continue
		var lateral: float = (enemy.global_position - ball).dot(side)
		var falloff := 1.0 - (absf(lateral) - Weapons.DRIVE_WAVE_NEAR) / (Weapons.DRIVE_WAVE_FAR - Weapons.DRIVE_WAVE_NEAR)
		enemy.knock(side * signf(lateral) + Vector3.UP * 0.3, Weapons.DRIVE_WAVE_KNOCK * falloff)
		enemy.flash()
		thrown += 1
	return thrown


func peak(id: String, at: Vector3) -> void:
	selected_shapes.clear()
	var heft: float = Ultimate.HEFT_MULT[_class() - 1]
	var hits := 0
	if id == "juggernaut_drive":
		var ult = combat.ultimate
		_shoulder = ult.beat_length() if ult.beat_length() > 0.0 else 0.35
		return
	if id == "prism_cutter":
		var d := _beam_aim(at, _peak_aim(), Weapons.CUTTER_LENGTH)
		var beam := _commit_beam(at, d, Weapons.CUTTER_LENGTH, Weapons.PRISM_FOCUS_WIDTH)
		_draw_beam(0, beam)
		for enemy in select(beam).slice(0, Weapons.PRISM_FOCUS_PIERCE):
			_beam_hit(enemy, Weapons.PRISM_FOCUS_DAMAGE * heft, at)
			hits += 1
	else:
		hits = full_cut(at, _beam_aim(at, _peak_aim(), Weapons.FULL_CUT_REACH), heft)
	if combat.ultimate != null:
		combat.ultimate.add_record_count("volley_hits", hits)


func _peak_aim() -> Vector3:
	return _last_aim if _last_aim != Vector3.ZERO else ctx.aim_forward()


const CUT_TICKS := LATE_TICKS
const CUT_LATEST := 27
var cut_ticks := CUT_TICKS
# False: also a headless game goes on while a cut is worked out.
var cuts_wait := true
var cuts_due: Array = []
var _cuts_dropped: Array = []


func full_cut(at: Vector3, dir: Vector3, heft: float) -> int:
	carve_stats["full_cut"] += 1
	var sector := _sector_cells(at, dir, Weapons.FULL_CUT_REACH, deg_to_rad(Weapons.FULL_CUT_DEG * 0.5), Weapons.FULL_CUT_WIDTH)
	if cut_ticks <= 0:
		var shadows: Array = []
		var cells := _commit_terrain(at, sector["cells"], shadows, sector["hull"])
		return _land_cut(_sector_shape(sector, cells, shadows), at, heft)
	var found := _terrain_near(at, sector["cells"])
	cuts_due.append({"due": Engine.get_physics_frames() + cut_ticks, "sector": sector, "at": at, "heft": heft,
		"work": CutWork.new(at, sector["cells"], sector["hull"], found),
		"record": combat.ultimate.current_record() if combat.ultimate != null else {}})
	return 0


func _land_cut(shape: Dictionary, at: Vector3, heft: float) -> int:
	var hits := _cut_through(select(shape), at, heft)
	_leave_scar(shape)
	return hits


func _cut_through(enemies: Array, at: Vector3, heft: float) -> int:
	for enemy: Node3D in enemies:
		_beam_hit(enemy, Weapons.FULL_CUT_DAMAGE * heft, at)
	return enemies.size()


func _leave_scar(shape: Dictionary) -> void:
	_sweep_blade("rivet_scar", shape)
	_scar_left = Weapons.FULL_CUT_SCAR


# A game that counts ticks waits for the workers, so the cut lands on the same tick every time. A player's game
# does not stand still for them. There a cut that takes longer lands when it is done, or, CUT_LATEST ticks after
# the blow, on whoever stands in it with nothing between; its scar follows.
func step_cuts(now := Engine.get_physics_frames()) -> void:
	if not _cuts_dropped.is_empty():
		_cuts_dropped = _cuts_dropped.filter(func(work: CutWork) -> bool: return not work.done(false))
	for job: Dictionary in cuts_due:
		var early: CutWork = job["work"]
		var _handed_out := early.done(false)
	var wait := cuts_wait and (SimClock.ticks or AppShell.headless())
	for job: Dictionary in cuts_due.duplicate():
		# The blow before it can end the park, and every cut with it.
		if job not in cuts_due:
			return
		if now < int(job["due"]):
			return
		var work: CutWork = job["work"]
		if work.done(wait):
			cuts_due.erase(job)
			var shape := _sector_shape(job["sector"], work.lit_cells(), work.shadows)
			if not job.has("landed"):
				_count_cut(job, _cut_through(select(shape), job["at"], job["heft"]))
			_leave_scar(shape)
		elif not job.has("landed") and now >= int(job["due"]) - cut_ticks + CUT_LATEST:
			job["landed"] = true
			var sector: Dictionary = job["sector"]
			var open := select(_sector_shape(sector, sector["cells"], [])).filter(_in_the_open.bind(job["at"]))
			_count_cut(job, _cut_through(open, job["at"], job["heft"]))


func _count_cut(job: Dictionary, hits: int) -> void:
	var record: Dictionary = job["record"]
	if not record.is_empty():
		record["volley_hits"] = int(record.get("volley_hits", 0)) + hits


# Its middle or its top can be seen from there past the ground.
func _in_the_open(enemy: Node3D, from: Vector3) -> bool:
	var space := enemy.get_world_3d().direct_space_state
	for up: float in [0.0, 0.8]:
		@warning_ignore("unsafe_method_access")
		var to := enemy.global_position + Vector3.UP * up * float(combat.enemy_hull(enemy))
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Hitscan.WORLD)).is_empty():
			return true
	return false


# Their workers end by themselves; whoever leaves for good waits for them.
func _drop_cuts(join := false) -> void:
	for job: Dictionary in cuts_due:
		var work: CutWork = job["work"]
		work.stop()
		_cuts_dropped.append(work)
	cuts_due = []
	_cuts_dropped = _cuts_dropped.filter(func(work: CutWork) -> bool: return not work.done(join))


func breach_reach() -> float:
	return Weapons.BREACH_REACH_SCALE * float(Ultimate.LANDING_RADIUS[_class() - 1]) + float(_knob("ult_radius", 0.0))


func landing(id: String, at: Vector3, heft: float, chain: float) -> Array:
	selected_shapes.clear()
	var heading := _flat(_heading()).normalized()
	var reach := breach_reach()
	var pins: float = float(_knob("ult_pins", 1.0))
	var damage: float = Ultimate.LANDING_DAMAGE * heft * chain
	ctx.break_props(at, combat.ultimate.landing_radius(), "ultimate")
	var late := _carve_late(id, at, heading, reach, pins, damage)
	last_landing = late
	var result: Array = [0, 0.0, "late"]
	if _shade_late(late, landing_work(bool(late["level"]))):
		result = _breach(id, _late_shape(late), at, heading, reach, pins, damage)
	else:
		var next: int = late["next"]
		var sector: Dictionary = late["sector"]
		var cells: Array = sector["cells"]
		late["work_on"] = CutWork.new(at, cells.slice(next), sector["hull"], {}, late["cuts"])
		breaches_due.append(late)
	var ride = combat.ultimate.flight_ride() if combat.ultimate != null else null
	if ride != null:
		ride.mode = RideRail.LINE
		ride.velocity = ride.heading * ride.release_speed
	ctx.player.abilities.grant(AbilityState.MOVEMENT, Weapons.BREACH_SPRINT)
	if id == "juggernaut_drive":
		ctx.player.grant_immunity(Ultimate.RECOVER_SECONDS + Weapons.DRIVE_IMMUNE)
	if id in BEAM_PIECES and _cut.size() >= CUTTER_CARD_CUTS:
		_discover("rivet_foundry_cutter", "set_piece", at)
	var more: bool = combat.ultimate != null and combat.ultimate.has_more_legs()
	if more:
		_rammed = {}
		_cut = {}
		_shoulder = 0.0
	else:
		_clear_piece()
	return result


func _breach(id: String, shape: Dictionary, at: Vector3, heading: Vector3, reach: float, pins: float, damage: float) -> Array:
	shape["strict_angle"] = true
	var result := _breach_hits(select(shape), at, heading, reach, pins, damage)
	_leave_breach(id, shape)
	return result


func _breach_hits(enemies: Array, at: Vector3, heading: Vector3, reach: float, pins: float, damage: float) -> Array:
	carve_stats["breach_hits"] += 1
	var hits := 0
	var dealt := 0.0
	for enemy in enemies:
		if _warden(enemy) or _boss(enemy):
			dealt += combat.apply_ult_hit(enemy, "slam", damage, at, true)
		else:
			if enemy.has_method("_on_slammed"):
				enemy._on_slammed(at, 1.0, 1.0)
			var falloff := clampf(1.0 - _flat(enemy.global_position - at).length() / reach, 0.0, 1.0)
			combat.apply_kit_hit(enemy, "slam", slam_force(damage), heading, {"knock": Ultimate.LANDING_KNOCK * falloff * pins, "source": "special", "impact": "slam"})
			dealt += damage
		hits += 1
	return [hits, dealt]


func _leave_breach(id: String, shape: Dictionary) -> void:
	if id in BEAM_PIECES:
		_sweep_blade("rivet_breach", shape)
	else:
		_draw_shape("rivet_breach", shape)
	_scar_left = maxf(_scar_left, Weapons.FULL_CUT_SCAR)


const LATE_TICKS := 5
const LATE_WORK := 182
const LANDING_WORK := 160
const LEVEL_GROUND_DEG := 5.0
const LEVEL_TOLERANCE_DEG := 2.0
const LEVEL_DEVIATION := 0.05
const LEVEL_LANDING_WORK := 400

var last_landing := {}

var late_work := LATE_WORK


func landing_work(level: bool) -> int:
	if level:
		return maxi(1, roundi(float(late_work) * LEVEL_LANDING_WORK / LATE_WORK))
	return mini(late_work, LANDING_WORK)


func level_ground(faces: Array, at: Vector3) -> bool:
	var normal := TerrainFaces.ground_normal(faces, at)
	return normal.y >= cos(deg_to_rad(LEVEL_GROUND_DEG))

var breaches_due: Array = []

var carve_stats := {"full_cut": 0, "breach_started": 0, "breach_flat": 0, "breach_slope": 0, "breach_uncut": 0, "shares": 0, "breach_hits": 0}


func _carve_late(id: String, at: Vector3, heading: Vector3, reach: float, pins: float, damage: float) -> Dictionary:
	var sector := _sector_cells(at, heading, reach, acos(PlayerBall.SKID_CONE), 0.0, Weapons.BREACH_INNER)
	var cells: Array = sector["cells"]
	var found := _terrain_near(at, cells)
	var shadows: Array = []
	var level := level_ground(found["faces"], at)
	var src: Array = found.get("merged", found["faces"])
	var merged: Array = TerrainFaces.merge_level(src, LEVEL_GROUND_DEG, LEVEL_TOLERANCE_DEG, LEVEL_DEVIATION) if level else TerrainFaces.merge(src)
	var cut_list := SectorCarver.cuts(at, merged, cells, shadows, sector["hull"])
	var start := Engine.get_physics_frames()
	var late := {"centre": _commit_beam(at, heading, reach, 0.0), "start": start, "due": start + LATE_TICKS, "sector": sector,
		"cuts": cut_list, "cell_cuts": [], "next": 0, "lit": [], "shadows": shadows, "id": id, "at": at, "heading": heading,
		"reach": reach, "pins": pins, "damage": damage, "level": level, "record": combat.ultimate.current_record() if combat.ultimate != null else {}}
	carve_stats["breach_started"] += 1
	late["shares"] = 0
	if found.has("unreadable"):
		late["result"] = []
		carve_stats["breach_uncut"] += 1
	elif cut_list.is_empty():
		late["result"] = cells
		carve_stats["breach_uncut"] += 1
	else:
		for cell in cells:
			(late["cell_cuts"] as Array).append(SectorCarver.cell_cuts(cut_list, cell))
	return late


func _shade_late(late: Dictionary, budget := -1) -> bool:
	if late.has("result"):
		return true
	if budget < 0:
		budget = late_work
	var cells: Array = late["sector"]["cells"]
	var cell_cuts: Array = late["cell_cuts"]
	var lit: Array = late["lit"]
	carver.shade_work = 0
	late["shares"] = int(late["shares"]) + 1
	carve_stats["shares"] += 1
	while int(late["next"]) < cells.size() and carver.shade_work < budget:
		var i: int = late["next"]
		lit.append_array(carver.shade_cell(late["at"], cell_cuts[i], [cells[i]]))
		late["next"] = i + 1
	late["work"] = int(late.get("work", 0)) + carver.shade_work
	if int(late["next"]) == cells.size():
		late["result"] = lit
		carve_stats["breach_flat" if int(late["shares"]) == 1 else "breach_slope"] += 1
	return late.has("result")


func _late_shape(late: Dictionary) -> Dictionary:
	return _sector_shape(late["sector"], late["result"], late["shadows"], late["centre"])


# What the landing could not carve itself is carved on worker threads. As with a Full Cut, a game that counts ticks
# waits for them at the due tick, and a player's game lets it land when it is done, at the latest CUT_LATEST ticks after
# the landing on whoever stands in it with nothing between.
func step_breaches(now := Engine.get_physics_frames()) -> void:
	var wait := cuts_wait and (SimClock.ticks or AppShell.headless())
	for late: Dictionary in breaches_due.duplicate():
		if late not in breaches_due:
			return
		if now < int(late["due"]):
			return
		var work: CutWork = late["work_on"]
		var landed: bool = late.has("landed")
		if work.done(wait):
			breaches_due.erase(late)
			var lit: Array = late["lit"]
			lit.append_array(work.lit_cells())
			late["result"] = lit
			carve_stats["breach_slope"] += 1
			var shape := _late_shape(late)
			shape["strict_angle"] = true
			if not landed:
				_land_late(late, select(shape))
			_leave_breach(late["id"], shape)
		elif not landed and now >= int(late["start"]) + CUT_LATEST:
			late["landed"] = true
			var sector: Dictionary = late["sector"]
			var whole := _sector_shape(sector, sector["cells"], [], late["centre"])
			whole["strict_angle"] = true
			_land_late(late, select(whole).filter(_in_the_open.bind(_off_the_ground(late["at"]))))


# A flight can land on the ground itself, where the next stone hides everything: from there it is asked at the ball's height.
func _off_the_ground(at: Vector3) -> Vector3:
	@warning_ignore("unsafe_method_access")
	var space: PhysicsDirectSpaceState3D = ctx.player.body().get_world_3d().direct_space_state
	var from := at + Vector3.UP * MovementTuning.RADIUS
	var ground: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, at + Vector3.DOWN * MovementTuning.RADIUS, Hitscan.WORLD))
	if ground.is_empty():
		return at
	var floor_at: Vector3 = ground["position"]
	return at + Vector3.UP * maxf(0.0, floor_at.y + MovementTuning.RADIUS - at.y)


func _land_late(late: Dictionary, enemies: Array) -> void:
	var result := _breach_hits(enemies, late["at"], late["heading"], late["reach"], late["pins"], late["damage"])
	if combat.ultimate != null:
		combat.ultimate.report_landing(late["record"], late["id"], late["at"], result)


func _drop_late(report := false) -> void:
	var dropped := breaches_due
	breaches_due = []
	for late: Dictionary in dropped:
		var work: CutWork = late["work_on"]
		work.stop()
		_cuts_dropped.append(work)
		if report and combat.ultimate != null and not late.has("landed"):
			combat.ultimate.report_landing(late["record"], late["id"], late["at"], [0, 0.0])


func _step_piece(delta: float) -> void:
	_shoulder = maxf(0.0, _shoulder - delta)
	if _scar_left > 0.0:
		_scar_left -= delta
		if _scar_left <= 0.0:
			blade.release("rivet_scar")
			blade.release("rivet_breach")
			volume_indicator.clear("rivet_breach")
	if _piece != "juggernaut_drive" or combat.ultimate == null or combat.ultimate.phase() != Ultimate.FLIGHT:
		return
	drive_step(ctx.player.ball_position())


func drive_reach() -> float:
	if _shoulder > 0.0:
		return Weapons.DRIVE_SHOULDER_REACH
	return Weapons.DRIVE_REACH + float(_knob("ult_volley", 0))


func drive_step(ball: Vector3) -> int:
	selected_shapes.clear()
	var heading := _flat(_heading()).normalized()
	var heft: float = Ultimate.HEFT_MULT[_class() - 1]
	var held = ctx.player.exceptions
	var rams := 0
	for enemy in _enemies():
		var to := _flat(enemy.global_position - ball)
		var closed_guard: bool = _warden(enemy) and not enemy.staggered()
		if closed_guard and _excepted.has(enemy):
			held.release(enemy)
			_excepted.erase(enemy)
		if enemy is PhysicsBody3D and not closed_guard and not _excepted.has(enemy) and to.length() < Weapons.DRIVE_WAVE_AHEAD * 2.0:
			held.hold(enemy)
			_excepted.append(enemy)
	var shape := _commit_sector(ball, heading, drive_reach(), PI, 0.0, ctx.player.tuning.RADIUS)
	_draw_shape("rivet_ram", shape)
	for enemy in select(shape):
		var to: Vector3 = enemy.global_position - ball
		var id: int = enemy.get_instance_id()
		if _rammed.has(id):
			continue
		_rammed[id] = true
		var damage: float = Weapons.DRIVE_DAMAGE * heft * Weapons.DRIVE_RAM_MULT * (Weapons.DRIVE_SHOULDER_MULT if _shoulder > 0.0 else 1.0)
		var side := Vector3(-heading.z, 0.0, heading.x)
		var outward := side * (1.0 if to.dot(side) >= 0.0 else -1.0)
		if _warden(enemy):
			combat.strike(enemy, "ram", ram_force(damage), "", "special")
		elif _boss(enemy):
			combat.strike(enemy, "ram", ram_force(damage * Ultimate.BOSS_MULT), "", "special")
		else:
			combat.apply_kit_hit(enemy, "ram", ram_force(damage), (outward + heading).normalized(), {"knock": Weapons.DRIVE_KNOCK * float(_knob("ult_pins", 1.0)), "source": "special", "impact": "overdrive"})
		rams += 1
	return rams


func _release_exceptions() -> void:
	var held = ctx.player.exceptions if ctx != null and ctx.player != null else null
	for enemy in _excepted:
		if held != null:
			held.release(enemy)
	_excepted.clear()


func _discover(id: String, after: String, at: Vector3) -> void:
	_cards[id] = {"after": after, "at": at, "queued": Engine.get_physics_frames()}


func _step_cards() -> void:
	for id in _cards.keys():
		var entry: Dictionary = _cards[id]
		var frame := Engine.get_physics_frames()
		if frame <= _card_frame or frame <= int(entry["queued"]):
			continue
		var after := String(entry["after"])
		if after == "":
			combat.discover(id, entry["at"])
		elif not combat.discover_when_known(id, after, entry["at"]):
			continue
		_cards.erase(id)
		_card_frame = frame
		break


func _physics_process(delta: float) -> void:
	if ctx == null or ctx.flow == null or not ctx.flow.in_play():
		return
	step(delta)


func step(delta: float) -> void:
	_clock += delta
	_warm_terrain()
	_step_pulses(delta)
	_step_haul(delta)
	_step_rail_grind(delta)
	_step_preview()
	_step_piece(delta)
	step_breaches()
	step_cuts()
	_step_cards()


const WARM_EVERY := 135
const WARM_REACH := 60.0


func _exit_tree() -> void:
	_drop_warm_volume()
	_drop_late()
	_drop_cuts(true)
	_stop_watching()
	terrain.finish()
	ahead.finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_drop_cuts(true)


func _drop_warm_volume() -> void:
	if is_instance_valid(_warm_volume):
		_warm_volume.queue_free()
	_warm_volume = null


func _prepare_ground() -> void:
	if not _rivet() or ctx == null or ctx.root == null or not ctx.root.is_inside_tree():
		return
	_watch_geometry()
	for body: PhysicsBody3D in _bodies:
		if _bodies[body] == null and body.collision_layer & Hitscan.WORLD:
			_bodies[body] = _geometry(body)
	_search_new_bodies()
	_warm_volume_materials()


func _warm_volume_materials() -> void:
	_drop_warm_volume()
	if AppShell.headless() or ctx == null or ctx.root == null or not ctx.root.is_inside_tree():
		return
	var holder := Node3D.new()
	holder.name = "RivetVolumeWarm"
	holder.scale = Vector3.ONE * 0.001
	var tri := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.05, 0.0, 0.0), Vector3(0.0, 0.0, 0.05)])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	tri.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for aim in [false, true]:
		var iv := MeshInstance3D.new()
		iv.mesh = tri
		iv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		iv.extra_cull_margin = 16384.0
		iv.material_override = Indicator.material(aim)
		holder.add_child(iv)
	var blade_iv := MeshInstance3D.new()
	blade_iv.mesh = tri
	blade_iv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade_iv.extra_cull_margin = 16384.0
	blade_iv.material_override = CutterBlade.material()
	holder.add_child(blade_iv)
	var raw_iv := MeshInstance3D.new()
	raw_iv.mesh = tri
	raw_iv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raw_iv.extra_cull_margin = 16384.0
	holder.add_child(raw_iv)
	ctx.root.add_child(holder)
	_warm_volume = holder
	if ctx.player != null:
		holder.global_position = ctx.player.ball_position() + Vector3.UP * 2.0
	_drop_warm_volume_later(holder)


func _drop_warm_volume_later(holder: Node3D) -> void:
	var tree := get_tree()
	if tree == null:
		return
	for _i in 3:
		await tree.process_frame
	if is_instance_valid(holder):
		holder.queue_free()
	if _warm_volume == holder:
		_warm_volume = null


func _watch_geometry() -> void:
	if ctx == null or ctx.root == null or not ctx.root.is_inside_tree():
		return
	var ground = ctx.get("terrain")
	var rev: int = ground.stage_revision() if ground != null and ground.has_method("stage_revision") else 0
	if _watching and _watched_root == ctx.root and _watched_rev == rev:
		return
	_stop_watching()
	_watching = true
	_watched_root = ctx.root
	_watched_rev = rev
	_watch_scans += 1
	_watch_subtree(ctx.root)


func geometry_watch_stats() -> Dictionary:
	return {
		"watching": _watching,
		"watched_nodes": _watched_nodes.size(),
		"bodies": _bodies.size(),
		"full_scans": _watch_scans,
		"owner_walks": _stale_owner_walks,
	}


func _is_parked_root(node: Node) -> bool:
	var ground = ctx.get("terrain") if ctx != null else null
	if ground == null:
		return false
	if ground.has_method("is_parked_root"):
		return ground.is_parked_root(node)
	if ground.has_method("is_parked"):
		return ground.is_parked(node)
	return false


func _skip_watch(node: Node) -> bool:
	return node == self or node is CanvasLayer or node is CanvasItem or node is CollisionShape3D \
			or node is CollisionPolygon3D or node is AudioStreamPlayer or node is AudioStreamPlayer3D \
			or node is Timer or node is GPUParticles3D or node is CPUParticles3D \
			or node is MultiMeshInstance3D or node is AnimationPlayer \
			or node is Label3D or node is Sprite3D or node is Decal or node is WorldEnvironment


func _watch_subtree(root_node: Node) -> void:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == null or _watched_nodes.has(node) or _skip_watch(node):
			continue
		if _is_parked_root(node):
			continue
		if node is PhysicsBody3D and not _bodies.has(node as PhysicsBody3D):
			_bodies[node as PhysicsBody3D] = null
			_unsearched.append(node as PhysicsBody3D)
		_watched_nodes[node] = true
		node.child_entered_tree.connect(_on_child_entered)
		node.child_exiting_tree.connect(_on_child_exiting)
		for child in node.get_children():
			stack.append(child)


func _unwatch_subtree(root_node: Node) -> void:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == null:
			continue
		if node is PhysicsBody3D:
			_bodies.erase(node as PhysicsBody3D)
		if _watched_nodes.erase(node) and is_instance_valid(node):
			if node.child_entered_tree.is_connected(_on_child_entered):
				node.child_entered_tree.disconnect(_on_child_entered)
			if node.child_exiting_tree.is_connected(_on_child_exiting):
				node.child_exiting_tree.disconnect(_on_child_exiting)
		if is_instance_valid(node):
			for child in node.get_children():
				stack.append(child)


func _on_child_entered(child: Node) -> void:
	if not _watching or child == null:
		return
	if child is CollisionShape3D or child is CollisionPolygon3D:
		var parent := child.get_parent()
		if parent is PhysicsBody3D:
			_invalidate_body(parent as PhysicsBody3D)
		return
	_watch_subtree(child)


func _on_child_exiting(child: Node) -> void:
	if not _watching or child == null:
		return
	if child is CollisionShape3D or child is CollisionPolygon3D:
		var parent := child.get_parent()
		if parent is PhysicsBody3D:
			_invalidate_body(parent as PhysicsBody3D)
		return
	_unwatch_subtree(child)


func _invalidate_body(body: PhysicsBody3D) -> void:
	if _bodies.has(body):
		var record := _bodies[body]
		if record != null:
			record.dirty = true


func _stop_watching() -> void:
	_watching = false
	_watched_root = null
	_watched_rev = -1
	for node: Node in _watched_nodes:
		if is_instance_valid(node):
			if node.child_entered_tree.is_connected(_on_child_entered):
				node.child_entered_tree.disconnect(_on_child_entered)
			if node.child_exiting_tree.is_connected(_on_child_exiting):
				node.child_exiting_tree.disconnect(_on_child_exiting)
	_watched_nodes.clear()
	_bodies.clear()
	_unsearched.clear()
	ahead.drop()


func _geometry(body: PhysicsBody3D) -> Geometry:
	var record := Geometry.new()
	record.pose = body.global_transform
	record.moving = body.get_class() != "StaticBody3D" or _moves(body)
	record.sealed = not record.moving and ShapeBounds.is_sealed(body)
	record.rid = body.get_rid()
	record.shape_count = PhysicsServer3D.body_get_shape_count(record.rid) if record.rid.is_valid() else 0
	if not record.moving and not record.sealed and record.rid.is_valid():
		record.shape_rids.resize(record.shape_count)
		record.shape_xfs.resize(record.shape_count)
		for k in record.shape_count:
			record.shape_rids[k] = PhysicsServer3D.body_get_shape(record.rid, k)
			record.shape_xfs[k] = PhysicsServer3D.body_get_shape_transform(record.rid, k)
	var boxes := {}
	for owner in body.get_shape_owners():
		var placement := record.pose * body.shape_owner_get_transform(owner)
		for i in body.shape_owner_get_shape_count(owner):
			var shape := body.shape_owner_get_shape(owner, i)
			if shape == null:
				continue
			if not boxes.has(shape):
				boxes[shape] = ShapeBounds.of(shape)
				shape.changed.connect(record.invalidate, CONNECT_ONE_SHOT)
			var box: AABB = placement * (boxes[shape] as AABB)
			record.bounds = box if record.shapes.is_empty() else record.bounds.merge(box)
			record.shapes.append([owner, shape, placement, box])
	return record


func _geometry_stale(body: PhysicsBody3D, record: Geometry) -> bool:
	if record == null or record.dirty or record.moving or body.global_transform != record.pose:
		return true
	if not record.rid.is_valid():
		return true
	var count := PhysicsServer3D.body_get_shape_count(record.rid)
	if count != record.shape_count:
		return true
	if record.sealed:
		return false
	for k in count:
		_stale_owner_walks += 1
		if PhysicsServer3D.body_get_shape(record.rid, k) != record.shape_rids[k] \
				or PhysicsServer3D.body_get_shape_transform(record.rid, k) != record.shape_xfs[k]:
			return true
	return false


func world_shapes_in(box: AABB, static_only: bool) -> Array:
	_watch_geometry()
	var out := []
	for body: PhysicsBody3D in _bodies:
		if not is_instance_valid(body) or not body.is_inside_tree():
			continue
		if (body.collision_layer & Hitscan.WORLD) == 0:
			continue
		var record := _bodies[body]
		if record != null and static_only and record.moving:
			continue
		if _geometry_stale(body, record):
			record = _geometry(body)
			_bodies[body] = record
		if (static_only and record.moving) or not box.intersects(record.bounds):
			continue
		for part in record.shapes:
			if box.intersects(part[3]) and not body.is_shape_owner_disabled(part[0]):
				out.append([part[1], part[2], record.moving])
	return out


var warm_cycles := 0


# The face search of a convex shape grows with the fourth power of its corners, so it starts when
# the shape appears, nearest first, and not when a cut first meets it.
func _search_new_bodies() -> void:
	if _unsearched.is_empty():
		return
	var bodies: Array = _unsearched.duplicate()
	_unsearched.clear()
	if not _rivet():
		ahead.drop()
		return
	var from: Vector3 = ctx.player.ball_position()
	var found: Array = []
	for item in bodies:
		if not is_instance_valid(item):
			continue
		var body := item as PhysicsBody3D
		if not body.is_inside_tree() or not body.collision_layer & Hitscan.WORLD:
			continue
		for owner in body.get_shape_owners():
			var at: Vector3 = (body.global_transform * body.shape_owner_get_transform(owner)).origin
			for i in body.shape_owner_get_shape_count(owner):
				var corners := ShapeBounds.corners_to_search(body.shape_owner_get_shape(owner, i))
				if not corners.is_empty():
					found.append([from.distance_squared_to(at), corners])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var lists: Array[PackedVector3Array] = []
	for row: Array in found:
		lists.append(row[1] as PackedVector3Array)
	ahead.search(lists)
	# Every winch has the same pieces, two of them seconds of search each, and a cut can come right
	# after one is built: they are searched once, behind what the park holds.
	ahead.search_later(Winch.pieces())


func _warm_terrain() -> void:
	_search_new_bodies()
	if Engine.get_physics_frames() % WARM_EVERY != 0 or ctx.player == null or not _rivet():
		return
	warm_cycle()


static func _moves(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur.is_in_group(MOVING_GROUP) or cur.is_in_group("enemy"):
			return true
		if cur != node and (cur is CharacterBody3D or cur is AnimatableBody3D or cur is RigidBody3D):
			return true
		cur = cur.get_parent()
	return false


func warm_cycle() -> void:
	warm_cycles += 1
	terrain.prune()
	var center: Vector3 = ctx.player.ball_position()
	var warm_box := AABB(center - Vector3.ONE * WARM_REACH, Vector3.ONE * (WARM_REACH * 2.0))
	var near: Array[PackedVector3Array] = []
	for item in world_shapes_in(warm_box, true):
		var shape := item[0] as Shape3D
		if shape is HeightMapShape3D:
			continue
		var corners := ShapeBounds.corners_to_search(shape)
		if not corners.is_empty() and not SectorCarver.convex_kept(corners):
			near.append(corners)
			continue
		_terrain_entry(shape, item[1] as Transform3D)
	ahead.search(near)


func _clear_piece() -> void:
	_piece = ""
	_last_aim = Vector3.ZERO
	_cut = {}
	_rammed = {}
	_shoulder = 0.0
	_release_exceptions()
	if ctx != null:
		_clear_beams()
		volume_indicator.clear("rivet_wave")
		volume_indicator.clear("rivet_ram")


func _clear() -> void:
	_drop_warm_volume()
	selected_shapes.clear()
	_drop_late(true)
	_drop_cuts()
	pulses.clear()
	if not haul.is_empty():
		_end_haul(false)
	if not rail_ride.is_empty():
		_end_rail_ride(false)
	_rail_regrab_cd = 0.0
	_cables_wait = false
	_sprinted = false
	_was_on_cable = false
	_cached_stage = -999
	_cached_rails.clear()
	_extra_rails.clear()
	last_punch = {}
	_clear_piece()
	_scar_left = 0.0
	if ctx != null:
		blade.clear()
		for layer in ["rivet_line", "rivet_arrival", "rivet_haul", "rivet_rail", "rivet_breach", "rivet_wave", "rivet_ram"]:
			ctx.player.indicator.clear(layer)
			volume_indicator.clear(layer)
