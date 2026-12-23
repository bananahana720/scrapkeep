# smoke: solo timeout=120s fixed-fps=90
extends SceneTree

# Who swings over the wave in the drum finds the trick "flood_ride". Whom the wave washes, or misses, does not.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const T := preload("res://tests/support/t.gd")
const TRICK := "flood_ride"
var t := T.new("flume_wave_trick_test")


# A wave that has already met the ball, in the way the case asks for.
class Wave extends Pressure:
	var met := Wash.CLEAR

	func step_strike(_dt: float, _phase: int, _ball: Vector3, _v: Vector3, _swinging: bool, _seen := true, _circling := false, _open := false) -> bool:
		return false

	func step_surge(_dt: float, _ball: Vector3, _v: Vector3) -> Wash:
		return met


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 3:
		await physics_frame
	game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	var driver = game.flow.warden.mount_driver
	var way := Vector3.BACK
	game.player.reset_to(driver.pressure.origin + Vector3(22.0, 1.05, 0.0), way * 12.0)
	game.camera.snap(way)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if driver.clock > 0.0:
			break
	t.check("(premise) the fight in the drum runs", driver.clock > 0.0)
	var found: Dictionary = game.combat.discovered
	var wave := Wave.new()
	wave.origin = driver.pressure.origin
	for met in [Pressure.Wash.CLEAR, Pressure.Wash.LOW, Pressure.Wash.HIGH]:
		wave.met = met
		driver.pressure = wave
		for i in 3:
			await physics_frame
		t.eq("%s finds the trick" % Pressure.Wash.keys()[met], found.has(TRICK), met == Pressure.Wash.HIGH)
	game.free()
	quit(t.verdict())
