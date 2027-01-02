extends Node3D

# What a curse costs, and how it is lifted. A dark ball rolls exactly where the player rolled, LAG_S later. It hurts only
# who rolls into its front; it never catches anybody up from behind. Who lets the front pass and hits its back at speed
# breaks it, and one curse with it.

const DamageDoor := preload("res://src/combat/damage_door.gd")
const Palette := preload("res://src/core/palette.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")
const Tuning := preload("res://src/movement/tuning.gd")

signal coming(at: Vector3)
signal bit(at: Vector3)
signal broke(at: Vector3)

const SOURCE := "curse_ball"
const LAG_S := 4.0
# Its way is marked on the ground so long ahead of it, and it does nothing before the player could see that for so long.
const WARN_S := 1.4
const MARKS := 12
const STEP_S := 1.0 / 30.0
# After a bite, or once it broke, it is gone for so long.
const REST_S := 8.0
const DAMAGE := 12.0
# Its teeth reach so far, and its back is caught from further off: two balls that cross at 15 m/s leave a
# quarter of a second between its teeth and its being gone. At 25 m/s it is 0.16 s.
const REACH := Tuning.RADIUS * 2.0 + 0.3
const CATCH := Tuning.RADIUS * 2.0 + 1.6
# Slower than this it sleeps, and so does the ball: nobody who stands is hurt, and nobody breaks it from a stand.
const ROLLS := 6.0
# Who meets it this far round from straight ahead of it meets its front, as a cosine.
const FRONT := 0.5
# Nobody is bitten who does not roll at it so fast.
const MEETS_AT := 3.0
# How fast the two have to close for its back to break.
const BREAKS_AT := 9.0
const BURST_M := 9.0
const BURST_DAMAGE := 40.0
const BURST_TOSS := 12.0
const HEARD_M := 34.0
const HEARD_EVERY_S := 0.7

var deal: Callable
var burst: Callable
var _ctx: Object
var _way := PackedVector3Array()
var _into := 0.0
var _age := 0.0
var _rest := 0.0
var _heard := 0.0
var _body := Node3D.new()
var _marks := MultiMeshInstance3D.new()


func setup(ctx: Object) -> void:
	_ctx = ctx
	name = "CurseBall"
	top_level = true
	_build()
	_show(false)
	var player: PlayerBall = _ctx.get("player")
	var _wired := player.body().teleporting.connect(reset)


# A new park, or the ball was set down elsewhere: its line begins there.
func reset() -> void:
	_way.clear()
	_into = 0.0
	_age = 0.0
	_show(false)


func new_run() -> void:
	reset()
	_rest = 0.0


func live() -> bool:
	return _body.visible and _age >= WARN_S


func step(delta: float) -> void:
	var run: RunState = _ctx.get("run")
	var player: PlayerBall = _ctx.get("player")
	var ball := player.ball_position()
	if run == null or not run.cursed() or _ctx.get("calm") == true or SiltBoil.exempt(_ctx.get("flow"), ball):
		reset()
		return
	_rest = maxf(0.0, _rest - delta)
	if _rest > 0.0:
		return
	_record(ball, delta)
	if _way.size() < roundi(LAG_S / STEP_S):
		return
	_age += delta
	_show(true)
	var at := where(LAG_S)
	var way := (where(LAG_S - 0.1) - at) / 0.1
	_place(at, way)
	_tell(at, way, ball, delta)
	if live():
		_meet(at, way, ball, player.state.velocity)


# Where the ball was so many seconds ago.
func where(ago: float) -> Vector3:
	var from_end := (ago - _into) / STEP_S
	var i := clampf(_way.size() - 1 - from_end, 0.0, _way.size() - 1)
	var low := floori(i)
	return _way[low].lerp(_way[mini(low + 1, _way.size() - 1)], i - low)


# What happens as the two touch: "bite", "break" or nothing. `to_ball` points from it to the ball.
static func meeting(to_ball: Vector3, way: Vector3, ball_way: Vector3) -> String:
	if way.length() < ROLLS or ball_way.length() < ROLLS:
		return ""
	var aside := to_ball.normalized()
	var closes := -ball_way.dot(aside)
	var front := way.normalized().dot(aside)
	if to_ball.length() > (CATCH if front <= 0.0 else REACH):
		return ""
	if front > FRONT:
		return "bite" if closes >= MEETS_AT else ""
	# Whoever only grazes past its teeth, coming the other way, has not been behind it.
	if front > 0.0 and way.normalized().dot(ball_way.normalized()) < -FRONT:
		return ""
	return "break" if closes + way.dot(aside) >= BREAKS_AT else ""


func _record(ball: Vector3, delta: float) -> void:
	_into += delta
	while _into >= STEP_S:
		_into -= STEP_S
		var _full := _way.push_back(ball)
	while _way.size() > ceili(LAG_S / STEP_S) + 3:
		_way.remove_at(0)


func _meet(at: Vector3, way: Vector3, ball: Vector3, ball_way: Vector3) -> void:
	match meeting(ball - at, way, ball_way):
		"bite":
			# It is still there as the blow lands: a last one shows who dealt it.
			deal.call(DAMAGE, at)
			bit.emit(at)
			_go()
		"break":
			_go()
			var run: RunState = _ctx.get("run")
			if run.lift_curse():
				burst.call(at)
				broke.emit(at)


func _go() -> void:
	reset()
	_rest = REST_S


func _tell(at: Vector3, way: Vector3, ball: Vector3, delta: float) -> void:
	_heard -= delta
	if _heard <= 0.0 and way.length() >= ROLLS and at.distance_to(ball) < HEARD_M:
		_heard = HEARD_EVERY_S
		coming.emit(at)


func _show(on: bool) -> void:
	if on and not _body.visible:
		_body.reset_physics_interpolation.call_deferred()
	_body.visible = on
	_marks.visible = on


func _place(at: Vector3, way: Vector3) -> void:
	var grown := clampf(_age / WARN_S, 0.05, 1.0)
	_body.position = at
	if way.length() > 0.5:
		_body.basis = _along(way)
	_body.scale = Vector3.ONE * grown
	for i in MARKS:
		var ago := LAG_S - WARN_S * (i + 1.0) / MARKS
		var spot := where(ago)
		var on := where(ago - 0.1) - spot
		# It rolls there so slowly that it does nothing.
		var size := 0.0 if on.length() < ROLLS * 0.1 else grown * 1.3 * (1.0 - 0.4 * i / MARKS)
		var lies := Basis.IDENTITY.scaled(Vector3.ONE * 0.001) if size == 0.0 else _along(on).scaled_local(Vector3.ONE * size)
		_marks.multimesh.set_instance_transform(i, Transform3D(lies, spot + Vector3.DOWN * (Tuning.RADIUS - 0.12)))


static func _along(way: Vector3) -> Basis:
	return Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)


func _build() -> void:
	add_child(_body)
	var shell := SphereMesh.new()
	shell.radius = Tuning.RADIUS
	shell.height = Tuning.RADIUS * 2.0
	_part(shell, Palette.solid(Palette.CHARCOAL), Transform3D.IDENTITY)
	# danger: the front of the dark ball, which hurts who rolls into it.
	var hot := Palette.solid(Palette.HAZARD, 0.35, false)
	var tooth := CylinderMesh.new()
	tooth.top_radius = 0.0
	tooth.bottom_radius = 0.24
	tooth.height = 0.7
	tooth.radial_segments = 6
	for i in 6:
		var out := Vector3(0.0, 0.0, -1.0).rotated(Vector3.RIGHT, 0.55).rotated(Vector3.BACK, TAU * i / 6.0)
		_part(tooth, hot, Transform3D(Basis(Quaternion(Vector3.UP, out)), out * (Tuning.RADIUS + 0.2)))
	# Cream, the sign of "hit here": a plate and a ring round it on its back.
	var cream := Palette.solid(Palette.LEDGER_CREAM, 0.9, false)
	var plate := CylinderMesh.new()
	plate.top_radius = 0.4
	plate.bottom_radius = 0.5
	plate.height = 0.16
	var back := Basis(Vector3.RIGHT, PI * 0.5)
	_part(plate, cream, Transform3D(back, Vector3.BACK * Tuning.RADIUS))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.66
	ring.outer_radius = 0.84
	_part(ring, cream, Transform3D(back, Vector3.BACK * 0.74))
	var marks := MultiMesh.new()
	marks.transform_format = MultiMesh.TRANSFORM_3D
	marks.mesh = _chevron()
	marks.instance_count = MARKS
	_marks.multimesh = marks
	_marks.material_override = hot
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marks.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_marks.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	add_child(_marks)


func _part(mesh: Mesh, stuff: Material, lies: Transform3D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = stuff
	part.transform = lies
	_body.add_child(part)


# An arrow head that lies on the ground and points the way it comes.
static func _chevron() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for side: float in [-1.0, 1.0]:
		var tip := Vector3(0.0, 0.0, -0.7)
		var notch := Vector3(0.0, 0.0, -0.2)
		var wide := Vector3(side * 0.85, 0.0, 0.2)
		var end := Vector3(side * 0.85, 0.0, 0.7)
		var face := [tip, wide, notch, notch, wide, end]
		if side < 0.0:
			face.reverse()
		for at: Vector3 in face:
			tool.add_vertex(at)
	return tool.commit()
