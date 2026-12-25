# smoke: solo timeout=180s fixed-fps=90 (strikes the shut pump, flies through its wheel and into its mouths)
# PLANT --plant-bright-ram -> [ram from afar: answered dull]
# PLANT --plant-silent-wheel -> [through the wheel at 14 m/s, 0: one clang]
# PLANT --plant-braking-wheel -> [through the wheel at 14 m/s, 0: its speed stays]
# PLANT --plant-mark-stays -> [section 1, shut again: no mark on the mouth]
extends SceneTree

# What reaches the shut pump from afar costs it nothing, so it answers dull. No ball can ram the wheel: it has no body, and
# the ball flies on through it with a clang. The mark on a mouth stands only while a ball that flies into it tears the horn off. One moment is meant to be different: with the cap ready and the ball still on the line the mark says
# "let go now", and letting go is what opens the mouth.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Pump := preload("res://src/combat/warden_flume.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("flume_useless_ram_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var driver
var struck := 0
var dull := 0
var bright := 0
var clangs := 0
var _kind := "ram"


class BrightPosture extends Pump.PumpPosture:
	func _changes_nothing(_result: Dictionary) -> void:
		pass


class SilentPump extends View:
	func _clang(_w, _swing, _dt: float) -> void:
		pass


# The water stays away: this is about the ball and the pump.
class NoWater extends Pressure:
	func change(_next_surge) -> void:
		pass

	func step_strike(_dt: float, _phase: int, _ball: Vector3, _v: Vector3, _swinging: bool, _seen := true, _circling := false,
			_open := false) -> bool:
		return false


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
	game.ctx.events.enemy_struck.connect(_on_struck)
	game.ctx.events.strike_deflected.connect(_on_deflected)
	for speed: float in [14.0, 26.0]:
		await _enter(1)
		await _through_the_wheel(speed)
	await _enter(1)
	# Rockets, a lifting pulse and the like strike as a ram without a ball.
	for kind: String in ["ram", "shell", "slam"]:
		await _strike_from_afar(kind)
	for section: int in [1, 2, 3]:
		for moment: String in ["shut again", "on the line", "about to shut", "just open"]:
			await _enter(section)
			await _mark_on_the_mouth(section, moment)
	game.free()
	await physics_frame
	quit(t.verdict())


func _enter(section: int) -> void:
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = game.flow.warden
	driver = w.mount_driver
	var dry := NoWater.new()
	dry.origin = driver.pressure.origin
	driver.pressure = dry
	if T.plant_active("--plant-bright-ram"):
		var posture := BrightPosture.new()
		posture.chunks = w.posture_model().chunks
		w.replace_posture(posture)
	_park_ball()
	for i in hz:
		await _frames(1)
		if driver.clock > 0.0:
			break
	for lost in section - 1:
		w.posture_model().chunks -= 1
		await _frames(2)
	t.eq("section %d" % section, driver.swing.phase, section)


func _park_ball() -> void:
	game.player.reset_to(driver.pressure.origin + Vector3.RIGHT * 27.0 + Vector3.UP * 1.05)


# What the combat has judged about this blow, asked in the moment it is told of.
func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if enemy == w and kind == _kind:
		struck += 1
		bright += int(not enemy.hit_is_futile(game.ctx.spawner.pending_strike_result(enemy)))


func _on_deflected(enemy: Node3D, kind: String, _punch: float, _plating: float) -> void:
	if enemy == w and kind == _kind:
		dull += 1


func _through_the_wheel(speed: float) -> void:
	var case := "through the wheel at %.0f m/s" % speed
	_kind = "ram"
	struck = 0
	var view := SilentPump.new() if T.plant_active("--plant-silent-wheel") else View.new()
	w.add_child(view)
	view.build(w)
	driver.bind_pump(view)
	view.clanged.connect(_on_clang)
	for run in 3:
		_park_ball()
		await _frames(hz)
		clangs = 0
		var wheel: Vector3 = driver.grip_point()
		# Along the wheel's way round, clear of the skirt.
		var out: Vector3 = (wheel - driver.pressure.origin).slide(Vector3.UP).normalized()
		var way := out.cross(Vector3.UP)
		game.player.reset_to(wheel - way * 4.0 + Vector3.UP * 0.5, way * speed)
		var nearest := INF
		var before := speed
		var lost := 0.0
		for tick in roundi(hz * 8.0 / speed):
			var heard := clangs
			await _frames(1)
			nearest = minf(nearest, game.player.shown_position().distance_to(driver.grip_point()))
			var now: float = game.player.planar_velocity().length()
			if clangs > heard:
				lost = maxf(lost, absf(now - before))
			before = now
		t.check("%s, %d: the ball was in it" % [case, run], nearest < 1.0, "%.2f m" % nearest)
		t.eq("%s, %d: one clang" % [case, run], clangs, 1)
		t.check("%s, %d: its speed stays" % [case, run], lost <= 0.05, "%.3f m/s" % lost)
	t.eq(case + ": no blow", struck, 0)


func _on_clang(_at: Vector3) -> void:
	clangs += 1
	if T.plant_active("--plant-braking-wheel"):
		game.player.set_velocity_now(game.player.planar_velocity() * 0.9)


func _strike_from_afar(kind: String) -> void:
	var case := kind + " from afar"
	_kind = kind
	struck = 0
	dull = 0
	bright = 0
	var hp: float = w.hp
	for i in 3:
		game.ctx.spawner.strike(w, kind, 40.0)
		await _frames(hz / 3)
	print("RAM %s: %d blows, %d dull, %d bright" % [case, struck, dull, bright])
	t.check(case + ": it is a blow", struck > 0)
	t.check(case + ": answered dull", dull == struck and bright == 0, "%d blows, %d dull, %d bright" % [struck, dull, bright])
	t.eq(case + ": it costs nothing", w.hp, hp)
	t.eq(case + ": the wheel keeps the hook's mark", _marks(), ["latch"])


func _marks() -> Array:
	return driver.plate_targets(w).map(func(row: Dictionary) -> String: return row["what"])


# Into the mouth as soon as the mark stands and in the last moment. No mark once it has shut.
func _mark_on_the_mouth(section: int, moment: String) -> void:
	var case := "section %d, %s" % [section, moment]
	if moment == "on the line":
		driver.swing.hooked = true
		driver.swing.lift = 1.0
		t.eq(case + ", cap ready: the mark says let go", _marks(), ["core"])
		var beat: int = driver.swing.step(1.0 / hz, Vector2(24, 0), Vector2(0, 16), false, 9.0, true)
		t.eq(case + ", cap ready: letting go opens the mouth", beat, Pump.Swing.Beat.OPEN)
		return
	var left: int = w.chunks_left()
	w.posture_model().stagger_seconds = 3.0
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	await _frames(2)
	if moment != "just open":
		while w.stagger_left() > 3.0 / hz:
			await _frames(1)
	if moment == "shut again":
		await _frames(4)
		t.check(case + ": it is shut", not w.staggered())
		if T.plant_active("--plant-mark-stays"):
			driver.swing.hooked = true
			driver.swing.lift = 1.0
		t.check(case + ": no mark on the mouth", not _marks().has("core"))
		return
	t.eq(case + ": the mark is on the mouth", _marks(), ["core"])
	var into: Vector3 = driver.booms.facing(driver.booms.live)
	game.player.reset_to(driver.core_point() + into * 0.5, -into * 20.0)
	await _frames(1)
	# With its last horn the pump itself is gone.
	var now: int = w.chunks_left() if is_instance_valid(w) else 0
	t.eq(case + ": a ball in it tears the horn off", now, left - 1)
