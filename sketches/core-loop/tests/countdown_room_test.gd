# smoke: fixed-fps=120
# PLANT --plant=early -> [open just before the hit]
# PLANT --plant=bat -> [batted back: the room closes]
# PLANT --plant=deep -> [two are no deeper than one]
# PLANT --plant=ends -> [open just before the hit]
extends SceneTree

# Rule: while something counts down to a landing (MixRows.COUNTDOWNS, `room_until_hit`) the band and the small effects
# stay back until the hit, and come forward when it has landed, was batted back or is gone. Several at once hold the
# same room as one. The ball's own hard blow does not step back into it.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const T := preload("res://tests/support/t.gd")

const SOUND := "leave_spot"
const SMALL := "hit_tick"
const RATES := [60, 90, 120]
const FLIGHT := 1.9
# The band's way back from FOCUS, and a little more.
const BACK_S := 0.8

var _t := T.new("countdown_room_test")
var _game
var _audio
var _ball := Vector3.ZERO
var _plant := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_audio = _game.presentation.audio
	_audio.bake_now()
	_audio.allow_spatial_without_live_output = true
	await _frames(3)
	_game.player.body().freeze = true
	_ball = _game.player.shown_position()
	var ticks := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _until_the_hit(hz)
		await _let_go(hz, "batted back", func(shell): shell.bat())
		await _let_go(hz, "taken away", func(shell): shell.free())
		await _two(hz)
	Engine.physics_ticks_per_second = ticks
	await _hard_blow()
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await _frame()


# The recording runs in real time and the game in fixed frames, so on a slow machine it would be over before the hit, and
# its room with it. Here it hardly moves on. The plant plays it far too fast, as a slow machine would.
func _frame() -> void:
	for slot in _audio.spatial_slots():
		if slot["sound"] == SOUND and is_instance_valid(slot["player"]):
			slot["player"].pitch_scale = 40.0 if _plant == "ends" else 0.05
	await physics_frame


func _clean(hz: int) -> void:
	for group in ["enemy", "enemy_shot", "telegraph", "threat"]:
		for node in get_nodes_in_group(group):
			if is_instance_valid(node):
				node.free()
	await _frames(int(BACK_S * hz))
	_audio.clear_sound_gap()


func _shell(side: Vector3, flight := FLIGHT) -> Node3D:
	var shell := Projectile.new()
	_game.add_child(shell)
	shell.setup(_game.player, _game.ctx.terrain, _game, func() -> bool: return true, _ball + side * 20.0 + Vector3.UP * 6.0, _ball + side * 8.0, flight, null)
	return shell


# How far each stands back: the band's level, the band's dip in the warnings' band (0 to 1), a small effect.
func _back() -> Array:
	var rest := MixRows.state_db(_audio.mix_state(), "Music")
	return [snappedf(float(_audio.mix_db["Music"]) - rest, 0.1), snappedf(_audio.music_dsp.warned, 0.1), _audio.room_offset_of(SMALL)]


func _open() -> Array:
	return [MixRows.FOCUS["Music"], 1.0, MixRows.MAKE_ROOM[SOUND]["db"]]


func _until_the_hit(hz: int) -> void:
	await _clean(hz)
	_t.eq("%d Hz: before the shell nothing stands back" % hz, _back(), [0.0, 0.0, 0.0])
	var shell := _shell(Vector3.RIGHT)
	var landed := [false]
	shell.exploded.connect(func(_at, _radius, _hit) -> void: landed[0] = true)
	await _frames(int((FLIGHT - 0.9) * hz))
	if _plant == "early":
		shell.ring.free()
	await _frames(int(0.8 * hz))
	_t.eq("%d Hz: the room is still open just before the hit" % hz, [landed[0], _back()], [false, _open()])
	await _frames(ceili(0.1 * hz) + 6)
	_t.eq("%d Hz: after the hit the small effects are back at once" % hz, [landed[0], _audio.room_offset_of(SMALL)], [true, 0.0])
	await _frames(int(BACK_S * hz))
	_t.eq("%d Hz: and the band soon after" % hz, _back(), [0.0, 0.0, 0.0])


func _let_go(hz: int, how: String, act: Callable) -> void:
	await _clean(hz)
	var shell := _shell(Vector3.RIGHT)
	await _frames(int(0.8 * hz))
	_t.eq("%d Hz, %s: it was open" % [hz, how], _back(), _open())
	if _plant != "bat":
		act.call(shell)
	await _frames(4)
	_t.near("%d Hz, %s: the room closes" % [hz, how], _audio.room_offset_of(SMALL), 0.0)
	await _frames(int(BACK_S * hz))
	_t.eq("%d Hz, %s: and stays closed" % [hz, how], _back(), [0.0, 0.0, 0.0])


func _two(hz: int) -> void:
	await _clean(hz)
	_shell(Vector3.RIGHT)
	await _frames(int(0.6 * hz))
	_shell(Vector3.LEFT)
	var most := [0.0, 0.0, 0.0]
	for i in int((FLIGHT - 0.7) * hz):
		await _frame()
		if _plant == "deep" and i == hz / 2:
			_audio.play_at("hit", _ball, 0.0, 1.0, "SFX", "hurt")
		var now := _back()
		most = [minf(most[0], now[0]), maxf(most[1], now[1]), minf(most[2], now[2])]
	_t.eq("%d Hz: two are no deeper than one" % hz, most, _open())
	await _frames(int(0.4 * hz))
	_t.eq("%d Hz: when the first has landed the second still holds the room" % hz, _back(), _open())
	await _frames(int((0.6 + BACK_S) * hz))
	_t.eq("%d Hz: after both it is closed" % hz, _back(), [0.0, 0.0, 0.0])


func _hard_blow() -> void:
	await _clean(RATES[-1])
	var enemy = _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(_ball.x + 6.0, _ball.z, 1.5))
	enemy.max_hp = 99999.0
	enemy.hp = 99999.0
	enemy.set_physics_process(false)
	_shell(Vector3.RIGHT)
	await _frames(int(0.8 * Engine.physics_ticks_per_second))
	_game.events.pressure_changed.emit(0.5)
	_t.check("the pressure makes it a fight", _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	_game.events.enemy_struck.emit(enemy, "ram", MixRows.HARD_BLOW_FORCE + 5.0)
	_t.eq("a hard blow in a fight stands in full while the small effects stand back",
		[_audio.by_hard_blow(), _audio.start_room_of("enemy_struck", "ball_blow"), _audio.start_room_of("enemy_struck", "womp"), _audio.room_offset_of(SMALL)],
		[true, 0.0, 0.0, MixRows.MAKE_ROOM[SOUND]["db"]])
	_t.check("and one that already sounds keeps its level", MixRows.MAKE_ROOM[SOUND].get("blow_keeps", false))
