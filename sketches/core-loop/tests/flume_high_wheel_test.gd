# smoke: solo timeout=180s fixed-fps=90 (watches the wheel of the last round come down)
# PLANT --plant-early-cream -> [never cream before the hook can take it]
# PLANT --plant-waits-for-water -> [without a wave the wheel is down soon after the flood]
extends SceneTree

# In the last round the wheel hangs out of reach for long. It is dark and swings slowly then. The moment a hook can take it,
# and not one tick before, it is cream and hangs still.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const WATCH := 18.0
# So long after the hook can take it the colour may still be missing, in ticks: the picture is posed before the rule.
const LATE := 2
const SETTLED := 0.5
var t := T.new("flume_high_wheel_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var driver


class WaitsForWater extends Swing:
	func step(dt: float, offset: Vector2, motion: Vector2, attached: bool, gap: float, released: bool, placed := true,
			rammed := false) -> Beat:
		_patience = 1.0
		return super(dt, offset, motion, attached, gap, released, placed, rammed)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = game.flow.warden
	driver = w.mount_driver
	if T.plant_active("--plant-waits-for-water"):
		driver.swing = WaitsForWater.new()
	var view := View.new()
	w.add_child(view)
	view.build(w)
	driver.bind_pump(view)
	_ride()
	for i in hz:
		await _frames(1)
		if driver.clock > 0.0:
			break
	for lost in 2:
		w.posture_model().chunks -= 1
		await _frames(2)
	t.eq("the last round", driver.swing.phase, 3)
	var ring := view.find_child("Handle", true, false) as MeshInstance3D
	var early := 0
	var late := 0
	var there := 0
	var dark := 0
	var longest := 0
	var downs := 0
	var was := false
	var up := 0
	var most_up := 0
	var apart := 0.0
	var still := 0.0
	for tick in roundi(hz * WATCH):
		if tick % hz == 0:
			_ride()
		await _frames(1)
		var usable: bool = w.harpoon_anchor and not w.has_meta(Augments.HANDLES)
		if T.plant_active("--plant-early-cream") and driver.swing.return_left < 0.4:
			ring.material_override = null
		up = up + 1 if driver.swing.return_left > 0.0 else 0
		most_up = maxi(most_up, up)
		var cream := ring.material_override == null
		early += int(cream and not usable)
		downs += int(usable and not was)
		was = usable
		there = there + 1 if usable else 0
		late = maxi(late, there if not cream else 0)
		dark = dark + 1 if not cream else 0
		longest = maxi(longest, dark)
		var off := ring.global_position.distance_to(driver.grip_point())
		if not usable:
			apart = maxf(apart, off)
		elif there > hz * SETTLED:
			still = maxf(still, off)
	print("WHEEL dark for up to %.1f s, came down %d times, swings %.2f m, hangs within %.2f m" % [float(longest) / hz, downs, apart, still])
	t.check("without a wave the wheel is down soon after the flood", most_up <= roundi((Pressure.RISE + Pressure.FLOOD + 0.9) * hz) + 2, "%.2f s" % (float(most_up) / hz))
	t.check("the wheel comes down at least once", downs > 0)
	t.eq("never cream before the hook can take it", early, 0)
	t.check("cream as soon as the hook can take it", late <= LATE, "%d ticks" % late)
	t.check("out of reach it swings on its chain", apart > still + 0.15, "%.2f m against %.2f m" % [apart, still])
	game.free()
	await physics_frame
	quit(t.verdict())


# Round the pump on the foot of the bank, where the wheel is there to be hooked once it is down.
func _ride() -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
	game.player.reset_to(driver.pressure.origin + out * 26.0 + Vector3.UP * 1.05, Vector3.UP.cross(out) * 16.0)
	game.camera.snap(Vector3.UP.cross(out))
