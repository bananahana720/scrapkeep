extends SceneTree
# smoke: fixed-fps=60 timeout=120s
# The round red floor plate of the hoist's cage, on the real rig by itself, with a lens and a ball that are set down.
#   - it hangs between the lens and a ball under it, at every height and from every side: hardly seen, as one piece, and
#     its shadow stays
#   - neither between them nor near the lens, or with the ball far off: whole, in its own paint
#   - it lies low and closes the shaft: whole in every picture, also with the lens close over it
# How it goes from one to the other from picture to picture is asked in wheel_fade_test.
# PLANT --plant-never-thins -> [26.0 m up: thin before the ball], [8.6 m up: thin before the ball]
# PLANT --plant-stays-thin -> [26.0 m up: whole again beside the ball]
# PLANT --plant-other-paint -> [26.0 m up: it wears its own paint again]
# PLANT --plant-never-lies -> [it lies 0.0 m up: whole in every picture], [it lies 2.0 m up: whole in every picture]

const T := preload("res://tests/support/t.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const Glass := preload("res://src/presentation/pit_plate_glass.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const DECK := Vector3(40.0, 5.0, -30.0)
const BALL_R := 0.9
const THIN := 0.4
const SIDES := 8
# Longer than it takes to wait, to come back and to thin again.
const SETTLED := 40
# Up on its timbers, two of them gone, level with the skips, and on its way down.
const HANGS := [Hoist.HUNG, Hoist.HUNG - 2.0 * Hoist.SETTLE, Hoist.LEVEL, 4.0]
const LIES := [0.0, 1.0, 2.0]

var t := T.new("pit_plate_lens_test")
var cam := Camera3D.new()
var hoist := Hoist.new(2)
var rig := Rig.new()
var plate: MeshInstance3D
var own: Material


class Flat:
	func height(_x: float, _z: float) -> float:
		return DECK.y

	func map() -> Object:
		return self

	var ok := true
	var park := {"park_rows": [{"element": "bowl", "at": [DECK.x, DECK.z], "size": [70.0, 4.0]}]}

	func warden_spec() -> Dictionary:
		return {}


class Errors:
	extends Logger
	var told: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			told.append("%s:%d %s %s" % [file, line, code, rationale])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	var errors := Errors.new()
	OS.add_logger(errors)
	HoopFade.reset_for_tests()
	root.add_child(cam)
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.make_current()
	root.add_child(rig)
	rig.built.connect(func() -> void: Glass.lay(rig))
	rig.build(DECK, [0, 90], Flat.new(), hoist)
	plate = _find_plate()
	if t.check("the cage has its floor plate", plate != null):
		own = plate.get_active_material(0)
		await _lie()
		for up: float in HANGS:
			await _hang(up)
	rig.free()
	cam.free()
	await process_frame
	HoopFade.reset_for_tests()
	OS.remove_logger(errors)
	t.check("no error is printed", errors.told.is_empty(), "; ".join(PackedStringArray(errors.told.slice(0, 3))))
	quit(t.verdict())


func _hang(up: float) -> void:
	_raise(up)
	var id := "%.1f m up" % up
	var middle := DECK + Vector3.UP * up
	var most := 0.0
	var least := 1.0
	var far := 1.0
	var bare := []
	var unshaded := 0
	for k in SIDES:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / SIDES)
		# The ball stands at the timbers. The line to the lens goes through the plate's middle or near its edge.
		for through: float in [0.0, 2.4]:
			for above: float in [1.5, 6.0]:
				var ball := DECK + out * -2.6 + Vector3.UP * 1.05
				var at := middle + out * through
				var lens := at + (at - ball) * above / (at.y - ball.y)
				most = maxf(most, await _settle(lens, ball))
				unshaded += 0 if _throws_shadow() else 1
				# The lens stays high and the ball rolls out from under it, on the lens's side.
				least = minf(least, await _settle(middle + out * 16.0 + Vector3.UP * above, DECK + out * 14.0 + Vector3.UP))
				if T.plant_active("--plant-other-paint"):
					plate.material_override = own.duplicate()
				if not _wears_own():
					bare.append(k)
		far = minf(far, await _settle(middle + out * 12.0 + Vector3.UP * 4.0, DECK + out * 60.0 + Vector3.UP))
	t.check("%s: thin before the ball" % id, most <= THIN, "at most %.2f seen" % most)
	t.check("%s: thinned, it still throws its shadow" % id, unshaded == 0, "%d without" % unshaded)
	t.check("%s: whole again beside the ball" % id, least >= HoopFade.EXIT_FADE, "least %.3f" % least)
	t.check("%s: it wears its own paint again" % id, bare.is_empty(), "not from sides %s" % [bare])
	t.check("%s: whole with the ball far off" % id, far >= HoopFade.EXIT_FADE, "least %.3f" % far)


# The lens glides close over the plate and stops there, with the ball on it, beyond it and far off.
func _lie() -> void:
	for up: float in LIES:
		_raise(up)
		var middle := DECK + Vector3.UP * up
		var least := 1.0
		for k in SIDES:
			var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / SIDES)
			for ball: Vector3 in [middle + Vector3.UP * 0.9, DECK - out * 4.5 + Vector3.UP * 0.5, DECK - out * 60.0]:
				for step in SETTLED:
					_stand(middle + out * maxf(0.5, 12.0 - step * 0.5) + Vector3.UP * 0.6, ball)
					await process_frame
					least = minf(least, _seen())
		t.check("it lies %.1f m up: whole in every picture" % up, least >= HoopFade.EXIT_FADE and _wears_own(), "least %.3f" % least)


func _raise(up: float) -> void:
	hoist.height = up
	rig.pose()
	if T.plant_active("--plant-never-lies"):
		plate.get_node("PostFade").lies = Callable()


func _settle(lens: Vector3, ball: Vector3) -> float:
	_stand(lens, ball)
	for k in SETTLED:
		await process_frame
	if T.plant_active("--plant-stays-thin"):
		plate.get_node("PostFade").hold(HoopFade.OCC_MIN_ALPHA)
	if T.plant_active("--plant-never-thins"):
		plate.get_node("PostFade").hold(1.0)
	return _seen()


func _stand(lens: Vector3, ball: Vector3) -> void:
	HoopFade.set_ball(ball, BALL_R)
	cam.look_at_from_position(lens, ball, Vector3.UP if absf(lens.direction_to(ball).y) < 0.99 else Vector3.FORWARD)


# The flat round thing in the cage, by its shape: 0.4 m thick, as wide as the hatch.
func _find_plate() -> MeshInstance3D:
	for part in rig.cage.get_children():
		if part is MeshInstance3D and part.mesh != null:
			var size: Vector3 = part.mesh.get_aabb().size
			if size.y < 0.5 and size.x > Rig.HATCH and size.z > Rig.HATCH:
				return part
	return null


# As much as is drawn. What nothing thins is drawn whole.
func _seen() -> float:
	var asked = plate.get_instance_shader_parameter("hoop_alpha")
	var paint := plate.get_active_material(0) as BaseMaterial3D
	var drawn := paint.albedo_color.a if paint.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA else 1.0
	return maxf(asked, drawn) if asked != null and drawn < 1.0 else drawn


func _wears_own() -> bool:
	return plate.get_active_material(0) == own and rig.cage.find_children("*_DepthPre", "", true, false).is_empty() \
		and rig.cage.find_children("*_Shade", "", true, false).is_empty()


func _throws_shadow() -> bool:
	if plate.get_active_material(0) == own:
		return plate.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return rig.cage.find_children("*_Shade", "MeshInstance3D", true, false).any(func(shade: MeshInstance3D) -> bool:
		return shade.is_visible_in_tree() and shade.material_override == own and shade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
