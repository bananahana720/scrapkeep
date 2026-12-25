extends SceneTree
# smoke: timeout=120s fixed-fps=90
# PLANT --plant-old-guard -> [a guard that waits says what it waits for]

# Where only a machine of the place opens a Warden's guard, blows bring it to the last half point and no further. The
# screen does not leave the player hammering at it: the ring on the Warden stands in parts, and the row says what to do.

const BossPosture := preload("res://src/combat/boss_posture.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 6
const WAIT_S := 8.0

var t := T.new("warden_guard_waits_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_latch()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null or _game.hud == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _seconds(0.5)
	var warden = _game.flow.warden
	_game.flow.open_warden_fight()
	await _seconds(0.5)
	t.check("no blow opens this guard", warden.opened_by_machine())
	t.eq("a fight that has just begun keeps the row empty", _words(), "")
	for blow in 20:
		warden.apply_posture_hit({"gain": 1000.0})
	t.check("half down it is a guard like any other", warden.posture() > 30.0 and not _game.hud.guard_waits(), "%.1f" % warden.posture())
	for blow in 60:
		warden.apply_posture_hit({"gain": 1000.0})
	var said := {}
	var ticks := roundi(WAIT_S * Engine.physics_ticks_per_second)
	for tick in ticks:
		if T.plant_active("--plant-old-guard"):
			warden.spec["strike_relay"] = false
		await physics_frame
		if tick % 45 == 0:
			warden.apply_posture_hit({"gain": 1000.0})
		if _words() != "":
			said[_words()] = said.get(_words(), 0.0) + 1.0 / Engine.physics_ticks_per_second
	t.check("blows leave it closed", not warden.staggered() and warden.posture() >= BossPosture.HOLD_CAP - 7.0, "%.1f" % warden.posture())
	t.check("a guard that waits says what it waits for", said.get(warden.guard_words, 0.0) >= 1.5 and said.size() == 1, str(said))
	t.check("and the ring on the Warden stands in parts", _game.hud.guard_waits())
	var parts: int = warden.chunks_left()
	warden.receive_strike()
	await _seconds(0.1)
	t.check("the machine's strike takes a piece and ends the waiting", warden.chunks_left() == parts - 1 and not _game.hud.guard_waits())
	_game.free()
	quit(t.verdict())


# A guard drains between two blows: what says "it waits" must not come and go with that.
func _latch() -> void:
	var waits := false
	var turns := 0
	for value: float in [60.0, 98.0, 99.5, 88.0, 99.5, 70.0, 99.5, 40.0, 80.0]:
		var next := BossPosture.at_cap(value, waits)
		turns += int(next != waits)
		waits = next
	t.eq("a guard that drains between blows waits once and lets go once", turns, 2)


func _words() -> String:
	return _game.hud.objective_reading().words


func _seconds(count: float) -> void:
	for i in roundi(count * Engine.physics_ticks_per_second):
		await physics_frame
