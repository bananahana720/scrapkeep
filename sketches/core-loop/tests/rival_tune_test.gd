extends SceneTree

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Combat := preload("res://src/combat/combat.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Flow := preload("res://src/core/flow.gd")
const RadioDeck := preload("res://src/presentation/radio_deck.gd")
const Rival := preload("res://src/combat/rival.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")

# Gate Crane No. 14 is met twice and has no second phase: it leaves at half health the first time and fights to the end
# the second. After half the time of a meeting the harder half comes however little the crane is hurt. Its music still turns to the harder half at the half of each fight, and to another tune the second time.
# The crane is the one the game makes. Only its health is set. A record found in the fight does not take its tune away.

const CRANE := "rogue_crane"
const OTHER := "miniboss"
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
	for id: String in [OPENING, OTHER, OTHER + "-heavy"] + HARDER.values():
		LeadIn.stand_in(id, 0)
	_run.call_deferred()


func _run() -> void:
	for meeting: int in HARDER:
		await _fight(meeting)
		await _slow_fight(meeting)
	await _beside_another()
	LeadIn.uninstall()
	quit(_t.verdict())


# Another miniboss stands beside the crane, called before or after it. Each turns its own music, and the other's still
# turns when the crane has gone.
func _beside_another() -> void:
	for crane_first: bool in [false, true]:
		var game := await _in_park()
		var kinds := [CRANE, OTHER] if crane_first else [OTHER, CRANE]
		var fighters := {}
		for kind: String in kinds:
			var one: Node3D = _spawner(game).spawn_enemy(kind, Vector3(30.0 * fighters.size(), 40.0, 0.0))
			one.set_physics_process(false)
			fighters[kind] = one
			_hold(1.0)
		var crane: Rival = fighters[CRANE]
		crane.meet(1)
		crane.hp = crane.max_hp * lerpf(ENDS_AT[1], 1.0, 0.45)
		await _look()
		_hold(HOLD_S)
		var heard: Array[String] = [_pack()]
		var goes: Node3D = fighters[OTHER if crane_first else CRANE]
		goes.free()
		_hold(HOLD_S)
		heard.append(_pack())
		var events: GameEvents = game.events
		events.fight_phase_changed.emit(OTHER, 2, 2)
		_hold(HOLD_S)
		heard.append(_pack())
		var want: Array[String] = [HARDER[1], OTHER, OTHER + "-heavy"]
		if crane_first:
			want = [OTHER, HARDER[1], HARDER[1]]
		var _told := _t.eq("with another miniboss called %s the crane each turns its own music" % ("after" if crane_first else "before"), heard, want)
		game.queue_free()
		await process_frame


func _in_park() -> Game:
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
	flow.enter_stage(2, Vector3.ZERO, false)
	_hold(HOLD_S)
	return game


func _spawner(game: Game) -> Combat:
	return game.ctx.spawner


func _pack() -> String:
	return String(_audio.music_state()["pack"])


func _fight(meeting: int) -> void:
	var game := await _in_park()
	var deck: RadioDeck = game.radio_deck
	var crane: Rival = _spawner(game).spawn_enemy(CRANE, Vector3(0.0, 40.0, 0.0))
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
		heard.append(_pack())
	var _same := _t.eq("meeting %d: the harder half begins at the half of this fight, with its own tune" % meeting,
		heard, [OPENING, OPENING, HARDER[meeting], HARDER[meeting]] as Array[String])
	game.queue_free()
	await process_frame


# The crane is never hurt. Its fight is watched for as long as a slow player needs.
func _slow_fight(meeting: int) -> void:
	var game := await _in_park()
	var crane: Rival = _spawner(game).spawn_enemy(CRANE, Vector3(0.0, 40.0, 0.0))
	crane.set_physics_process(false)
	crane.meet(meeting)
	crane.started = true
	var heard: Array[String] = []
	for seconds: float in [Rival.MEETING_S * 0.45, Rival.MEETING_S * 0.1]:
		crane._watch(seconds)
		await _look()
		_hold(HOLD_S)
		heard.append(_pack())
	var _same := _t.eq("meeting %d: a slow fight gets its harder half after half the time of a meeting" % meeting,
		heard, [OPENING, HARDER[meeting]] as Array[String])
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
