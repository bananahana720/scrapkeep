# smoke: fixed-fps=60
# guards: src/presentation/audio.gd _hit_is_said _on_struck
# guards: src/presentation/hit_light.gd takes
extends SceneTree

# Twenty hits land in one picture. Each takes exactly the health it takes alone, the ear and the eye get what one of a kind
# gives, and the strongest keeps all of its own, even when it lands last.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const GameAudio := preload("res://src/presentation/audio.gd")
const Juice := preload("res://src/presentation/juice.gd")
const T := preload("res://tests/support/t.gd")

const SHOTS := 29
const HEALTH := 100000.0

var _t := T.new("many_hits_test")
var _game: Game
var _pack: Array[Enemy] = []


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")
func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.presentation.audio.sound_ready = true
	# Nothing here lands on the beat, or one blow would sound more than another.
	_game.presentation.audio.beat_offset_hook = func() -> float: return 1.0
	await physics_frame
	var ball: Vector3 = _game.player.ball_position()
	for i in SHOTS + 1:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / (SHOTS + 1))
		var enemy: Enemy = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(ball.x + way.x * 9.0, ball.z + way.z * 9.0, 1.0))
		enemy.set_physics_process(false)
		enemy.plating = 0.0
		_pack.append(enemy)

	var shot := await _blows([["cannon", 0]])
	var ram := await _blows([["ram", SHOTS]])
	var shots: Array = range(SHOTS).map(func(i: int) -> Array: return ["cannon", i])
	var many := await _blows(shots)
	var both := await _blows(shots + [["ram", SHOTS]])
	_t.check("one shot is heard and takes health", not shot.heard.is_empty() and shot.lost[0] > 0.0, str([shot.heard, shot.lost[0]]))
	_t.check("a ram is heard and lights up stronger than a shot", not ram.heard.is_empty() and ram.light > shot.light, str([ram.heard, ram.light, shot.light]))
	_t.eq("each of many shots takes what one alone takes", many.lost.slice(0, SHOTS), range(SHOTS).map(func(_i: int) -> float: return shot.lost[0]))
	_t.eq("many shots sound like one", many.heard, shot.heard)
	_t.eq("and light up like one", many.light, shot.light)
	_t.eq("each shot takes the same with a ram among them", both.lost.slice(0, SHOTS), many.lost.slice(0, SHOTS))
	# The ball keeps rolling between two rounds, and its speed counts a little.
	_t.near("and the ram takes what it takes alone", both.lost[SHOTS], ram.lost[SHOTS], ram.lost[SHOTS] * 0.01)
	_t.check("so many machines are a horde", bool(_game.ctx.root.get_meta("horde_active", false)))
	_t.eq("a ram that lands after all the shots is heard whole", ram.heard.filter(func(cue: String) -> bool: return cue not in both.heard), [])
	_t.eq("its light is as strong as alone", both.light, ram.light)
	_t.eq("its kick is as strong as alone", snappedf(both.kick, 0.001), snappedf(ram.kick, 0.001))
	# The music makes room for a hard blow, the more the harder it is.
	await _blows([["ram", 0]])
	_t.eq("a soft ram leaves the music alone", _room(), 0.0)
	await _blows([["ram", 1, 160.0]])
	var room := _room()
	_t.check("a hard ram takes room in it", room < -1.0, str(room))
	await _blows([["ram", 0], ["ram", 1, 160.0]])
	_t.eq("a hard ram after a soft one takes as much", _room(), room)
	await _blows([["ram", 0, 50.0], ["ram", 1, 160.0]])
	_t.eq("and so does one after a weaker hard one", _room(), room)
	_pack[0].kind = "vault"
	var vault := await _blows([["cannon", 0], ["cannon", 0], ["cannon", 0]])
	_t.eq("every shot on a vault sounds its note", vault.heard, ["vault_rise", "vault_rise", "vault_rise"])
	quit(_t.verdict())


# `blows` are [kind, which machine, how hard]. They all land in one tick.
func _blows(blows: Array) -> Dictionary:
	# Long enough for a chain of the ball's hits to end.
	for i in 170:
		await physics_frame
	var audio: GameAudio = _game.presentation.audio
	var juice: Juice = _game.presentation.juice
	juice.flush()
	juice.reset_stops()
	_game.player.set_velocity_now(Vector3.ZERO)
	_game.presentation.vfx.hit_light.clear()
	audio.clear_sound_gap()
	audio.reset_cue_log()
	for enemy in _pack:
		enemy.max_hp = HEALTH
		enemy.hp = HEALTH
	var rest: Vector3 = _game.camera.kick_offset()
	for blow: Array in blows:
		_game.combat.strike(_pack[blow[1]], blow[0], blow[2] if blow.size() > 2 else 30.0)
	juice.flush()
	var heard: Array = audio.cue_log.filter(func(cue: Array) -> bool: return cue[2] == "now").map(func(cue: Array) -> String: return cue[1])
	return {"heard": heard, "light": _game.presentation.vfx.hit_light.rank(), "kick": (_game.camera.kick_offset() - rest).length(),
		"lost": _pack.map(func(enemy: Node3D) -> float: return snappedf(HEALTH - enemy.hp, 0.01))}


# How far the last blow has turned the music down, in dB.
func _room() -> float:
	var audio: GameAudio = _game.presentation.audio
	return snappedf(float(audio.music_dsp.snapshot()["kick_db"]), 0.01)
