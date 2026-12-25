# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# No dust devil near a Warden from his name to his end: it goes when he is announced, before the fight, with its lift, and
# comes back after his end. A ball it carries by then rides to the end first. One farther off stays, and so does rising air
# that is no dust devil.
# Plant, must turn this red: --plant-no-row (the dust devil is a recipe that has no row).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RisingAir := preload("res://src/world/rising_air.gd")
const T := preload("res://tests/support/t.gd")
const PIT := 3
const RATES := [60, 90, 120]
# From here he is announced (147 m) and his hoist does not wake yet (130 m).
const NAMED_M := 140.0

var t := T.new("air_stands_down_test")
var g
var named := [0]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: int in RATES:
		_ride(hz)
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	while g.flow == null:
		await physics_frame
	g.flow.force_warden = true
	g.player.source = Intent.Scripted.new()
	g.events.warden_sighted.connect(func(_stage: int): named[0] += 1)
	g.flow.press_start()
	g.flow.choose_class(0)
	g.run.set_max_hp(99999.0)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pit("%d Hz" % hz)
	g.free()
	await physics_frame
	quit(t.verdict())


func _seconds(s: float) -> void:
	for i in ceili(s * Engine.physics_ticks_per_second):
		await physics_frame


# At least one tick.
func _hold(spot: Vector3, s: float) -> void:
	for i in maxi(1, ceili(s * Engine.physics_ticks_per_second)):
		g.player.reset_to(spot)
		await physics_frame


func _ride(hz: int) -> void:
	var delta := 1.0 / hz
	var air := RisingAir.new()
	var held := true
	for i in 3 * hz:
		air.carry(delta)
		air.hush(true, delta)
		held = held and is_equal_approx(air.lift(), 1.0)
	t.check("%d Hz: a ball in the air rides on when he is announced" % hz, held)
	for i in 3 * hz:
		air.leave(delta)
		air.hush(true, delta)
		air.step_shown(delta)
	t.check("%d Hz: once it has left, the air and its lift are gone" % hz, air.shown == 0.0 and air.lift() == 0.0, "seen %.2f lift %.2f" % [air.shown, air.lift()])
	air.carry(delta)
	air.hush(true, delta)
	t.check("%d Hz: a ball that comes into it then is not carried" % hz, air.lift() == 0.0)


func _pit(what: String) -> void:
	g.ctx.calm = false
	named[0] = 0
	g.flow.enter_stage(PIT, Vector3.ZERO, false)
	await _seconds(0.1)
	g.world.rogue_plan = {}
	g.world.rogue = null
	g.ctx.calm = true
	await _seconds(2.0)
	var works = g.world.contraptions[PIT]
	var air: RisingAir = works.thermals[0].air
	var look: ShaderMaterial = works.thermals[0].looks[0]
	var warden: Node3D = g.flow.warden
	if not t.check("%s: (premise) the Pit has a Warden and rising air" % what, is_instance_valid(warden) and air != null):
		return
	t.check("%s: before he is seen the air stands" % what, air.shown == 1.0 and air.lift() == 1.0)
	if T.plant_active("--plant-no-row"):
		works.thermals[0].spec = works.thermals[0].spec.merged({"recipe": "geyser_vent"}, true)
	var at := Vector2(warden.global_position.x, warden.global_position.z - NAMED_M)
	var spot := Vector3(at.x, g.world.terrain.height(at.x, at.y) + 1.5, at.y)
	for i in 3 * Engine.physics_ticks_per_second:
		if named[0] > 0:
			break
		await _hold(spot, 0.0)
	t.check("%s: he is announced, and there is no fight yet" % what, named[0] == 1 and not g.flow.engaged(), str(named))
	await _hold(spot, 0.3)
	t.check("%s: it goes gently, not at once" % what, air.shown > 0.3 and air.shown < 1.0, "%.2f" % air.shown)
	await _hold(spot, 0.7)
	t.check("%s: before the fight it is gone, with its lift" % what, not g.flow.engaged() and air.shown == 0.0 and air.lift() == 0.0 and look.get_shader_parameter("shown") == 0.0, "%.2f" % air.shown)
	g.flow.begin_fight()
	await _seconds(1.0)
	t.check("%s: in the fight it stays gone" % what, g.flow.big_fight_on() and air.shown == 0.0 and air.lift() == 0.0, "%.2f" % air.shown)
	# What his fall runs in the game: the gate opens and the fight is over.
	g.flow.unseal()
	await _seconds(2.0)
	t.check("%s: after the Warden's end it is back" % what, not g.flow.big_fight_on() and air.shown == 1.0 and look.get_shader_parameter("shown") == 1.0, "%.2f" % air.shown)
	var column: Dictionary = works.thermals[0]
	_warden_beside(works, column.base + Vector3(250, 0, 0))
	t.check("%s: a Warden 250 m off leaves it alone" % what, air.shown == 1.0)
	var spec: Dictionary = column.spec
	column.spec = spec.merged({"recipe": "geyser_vent"}, true)
	_warden_beside(works, column.base)
	t.check("%s: steam that rises beside one stays" % what, air.shown == 1.0)
	column.spec = spec
	_warden_beside(works, column.base)
	t.check("%s: (control) the dust devil in its place goes" % what, air.shown < 1.0)


func _warden_beside(works, at: Vector3) -> void:
	works.clear_air_round(at)
	works.step(1.0 / Engine.physics_ticks_per_second, g.player.ball_position(), Vector3.ZERO, g.player.kit, false)
