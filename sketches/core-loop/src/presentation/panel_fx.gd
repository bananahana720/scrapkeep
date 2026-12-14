extends Node

const Panels := preload("res://src/build/panels.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ActiveFx := preload("res://src/presentation/active_fx.gd")


signal popped(words: String, tint: Color, row: int, life: float)

const POP_LIFE := 1.2
const POP_ROWS := 2
const ROW_HOLD := POP_LIFE - 0.05
const MIXED_NOUN := "PANELS"
const STREAK_MS := 2000
const PHRASE_LENGTH := 8
const PHRASE_STEPS := [-1, 1, 1, 2, -2, 1]
const SNAP_S := 0.105


static func settle_s() -> float:
	return 0.0 if MotionPrefs.reduced_motion else SNAP_S


static func confirm_pitch(step_index: int) -> float:
	return Harmony.ratio(Harmony.pentatonic_step(clampi(step_index, 0, 7)))


func streak_intensity() -> float:
	return clampf(float(streak) / float(PHRASE_LENGTH), 0.0, 1.0)

var ctx
var audio
var phrase: Array = []
var streak := 0
var _last_ms := -100000
var _phrase_seed := -1
var played: Array = []
var _row_left: Array = []
var _waiting: Array = []


func setup(ctx_ref, audio_ref) -> void:
	ctx = ctx_ref
	audio = audio_ref
	name = "PanelFx"
	ctx.events.panel_gained.connect(_on_panel_gained)
	set_process(false)
	ctx.events.run_started.connect(_on_run_started)
	var vanes := ActiveFx.new()
	add_child(vanes)
	vanes.setup(ctx)


func _on_run_started(_class_id: String) -> void:
	streak = 0
	_waiting.clear()
	_row_left.clear()


static func phrase_for(run_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "panel_phrase"])
	var rungs := [0]
	while rungs.size() < PHRASE_LENGTH:
		var next: int = clampi(int(rungs.back()) + int(PHRASE_STEPS[rng.randi_range(0, PHRASE_STEPS.size() - 1)]), 0, 7)
		rungs.append(next)
	return rungs


func next_rung(now_ms: int) -> int:
	var seed_now: int = ctx.run.run_seed if ctx != null and ctx.run != null else 0
	if seed_now != _phrase_seed or phrase.is_empty():
		_phrase_seed = seed_now
		phrase = phrase_for(seed_now)
	streak = streak + 1 if now_ms - _last_ms < STREAK_MS else 0
	_last_ms = now_ms
	return int(phrase[streak % phrase.size()])


func _on_panel_gained(panel_id: String, _count: int, _at: Vector3, jackpot: bool) -> void:
	var rung := next_rung(Time.get_ticks_msec())
	played.append([panel_id, rung, jackpot])
	if played.size() > 64:
		played.pop_front()
	if audio != null:
		audio.play("panel_gained")
		audio.play("panel_gained", 0.0, Harmony.ratio(Harmony.pentatonic_step(rung)), "SFX", "panel_note")
		if jackpot:
			audio.play("panel_gained", 0.0, 1.0, "SFX", "panel_jackpot")
	_wait(panel_id, jackpot)
	_release()


func _wait(panel_id: String, jackpot: bool) -> void:
	set_process(true)
	if _waiting.size() < POP_ROWS:
		_waiting.append([panel_id, jackpot, 1])
		return
	var line: Array = _waiting.back()
	for waiting in _waiting:
		if waiting[0] == panel_id:
			line = waiting
			break
	if line[0] != panel_id:
		line[0] = ""
	line[1] = bool(line[1]) or jackpot
	line[2] = _count(line) + 1


static func _count(pop: Array) -> int:
	return int(pop[2]) if pop.size() > 2 else 1


static func pop_words(pop: Array) -> String:
	var n := _count(pop)
	if n == 1:
		return Panels.pop_text(pop[0])
	var noun: String = String(Panels.row(pop[0]).get("noun", "")).to_upper() if pop[0] != "" else ""
	return "+%d %s" % [n, noun if noun != "" else MIXED_NOUN]


func _release() -> void:
	while not _waiting.is_empty():
		var row := next_pop_row()
		if row < 0:
			return
		var pop: Array = _waiting.pop_front()
		popped.emit(pop_words(pop), Palette.AMBER if pop[1] else Palette.SAND, row, POP_LIFE)


func next_pop_row() -> int:
	if _row_left.size() != POP_ROWS:
		_row_left.resize(POP_ROWS)
		_row_left.fill(0.0)
	for row in POP_ROWS:
		if float(_row_left[row]) <= 0.0:
			_row_left[row] = ROW_HOLD
			set_process(true)
			return row
	return -1


func _process(delta: float) -> void:
	var any_active := false
	for row in _row_left.size():
		var left := maxf(float(_row_left[row]) - delta, 0.0)
		_row_left[row] = left
		if left > 0.0:
			any_active = true
	if not _waiting.is_empty():
		_release()
		if not _waiting.is_empty():
			any_active = true
	if not any_active:
		set_process(false)
