extends SceneTree

# smoke: timeout=600s
# PLANT --plant-other-pack -> [90 Hz: the fight keeps its own band]
# PLANT --plant-twice -> [90 Hz: phases 2 and 3 are told once each]
# PLANT --plant-climb-told -> [90 Hz: nothing is told in the climb]
# PLANT --plant-on-the-blow -> [90 Hz: the band is silent under the blow, and drops on a bar]
# PLANT --plant-wavers -> [90 Hz: near the end of a phase the band steps back once]
# PLANT --plant-comes-back -> [90 Hz: gone, it stays away]
# PLANT --plant-too-soon -> [90 Hz: tried again, the phase is told after the arena]
# PLANT --plant-answers-nothing -> [90 Hz: without a word from the fight the band plays on as it did]

# A boss with a band of its own (its row's "pack") keeps that band through its phases (audio.gd _own_band_drops). Through
# the real run and the real mix, at 60, 90 and 120 Hz: this proves order and timing, never how it sounds.

const Game := preload("res://src/game.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const GreatBoss := preload("res://src/presentation/great_boss.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const LAST := 8
const OWN := "dig-deep"
const PARTS: Array[String] = ["other", "bass", "drums"]

var t := T.new("boss_own_band_test")
var game: Game
var audio: Audio
var ace: Ace
var hz := 90
var told: Array = []
var _rows := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/dig_deep")).any(func(name: String) -> bool: return name.ends_with(".ogg")):
		var _dir := AceStub.install()
	await _enter()
	for rate: int in [60, 90, 120]:
		hz = rate
		_fight()
	game.free()
	await process_frame
	quit(t.verdict())


# One game for all rates: each fights in the arena anew.
func _enter() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	Harness.boot(game)
	await physics_frame
	var events: GameEvents = game.events
	var flow: Flow = game.flow
	var _r1 := events.boss_arena_entered.connect(func() -> void: told.append("arena"))
	var _r2 := events.boss_phase_changed.connect(func(phase: int, called: String) -> void: told.append([phase, called]))
	flow.enter_stage(LAST, Vector3.ZERO, false)
	await physics_frame
	_rows = flow.boss_row_override.duplicate()


func _fight() -> void:
	var events: GameEvents = game.events
	var flow: Flow = game.flow
	ace = null
	flow.boss_row_override = _rows.duplicate()
	told.clear()
	flow.enter_boss(Vector3.ZERO)
	var boss := _still()
	var _p1 := _play(8.0)
	ace = audio.ace
	_check("the fight has its own band", _pack() == OWN and ace.section == "build", "%s in %s" % [_pack(), ace.section])

	var mark: int = audio.cue_log_total
	if T.plant_active("--plant-answers-nothing"):
		events.boss_phase_changed.emit(2, "")
	var quiet := _play(8.0)
	_check("without a word from the fight the band plays on as it did", quiet == 0.0 and ace.section == "build" and _cues(mark).is_empty(),
		"%.2f s silent, %s, %s" % [quiet, ace.section, _cues(mark)])
	told.clear()

	var bout: GreatBout = boss.fight.bout
	var since: int = ace.events_log.size()
	for off: float in [11.0, 2.0, 11.0, 6.0]:
		bout.off = off
		boss._physics_process(1.0 / hz)
		if T.plant_active("--plant-wavers"):
			audio.band_stands("telegraph" if off > 10.0 else "closed")
		var _p2 := _play(3.0)
	_check("near the end of a phase the band steps back once", _entered(since) == ["telegraph"], str(_entered(since)))

	mark = audio.cue_log_total
	if T.plant_active("--plant-other-pack"):
		var row: Dictionary = flow.boss_row(4)
		flow.boss_row_override[4] = row.merged({"pack": ""}, true)
	_blow(boss, 1, GreatBout.FREE)
	_drops()
	_blow(boss, 2, GreatBout.HOT)
	_drops()
	if T.plant_active("--plant-twice"):
		events.boss_phase_changed.emit(3, "")
	_check("phases 2 and 3 are told once each", told == [[2, ""], [3, ""]], str(told))
	_check("the fight keeps its own band", _pack() == OWN and audio.ace == ace, _pack())
	_check("and no sting falls into it", _stings(mark).is_empty(), str(_stings(mark)))

	bout.kindled.emit(Vector3.ZERO)
	var _p3 := _play(4.0)
	_check("while the stone is hot the band holds its breath", ace.section == "open", ace.section)
	bout.thrown.emit(Vector3.ZERO)
	var _p4 := _play(3.4)
	_check("and plays on when the water throws it", ace.section == "build", ace.section)

	told.clear()
	bout.state = GreatBout.DONE
	bout.landed.emit(Vector3.ZERO)
	bout.band_burst.emit(3, Vector3.ZERO)
	if T.plant_active("--plant-climb-told"):
		events.boss_phase_changed.emit(4, "")
	boss.fight.climb.slowed.emit()
	var went: Array = []
	for i in 12 * hz:
		_step()
		for part: String in PARTS:
			if ace.remains.get(part, 1.0) == 0.0 and part not in went:
				went.append(part)
	_check("nothing is told in the climb", told.is_empty(), str(told))
	_check("the band leaves it one by one, the drums last", went == PARTS, str(went))
	if T.plant_active("--plant-comes-back"):
		ace.come_back(100)
	boss._physics_process(1.0 / hz)
	var silent := _play(10.0)
	_check("gone, it stays away", silent > 9.9, "%.2f s of 10 silent" % silent)

	boss.fight.begin(GreatBout.FREE)
	told.clear()
	if T.plant_active("--plant-too-soon"):
		events.boss_phase_changed.emit(2, "")
	flow.retry_stage()
	_check("tried again, the phase is told after the arena", told == ["arena", [2, ""]], str(told))
	var _again := _still()
	var _p5 := _play(6.0)
	_check("and the own band is back", _pack() == OWN and audio.ace.section in ["drop", "build"] and audio.music_heard(), "%s in %s" % [_pack(), audio.ace.section])
	boss.exit_arena()


# The blow that ends a phase, as the stone gives it.
func _blow(boss: GreatBoss, phase: int, next: int) -> void:
	boss.fight.bout.set("state", next)
	boss.fight.bout.band_burst.emit(phase, Vector3.ZERO)
	if T.plant_active("--plant-on-the-blow"):
		var _at := ace.drop_now()


func _drops() -> void:
	var from: int = ace.clock
	var booked: Dictionary = ace.pending
	var at := int(booked.get("at", -1))
	var on_bar := at >= 0 and posmod(at - ace.origin, ace.grid_bar) == 0
	var heard := false
	# The band needs a moment to fall silent, and takes its place again just before the drop.
	var _p6 := _play(0.1)
	for i in 4 * hz:
		if ace.clock >= at - int(0.1 * Harmony.RATE):
			break
		_step()
		heard = heard or ace.is_heard()
	var wait := float(at - from) / Harmony.RATE
	_check("the band is silent under the blow, and drops on a bar", booked.get("section", "") == "drop" and on_bar and not heard and wait >= Audio.PHASE_BLOW_S,
		"%s %.2f s later, on a bar %s, heard %s" % [booked.get("section", ""), wait, on_bar, heard])
	var _p7 := _play(0.3)
	_check("there the band is back", ace.section == "drop" and ace.is_heard(), ace.section)
	var _p8 := _play(5.0)


# The boss the run is in now. game.boss stays the one the game was built with.
func _still() -> GreatBoss:
	var boss: GreatBoss = game.ctx.boss
	boss.set_physics_process(false)
	boss.fight.process_mode = Node.PROCESS_MODE_DISABLED
	return boss


func _step() -> void:
	audio.advance_music(roundi(Harmony.RATE / float(hz)))


# Plays on, and gives for how many seconds of it the band was silent.
func _play(seconds: float) -> float:
	var silent := 0
	for i in roundi(seconds * hz):
		_step()
		silent += 1 if ace != null and not ace.is_heard() else 0
	return float(silent) / hz


func _entered(since: int) -> Array:
	return ace.events_log.slice(since).filter(func(e: Array) -> bool: return e[0] == "enter").map(func(e: Array) -> String: return e[2])


func _cues(mark: int) -> Array:
	return audio.cues_since(mark).filter(func(c: Array) -> bool: return c[0] == "boss_phase_music") + _stings(mark)


func _stings(mark: int) -> Array:
	return audio.cues_since(mark).filter(func(c: Array) -> bool: return c[0] == "boss_phase_changed" and c[1] == "boss_phase")


func _pack() -> String:
	return String(audio.music_state()["pack"])


func _check(what: String, ok: bool, seen := "") -> void:
	var _ok := t.check("%d Hz: %s" % [hz, what], ok, seen)
