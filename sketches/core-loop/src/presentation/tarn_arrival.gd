extends Node3D
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "unsafe_cast")

# How Tarn joins. A plate of the wreck comes down ahead of the ball while the win's gates wait, and somebody knocks under
# it, softly. The ball takes it along: it has no body, so the ball is not touched. Left alone, or once a gate is
# taken, it is lifted off from below, and the meeting is the same (freed_show.gd).

const Context := preload("res://src/core/context.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const FreedShow := preload("res://src/presentation/freed_show.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Palette := preload("res://src/core/palette.gd")
const Rider := preload("res://src/presentation/brindle_rider.gd")
const Shapes := preload("res://src/core/craft_prop_meshes.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const WHO := "tarn"
# As tall as a pilot who comes out of a cage.
const BODY_SCALE := 1.6
const PLATE := Vector3(3.8, 0.3, 3.0)
const PLATE_REST := 0.34
const REACH_M := PLATE.x * 0.5 + Tuning.RADIUS
const FLIGHT_S := 0.45
const FLIGHT_RISE := 4.0
# How far ahead of the ball it comes down: never on top of it, and always short of the gates.
const AHEAD := Vector2(11.0, 26.0)
const GATE_SHARE := 0.72
const LEAD_S := 1.4
const FLOOR_R := 42.0
# Knock, knock, knock, and a polite wait.
const KNOCKS := [0.1, 0.3, 0.5]
const KNOCK_EVERY := 1.5
const KNOCK_S := 0.17
const KNOCK_LIFT := 0.5
const KNOCK_TILT := 0.16
const PATIENCE_S := 9.0
# A win without gates waits for nobody.
const HURRY_S := 0.5
const THROW_G := 20.0

enum { WAITING, FALLING, KNOCKING, OUT }

var state := WAITING
var show_of: FreedShow

var _ctx: Context
var _arena: Node3D
var _plate: MeshInstance3D
var _body := Node3D.new()
var _animator: AnimationPlayer
var _still := false
var _from := Vector3.ZERO
var _spot := Vector3.ZERO
var _t := 0.0
var _gone_v := Vector3.ZERO
var _gone_turn := Vector3.RIGHT
var _gone_rest := false


# What the scene loads. Whoever plays it asks for these during the fight, so that nothing is read in the winning moment.
static func files() -> Array[String]:
	var out: Array[String] = [CraftBall.model_of(WHO)]
	out.append_array(CraftBall.art_paths(WHO))
	return out


# The figure and the plate, out of sight and outside the tree until the win.
func build(ctx: Context) -> void:
	name = "TarnArrival"
	_ctx = ctx
	_body.name = "Newcomer"
	_body.scale = Vector3.ONE * BODY_SCALE
	_body.hide()
	add_child(_body)
	var fitted: Dictionary = ctx.root.presentation.hero_assets.fit_pilot_into(_body, WHO, ClassDef.by_id(WHO).color)
	_animator = fitted.get("animator")
	_plate = MeshInstance3D.new()
	_plate.name = "Plate"
	_plate.mesh = _plate_mesh()
	var paint := Palette.solid(Color.WHITE, 0.0, false)
	paint.vertex_color_use_as_albedo = true
	_plate.material_override = LoosePaint.of(paint)
	_plate.hide()
	add_child(_plate)
	LoosePaint.wear(_plate)


# In the bowl, once the fight is won.
func begin(wreck_at: Vector3, still: bool) -> void:
	_arena = get_parent()
	# The one who comes out is moved in the world's own places.
	global_transform = Transform3D.IDENTITY
	top_level = true
	_from = wreck_at
	_still = still


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_t += delta
	var ball: Vector3 = _ctx.player.shown_position()
	match state:
		WAITING:
			if not get_tree().has_group("brindle_rout_focus") and (_gates_up() or _t > HURRY_S and not _ctx.flow.choice_open()):
				_send(ball)
		FALLING:
			_fall()
			if _t >= FLIGHT_S:
				_land()
		KNOCKING:
			_knock(delta)
			if _flat(ball - _spot).length() < REACH_M and ball.y - _spot.y < Tuning.RADIUS + 1.5:
				_come_out(_ctx.player.state.velocity, true)
			elif _t > PATIENCE_S or not _ctx.flow.choice_open() and _t > HURRY_S:
				_come_out(Vector3.ZERO, false)
		OUT:
			_fly(delta)
			if show_of != null:
				show_of.step(minf(delta, 0.1), ball, _ctx.player.state.velocity)
				if show_of.over():
					show_of.queue_free()
					show_of = null


func _gates_up() -> bool:
	return not _ctx.boss.choice_points().is_empty()


func _send(ball: Vector3) -> void:
	var velocity: Vector3 = _flat(_ctx.player.state.velocity)
	var heading := velocity.normalized() if velocity.length() > 1.0 else _flat(_ctx.heading()).normalized()
	var ahead := clampf(velocity.length() * LEAD_S, AHEAD.x, AHEAD.y)
	for gate: Vector3 in _ctx.boss.choice_points():
		ahead = minf(ahead, _flat(gate - ball).length() * GATE_SHARE)
	_spot = ball + heading * ahead
	var out := _flat(_spot - _arena.global_position)
	_spot = _arena.global_position + out.limit_length(FLOOR_R)
	_spot.y = _arena.ground(_spot)
	_plate.show()
	_t = 0.0
	state = FALLING
	if _still:
		_land()
	else:
		_fall()


func _fall() -> void:
	var f := clampf(_t / FLIGHT_S, 0.0, 1.0)
	var at := _from.lerp(_spot + Vector3.UP * PLATE_REST, f) + Vector3.UP * FLIGHT_RISE * 4.0 * f * (1.0 - f)
	_plate.global_transform = Transform3D(Basis(Vector3.UP, 0.5 * f) * Basis(Vector3.RIGHT, TAU * 2.0 * (1.0 - f)), at)


func _land() -> void:
	state = KNOCKING
	_t = 0.0
	_plate.global_transform = Transform3D(Basis(Vector3.UP, 0.5), _spot + Vector3.UP * PLATE_REST)
	FxLibrary.burst(_arena, "slam_dust", _spot)
	_sound("clank", 0.0, 0.7)


func _knock(delta: float) -> void:
	var lift := 0.0
	var turn := 0.0
	for i in KNOCKS.size():
		var since := fmod(_t, KNOCK_EVERY) - float(KNOCKS[i])
		if since >= 0.0 and since < delta:
			_sound("clank", -7.0, 1.25)
			FxLibrary.burst(_arena, "steam_puff", _spot + Vector3.UP * 0.3, 4, Color("8b7a68"))
		if since >= 0.0 and since < KNOCK_S and not _still:
			lift = sin(PI * since / KNOCK_S)
			turn = lift * (1.0 if i % 2 == 0 else -1.0)
	_plate.global_transform = Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, turn * KNOCK_TILT),
		_spot + Vector3.UP * (PLATE_REST + lift * KNOCK_LIFT))


func _come_out(velocity: Vector3, rammed: bool) -> void:
	state = OUT
	_t = 0.0
	FxLibrary.burst(_arena, "brass_spark", _spot + Vector3.UP * 0.5)
	if rammed:
		FxLibrary.burst(_arena, "slam_dust", _spot)
	_sound("destructible_steel", 0.0 if rammed else -6.0, 0.9)
	_body.show()
	_body.global_position = _spot + Vector3.UP * 0.4
	show_of = FreedShow.new()
	show_of.name = "Freed"
	add_child(show_of)
	show_of.setup(_body, _animator, WHO, _ctx.player.shown_position(), _ctx.player.state.velocity,
		func(x: float, z: float) -> float: return _arena.ground(Vector3(x, 0.0, z)), -_ctx.camera.yaw_basis().z)
	# Off the ball's line, on the side they do not take.
	var along := _flat(velocity)
	var aside := (along if rammed else _flat(_ctx.player.shown_position() - _spot)).normalized().cross(Vector3.UP) * -show_of.run.side
	_gone_v = along * 0.9 + aside * 9.0 + Vector3.UP * (9.0 if rammed else 7.0)
	_gone_turn = aside.cross(Vector3.DOWN).normalized() if aside.length() > 0.1 else Vector3.RIGHT


func _fly(delta: float) -> void:
	if _gone_rest:
		return
	_gone_v.y -= THROW_G * delta
	var at := _plate.global_position + _gone_v * delta
	var floor_y: float = _arena.ground(at) + PLATE.y * 0.5
	_plate.global_transform = Transform3D(Basis(_gone_turn, 7.0 * delta) * _plate.global_basis, at)
	if at.y <= floor_y and _gone_v.y < 0.0:
		_gone_rest = true
		at.y = floor_y
		_plate.global_transform = Transform3D(Basis(Vector3.UP, 1.1), at)
		FxLibrary.burst(_arena, "slam_dust", at)
		_sound("clank", -4.0, 0.8)


func _sound(sound: String, db: float, pitch: float) -> void:
	_ctx.root.presentation.audio.play_at("world_fact", _spot, db, pitch, "SFX", sound)


static func _plate_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := PLATE * 0.5
	for block: Array in [
		[Color("63838b"), Vector3.ZERO, PLATE],
		[Rider.COAT, Vector3.ZERO, Vector3(PLATE.x * 0.72, PLATE.y * 1.2, PLATE.z * 0.66)],
		[Rider.GOLD, Vector3(0.0, 0.0, half.z), Vector3(PLATE.x + 0.1, PLATE.y * 1.5, 0.2)],
		[Rider.GOLD, Vector3(0.0, 0.0, -half.z), Vector3(PLATE.x + 0.1, PLATE.y * 1.5, 0.2)],
		[Rider.INK, Vector3(half.x, 0.0, 0.0), Vector3(0.2, PLATE.y * 1.4, PLATE.z)],
		[Rider.INK, Vector3(-half.x, 0.0, 0.0), Vector3(0.2, PLATE.y * 1.4, PLATE.z)],
	]:
		surface.set_color((block[0] as Color).srgb_to_linear())
		Shapes.bevel_box(surface, block[1], block[2], 0.05)
	return surface.commit()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
