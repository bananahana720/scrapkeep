# smoke: solo timeout=300s
extends SceneTree

# What is only shown need not be worked out in every step, but nobody may see the difference.
# 1. The plants' paint knows at each picture where the ball is after the last step.
# 2. A sign that is turned every second step comes round as fast as one that is turned in every step.
# 3. The hint at a machine is there one step late at most.
# 4. The key of something that keeps working stays up without a gap, the ultimate's too.
# PLANT --plant-still -> [picture 0: the paint has the ball's last place], [picture 1: the paint has the ball's last place], [picture 2: the paint has the ball's last place], [picture 3: the paint has the ball's last place], [picture 4: the paint has the ball's last place], [picture 5: the paint has the ball's last place]: (1) nobody tells the paint
# PLANT --plant-slow -> [a sign comes round as fast]: (2) two steps count as one
# PLANT --plant-tired -> [60 Hz: the hint is up after two steps], [90 Hz: the hint is up after two steps], [120 Hz: the hint is up after two steps]: (3) the hints rest for three steps
# PLANT --plant-blink -> [90 Hz: the ultimate's key stays without a gap]: (4) the key goes on every second step

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flora := preload("res://src/world/flora.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const FAR_M := 60.0

var _t := T.new("shown_every_second_step_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _paint()
	_sign()
	await _hints()
	quit(_t.verdict())


func _paint() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var plants := Flora.perch(holder, {"sagebrush": [Transform3D.IDENTITY]})
	var paint: ShaderMaterial = plants.find_children("*", "MultiMeshInstance3D", true, false)[0].multimesh.mesh.surface_get_material(0)
	for i in 6:
		await physics_frame
		for step in 3:
			plants.roll_through(Vector3(i * 3 + step, 50.0, 0.0), 1.0, Vector3.ZERO)
		if T.plant_active("--plant-still"):
			plants.set_process(false)
		await process_frame
		await process_frame
		var told = paint.get_shader_parameter("ball")
		_t.check("picture %d: the paint has the ball's last place" % i, told == Vector4(i * 3 + 2, 50.0, 0.0, 1.0), str(told))
	holder.free()


func _sign() -> void:
	var each: Node3D = CrewSign.make("count", Color.WHITE, 2.0)
	var second: Node3D = CrewSign.make("count", Color.WHITE, 2.0)
	root.add_child(each)
	root.add_child(second)
	var ball := Vector3(20.0, 0.0, -14.0)
	var head: Node3D = each.find_child("Head", true, false)
	var other: Node3D = second.find_child("Head", true, false)
	var from: float = head.global_rotation.y
	for i in 30:
		each.turn_to(ball)
		if i % 2 == 1:
			second.turn_to(ball, 1 if T.plant_active("--plant-slow") else 2)
	var turned: float = head.global_rotation.y - from
	var off: float = absf(angle_difference(head.global_rotation.y, other.global_rotation.y))
	_t.check("the sign turns at all", absf(turned) > 0.5, "%.2f rad" % turned)
	_t.check("a sign comes round as fast", off < 0.001, "%.4f rad apart" % off)
	each.free()
	second.free()


func _hints() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	while not _game.flow.in_stage() or not _game.ctx.terrain.is_ready(1):
		await physics_frame
	for i in 60:
		await physics_frame
	var interact = _game.world.interact
	var before := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		var seen := 0
		var late := 0
		for device in interact.devices.duplicate():
			if not interact.live(device) or device.roll != null or device.spent:
				continue
			var at: Vector3 = device.reach_point()
			await _hold(at + Vector3.UP * FAR_M, 4)
			if device.hint_up():
				continue
			var tired: bool = T.plant_active("--plant-tired")
			interact.set_physics_process(not tired)
			await _hold(at + Vector3.UP * 1.5, 3)
			var soon: bool = device.hint_up()
			interact.set_physics_process(true)
			await _hold(at + Vector3.UP * 1.5, 12)
			# Some keep quiet for good, a cage with nobody in it.
			if not device.hint_up():
				continue
			seen += 1
			late += int(not soon)
		_t.check("%d Hz: the hint is up after two steps" % hz, seen >= 3 and late == 0, "%d of %d late" % [late, seen])
	await _stays()
	Engine.physics_ticks_per_second = before
	_game.free()


func _stays() -> void:
	var glyphs = _game.hud.key_glyphs
	_game.combat.ultimate.meter.refund(100.0)
	for hz: int in [90, 120]:
		Engine.physics_ticks_per_second = hz
		for i in hz * 3:
			if "ultimate" in glyphs.shown_verbs():
				break
			await physics_frame
		var there := ""
		for i in 40:
			await physics_frame
			if T.plant_active("--plant-blink") and i % 2 == 1:
				glyphs.hold("ultimate")
			there += str(int("ultimate" in glyphs.shown_verbs()))
		_t.check("%d Hz: the ultimate's key stays without a gap" % hz, there == "1".repeat(40), there)


# The third step is there because a wait ends before its own step runs.
func _hold(at: Vector3, steps: int) -> void:
	for i in steps:
		_game.player.reset_to(at)
		await physics_frame
