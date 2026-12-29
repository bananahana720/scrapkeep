extends Node3D

# A wall of timbers across a channel, the pond gathered behind it, and the flood the ball lets go by breaking it.
# One stoplog_rows entry of a park file places one wall. The wall's bays are pieces of ctx.destructibles, so every
# move that breaks timber breaks them; this node draws the logs, the frames and the water, and carries what floats.
# A row with `beat` listens to the double beat at the place of that name: the first blow shakes dust from the joints, the second
# lifts the wall. While it hangs loose it breaks at any pace. Then it drops back, and opens to a ram as before.

const Flood := preload("res://src/world/stoplog_flood.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const ThrowLook := preload("res://src/world/throw_look.gd")
const POND := preload("res://src/world/stoplog_pond.gdshader")
const WATER := preload("res://src/world/stoplog_water.gdshader")
const FRAME := preload("res://assets/models/world_one/canal_stoplog_frame.glb")
const LOGS := [
	{"whole": preload("res://assets/models/world_one/canal_stoplog_wet.glb"), "snap": preload("res://assets/models/world_one/canal_stoplog_wet_snap.glb"), "until": 3},
	{"whole": preload("res://assets/models/world_one/canal_stoplog_line.glb"), "snap": preload("res://assets/models/world_one/canal_stoplog_line_snap.glb"), "until": 4},
	{"whole": preload("res://assets/models/world_one/canal_stoplog.glb"), "snap": preload("res://assets/models/world_one/canal_stoplog_snap.glb"), "until": LOGS_HIGH},
]
const HALVES := ["StoplogHalfNegX", "StoplogHalfPosX"]

const LOGS_HIGH := 8
const LOG_M := 1.2
# The models are 14 m wide over an 11 m opening. Stretched, the middle opening leaves the ball 14 m between the piers.
const STRETCH := 1.25
const BAY_M := 14.0 * STRETCH
const OPEN_M := 11.0 * STRETCH
const FRAME_TALL_M := 11.0
const PIER_Z := Vector2(-1.6, 1.2)
const NOSE_M := 3.5
# The tones of the pier model, and how high the old water stood on it.
const NOSE_DRY := Color(0.84, 0.81, 0.72)
const NOSE_WET := Color(0.39, 0.36, 0.30)
const NOSE_TIDE_M := 3.4
const BAY_SCRAP := 6

# Less than the ball is wide, so a lifted wall is still struck.
const LIFT_M := 1.4
const LIFT_MPS := 9.0
# A round board on the timbers of every opening, over the pond: a ball at speed snaps a plank.
const PLATE_R := 2.3
const PLATE_BALL_R := 0.78
# What is drawn beside the ball: middle, length and width, and how far it leans. Behind it three streaks, before it the
# plank in two halves and the splinters that fly off.
const PLATE_STROKES := [
	[Vector2(1.35, 0.0), Vector2(0.85, 0.2), 0.0], [Vector2(1.15, 0.6), Vector2(0.6, 0.2), 0.0], [Vector2(1.15, -0.6), Vector2(0.6, 0.2), 0.0],
	[Vector2(-0.72, 1.32), Vector2(0.42, 1.15), 0.4], [Vector2(-0.72, -1.32), Vector2(0.42, 1.15), -0.4],
	[Vector2(-1.35, 0.4), Vector2(0.45, 0.17), -0.5], [Vector2(-1.55, -0.1), Vector2(0.4, 0.17), 0.15], [Vector2(-1.3, -0.55), Vector2(0.4, 0.17), 0.6],
]
# Low, and beside the middle of its bay: the goal lamp hangs over the middle of the wall.
const PLATE_Y := 4.4
const PLATE_ASIDE := 3.2
const PLATE_DARK := Color(0.3, 0.3, 0.32)
const NEXT_BAY_S := 0.12
const WRECK_S := 0.45
const FLOOD_DAMAGE := 12.0
const FLOOD_TOSS := 16.0
const DRIFT_EVERY := 3

const GRAVITY := 22.0
# The throw of a half as the wall gives way. Out from the ball's line it goes at this share of the ball's speed
# (never less than a brisk ram's), and ahead at under half of it, so that none flies along with the camera.
const OUT_SHARE := Vector2(0.65, 1.05)
const AHEAD_SHARE := Vector2(0.2, 0.45)
# Upward speed of the lowest row, and how much less each row above it gets.
const UP_MPS := 5.5
const UP_LESS_PER_ROW := 0.65
const LOG_REST_M := 0.5
const LOG_LIFE_S := 7.0
const LOG_SINK_S := 2.0
# A timber lies on ground that rises less than this per metre (45 degrees) and climbs at most a small step at once.
const LOG_STEEP := 1.0
const LOG_STEP_M := 0.3
const LOG_BOUNCE := 0.25
const SLOPE_SAMPLE_M := 0.1
# How close a timber out of the bank comes to the line the ball takes: half a log and the ball.
const LOG_CLEAR_M := 6.0

var flood: Flood
var bays := 1

# Presentation hands over what rides the front of the flood: foam, flecks and the sound of it.
static var _foam_maker := Callable()
# Presentation hooks pond planar reflections without world importing presentation.
static var _pond_mirror_hook := Callable()

var _ctx
var _id := ""
var _wrecks: Array = []
var _pieces
var _yaw := Basis.IDENTITY
var _foot := Vector3.ZERO
var _due: Array[Dictionary] = []
var _struck := {}
var _tick := 0
var _wholes: Array[MultiMeshInstance3D] = []
var _plates: Array[Node3D] = []
var _halves: Array[MultiMeshInstance3D] = []
var _flying: Array[Flying] = []
# The line the ball took through the wall: a point on it, and the way across it.
var _line_at := Vector3.ZERO
var _line_across := Vector3.RIGHT
var _pond_view: MeshInstance3D
var _sheet: MeshInstance3D
var _water: ShaderMaterial
var _foam: Node3D
var _beat_place := ""
var _lift := 0.0
var _loose := false


class Flying:
	var view: MultiMesh
	var slot := 0
	var at := Vector3.ZERO
	var turn := Basis.IDENTITY
	var velocity := Vector3.ZERO
	var spin := Vector3.ZERO
	var age := 0.0
	var in_bank := false
	# Which side of the ball's line the timber started on. It never comes back across.
	var line_side := 0.0


static func reset_for_tests() -> void:
	_foam_maker = Callable()
	_pond_mirror_hook = Callable()


static func rows_in(park: Dictionary) -> Array:
	return park.get("stoplog_rows", [])


static func set_foam_maker(maker: Callable) -> void:
	_foam_maker = maker


static func set_pond_mirror_hook(hook: Callable) -> void:
	_pond_mirror_hook = hook


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Stoplogs_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_id = String(row.id)
	_wrecks = row.wrecks
	bays = int(row.bays)
	_pieces = _ctx.destructibles
	_yaw = Basis(Vector3.UP, deg_to_rad(float(row.yaw_deg)))
	var at := Vector2(row.at[0], row.at[1])
	_foot = Vector3(at.x, _ctx.terrain.height(at.x, at.y), at.y)
	var pond: Array = row.pond
	flood = Flood.new(row.run, _along(row.run, at), Rect2(pond[0], pond[1], pond[2], pond[3]), float(row.level), float(row.level) - _foot.y + 0.4,
		Callable(_ctx.terrain, "height"))
	if row.has("carry"):
		var carry: Dictionary = row.carry
		flood.set_carry(Vector2(carry.from[0], carry.from[1]), Vector2(carry.lip[0], carry.lip[1]), float(carry.mps), float(carry.toss_mps))
	_build_frames(draw)
	for bay in bays:
		_pieces.add_piece({"id": bay_id(bay), "tier": 1, "at": _bay_foot(bay) + Vector3.UP * LOGS_HIGH * LOG_M * 0.5,
			"size": Vector3(OPEN_M, LOGS_HIGH * LOG_M, LOG_M), "yaw_deg": float(row.yaw_deg), "family": "timber",
			"scrap_reward": BAY_SCRAP, "visual": Node3D.new() if draw else null, "on_break": _on_bay_broken.bind(bay)})
	if draw:
		_build_logs()
		_build_plates()
		_build_water()
	_ctx.terrain.add_water(self)
	_beat_place = String(row.get("beat", ""))
	var beat = _ctx.get("deep_beat")
	if beat != null and _beat_place != "":
		beat.struck.connect(_on_beat)


func _exit_tree() -> void:
	if _ctx != null and is_instance_valid(_ctx.terrain):
		_ctx.terrain.remove_water(self)


static func _along(line: Array, at: Vector2) -> float:
	var flat := PackedVector2Array()
	for p in line:
		flat.append(Vector2(p[0], p[1]))
	return Flood.Route.new(flat).project(at).x


func bay_id(bay: int) -> String:
	return "%s_bay_%d" % [_id, bay + 1]


# The water here, or -INF. Terrain asks this, so the ball sprays, wakes and sounds as it does in any other water.
func water_surface(point: Vector3) -> float:
	return flood.surface(point)


func is_loose() -> bool:
	return _loose


func _on_beat(blow: int, beat: Dictionary) -> void:
	if beat.place != _beat_place or flood.phase != Flood.HELD:
		return
	for bay in bays:
		var foot := _bay_foot(bay)
		for side: float in [-0.5, 0.0, 0.5]:
			_ctx.events.world_fact.emit("timber_dust", foot + _yaw * Vector3(side * OPEN_M, 0.4 if blow == 2 else LOG_M * LOGS_HIGH * 0.6, LOG_M))
	if blow == 2:
		_set_loose(true)
		_ctx.deep_beat.let_go(_beat_place, _foot + Vector3.UP * LOGS_HIGH * LOG_M * 0.5)


func _set_loose(loose: bool) -> void:
	_loose = loose
	for bay in bays:
		_pieces.loosen(bay_id(bay), loose)


# The whole wall hangs a little up while it is loose, then sinks back.
func _step_lift(delta: float) -> void:
	if _loose and (flood.phase != Flood.HELD or not _ctx.deep_beat.is_loose()):
		_set_loose(false)
	var goal := LIFT_M if _loose else 0.0
	if _lift == goal or flood.phase != Flood.HELD:
		return
	_lift = move_toward(_lift, goal, LIFT_MPS * delta)
	for bay in bays:
		_pieces.move_piece(bay_id(bay), _bay_foot(bay) + Vector3.UP * (LOGS_HIGH * LOG_M * 0.5 + _lift))
	_hang_plates()
	var from := 0
	for kind in _wholes.size():
		var rows: int = LOGS[kind].until - from
		for bay in bays:
			for r in rows:
				_wholes[kind].multimesh.set_instance_transform(bay * rows + r, _log_rest(bay, from + r))
		from = LOGS[kind].until


func _bay_foot(bay: int) -> Vector3:
	return _foot + _yaw * Vector3((bay - (bays - 1) * 0.5) * BAY_M, 0.0, 0.0)


func _build_frames(draw: bool) -> void:
	var solids := StaticBody3D.new()
	solids.name = "Piers"
	add_child(solids)
	var concrete := PieceSurfaces.named("dam_concrete")
	for bay in bays:
		if draw:
			var view: Node3D = FRAME.instantiate()
			add_child(view)
			view.transform = Transform3D(_yaw * Basis.from_scale(Vector3(STRETCH, 1.0, 1.0)), _bay_foot(bay))
			PieceSurfaces.dress(view)
		var girder := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(BAY_M, FRAME_TALL_M - LOGS_HIGH * LOG_M, PIER_Z.y - PIER_Z.x)
		girder.shape = box
		solids.add_child(girder)
		girder.transform = Transform3D(_yaw, _bay_foot(bay) + _yaw * Vector3(0.0, (FRAME_TALL_M + LOGS_HIGH * LOG_M) * 0.5, (PIER_Z.x + PIER_Z.y) * 0.5))
	# The nose upstream turns a ball that meets a pier past it instead of stopping it.
	var half := (BAY_M - OPEN_M) * 0.5
	for i in bays + 1:
		var foot := _foot + _yaw * Vector3((i - bays * 0.5) * BAY_M, 0.0, 0.0)
		var plan := PackedVector2Array([Vector2(-half, PIER_Z.y), Vector2(-half, PIER_Z.x), Vector2(0.0, PIER_Z.x - NOSE_M),
			Vector2(half, PIER_Z.x), Vector2(half, PIER_Z.y)])
		var points := PackedVector3Array()
		for p in plan:
			points.append(Vector3(p.x, -2.0, p.y))
			points.append(Vector3(p.x, FRAME_TALL_M, p.y))
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var pier := CollisionShape3D.new()
		pier.shape = hull
		solids.add_child(pier)
		pier.transform = Transform3D(_yaw, foot)
		if draw:
			var nose := MeshInstance3D.new()
			nose.mesh = _nose_mesh(half)
			nose.material_override = concrete
			add_child(nose)
			nose.transform = Transform3D(_yaw, foot)


# The pointed upstream end of a pier, capped with a slope and dark where the pond stood.
static func _nose_mesh(half: float) -> ArrayMesh:
	var tip := PIER_Z.x - NOSE_M
	var tall := FRAME_TALL_M - LOGS_HIGH * LOG_M * 0.25
	var plan := [Vector3(-half, 0.0, PIER_Z.x), Vector3(0.0, 0.0, tip), Vector3(half, 0.0, PIER_Z.x)]
	var rings := [[-2.0, NOSE_WET], [NOSE_TIDE_M, NOSE_WET], [NOSE_TIDE_M + 0.5, NOSE_DRY], [tall, NOSE_DRY]]
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	made.set_smooth_group(-1)
	var put := func(corner: int, ring: int) -> void:
		made.set_color(rings[ring][1])
		made.add_vertex(plan[corner] + Vector3.UP * float(rings[ring][0]))
	for ring in rings.size() - 1:
		for side in 2:
			for c in [[side, 0], [side + 1, 0], [side + 1, 1], [side, 0], [side + 1, 1], [side, 1]]:
				put.call(c[0], ring + c[1])
	for corner in 3:
		put.call(corner, rings.size() - 1)
	made.generate_normals()
	return made.commit()


func _log_rest(bay: int, i: int) -> Transform3D:
	return Transform3D(_yaw * Basis.from_scale(Vector3(STRETCH, 1.0, 1.0)), _bay_foot(bay) + Vector3.UP * (LOG_M * (i + 0.5) + _lift))


func _build_logs() -> void:
	var from := 0
	for kind in LOGS:
		var rows: int = kind.until - from
		var whole := _many(kind.whole, "Stoplog", rows * bays)
		var snapped: Array[MultiMeshInstance3D] = [_many(kind.snap, HALVES[0], rows * bays), _many(kind.snap, HALVES[1], rows * bays)]
		for bay in bays:
			for r in rows:
				whole.multimesh.set_instance_transform(bay * rows + r, _log_rest(bay, from + r))
		for half in snapped:
			for i in rows * bays:
				half.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), _foot))
			half.visible = false
		_wholes.append(whole)
		_halves.append_array(snapped)
		from = kind.until


func _build_plates() -> void:
	var look := ThrowLook.new()
	for bay in bays:
		# The wall stands in its own shade, and the cream has to stay cream from afar.
		var target := ThrowLook.Weld.new()
		var front := Vector3.FORWARD * (LOG_M * 0.5 + 0.1)
		target.rod(look.iron(), front + Vector3.BACK * 0.1, front, PLATE_R + 0.16, 40, PLATE_DARK)
		target.rod(look.cream_lit(), front, front + Vector3.FORWARD * 0.05, PLATE_R, 40)
		target.rod(look.iron(), front, front + Vector3.FORWARD * 0.12, PLATE_BALL_R, 32, PLATE_DARK)
		for stroke in PLATE_STROKES:
			target.box(look.iron(), Vector3(stroke[1].x, stroke[1].y, 0.1), front + Vector3(stroke[0].x, stroke[0].y, -0.06),
				Basis(Vector3.BACK, stroke[2]), PLATE_DARK)
		var plate := Node3D.new()
		plate.name = "HitHere%d" % bay
		add_child(plate)
		target.mount(plate, "Target")
		_plates.append(plate)
	_hang_plates()


func _hang_plates() -> void:
	for bay in _plates.size():
		var aside := -PLATE_ASIDE if bay >= (bays - 1) * 0.5 else PLATE_ASIDE
		_plates[bay].transform = Transform3D(_yaw, _bay_foot(bay) + _yaw * Vector3.RIGHT * aside + Vector3.UP * (PLATE_Y + _lift))


func _many(scene: PackedScene, part: String, count: int) -> MultiMeshInstance3D:
	var model := scene.instantiate()
	var source := model.find_child(part, true, false) as MeshInstance3D
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = PieceSurfaces.dressed(source.mesh)
	many.instance_count = count
	many.set_meta("offset", source.position)
	model.free()
	var view := MultiMeshInstance3D.new()
	view.name = part
	view.multimesh = many
	# The flood takes the halves far from the wall, and the engine measures the box only once.
	view.custom_aabb = AABB(_foot - Vector3(150.0, 150.0, 150.0), Vector3(300.0, 200.0, 500.0))
	add_child(view)
	return view


func pond_mirror_spec() -> Dictionary:
	if _pond_view == null:
		return {}
	var mats: Array[ShaderMaterial] = []
	if _pond_view.material_override is ShaderMaterial:
		mats.append(_pond_view.material_override as ShaderMaterial)
	return {
		"id": "stoplog_pond_" + _id,
		"plane_y": _pond_view.global_position.y if _pond_view.is_inside_tree() else flood.pond_level,
		"box": flood.pond,
		"materials": mats,
		"mirror_layer_bit": 0,
		"exclude_nodes": [_pond_view],
		"surface_node": _pond_view,
	}


func _build_water() -> void:
	_pond_view = MeshInstance3D.new()
	_pond_view.name = "Pond"
	var plane := PlaneMesh.new()
	plane.size = flood.pond.size
	_pond_view.mesh = plane
	var still := ShaderMaterial.new()
	still.shader = POND
	_pond_view.material_override = still
	_pond_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pond_view)
	var middle := flood.pond.get_center()
	_pond_view.position = Vector3(middle.x, flood.pond_level, middle.y)
	if _pond_mirror_hook.is_valid():
		_pond_mirror_hook.call(self, pond_mirror_spec())
	_water = ShaderMaterial.new()
	_water.shader = WATER
	_water.set_shader_parameter("run_m", flood.run.total)
	_sheet = MeshInstance3D.new()
	_sheet.name = "Flood"
	_sheet.mesh = sheet_mesh(flood)
	_sheet.material_override = _water
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.visible = false
	add_child(_sheet)


# The flood's surface at no depth: the level a section fills from, or the ground where that lies lower.
static func sheet_mesh(of: Flood) -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wide := Flood.COLUMNS + 1
	for i in of.sections():
		for k in wide:
			var u := k * 2.0 / Flood.COLUMNS - 1.0
			var p := of.spot(of.section_m(i), u)
			made.set_uv(Vector2(of.section_m(i), u))
			made.set_normal(Vector3.UP)
			made.add_vertex(Vector3(p.x, of.level_at(of.section_m(i), of.bases[i], of.floors[i * wide + k]), p.y))
	for i in of.sections() - 1:
		for k in Flood.COLUMNS:
			var a := i * wide + k
			for corner in [a, a + 1, a + wide, a + 1, a + wide + 1, a + wide]:
				made.add_index(corner)
	return made.commit()


func _on_bay_broken(_id: String, _at: Vector3, bay: int) -> void:
	if flood.phase == Flood.HELD:
		var way: Vector3 = _ctx.player.state.velocity * Vector3(1.0, 0.0, 1.0)
		_line_at = _ctx.player.ball_position()
		_line_across = (way.normalized() if way.length() > 1.0 else _yaw * Vector3.BACK).cross(Vector3.UP)
	_let_go(bay)
	if flood.phase != Flood.HELD:
		return
	flood.release()
	_ctx.events.world_fact.emit("timbers_gone", _bay_foot(bay) + Vector3.UP * 2.0)
	for other in bays:
		if other != bay:
			_due.append({"in": NEXT_BAY_S * absi(other - bay), "id": bay_id(other)})
	for home in _wrecks:
		_due.append({"in": WRECK_S, "id": "camp_" + String(home)})
	if _sheet != null:
		_sheet.visible = true
		_foam = _foam_maker.call() if _foam_maker.is_valid() else null
	if _foam != null:
		add_child(_foam)
		_foam.fit(Vector2(flood.half_at(flood.front) * 0.8, 5.0))


# The logs of one bay snap in the middle, all at once, and part to both sides of the line the ball takes.
func _let_go(bay: int) -> void:
	if _wholes.is_empty():
		return
	_plates[bay].hide()
	var speed: float = (_ctx.player.state.velocity * Vector3(1.0, 0.0, 1.0)).length()
	var pace := clampf(speed, 14.0, 34.0)
	var ahead := Vector3.UP.cross(_line_across)
	var from := 0
	for kind in LOGS.size():
		var rows: int = LOGS[kind].until - from
		for r in rows:
			var slot := bay * rows + r
			var i := from + r
			_wholes[kind].multimesh.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ZERO), _foot))
			for h in 2:
				var view := _halves[kind * 2 + h]
				view.visible = true
				var piece := Flying.new()
				piece.view = view.multimesh
				piece.slot = slot
				var rest := _log_rest(bay, i)
				piece.turn = rest.basis
				piece.at = rest * (view.multimesh.get_meta("offset") as Vector3)
				var luck := _luck(bay * 100 + i * 10 + h)
				piece.line_side = signf((piece.at - _line_at).dot(_line_across))
				if piece.line_side == 0.0:
					piece.line_side = h * 2.0 - 1.0
				piece.velocity = _line_across * (piece.line_side * pace * lerpf(OUT_SHARE.x, OUT_SHARE.y, luck.x)) \
					+ ahead * (clampf(speed, 4.0, 34.0) * lerpf(AHEAD_SHARE.x, AHEAD_SHARE.y, luck.z)) \
					+ Vector3.UP * (UP_MPS - UP_LESS_PER_ROW * i + 2.0 * luck.y)
				var out := signf(piece.velocity.dot(_yaw.x))
				piece.spin = _yaw * Vector3(4.0 + 5.0 * luck.y, out * 3.0 * luck.x, out * 2.5 * luck.z)
				_start_in_bank(piece, 5.0 + 6.0 * luck.x)
				view.multimesh.set_instance_transform(slot, Transform3D(piece.turn, piece.at))
				_flying.append(piece)
		from = LOGS[kind].until


# A half that lay under the face of the bank is hidden by it, and is thrown inward instead of further in.
func _start_in_bank(piece: Flying, inward: float) -> void:
	if piece.at.y >= _ctx.terrain.height(piece.at.x, piece.at.z) + LOG_REST_M - LOG_STEP_M:
		return
	var side := signf((piece.at - _foot).dot(_yaw.x))
	var across := piece.velocity.dot(_yaw.x)
	piece.velocity -= _yaw.x * (across + side * inward)
	piece.in_bank = true


static func _luck(n: int) -> Vector3:
	return Vector3(fposmod(sin(n * 12.9898) * 43758.5453, 1.0), fposmod(sin(n * 78.233) * 12543.123, 1.0), fposmod(sin(n * 39.425) * 24634.634, 1.0))


func _physics_process(delta: float) -> void:
	for due in _due.duplicate():
		due["in"] -= delta
		if due["in"] <= 0.0:
			_due.erase(due)
			_break_by_flood(due.id)
	_step_lift(delta)
	if flood.phase != Flood.RUNNING:
		return
	var velocity: Vector3 = _ctx.player.state.velocity
	var ball: Vector3 = _ctx.player.ball_position()
	flood.step(delta, Vector3.INF if _ctx.calm else ball, velocity)
	if not _ctx.calm:
		_ctx.player.add_external_accel(EventDirector.never_brake(flood.push(ball, velocity, _ctx.tuning.f("cruise")), velocity))
	HazardHits.strike(get_tree(), flood.sweeps, _id, FLOOD_DAMAGE, FLOOD_TOSS, _struck,
		func(feet: Vector3) -> Vector3: return flood.drift(feet).normalized() + Vector3.UP * 0.5)
	_tick += 1
	if _tick % DRIFT_EVERY == 0 and _ctx.build != null and _ctx.build.scrap != null:
		_ctx.build.scrap.carry(flood.drift, Callable(_ctx.terrain, "height"), delta * DRIFT_EVERY)


func _break_by_flood(id: String) -> void:
	if not is_instance_valid(_pieces) or _pieces.state_of(id) != "intact":
		return
	var at: Vector3 = _pieces.bounds_of(id).get_center()
	_pieces.hit_piece(id, "flood", INF, at, _yaw * Vector3.BACK, _ctx.tuning.f("cruise"), false, "flood")


func _process(delta: float) -> void:
	if _sheet == null or flood.phase == Flood.HELD:
		return
	_step_logs(delta)
	_pond_view.position.y = flood.pond_level - flood.pond_drop()
	_pond_view.visible = flood.pond_drop() < flood.pond_deep
	_sheet.visible = flood.phase == Flood.RUNNING
	_water.set_shader_parameter("front_m", flood.front)
	if _foam == null:
		return
	if flood.front > flood.run.total - Flood.FADE_M * 0.5:
		_foam.queue_free()
		_foam = null
		return
	var middle := flood.run.at(flood.front - 3.0)
	var along := flood.run.tangent(flood.front)
	_foam.transform = Transform3D(Basis(Vector3.UP, atan2(along.x, along.y)),
		Vector3(middle.x, _ctx.terrain.height(middle.x, middle.y) + Flood.CREST_M, middle.y))


# A read-only snapshot of every half timber in fixed view/slot order, as it stands in the world.
# A half not in flight or resting on the floor has its origin at Vector3.INF.
func half_poses() -> Array[Transform3D]:
	var live := {}
	for piece: Flying in _flying:
		live[[piece.view, piece.slot]] = Transform3D(piece.turn, piece.at)
	var out: Array[Transform3D] = []
	for view: MultiMeshInstance3D in _halves:
		var many: MultiMesh = view.multimesh
		for slot in many.instance_count:
			out.append(live.get([many, slot], Transform3D(Basis.IDENTITY, Vector3.INF)))
	return out


# The box of each half timber's model, in the same order.
func half_boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	for view: MultiMeshInstance3D in _halves:
		for slot in view.multimesh.instance_count:
			out.append(view.multimesh.mesh.get_aabb())
	return out


# The origins of half_poses().
func half_places() -> PackedVector3Array:
	var out := PackedVector3Array()
	for pose in half_poses():
		out.append(pose.origin)
	return out


func _step_logs(delta: float) -> void:
	for piece: Flying in _flying.duplicate():
		piece.age += delta
		piece.velocity.y -= GRAVITY * delta
		_keep_line_free(piece)
		var was_y := piece.at.y
		piece.at += piece.velocity * delta
		var ground: float = _ctx.terrain.height(piece.at.x, piece.at.z)
		var floor_y := ground + LOG_REST_M
		if piece.age > LOG_LIFE_S:
			floor_y -= (piece.age - LOG_LIFE_S) * LOG_M / LOG_SINK_S * 1.5
		if piece.in_bank:
			_come_out(piece, floor_y)
		elif piece.at.y < floor_y:
			var uphill := _uphill(piece.at, ground)
			var rise := uphill.length()
			if rise > LOG_STEEP or (floor_y - was_y > LOG_STEP_M and rise > 0.05):
				_keep_off(piece, uphill, floor_y - piece.at.y)
			else:
				piece.at.y = floor_y
				var carried := flood.drift(piece.at)
				piece.velocity = piece.velocity.lerp(Vector3(carried.x, 0.0, carried.z), 1.0 - exp(-1.6 * delta))
				piece.velocity.y = 0.0
				piece.spin *= exp(-2.5 * delta)
		var rate := piece.spin.length()
		if rate > 0.05:
			piece.turn = Basis(piece.spin / rate, rate * delta) * piece.turn
		var gone := piece.age > LOG_LIFE_S + LOG_SINK_S
		piece.view.set_instance_transform(piece.slot, Transform3D(Basis.from_scale(Vector3.ZERO) if gone else piece.turn, piece.at))
		if gone:
			_flying.erase(piece)
	if _flying.is_empty():
		for view in _halves:
			view.visible = false


# A timber that lay in the bank flies out towards the middle. The ground does not touch it until it is out, and
# inside it never drops under the bed of the channel.
func _come_out(piece: Flying, floor_y: float) -> void:
	if floor_y - piece.at.y <= LOG_STEP_M:
		piece.in_bank = false
		return
	if piece.velocity.y >= 0.0:
		return
	var middle := piece.at - _yaw.x * (piece.at - _foot).dot(_yaw.x)
	var bed: float = _ctx.terrain.height(middle.x, middle.z) + LOG_REST_M
	if piece.at.y < bed:
		piece.at.y = bed
		piece.velocity.y = 0.0


# Short of the ball's line, a timber loses what carries it further across.
func _keep_line_free(piece: Flying) -> void:
	var off := (piece.at - _line_at).dot(_line_across) * piece.line_side
	var toward := -piece.velocity.dot(_line_across) * piece.line_side
	if off < LOG_CLEAR_M and toward > 0.0:
		piece.velocity += _line_across * (piece.line_side * toward)


# How much the ground rises per metre along x and along z, right here.
func _uphill(at: Vector3, ground: float) -> Vector2:
	return Vector2(
		_gentler(_ctx.terrain.height(at.x + SLOPE_SAMPLE_M, at.z) - ground, ground - _ctx.terrain.height(at.x - SLOPE_SAMPLE_M, at.z)),
		_gentler(_ctx.terrain.height(at.x, at.z + SLOPE_SAMPLE_M) - ground, ground - _ctx.terrain.height(at.x, at.z - SLOPE_SAMPLE_M))) / SLOPE_SAMPLE_M


# Of the rise ahead and the rise behind, the smaller, and none where they disagree: at the foot of
# a bank the floor is still level.
static func _gentler(ahead: float, behind: float) -> float:
	if ahead * behind <= 0.0:
		return 0.0
	return ahead if absf(ahead) < absf(behind) else behind


# A bank too steep or too high to lie on does not lift a timber: it is put out from the face, loses its speed
# into it and falls on. `under` is how far below the face it came.
func _keep_off(piece: Flying, uphill: Vector2, under: float) -> void:
	var away := -uphill.normalized()
	var out := away * (under / maxf(uphill.length(), 1.0))
	piece.at += Vector3(out.x, 0.0, out.y)
	var into := away.dot(Vector2(piece.velocity.x, piece.velocity.z))
	if into < 0.0:
		piece.velocity -= Vector3(away.x, 0.0, away.y) * into * (1.0 + LOG_BOUNCE)
