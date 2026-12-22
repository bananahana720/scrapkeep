extends Node3D

# A building the ball drives through at speed (park file `hall_rows`): a grey shell, one live wall chosen by name from
# the row's `live_walls`, a moving slide under the roof glass, a turbine on its shaft, a relief jet, and a boiler that throws the ball when it bursts. The
# breakable parts (`pieces`) stand with the park's other destructibles; the hall only listens for its boiler.

const LiveWall := preload("res://src/world/park/live_wall.gd")
const LiveSlide := preload("res://src/world/park/live_slide.gd")
const ReliefJet := preload("res://src/world/park/relief_jet.gd")
const View := preload("res://src/world/park/live_hall_view.gd")

const WALL_GRIP := 0.05
# A drawn moving face stands this far off its box, so the two do not flicker.
const FACE_PROUD_M := 0.03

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


# Whether a point of the park (x and z) is within `margin` of the building or of the lane its wall runs beside.
static func covers(row: Dictionary, point: Vector2, margin := 0.0) -> bool:
	var shell := Rect2()
	for part: Dictionary in row.shell:
		var size := Vector2(part.size[0], part.size[2])
		var box := Rect2(Vector2(part.at[0], part.at[2]) - size * 0.5, size)
		shell = shell.merge(box) if shell.has_area() else box
	if shell.grow(margin).has_point(point):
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
	if not no_visuals:
		_view = View.new()
		add_child(_view)
		_view.build(row, _jet)
		_view.show_strips(slide.strips())
		_view.show_strips(_moving_faces(row.shell))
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


func on_piece_shattered(id: String) -> void:
	var boiler: Dictionary = _row.boiler
	if id != String(boiler.piece) or _burst:
		return
	_burst = true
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


# A shell part with `carry_mps` has upright faces that travel along its longer side (toward + when positive) and hold the
# ball by `carry_grip`, so a ball that leans on them is taken along.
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
		body.constant_linear_velocity = _along(size) * float(part.get("carry_mps", 0.0))
	add_child(body)
	body.position = _vec(part.at)


static func _along(size: Vector3) -> Vector3:
	return Vector3.RIGHT if size.x > size.z else Vector3.BACK


# The travelling faces of the shell, as strips for the view.
static func _moving_faces(shell: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for part: Dictionary in shell:
		if not part.has("carry_mps"):
			continue
		var size := _vec(part.size)
		var along := _along(size) * signf(float(part.carry_mps))
		var length := absf(size.dot(along))
		var across := Vector3(along.z, 0.0, along.x).abs()
		for side: float in [-1.0, 1.0]:
			var corner := _vec(part.at) - along * length * 0.5 - Vector3.UP * size.y * 0.5 \
				+ across * side * (size.dot(across) * 0.5 + FACE_PROUD_M)
			var uvs := PackedVector2Array([Vector2.ZERO, Vector2(length, 0.0), Vector2(length, size.y),
				Vector2.ZERO, Vector2(length, size.y), Vector2(0.0, size.y)])
			var faces := PackedVector3Array()
			for uv in uvs:
				faces.append(corner + along * uv.x + Vector3.UP * uv.y)
			out.append({"faces": faces, "uvs": uvs, "speed_mps": absf(float(part.carry_mps))})
	return out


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
