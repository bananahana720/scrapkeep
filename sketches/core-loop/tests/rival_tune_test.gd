extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Combat := preload("res://src/combat/combat.gd")
const Flow := preload("res://src/core/flow.gd")
const RadioDeck := preload("res://src/presentation/radio_deck.gd")
const Rival := preload("res://src/combat/rival.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")

# Gate Crane No. 14 is met twice and has no second phase: it leaves at half health the first time and fights to the end
# the second. Its music still turns to the harder half at the half of each fight, and to another tune the second time.
# The crane is the one the game makes. Only its health is set. A record found in the fight does not take its tune away.

const CRANE := "rogue_crane"
const OPENING := "anthem-gate-crane"
const HARDER := {1: "anthem-gate-crane-dancehall", 2: "anthem-gate-crane-heavy"}
# The share of its health at which each fight is over.
const ENDS_AT := {1: 0.5, 2: 0.0}
# A record that the player finds in the middle of the fight. It is put on at once anywhere else.
const FOUND := "take-heavyweight-drum-corps"
const HOLD_S := 3.0
const RATE := 44100
const HZ := 60

var _t := T.new("rival_tune_test")
var _audio: Audio


func _initialize() -> void:
	LeadIn.install()
	for id: String in [OPENING] + HARDER.values():
		LeadIn.stand_in(id, 0)
	_run.call_deferred()


func _run() -> void:
	for meeting: int in HARDER:
		await _fight(meeting)
	LeadIn.uninstall()
	quit(_t.verdict())


func _fight(meeting: int) -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	_audio = game.presentation.audio
	_audio.set_process(false)
	_audio.tune_available = func(id: String) -> bool: return TuneMoments.TUNES.has(id) and MusicRows.pack_on_disk(TuneMoments.manifest_of(id))
	await process_frame
	_audio.bake_now()
	game.ctx.calm = true
	Harness.start_run(game)
	var flow: Flow = game.flow
	var deck: RadioDeck = game.radio_deck
	flow.enter_stage(2, Vector3.ZERO, false)
	_hold(HOLD_S)
	var spawner: Combat = game.ctx.spawner
	var crane: Rival = spawner.spawn_enemy(CRANE, Vector3(0.0, 40.0, 0.0))
	crane.set_physics_process(false)
	crane.meet(meeting)
	var heard: Array[String] = []
	# A little before the half of this fight, a little after it, and near its end.
	for left: float in [1.0, 0.55, 0.45, 0.1]:
		crane.hp = crane.max_hp * lerpf(ENDS_AT[meeting], 1.0, left)
		await _look()
		if left == 0.45:
			var _new := deck.find(FOUND)
		_hold(HOLD_S)
		heard.append(String(_audio.music_state()["pack"]))
	var _same := _t.eq("meeting %d: the harder half begins at the half of this fight, with its own tune" % meeting,
		heard, [OPENING, OPENING, HARDER[meeting], HARDER[meeting]] as Array[String])
	game.queue_free()
	await process_frame


# The game's own frames, in which its sound looks at the fight.
func _look() -> void:
	_audio.set_process(true)
	for i in HZ:
		await process_frame
	_audio.set_process(false)


func _hold(seconds: float) -> void:
	@warning_ignore("integer_division")
	var frame := RATE / HZ
	var until := _audio.engine.clock + roundi(RATE * seconds)
	while _audio.engine.clock < until:
		_audio.advance_music(mini(frame, until - _audio.engine.clock))
