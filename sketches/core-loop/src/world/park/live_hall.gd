extends Node3D

# A building the ball drives through at speed (park file `hall_rows`): a grey shell, one live wall chosen by name from
# the row's `live_walls`, a moving slide under the roof glass, moving wedges in the corners that would hold a ball, a
# turbine on its shaft, a relief jet, and a boiler that throws the ball when it bursts. The breakable parts (`pieces`)
# stand with the park's other destructibles; the hall only listens for its boiler.

const LiveWall := preload("res://src/world/park/live_wall.gd")
const LiveSlide := preload("res://src/world/park/live_slide.gd")
const LiveGuide := preload("res://src/world/park/live_guide.gd")
const ReliefJet := preload("res://src/world/park/relief_jet.gd")
const View := preload("res://src/world/park/live_hall_view.gd")

const WALL_GRIP := 0.05
# How high a moving belt round the foot of a carrying box is drawn, and how far off its skin.
const BELT_M := 3.0
const BELT_PROUD_M := 0.05

signal burst(at: Vector3)

var _row := {}
var _wall: LiveWall
var _wall_id := ""
var _jet: ReliefJet
var _plate: AnimatableBody3D
var _plate_t := 0.0
var _burst := false
var _ball_mps := 0.0
var _view: View
var _wall_view: Array[Node3D] = []
var _boiler_view: Array[Node3D] = []


# Whether a point of the park (x and z) is within `margin` of the building, of the lane its wall runs beside or of the
# ground the row keeps open before its other ways in and out (`open_ground`: [x, z, width, depth]).
static func covers(row: Dictionary, point: Vector2, margin := 0.0) -> bool:
	var shell := Rect2()
	for part: Dictionary in row.shell:
		var size := Vector2(part.size[0], part.size[2])
		var box := Rect2(Vector2(part.at[0], part.at[2]) - size * 0.5, size)
		shell = shell.merge(box) if shell.has_area() else box
	if shell.grow(margin).has_point(point):
		return true
	for open: Array in row.open_ground:
		if Rect2(open[0], open[1], open[2], open[3]).grow(margin).has_point(point):
			return true
	return row.live_walls.any(func(wall: Dictionary) -> bool:
		return LiveWall.lanes(wall).any(func(lane: Rect2) -> bool: return lane.grow(margin).has_point(point)))


func build(row: Dictionary, no_visuals := false) -> void:
	_row = row
	name = "Hall_" + String(row.id)
	for part: Dictionary in row.shell:
		_solid(part)
	var turbine: Dictionary = row.turbine
	_drum(turbine, float(turbine.across_m), float(turbine.height_m), float(turbine.floor_m))
	_drum(turbine, float(turbine.shaft_m), float(turbine.shaft_height_m), float(turbine.floor_m))
	_jet = ReliefJet.new()
	add_child(_jet)
	_jet.build(row.jet)
	var slide := LiveSlide.new()
	add_child(slide)
	slide.build(row.live_slide)
	var strips := slide.strips().duplicate()
	for part: Dictionary in row.guides:
		var guide := LiveGuide.new()
		add_child(guide)
		guide.build(part)
		strips.append_array(guide.strips())
	if not no_visuals:
		_view = View.new()
		add_child(_view)
		_view.build(row, _jet)
		_view.show_strips(strips)
		for part: Dictionary in row.shell:
			_view.show_strips(_belts(part))
		for piece: Dictionary in row.pieces:
			if piece.id == row.boiler.piece:
				_boiler_view = _view.show_strips(_belts(piece))
	use_wall(String(row.live_wall))


func wall() -> LiveWall:
	return _wall


func wall_id() -> String:
	return _wall_id


func jet() -> ReliefJet:
	return _jet


func use_wall(id: String) -> void:
	var rows: Array = _row.live_walls.filter(func(row: Dictionary) -> bool: return row.id == id)
	if id == _wall_id or rows.is_empty():
		return
	_wall_id = id
	if _wall != null:
		remove_child(_wall)
		_wall.queue_free()
	_wall = LiveWall.new()
	add_child(_wall)
	_wall.build(rows[0])
	if _view != null:
		for belt in _wall_view:
			belt.queue_free()
		_wall_view = _view.show_strips(_wall.strips())


func step(delta: float, ball: Vector3, velocity: Vector3, run) -> void:
	_ball_mps = velocity.length()
	_jet.step(delta, ball, velocity, run)
	_step_plate(delta)
	if _view != null:
		_view.follow(ball)


func on_piece_shattered(id: String) -> void:
	var boiler: Dictionary = _row.boiler
	if id != String(boiler.piece) or _burst:
		return
	_burst = true
	for belt in _boiler_view:
		belt.queue_free()
	_boiler_view.clear()
	var plate: Dictionary = boiler.plate
	_plate = AnimatableBody3D.new()
	_plate.sync_to_physics = false
	_plate.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = _vec(plate.size)
	shape.shape = box
	_plate.add_child(shape)
	add_child(_plate)
	_plate.transform = Transform3D(_plate_basis(), _vec(plate.at))
	# A rammed boiler goes off once the ball is well inside it, however fast it came.
	_plate_t = -float(plate.fuse_m) / maxf(_ball_mps, float(plate.fuse_m))
	if _view != null:
		_view.show_plate(_plate, box.size)
	burst.emit(_vec(plate.at))


# The two sides of a box that travel along themselves, as strips for the view. A shell part or a piece says how fast in
# `carry` (x and z), and holds a ball that leans on it with `carry_grip`.
static func _belts(box: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not box.has("carry"):
		return out
	var carry := Vector3(float(box.carry[0]), 0.0, float(box.carry[1]))
	var size := _vec(box.size)
	var ahead := carry.normalized()
	var side := Vector3.UP.cross(ahead)
	var length := absf(size.dot(ahead))
	var foot := _vec(box.at) + Vector3.DOWN * size.y * 0.5 - ahead * length * 0.5
	var high := minf(size.y, BELT_M)
	var uvs := PackedVector2Array([Vector2.ZERO, Vector2(length, 0.0), Vector2(length, high),
		Vector2.ZERO, Vector2(length, high), Vector2(0.0, high)])
	for way: float in [-1.0, 1.0]:
		var skin := foot + side * way * (absf(size.dot(side)) * 0.5 + BELT_PROUD_M)
		var faces := PackedVector3Array()
		for uv in uvs:
			faces.append(skin + ahead * uv.x + Vector3.UP * uv.y)
		out.append({"faces": faces, "uvs": uvs, "speed_mps": carry.length()})
	return out


# The shell plate the boiler throws. Its flat face leads, so a ball it catches leaves the way the face points.
func _step_plate(delta: float) -> void:
	if not is_instance_valid(_plate):
		return
	var plate: Dictionary = _row.boiler.plate
	_plate_t += delta
	var flown := clampf(_plate_t, 0.0, float(plate.stroke_s))
	_plate.position = _vec(plate.at) + _plate_basis().y * float(plate.speed_mps) * flown
	if _plate_t > float(plate.stroke_s) + float(plate.rest_s):
		_plate.queue_free()


func _plate_basis() -> Basis:
	var plate: Dictionary = _row.boiler.plate
	return Basis.from_euler(Vector3(deg_to_rad(float(plate.pitch_deg)), 0.0, deg_to_rad(float(plate.roll_deg))))


func _solid(part: Dictionary) -> void:
	var size := _vec(part.size)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	# An upright face turns a ball along it and takes no speed by rubbing. A floor keeps its grip.
	if size.min_axis_index() != Vector3.AXIS_Y:
		body.physics_material_override = PhysicsMaterial.new()
		body.physics_material_override.friction = float(part.get("carry_grip", WALL_GRIP))
	if part.has("carry"):
		body.constant_linear_velocity = Vector3(float(part.carry[0]), 0.0, float(part.carry[1]))
	add_child(body)
	body.position = _vec(part.at)


func _drum(turbine: Dictionary, across: float, height: float, floor_m: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var drum := CylinderShape3D.new()
	drum.radius = across * 0.5
	drum.height = height
	shape.shape = drum
	body.add_child(shape)
	body.constant_angular_velocity = Vector3(0.0, -float(turbine.spin_rad_s), 0.0)
	add_child(body)
	body.position = Vector3(float(turbine.at[0]), floor_m + height * 0.5, float(turbine.at[1]))


static func _vec(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[1]), float(v[2]))
