extends Node3D

# How a machine that runs off (runner.gd) looks and sounds: its body, the part in its cream cradle, wheels that turn as fast
# as the ground passes, dust behind them, and a rattle that comes from where it is. The body rides on a spring: it leans
# out of a bend, hangs back when the machine pulls away and is thrown about by a ram. A row with `hung` swings on the
# bar of a wheeled frame instead. The part stands in the body and does whatever the body does.
# runner.gd moves it and calls step() after each move. Nothing here is solid.

const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Kit := preload("res://src/build/shape_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# As shares of a wheel's radius: how wide it is, its rim, the dark dish in that, and the hub.
const TYRE_W := 0.62
const RIM_R := 0.8
const DISH_R := 0.6
const HUB_R := 0.24
const SPOKES := 5
const TYRE := Color(0.13, 0.13, 0.14)
const PART_M := 4.2
# Its paint is clean and bright: the one new thing on a worn machine.
const PART_GLOW := 0.1
const PAINT_TILE_M := 2.0
# The part stands slanting across the machine, so it shows its broad side to whoever follows and much of it from beside.
const PART_YAW := deg_to_rad(35.0)
const RING_M := 2.4
const RING_THICK := 0.2
const RIM_M := 2.66
# The cradle is open at the top: closed, it was taken for a window with something painted on it.
const CRADLE_RAD := deg_to_rad(200.0)
const CRADLE_STEPS := 18
const RIM_THICK := 0.13
const RING_GLOW := 0.35
const IRON := Color(0.2, 0.21, 0.22)
# Beyond TRUE_M all of it is drawn larger, foot on the ground, so that it can be told from the far end of a straight.
const TRUE_M := 45.0
const FAR_SIZE := 2.2
# The spring: turns a second, how fast it calms, and how far one metre a second squared pushes it.
const SPRING := {"hz": 2.0, "calm": 0.22, "push": 0.012, "most": Vector2(0.2, 0.24)}
const SWING := {"hz": 0.45, "calm": 0.12, "push": -0.03, "most": Vector2(0.42, 0.13)}
const SPEED_EASE := 8.0
const RAM_THROW := Vector2(3.4, 2.2)
const AXLE_M := 1.9
const TILT_RATE := 12.0
const DUST_MPS := 3.0
const DUST_UP := 0.2
const SCRAPS := 12
# One knock for each length of ground, so the rattle is as fast as the wheels.
const KNOCK_M := 3.4
const KNOCKS := [1.25, 0.95, 1.45, 1.1]
const RAMMED := "runner_rammed"
const RATTLE := "runner_rattle"

var _ctx
var _row := {}
var _spring := {}
var _tilt := Node3D.new()
var _body := Node3D.new()
var _seat := Node3D.new()
var _piece: Node3D
var _wheels: Array[Node3D] = []
var _dust: GPUParticles3D
var _rolled := 0.0
var _speed := Vector2.ZERO
# Nose up and lean, in radians, and how fast they change.
var _lean := Vector2.ZERO
var _lean_rate := Vector2.ZERO


func setup(ctx_ref, row: Dictionary, part_id: String, draw: bool) -> void:
	name = "Look"
	_ctx = ctx_ref
	_row = row
	_spring = SWING if row.has("hung") else SPRING
	add_child(_tilt)
	_tilt.add_child(_body)
	_body.position.y = float(row.pivot)
	_body.add_child(_seat)
	_seat.position.y = float(row.seat) - _body.position.y
	_seat.rotation.y = PART_YAW
	if draw:
		_draw_body()
		if part_id != "":
			_draw_part(part_id)
		ClearViewProps.mark(self)
		_draw_dust()


# Where the middle of the part is.
func seat() -> Vector3:
	return _seat.global_position


# The part leaves its place for good and belongs to the caller. The empty cradle goes with it. Null when nothing is drawn.
func let_go() -> Node3D:
	var piece := _piece
	_piece = null
	_seat.visible = false
	if piece != null:
		_seat.remove_child(piece)
		piece.basis = _seat.global_basis
	return piece


# After each move: how far it came along its road and how fast that is over the ground.
func step(delta: float, moved: Vector3, ball: Vector3) -> void:
	scale = Vector3.ONE * clampf(ball.distance_to(global_position) / TRUE_M, 1.0, FAR_SIZE)
	var ground := Vector2(moved.x, moved.z)
	_spring_on(delta, ground / delta)
	_lie_on_ground(delta)
	var before := _rolled
	_rolled += ground.length()
	for wheel in _wheels:
		wheel.rotation.x = -_rolled / float(_row.wheel.r)
	if _dust != null:
		_dust.emitting = ground.length() / delta > DUST_MPS
	if floorf(before / KNOCK_M) != floorf(_rolled / KNOCK_M):
		var knock := int(_rolled / KNOCK_M) % KNOCKS.size()
		_sound(RATTLE, "clank", 0.0, KNOCKS[knock], 1)
		if knock % 2 == 0:
			_sound(RATTLE, "grown_rattle", 3.0, KNOCKS[knock] * 0.8, 1)


# A ram: it is thrown about, sheds scrap and rings.
func jolt(ball: Vector3) -> void:
	var from := global_basis.inverse() * (global_position - ball)
	var hit := Vector2(from.x, from.z).normalized()
	_lean_rate += Vector2(-hit.y if hit.y < 0.0 else hit.y, hit.x if absf(hit.x) > 0.3 else 0.3) * RAM_THROW
	_sound(RAMMED, "bench_clank", 4.0, 0.72, 2)
	_sound(RAMMED, "hit_thwack", 2.0, 0.8, 2)
	var shown = _ctx.root.get("presentation")
	if shown != null and shown.get("vfx") != null:
		var at := global_position.lerp(ball, 0.3) + Vector3.UP * 1.6
		shown.vfx.burst("debris", at, Palette.STEEL, SCRAPS)
		shown.vfx.burst("dust", global_position + Vector3.UP * DUST_UP, Palette.SANDSTONE, SCRAPS)


func _spring_on(delta: float, speed: Vector2) -> void:
	var eased := _speed.lerp(speed, 1.0 - exp(-SPEED_EASE * delta))
	var pull := (eased - _speed) / delta
	_speed = eased
	var ahead := Vector2(-global_basis.z.x, -global_basis.z.z).normalized()
	var aside := Vector2(-ahead.y, ahead.x)
	# Pulling away lifts the nose, and in a right-hand bend the top goes left. What hangs does the opposite.
	var rest: Vector2 = Vector2(pull.dot(ahead), pull.dot(aside)) * float(_spring.push)
	var most: Vector2 = _spring.most
	rest = rest.clamp(-most, most)
	var turns := TAU * float(_spring.hz)
	_lean_rate += ((rest - _lean) * turns * turns - _lean_rate * 2.0 * float(_spring.calm) * turns) * delta
	_lean = (_lean + _lean_rate * delta).clamp(-most * 1.4, most * 1.4)
	_body.rotation = Vector3(_lean.x, 0.0, _lean.y)


# Its wheels stand on the slope it drives on.
func _lie_on_ground(delta: float) -> void:
	var ahead := -global_basis.z.normalized() * AXLE_M
	var front: float = _ctx.terrain.height(global_position.x + ahead.x, global_position.z + ahead.z)
	var back: float = _ctx.terrain.height(global_position.x - ahead.x, global_position.z - ahead.z)
	var slope := clampf(atan2(front - back, AXLE_M * 2.0), -0.8, 0.8)
	_tilt.rotation.x = lerp_angle(_tilt.rotation.x, slope, 1.0 - exp(-TILT_RATE * delta))


func _sound(kind: String, sound: String, db: float, pitch: float, priority: int) -> void:
	var shown = _ctx.root.get("presentation")
	if shown != null and shown.get("audio") != null:
		shown.audio.play_at(kind, global_position + Vector3.UP, db, pitch, "SFX", sound, priority)


func _draw_body() -> void:
	var model := (load(String(_row.body)) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * float(_row.size)
	if not _row.has("hung"):
		model.position.y = -_body.position.y
	_finish(model)
	_body.add_child(model)
	var radius := float(_row.wheel.r)
	var made := _wheel(radius)
	var tread := made.mesh
	made.free()
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var wheel := MeshInstance3D.new()
			wheel.mesh = tread
			wheel.position = Vector3(x * float(_row.wheel.x), radius, z * float(_row.wheel.z))
			_tilt.add_child(wheel)
			_wheels.append(wheel)
	if _row.has("hung"):
		_draw_frame(Vector3(float(_row.wheel.x) - 0.3, float(_row.pivot), float(_row.wheel.z)), radius)


# A dark tyre with a bright rim, spokes and a hub on both faces, so that it is seen to turn.
static func _wheel(radius: float) -> MeshInstance3D:
	var piece := Node3D.new()
	var tyre := Palette.solid(TYRE, 0.0, false)
	var steel := Palette.solid(Palette.STEEL_QUIET, 0.0, false)
	Palette.apply_look_pbr(steel, "rusted-salvaged-plate")
	var half := radius * TYRE_W * 0.5
	Kit.rod(piece, Vector3.LEFT * half, Vector3.RIGHT * half, radius, radius, tyre)
	for face: float in [-1.0, 1.0]:
		var out := Vector3.RIGHT * face
		Kit.rod(piece, Vector3.ZERO, out * (half + radius * 0.05), radius * RIM_R, radius * RIM_R, steel)
		Kit.rod(piece, Vector3.ZERO, out * (half + radius * 0.07), radius * DISH_R, radius * DISH_R, tyre)
		Kit.rod(piece, Vector3.ZERO, out * (half + radius * 0.24), radius * HUB_R, radius * HUB_R * 0.8, steel, 10)
		for i in SPOKES:
			var turn := TAU * i / SPOKES
			Kit.rod(piece, out * (half + radius * 0.08), out * (half + radius * 0.08) + Vector3(0.0, cos(turn), sin(turn)) * radius * 0.7,
				radius * 0.09, radius * 0.07, steel, 6)
	return Kit.weld(piece)


# Two trestles on wheels and the bar between them.
func _draw_frame(half: Vector3, foot: float) -> void:
	var frame := Node3D.new()
	var iron := _iron()
	Kit.rod(frame, Vector3(-half.x - 0.2, half.y, 0.0), Vector3(half.x + 0.2, half.y, 0.0), 0.16, 0.16, iron, 10)
	for x: float in [-half.x, half.x]:
		Kit.rod(frame, Vector3(x, foot, -half.z - 0.3), Vector3(x, foot, half.z + 0.3), 0.17, 0.17, iron, 8)
		for z: float in [-half.z, half.z]:
			Kit.rod(frame, Vector3(x, foot, z), Vector3(x, half.y + 0.1, 0.0), 0.17, 0.14, iron, 8)
	for z: float in [-half.z, half.z]:
		Kit.rod(frame, Vector3(-half.x - 0.3, foot, z), Vector3(half.x + 0.3, foot, z), 0.13, 0.13, iron, 8)
	_tilt.add_child(Kit.weld(frame))


# The part as the racks show it, in a cradle of the cream that marks what a hook can take, tied down to the body.
func _draw_part(part_id: String) -> void:
	_piece = Node3D.new()
	var own := MeshInstance3D.new()
	own.mesh = _ctx.build.racks.hung_mesh(part_id)
	var room := own.mesh.get_aabb()
	own.scale = Vector3.ONE * PART_M / room.get_longest_axis_size()
	own.position = -room.get_center() * own.scale.x
	for i in own.mesh.get_surface_count():
		var paint := own.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
		# Its metal has a face of its own. Plain paint gets the plates and rivets of that metal, or it looks unfinished so near.
		if paint.metallic == 0.0:
			Palette.apply_look_pbr(paint, "riveted-gyro-metal", PAINT_TILE_M)
		paint.emission_enabled = true
		paint.emission = paint.albedo_color
		paint.emission_energy_multiplier = FlashGuard.emit(PART_GLOW)
		own.set_surface_override_material(i, paint)
	_piece.add_child(own)
	_seat.add_child(_piece)
	var hold := Node3D.new()
	var cream := Palette.solid(Palette.LEDGER_CREAM, RING_GLOW, false)
	_cradle(hold, RING_M, RING_THICK, cream)
	var iron := _iron()
	_cradle(hold, RIM_M, RIM_THICK, iron)
	for side: float in [-1.0, 1.0]:
		Kit.rod(hold, Vector3(side * RING_M * 0.8, -RING_M * 0.6, 0.0), Vector3(side * 0.7, -RING_M * 1.15, 0.0), 0.12, 0.12, iron, 8)
	_seat.add_child(Kit.weld(hold))


static func _cradle(piece: Node3D, radius: float, thick: float, mat: Material) -> void:
	Kit.cord(piece, func(share: float) -> Vector3:
		var turn := -PI * 0.5 + (share - 0.5) * CRADLE_RAD
		return Vector3(cos(turn), sin(turn), 0.0) * radius, CRADLE_STEPS, thick, mat)
	for side: float in [-0.5, 0.5]:
		var turn := -PI * 0.5 + side * CRADLE_RAD
		Kit.ball(piece, thick * 1.3, Vector3(cos(turn), sin(turn), 0.0) * radius, mat)


func _draw_dust() -> void:
	var shown = _ctx.root.get("presentation")
	if shown != null and shown.get("vfx") != null:
		_dust = shown.vfx.wheel_dust(_row.dust)
		_dust.position = Vector3(0.0, DUST_UP, float(_row.wheel.z))
		add_child(_dust)


static func _iron() -> StandardMaterial3D:
	var iron := Palette.solid(IRON, 0.0, false)
	Palette.apply_look_pbr(iron, "rusted-salvaged-plate")
	return iron


# The import leaves the colours painted on these models out. They come back, over worn plate.
static func _finish(model: Node3D) -> void:
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var paint := view.get_active_material(i).duplicate() as StandardMaterial3D
			paint.vertex_color_use_as_albedo = true
			paint.albedo_color = Color.WHITE
			Palette.apply_look_pbr(paint, "rusted-salvaged-plate")
			view.set_surface_override_material(i, paint)
