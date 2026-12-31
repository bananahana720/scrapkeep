extends SceneTree
# guards: src/ui/screen_busy.gd setup

const Game := preload("res://src/game.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rows := preload("res://src/presentation/flourish_rows.gd")
const Cues := preload("res://src/presentation/flourish_cues.gd")
const Player := preload("res://src/presentation/flourish_player.gd")
const T := preload("res://tests/support/t.gd")

# Brindle's entrance is one name card. It neither slows the world nor adds a second picture: a boss
# gets one introduction, and the ball is never slowed to give it. This takes the place of ruling
# cf's close-up panel and slow-motion beat.
#   R1     neither form of the arrival carries a close-up panel or a slow beat.
#   G1-G3  game.slow_motion multiplies the scale a tool set and gives it back; a hit stop
#          inside it lifts back to the slowed speed, and one that outlasts it to full speed; it
#          leaves the smoothing setting (physics interpolation) alone.
#   B1, M1 a bot's arrival, and one with reduced motion, run at full speed with no panel.
#   K1-K2  the skip grace counts wall seconds, so an early press cannot end the card and a
#          later one can.
#   F1-F2  a screen away from play ends it, and no line of his follows the player there.
#   H1-H5  a hand on the controls: full speed from the first frame to the last, through a pause.
#   O1-O5  his first second, one voice at a time: the HUD's boss title stays down while his
#          card says the name; his line is spoken without being written as well; a jukebox record
#          and a field note found meanwhile wait for the card (O3, O5). An arena retry, which
#          replays no arrival, gets the title, even with another flourish's card up (O4).

const DT := 1.0 / 60.0

var _t = T.new("entrance_closeup_test")
var _game
var _started := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _to_arena() -> void:
	_game.flow.enter_stage(2, Vector3(0.0, 0.0, 16.0), false)
	_game.flow._finish_stage()


func _arrive(hands_on: bool) -> void:
	_game.flow.show_title()
	_game.bot_driven = not hands_on
	Harness.start_run(_game)
	_game.presentation.flourish.stop_all()
	_to_arena()


# Moves the row on to `clock` seconds and lets the cues read it, as a frame does.
func _to(clock: float) -> void:
	var player = _game.presentation.flourish
	while player.playing and player.clock < clock:
		player.advance(minf(DT, clock - player.clock + 0.0001))
		_frame()


func _frame() -> void:
	var cues = _game.presentation.flourish_cues
	if cues.is_processing():
		cues._process(DT)


func _panel_up() -> bool:
	return _game.presentation.flourish.live_nodes().any(func(node):
		return is_instance_valid(node) and String(node.get_meta("flourish_kind", "")) == "inset")


func _row_checks() -> void:
	var clean := true
	for short in [false, true]:
		clean = clean and not Cues.world_beats("brindle_arrival", short).any(func(b): return b.get("kind") == "slow") \
			and not Rows.pieces("brindle_arrival", short).any(func(p): return p.kind == "inset")
	_t.check("R1 neither form of the arrival carries a panel or a slow beat", clean)


func _game_checks() -> void:
	var tree: SceneTree = _game.get_tree()
	Harness.start_run(_game)
	var before: bool = tree.physics_interpolation
	Engine.time_scale = 2.0
	_game.slow_motion(0.5)
	var slowed := Engine.time_scale
	var smoothed: bool = tree.physics_interpolation
	_game.slow_motion(1.0)
	_t.check("G1 slow motion multiplies the scale a tool set, and gives it back", is_equal_approx(slowed, 1.0) and is_equal_approx(Engine.time_scale, 2.0),
		"%.2f inside, %.2f after" % [slowed, Engine.time_scale])
	_t.check("G3 it leaves the smoothing setting alone", before == smoothed and before == tree.physics_interpolation,
		"before %s, inside %s, after %s" % [before, smoothed, tree.physics_interpolation])
	Engine.time_scale = 1.0
	_game.slow_motion(0.3)
	_game.hit_stop(0.05)
	var active_slow: bool = bool(_game.is_hit_stopped())
	var stopped := Engine.time_scale
	_game._end_hit_stop()
	var back := Engine.time_scale
	_game.hit_stop(0.05)
	_game.slow_motion(1.0)
	var active_full: bool = bool(_game.is_hit_stopped())
	var held := Engine.time_scale
	_game._end_hit_stop()
	_t.check("G2 a hit stop inside preserves the slowed speed; one that lifts to full speed preserves full speed",
		active_slow and is_equal_approx(stopped, 0.3) and is_equal_approx(back, 0.3)
			and active_full and is_equal_approx(held, 1.0) and is_equal_approx(Engine.time_scale, 1.0)
			and not _game.is_hit_stopped(),
		"stop %.2f (hit=%s), back %.2f, held %.2f (hit=%s), after %.2f" % [stopped, active_slow, back, held, active_full, Engine.time_scale])


func _physics_process(_delta: float) -> bool:
	if _game.flow == null or _started:
		return false
	_started = true
	Harness.install(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	var player = _game.presentation.flourish
	var mid := 1.0
	_row_checks()
	_game_checks()

	_arrive(false)
	_to(mid)
	_t.check("B1 a bot's arrival runs at full speed with no panel", player.id == "brindle_arrival" and not player.short and not _panel_up()
			and is_equal_approx(Engine.time_scale, 1.0), "playing %s, panel %s, scale %.2f" % [player.id, _panel_up(), Engine.time_scale])

	_game.camera.reduced_motion = true
	Player.reduced_motion = true
	_arrive(true)
	_to(mid)
	_t.check("M1 so does one with reduced motion", not player.short and not _panel_up() and is_equal_approx(Engine.time_scale, 1.0),
		"panel %s, scale %.2f" % [_panel_up(), Engine.time_scale])
	_game.camera.reduced_motion = false
	Player.reduced_motion = false

	var bubble = _game.get_node("Workshop").bubble
	var press := InputEventKey.new()
	press.keycode = KEY_Q
	press.pressed = true
	_arrive(true)
	_to(mid)
	var early: bool = player.skippable()
	player._input(press)
	var held: bool = player.playing
	_t.check("K1 the skip grace counts wall seconds: an early press does not end the card", not early and held, "skippable %s, still up %s" % [early, held])
	_to(Player.SKIP_GRACE + 0.2)
	var late: bool = player.skippable()
	player._input(press)
	_t.check("K2 a later one does", late and not player.playing and is_equal_approx(Engine.time_scale, 1.0),
		"skippable %s, still up %s, scale %.2f" % [late, player.playing, Engine.time_scale])

	_arrive(true)
	_to(mid)
	_game.flow.show_title()
	_frame()
	_t.check("F1 a screen away from play ends it at full speed", not player.playing and is_equal_approx(Engine.time_scale, 1.0),
		"playing %s, scale %.2f" % [player.playing, Engine.time_scale])
	_t.check("F2 and no line of his follows the player to the title", bubble._intro_queue.is_empty() and not bubble.showing(),
		"waiting %d, showing %s" % [bubble._intro_queue.size(), bubble.showing()])

	_arrive(true)
	_frame()
	_t.check("H1 a hand on the controls: full speed as the card comes", player.id == "brindle_arrival"
			and is_equal_approx(Engine.time_scale, 1.0), "clock %.2f, scale %.2f" % [player.clock, Engine.time_scale])
	_to(mid)
	_t.check("H2 and while it reads, with no panel", not _panel_up() and is_equal_approx(Engine.time_scale, 1.0),
		"panel %s, scale %.2f" % [_panel_up(), Engine.time_scale])
	var hud = _game.hud
	bubble._process(DT)
	# Any pill an earlier arrival's run left up is cleared, so this one is the note found now.
	hud._lore_left = 0.0
	hud._lore_panel.visible = false
	hud._show_lore()
	var pill_held: bool = not hud._lore_panel.visible
	hud.take_found("Lights On, Late Set", "Moss's Back Room", "b-side")
	hud._step_ach(DT)
	var plate_held: bool = not hud.corner_rects().any(func(r): return r["name"] == "plate")
	_t.check("O1 his card says the name: the boss title stays down, and no line is written beside it", not String(EventKinds.hud("boss_arena_entered")) in hud.launch_card.drawn_words()
			and not bubble.showing(), "title %s, bubble '%s'" % [hud.launch_card.drawn_words(), bubble.text if bubble.showing() else ""])
	paused = true
	_frame()
	var under_pause := Engine.time_scale
	paused = false
	_frame()
	_t.check("H3 a pause changes no speed", is_equal_approx(under_pause, 1.0) and is_equal_approx(Engine.time_scale, 1.0),
		"%.2f paused, %.2f after" % [under_pause, Engine.time_scale])
	bubble._process(DT)
	_t.check("O2 his line is spoken only: it is not written as well", not bubble.visible, "bubble '%s'" % bubble.text)
	_to(player.length() + 0.1)
	_frame()
	# The arena is a fight from the moment it is entered (screen_busy.gd), so the record waits past the
	# card, through the fight, and shows once Brindle is down and the screen has been quiet.
	_game.ctx.screen_busy.step(2.5)
	hud._step_ach(DT)
	var held_in_fight: bool = not hud.corner_rects().any(func(r): return r["name"] == "plate")
	_game.ctx.screen_busy.fight_over()
	_game.ctx.screen_busy.step(2.5)
	hud._step_lore(DT)
	var still_held: bool = not hud._lore_panel.visible and not hud.corner_rects().any(func(r): return r["name"] == "plate")
	_t.check("H5 the arrival ends on its own at full speed", not player.playing and is_equal_approx(Engine.time_scale, 1.0)
			and not _game.presentation.flourish_cues.is_processing(), "playing %s, scale %.2f" % [player.playing, Engine.time_scale])

	hud.launch_card.visible = false
	player.play("cold_open", -1, {}, "full")
	_game.events.boss_arena_entered.emit()
	_t.check("O4 an arena retry replays no arrival, so the boss title goes up, whatever else reads", player.reading() and player.id == "cold_open"
			and String(EventKinds.hud("boss_arena_entered")) in hud.launch_card.drawn_words(), str(hud.launch_card.drawn_words()))

	# The note was found first, so it takes the screen first (oldest first, one at a time); the record follows it.
	_game.flow.show_title()
	_game.ctx.screen_busy.step(2.5)
	hud._step_lore(DT)
	var pill_up: bool = hud._lore_panel.visible
	hud._step_lore(3.1)
	hud._step_ach(DT)
	_t.check("O3 a record found meanwhile waited for the card, the fight and the run, then showed", plate_held and held_in_fight and still_held
			and hud.corner_rects().any(func(r): return r["name"] == "plate"),
		"held under the card %s, through the fight %s, after it %s" % [plate_held, held_in_fight, still_held])
	_t.check("O5 a field note found meanwhile waited too", pill_held and still_held and pill_up, "held %s, up %s" % [pill_held, pill_up])

	_game.bot_driven = true
	var code: int = _t.verdict()
	_game.free()
	quit(code)
	return true
