extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Companion := preload("res://src/core/companion.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")

# The companion pip and chirps (ALPHA-PLAN:68): the HUD reads the escape charge from
# run.companion, shows it as the companion_ready / companion_spent UI row, and chirps once
# per change between ready and spent. No pip and no chirp without a seated escape corridor.

var _t := T.new("companion_cue_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _doc(owned: Array, seated: Array) -> Dictionary:
	var m := Companion.new()
	for id in owned:
		m.acquire(id)
	if not seated.is_empty():
		m.assemble(seated)
	return m.to_dict()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	var flow = _game.flow
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	flow.press_start()
	flow.choose_class(1)
	await _frames(20)
	var hud = _game.hud
	var mark: Control = hud.card_nodes()["friend"]
	var run = _game.run

	run.companion = {}
	await _frames(3)
	_t.eq("empty companion state", hud.companion_state(), "none")
	_t.eq("empty companion is silent", hud.companion_cues(), [] as Array[String])
	_t.check("empty companion has no pip", not mark.visible, "pip hidden")

	run.companion = _doc(["escape_vent", "ram_prow"], ["escape_vent", "ram_prow"])
	await _frames(3)
	_t.eq("seated escape is ready", hud.companion_state(), "ready")
	_t.eq("none to ready is silent", hud.companion_cues(), [] as Array[String])
	_t.check("ready pip shows", mark.visible, "pip visible while playing")
	_t.check("ready: the ring hangs there and the lamp burns", mark.ringed() and mark.lamp_lit(), "")
	_t.check("ready pip in bottom pieces", hud.piece_rects()["bottom"].has(Rect2(mark.position, mark.size)), "pip rect listed")

	run.max_hp = 200.0
	run.hp = 60.0
	var ring: Node2D = hud.rescue_ring()
	_t.check("no ring at the ball before the rescue", not ring.showing(), "")
	run.damage(24.0, "test")
	await _frames(3)
	_t.check("hull at or under a quarter", run.hp > 0.0 and run.hp <= 50.0, "hp %.1f / %.1f" % [run.hp, run.max_hp])
	_t.eq("low-hull hit spends", hud.companion_state(), "spent")
	_t.eq("spent chirp", hud.companion_cues(), ["companion_spent"] as Array[String])
	_t.check("spent: the ring is gone and the lamp is out", not mark.ringed() and not mark.lamp_lit(), "")

	# The same ring is seen at the ball: it gets there, stands round it, and is gone within a second.
	_t.check("the rescue throws the ring", ring.showing(), "")
	var stood := 0.0
	var lasted := 0.0
	var farthest := 0.0
	var before_lamps := 0.0
	var last_word := LastWord.new()
	root.add_child(last_word)
	while ring.showing() and lasted < 2.0:
		# Read when ball, camera and ring all have their places for the picture, not between two pictures.
		var step: float = await last_word.settled
		lasted += step
		var ball: Rect2 = hud.ball_rect()
		if ring.showing() and ring.stands():
			stood += step if ring.modulate.a > 0.9 else 0.0
			before_lamps += step if ring.seen_at(180.0) > 0.1 else 0.0
			farthest = maxf(farthest, ring.position.distance_to(ball.get_center()) / ball.size.x)
	last_word.queue_free()
	_t.check("the ring stands round the ball and goes", stood >= 0.3 and lasted <= 1.0 and farthest < 0.02,
		"stood %.2f s, gone after %.2f s, at most %.3f balls beside it" % [stood, lasted, farthest])

	_t.check("the ring clears the hull's lamps at once and stays whole elsewhere", stood >= 0.3 and before_lamps <= 0.15 and is_equal_approx(ring.seen_at(0.0), 1.0)
		and is_equal_approx(ring.seen_at(270.0), 1.0), "%.2f s before the lamps" % before_lamps)

	run._on_stage_entered(run.stage, false)
	await _frames(3)
	_t.eq("fresh entry re-arms", hud.companion_state(), "ready")
	_t.check("re-armed: the ring is back", mark.ringed(), "")
	_t.eq("ready chirp", hud.companion_cues(), ["companion_spent", "companion_ready"] as Array[String])

	# A ball put somewhere else leaves the ring of its old place behind.
	ring.throw(mark.position, mark.size.x)
	await _frames(3)
	_t.check("the ring is thrown once more", ring.showing(), "")
	_game.events.stage_entered.emit(run.stage, true)
	_t.check("a retry ends the ring", not ring.showing(), "")
	ring.throw(mark.position, mark.size.x)
	await _frames(3)
	_game.events.boss_arena_entered.emit()
	_t.check("the way to the boss ends the ring", not ring.showing(), "")

	for id in ["companion_chirp_ready", "companion_chirp_spent"]:
		_t.check("%s recipe" % id, SfxBank.has_recipe(id), "TRIM_DB lists it")
		var peak := Synth.wav_peak(SfxBank.stream(id))
		_t.check("%s audible" % id, peak >= 0.1, "peak %.3f" % peak)
	_t.check("escape_window stays a grammar signal", EventKinds.GRAMMAR_SIGNALS.has("escape_window"), "listed")

	quit(_t.verdict())


# Has its turn in a frame after everything that is drawn at the ball.
class LastWord extends Node:
	signal settled(delta: float)

	func _init() -> void:
		process_priority = 1000

	func _process(delta: float) -> void:
		settled.emit(delta)
