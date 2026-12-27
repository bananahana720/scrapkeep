# smoke: solo timeout=240s
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Redline := preload("res://src/combat/redline.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const T := preload("res://tests/support/t.gd")

# The last two seconds before a shell at full heat goes off. The sign beside the ball names the key that empties it, and the
# key does so in time: as the brake on the ground, as the slam in the air. Left alone, the shell costs health.

const SPEED := 33.0

var t := T.new("too_hot_sign_test")
var game
var _source := Intent.Scripted.new()
var _own := 0


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = _source
	game.flow.press_start()
	game.flow.choose_class(1)
	game.ctx.events.player_hit.connect(func(_amount: float, source: String) -> void: _own += int(source == Redline.COOK_OFF_SOURCE))
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for way: String in ["alone", "ground", "air"]:
			await _burn(hz, way)
	game.free()
	quit(t.verdict())


func _shown() -> bool:
	return KeyGlyphs.VENT in game.hud.key_glyphs.shown_prompts()


# The ball is kept at speed until the sign stands; `way` says what the player does then.
func _burn(hz: int, way: String) -> void:
	var player = game.player
	var red = player.redline
	var say := "%d Hz, %s: " % [hz, way]
	_source.hold = {}
	red.set_mode(Redline.ON)
	_own = 0
	var at: Vector3 = game.ctx.terrain.drop_point(0.0, 540.0, player.tuning.RADIUS + 0.05)
	player.reset_to(at + Vector3.UP * (12.0 if way == "air" else 0.0))
	for i in 3:
		await physics_frame
	red.add_heat(Redline.MAX)
	var early := false
	var up := false
	for i in hz * 3:
		if red.fuse_left() > Redline.KETTLE_S:
			early = early or _shown()
		up = _shown()
		if up:
			break
		_keep(player, at, way)
		await physics_frame
	t.check(say + "the sign comes with the last seconds, not before", up and not early and red.kettle_live(), "%.2f s left" % red.fuse_left())
	t.check(say + "it names the key", "TOO HOT" in game.hud.key_glyphs.drawn_words(), str(game.hud.key_glyphs.drawn_words()))
	if way != "alone":
		_source.hold = {"brake_held": true}
	for i in floori(hz * 2.2):
		if way == "alone":
			_keep(player, at, way)
		await physics_frame
	_source.hold = {}
	t.eq(say + "the shell went off", _own, 1 if way == "alone" else 0)
	await _frames(hz / 4.0)
	t.eq(say + "and the sign is gone", _shown(), false)


func _keep(player, at: Vector3, way: String) -> void:
	if way == "air":
		player.reset_to(at + Vector3.UP * 12.0, Vector3.FORWARD * SPEED)
	elif player.ball_position().distance_to(at) > 12.0:
		player.reset_to(at, Vector3.FORWARD * SPEED)
	else:
		player.set_velocity_now(Vector3.FORWARD * SPEED)


func _frames(count: float) -> void:
	for i in ceili(count):
		await physics_frame
