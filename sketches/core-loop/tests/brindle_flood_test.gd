extends SceneTree

const Rider := preload("res://src/presentation/brindle_rider.gd")
const Arena := preload("res://src/boss/arena.gd")
const Flood := preload("res://src/boss/bank_flood.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# PLANT --plant-stale-landing -> [90 Hz 28 m/s roll keeps the whole bail-out in view]
# PLANT --plant-late-bow -> [the bow meets a rolling line across the bowl]
# PLANT --plant-full-bank -> [one leading third leaves the opposite bank dry]
# PLANT --plant-red-pour -> [the warning gives way to cooling iron and one dimmable light]
# PLANT --plant-trap -> [90 Hz 28 m/s steer clears the pour]
# PLANT --plant-glow-stays -> [the red in the cracks goes out once the pour burns nobody]
# PLANT --plant-slow-front -> [no point burns before the slag is drawn there]
var _t := T.new("brindle_flood_test")
var _bowl := Arena.new()
var _player := PlayerBall.new()
var _source := Intent.Scripted.new()
const MID := 50.5


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_bowl)
	var events := GameEvents.new()
	root.add_child(events)
	root.add_child(_player)
	_player.setup(Tuning.new(), events, _bowl.point_at(0, MID, 1.1))
	_player.source = _source
	await physics_frame
	_shape()
	for hz: int in [60, 90, 120]:
		for speed: float in [14.0, -28.0]:
			_hidden_burn(hz, speed)
		_ember(hz)
	var original := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: int in [14, 28]:
			_flight(hz, speed)
			for mode in ["steer", "brake", "jump"]:
				await _escape(hz, speed, mode)
	Engine.physics_ticks_per_second = original
	_player.free()
	events.free()
	_bowl.free()
	quit(_t.verdict())


func _pour(start: float, speed: float) -> Flood:
	var h := Flood.new()
	h.ground = _bowl.ground
	Works.heat_bank(h, _bowl, _bowl.point_at(start, MID), Arena.tangent(start) * speed)
	_bowl.add_child(h)
	return h


func _shape() -> void:
	var good := Works.BANK_GAP >= 3.0
	var meets := true
	for v: float in [-30.0, -14.0, 14.0, 30.0]:
		var origin := signf(v) * 3.08
		var h := _pour(origin, v)
		var ball := _bowl.point_at(origin, MID)
		var aim := Works.cut_off(_bowl, ball, Arena.tangent(origin) * v, Vector3.ZERO, Rules.CHARGE_WARN, 8.5, 8.0)
		if T.plant_active("--plant-late-bow"):
			aim = ball
		var arrival := Rules.CHARGE_WARN + (MID - 8.5) / Rules.CHARGE_SPEED
		meets = meets and aim.distance_to(_bowl.point_at(origin + v * arrival / MID, MID)) < 0.2
		if T.plant_active("--plant-full-bank"):
			h.a_to = h.a_from + TAU
		var lead := origin + 1.5 * v / MID
		good = good and is_equal_approx(h.a_to - h.a_from, signf(v) * TAU / 3.0)
		for offset in [0.01, 0.9, 2.07, 2.2, PI, 5.9]:
			var spot := _bowl.point_at(lead + signf(v) * offset, MID, 1.0)
			good = good and h.contains(spot) == (offset < TAU / 3.0)
		h.free()
	_t.check("the bow meets a rolling line across the bowl", meets)
	_t.check("one leading third leaves the opposite bank dry", good)
	var h := _pour(0.0, 14.0)
	var iron := h.get_node("MoltenIron") as MeshInstance3D
	var lamp := root.get_node("BrindlePour") as OmniLight3D
	var mat := iron.material_override as ShaderMaterial
	var shown: bool = h.painter().visible and not iron.visible
	h.step(h.warn_seconds + 0.5)
	h.light_near(_player.shown_position())
	var hot := lamp.light_energy
	if T.plant_active("--plant-red-pour"):
		h.painter().show()
	shown = shown and not h.painter().visible and iron.visible and not lamp.shadow_enabled and hot > 0.0 and lamp.visible
	FlashGuard.on = true
	h.step(0.1)
	shown = shown and lamp.light_energy < hot
	FlashGuard.reset_for_tests()
	# Half way through the setting of the crust, just before the last burn.
	h.step(h.live_seconds - 0.6 - Flood.CRUST_S - Flood.SET_S * 0.5)
	var closing := float(mat.get_shader_parameter("open_heat"))
	var inside := _bowl.point_at((h.a_from + h.a_to) * 0.5, MID, 1.0)
	var burns := h.contains(inside)
	h.step(0.31)
	_t.check("dimming iron stops burning before it disappears", burns and iron.visible and not h.contains(inside))
	h.step(0.70 + Flood.LIES_S)
	_t.check("the warning gives way to cooling iron and one dimmable light",
		shown and is_equal_approx(closing, 0.5) and not iron.visible and not h.painter().visible and not lamp.visible)
	h.free()


# Glow means hot, and hot means it burns. While the pour burns it glows. From the first safe moment nothing of it is
# molten, the red in its cracks only falls, and it is out while the iron still lies there. Then the iron goes piece by piece.
func _ember(hz: int) -> void:
	var h := _pour(0.0, 14.0)
	var iron := h.get_node("MoltenIron") as MeshInstance3D
	var mat := iron.material_override as ShaderMaterial
	var inside := _bowl.point_at((h.a_from + h.a_to) * 0.5, MID, 1.0)
	var number := func(key: String) -> float: return mat.get_shader_parameter(key)
	while not h.is_live() or not h.contains(inside):
		h.step(1.0 / hz)
	var burning_dark := 0
	while h.contains(inside):
		burning_dark += int(number.call("open_heat") <= 0.0 or number.call("ember") < 1.0 or number.call("crumbled") > 0.0)
		h.step(1.0 / hz)
	var safe := 0
	var molten := 0
	var rising := 0
	var red := 0
	var black := 0
	var before := 1.0
	var crumbled := 0.0
	while iron.visible:
		if T.plant_active("--plant-glow-stays"):
			mat.set_shader_parameter("ember", 1.0)
		var ember: float = number.call("ember")
		molten += int(number.call("open_heat") > 0.0)
		rising += int(safe > 0 and ember > 0.0 and ember >= before)
		red += int(ember > 0.0)
		black += int(ember <= 0.0 and iron.visible)
		before = ember
		crumbled = number.call("crumbled")
		safe += 1
		h.step(1.0 / hz)
	var note := "%d Hz: red for %.2f s after the last burn, then black for %.2f s" % [hz, float(red) / hz, float(black) / hz]
	_t.check("the pour glows as long as it burns", burning_dark == 0, "%d Hz: %d dark steps" % [hz, burning_dark])
	_t.check("the red in the cracks goes out once the pour burns nobody",
		molten == 0 and rising == 0 and float(red) / hz <= Flood.CRUST_S + 0.02 and float(black) / hz > 0.4, note)
	_t.check("the set iron crumbles away and does not vanish at once", crumbled > 0.9, "%d Hz: %.2f gone at the last step" % [hz, crumbled])
	h.free()


# Walk the whole bank through the whole flood. A point may only burn where the sheet is drawn at
# that moment: inside its mesh, and inside what the shader keeps of it by the numbers it was given,
# with every ragged jag and the front's wander taken at their worst.
func _hidden_burn(hz: int, speed: float) -> void:
	var h := _pour(0.0, speed)
	var iron := h.get_node("MoltenIron") as MeshInstance3D
	var mat := iron.material_override as ShaderMaterial
	var half := absf(h.a_to - h.a_from) * 0.5
	var mid := (h.a_from + h.a_to) * 0.5
	var bearings: Array[float] = []
	# Close pairs either side of each cut end, never on the line itself.
	for i in 24:
		for end in [mid - half, mid + half]:
			bearings.append(end + (i - 11.5) * 0.25 / MID)
	for i in 13:
		bearings.append(mid + lerpf(-half, half, (i + 0.43) / 13.0))
	var points := PackedVector3Array()
	var r := Arena.FLOOR_R - 3.0
	while r <= Arena.BANK_R:
		for bearing in bearings:
			points.append(_bowl.point_at(bearing, r, 1.0))
		r += 0.3
	var drawn_mesh := PackedByteArray()
	var dt := 1.0 / hz
	while not h.is_live():
		h.step(dt)
	var hidden := 0
	var burning := 0
	var worst := ""
	var tick := 0
	var parted := false
	while h.is_live():
		var elapsed := h.age - h.warn_seconds
		if speed < 0.0 and elapsed > 1.5 and not parted:
			parted = true
			h.part(_bowl.point_at(mid, 48.0), Rules.OPEN_DRY_R)
		if drawn_mesh.is_empty():
			drawn_mesh = _inside_mesh(iron, points)
		if T.plant_active("--plant-slow-front"):
			mat.set_shader_parameter("front_mps", 12.0)
		# Every tick while the front runs down the bank, every seventh after.
		if elapsed < 1.0 or tick % 7 == 0:
			for i in points.size():
				if not h.contains(points[i]):
					continue
				burning += 1
				if drawn_mesh[i] == 1 and iron.visible and _kept(mat, points[i] - h.centre):
					continue
				hidden += 1
				if worst.is_empty():
					worst = "first at r %.2f bearing %.3f, %.3f s into the burn (in mesh %d)" % [_bowl.radius_of(points[i]),
						_bowl.angle_of(points[i]) - mid, elapsed, drawn_mesh[i]]
		tick += 1
		h.step(dt)
	_t.check("no point burns before the slag is drawn there", hidden == 0,
		"%d Hz %d m/s: %d of %d burning samples unseen %s" % [hz, speed, hidden, burning, worst])
	_t.check("the drawn bank does burn", burning > points.size() * 4, "%d burning samples" % burning)
	h.free()


func _inside_mesh(iron: MeshInstance3D, points: PackedVector3Array) -> PackedByteArray:
	var faces := iron.mesh.get_faces()
	var flat := PackedVector2Array()
	for v in faces:
		var at := iron.to_global(v)
		flat.append(Vector2(at.x, at.z))
	var inside := PackedByteArray()
	inside.resize(points.size())
	for i in points.size():
		var p := Vector2(points[i].x, points[i].z)
		for k in range(0, flat.size(), 3):
			if Geometry2D.point_is_inside_triangle(p, flat[k], flat[k + 1], flat[k + 2]):
				inside[i] = 1
				break
	return inside


# The shader's cuts, fed with what the material holds. A number it was not given promises nothing.
func _kept(mat: ShaderMaterial, offset: Vector3) -> bool:
	var numbers := {}
	for key: String in ["rim", "seconds", "jag_top", "front_mps", "front_jag"]:
		var value = mat.get_shader_parameter(key)
		if value == null or not mat.shader.code.contains(" %s;" % key):
			return false
		numbers[key] = value
	var drop: float = numbers.rim - Vector2(offset.x, offset.z).length()
	var dry = mat.get_shader_parameter("dry")
	if dry != null and dry.z > 0.0 and Vector2(offset.x, offset.z).distance_to(Vector2(dry.x, dry.y)) < dry.z:
		return false
	var jag: Vector2 = numbers.jag_top
	return drop >= jag.y and drop <= numbers.front_mps * numbers.seconds - numbers.front_jag


# Start at the radial and angular midpoint of an already-committed arc.
# Only input changes after reset. Let Jolt integrate the real sloped bank.
func _escape(hz: int, speed: int, mode: String) -> void:
	var h := _pour(-PI / 3.0 - speed * 1.5 / MID, speed)
	var trapped := hz == 90 and speed == 28 and mode == "steer" and T.plant_active("--plant-trap")
	if trapped:
		h.r_in = 0.0
		h.warn_seconds = 0.01
	var tick := 1.0 / hz
	var heat := HotFloor.new()
	var at := _bowl.point_at(0.0, MID, 1.16)
	_player.reset_to(at, Vector3.BACK * speed)
	_source.hold = {}
	var clear := false
	var burned := false
	var radius := 0.0
	var lift := 0.0
	for frame in ceili((h.warn_seconds + 1.1) * hz):
		if mode == "steer":
			var here := _player.shown_position()
			_source.hold = {"move": Vector2(-here.x, here.z).normalized()}
		elif mode == "brake":
			# Scrub speed, then let gravity roll the ball into the water.
			_source.hold = {"brake_held": frame < hz * 0.8}
		elif frame == int(2.22 * hz):
			_source.press = {"jump_pressed": true}
		await physics_frame
		h.step(tick)
		var p := _player.shown_position()
		if h.is_live() and radius == 0.0:
			clear = not h.contains(p)
			radius = _bowl.radius_of(p)
			lift = p.y - _bowl.ground(p)
		if heat.step(tick, h.is_live() and h.contains(p)):
			burned = true
	var escaped := lift > Rules.SLAG_REACH if mode == "jump" else radius < Arena.FLOOR_R
	_t.check("%d Hz %d m/s %s clears the pour" % [hz, speed, mode], clear and escaped and not burned,
		"at strike r %.2f, height %.2f, burned %s" % [radius, lift, burned])
	h.free()


# Keep looking along the bank, without tracking the scooter. Project the
# mounted rider's feet and cap with the boss arm and resting field of view.
func _flight(hz: int, speed: int) -> void:
	var camera := Camera3D.new()
	_bowl.add_child(camera)
	camera.fov = 65.0
	var missed := 0
	var seat := Vector3(-2.75, 3.78, 1.2)
	for side in [-1.0, 1.0]:
		var radius := Rules.SCOOTER_RING
		var at := _bowl.point_at(0, radius, 1.0)
		var forward: Vector3 = Arena.tangent(0) * side
		var from := at + Vector3(0, 4.2, 0) + forward * 10.0 - seat
		var angle := Works.landing(_bowl, at, forward * speed)
		if hz == 90 and speed == 28 and T.plant_active("--plant-stale-landing"):
			angle = side * 0.34
		var to := _bowl.point_at(angle, radius, 0.7)
		var facing := Basis.IDENTITY
		for frame in roundi(Rules.EJECT_FLIGHT * hz) + 1:
			var seconds := float(frame) / hz
			var bearing: float = side * speed * seconds / radius
			var ball := _bowl.point_at(bearing, radius, 1.0)
			camera.global_position = ball + Vector3.UP * 4.0 - Arena.tangent(bearing) * side * 12.0
			camera.look_at(ball + Vector3.UP * 1.7)
			var fraction := seconds / Rules.EJECT_FLIGHT
			var dir := -1.0 if angle_difference(angle, bearing) > 0.0 else 1.0
			facing = Works.scooter_facing(facing.get_euler().y, Arena.tangent(angle) * dir, 1.0 / hz)
			var feet := Works.flight(_bowl, from, to, fraction) + facing * seat
			for p in [feet, feet + Vector3.UP * (3.04 * Rider.SEATED_SCALE)]:
				if camera.is_position_behind(p) or not root.get_visible_rect().has_point(camera.unproject_position(p)):
					missed += 1
	_t.check("%d Hz %d m/s roll keeps the whole bail-out in view" % [hz, speed], missed == 0, "%d misses" % missed)
	camera.free()
