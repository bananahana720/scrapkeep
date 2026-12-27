# smoke: fixed-fps=90 (sample the opening before the first maker set takes the discovery slot)
extends SceneTree

const Game := preload("res://src/game.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Synergies := preload("res://src/build/synergies.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Fonts := preload("res://src/ui/ui_fonts.gd")
const Icons := preload("res://src/ui/icons.gd")
const Parts := preload("res://src/build/parts.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const T := preload("res://tests/support/t.gd")

# The callout that shows why a synergy fired, through the real game on the slice table. Every
# CAUSE_ROWS id is fired and must draw a callout in its row's shape and colour with its two
# callout parts' icons and a name; it runs 0.9 s; a profile is taught each trick once, by name,
# and its effect speaks for itself after; a wave 11 callout (Tesla Pylon's Live Line) draws
# two registered icons that resolve to textures;
# one callout per row per 4 s, one on screen at a time in a fight or calm, and a firing over
# the limit still pulses the body; arming links two glyphs at the ball with no banner and
# the discovery burst and ring are gone; a discovery card raised in a fight waits for 3 s of
# calm; and the callout takes every colour from EventKinds. Clocks are stepped by hand.

const DT := 1.0 / 60.0
const AT := Vector3(0.0, 5.0, -8.0)
const SCREEN := Vector2(1600.0, 900.0)

var _game
var _why
var _vfx
var _banner
var _failures := 0
var _started := false


func _initialize() -> void:
	if T.new("why_callout_test").refused:
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _process(_delta: float) -> bool:
	if _started or _game == null or _game.flow == null:
		return false
	_started = true
	_run()
	return false


func _steps(count: int) -> void:
	for i in count:
		_why.step(DT)


# No callout up, nothing taught yet, calm.
func _fresh() -> void:
	_why.clear()
	_why._calm_left = 0.0
	for id in EventKinds.CAUSE_ROWS:
		_forget(id)


func _forget(id: String) -> void:
	_why.profile.glyph_uses.erase(WhyCallout.USE_PREFIX + id)


# The card's gate is the screen's quiet clock (screen_busy.gd, wave 36): it is stepped by hand with the
# banner, so "3 s of calm" is counted on the same clock as before.
func _card_step() -> void:
	_game.ctx.screen_busy.step(DT)
	_banner._process(DT)


# The quiet clock already past the finds' hold, as the old banner clock set to zero was.
func _card_calm() -> void:
	_game.ctx.screen_busy.step(ScreenBusy.FIND_HOLD)


func _threat() -> Node:
	var node := Node3D.new()
	node.add_to_group(Threat.GROUP)
	_game.add_child(node)
	return node


func _run() -> void:
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 4:
		await process_frame
	# Nothing new comes up in flight, and a run opens with the ball falling in: hold it at rest.
	_game.player.set_frozen(true)
	_game.player.set_physics_process(false)
	_game.player.state.grounded = true
	_game.player.state.velocity = Vector3.ZERO
	_why = _game.hud.why_callout
	_vfx = _game.presentation.vfx
	_banner = _game.presentation.banner
	_why.set_process(false)
	ClearScreen.now(_game)
	var events = _game.events

	var live := Synergies.ROWS.keys().filter(func(id): return not Synergies.told_on_wake(id))
	_check("all combat combinations have a display and a sound", EventKinds.CAUSE_ROWS.has_all(live)
		and EventKinds.CAUSE_ROWS.size() == live.size(), str(EventKinds.CAUSE_ROWS.keys()))
	for id in EventKinds.CAUSE_ROWS:
		_fresh()
		_game.run.parts.assign([Synergies.callout(id).a, Synergies.callout(id).b])
		var row: Dictionary = EventKinds.cause_row(id)
		var named: bool = Synergies.ROWS.has(id) and String(Synergies.ROWS[id]["name"]) != ""
		for label in [Synergies.ROWS[id].name, Synergies.callout(id).words]:
			var width := Fonts.bold().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, WhyCallout.NAME_FONT).x
			_check("name fits its plate", width <= WhyCallout.SIZE.x - 20.0, "%s = %.0f px" % [label, width])
		var glyphs := [Parts.icon_of(_game.run.parts[0]), Parts.icon_of(_game.run.parts[1])]
		events.cause_fired.emit(id, null, AT)
		var pieces: Array = _why.callouts()
		var piece = pieces[0] if pieces.size() == 1 else null
		_check("WY2-1 %s" % id, named and glyphs.size() == 2 and piece != null and piece.shape == String(row["shape"]) and piece.color == EventKinds.cause_color(id) and piece.part_icons == glyphs,
			"named %s, part icons %s, %d callout, shape %s against row %s, colour on the row's %s" % [named, glyphs, pieces.size(), piece.shape if piece != null else "none", row["shape"], EventKinds.cause_color(id) == (piece.color if piece != null else Color.BLACK)])

	_fresh()
	_game.run.parts.assign(["hot_rivets", "hot_rivets"])
	events.cause_fired.emit("wrecking_ball", null, AT)
	_check("a repeated part cannot explain a trick", _why.callouts().is_empty(), str(_why.callouts()))
	_game.run.parts.append("rivet_plating")
	events.cause_fired.emit("wrecking_ball", null, AT)
	var actual: Array = _why.callouts()
	_check("shows the two distinct parts held", actual.size() == 1 and actual[0].part_icons == [
		Parts.icon_of("hot_rivets"), Parts.icon_of("rivet_plating")], str(actual[0].part_icons) if actual else "no callout")
	_game.run.parts.assign(["double_feed", "hot_rivets", "loose_trigger", "long_barrel", "focus_lens", "live_line",
		"cross_split", "pin_setter", "arc_coil", "drop_weight"])
	_fresh()
	events.cause_fired.emit("wrecking_ball", null, AT)
	var first = _why.callouts()[0]
	_steps(53)
	var live_at_53: bool = _why.callouts().size() == 1
	_steps(2)
	var gone_at_55: bool = _why.callouts().is_empty() and first.is_queued_for_deletion()
	await process_frame
	_check("WY2-2", live_at_53 and gone_at_55 and not is_instance_valid(first),
		"on screen after 53 frames (%s), leaving the list and queued for deletion by 55 (0.9 s is 54 frames: %s), freed a frame later: %s" % [live_at_53, gone_at_55, not is_instance_valid(first)])

	_fresh()
	var words: Array = []
	for n in 3:
		events.cause_fired.emit("pinwheel", null, AT)
		var shown: Array = _why.callouts()
		words.append(" ".join(shown[0].drawn_words()) if shown.size() == 1 else "")
		_steps(250)
	var name_text: String = String(Synergies.ROWS["pinwheel"]["name"])
	_check("WY2-3", words == [name_text, "", ""] and WordBudget.words_in(name_text) <= 3,
		"firings one to three report %s" % [words])

	_fresh()
	var call := Synergies.callout("tesla_pylon")
	events.cause_fired.emit("tesla_pylon", null, AT)
	var tesla = _why.callouts()[0] if _why.callouts().size() == 1 else null
	var icons: Array = tesla.part_icons if tesla != null else []
	var resolve := icons.size() == 2 and icons.all(func(icon): return Icons.has(icon) and Icons.texture(icon) != null)
	if tesla != null:
		tesla.queue_redraw()
	await process_frame
	_check("GP2-3 new callout icons", call["b"] == "live_line" and resolve
			and icons == [Parts.icon_of(call["a"]), Parts.icon_of(call["b"])],
		"Tesla Pylon's callout %s + %s draws icons %s, registered and textured %s" % [call["a"], call["b"], icons, resolve])

	_fresh()
	events.cause_fired.emit("wrecking_ball", null, AT)
	events.cause_fired.emit("wrecking_ball", null, AT)
	_check("WY2-4 one row at once", _why.callouts().size() == 1, "two firings of one row on one tick drew %d callouts" % _why.callouts().size())
	_steps(60)
	_forget("wrecking_ball")
	events.cause_fired.emit("wrecking_ball", null, AT)
	_check("WY2-4 one row after the first ended", _why.callouts().is_empty(), "a third firing 1 s later drew %d callouts" % _why.callouts().size())

	_fresh()
	var hostile := _threat()
	var pulses_before: int = _vfx.spawned.get("cause_fired", 0)
	events.cause_fired.emit("wrecking_ball", null, AT)
	events.cause_fired.emit("tesla_pylon", null, AT)
	var fight_count: int = _why.callouts().size()
	var pulses: int = _vfx.spawned.get("cause_fired", 0) - pulses_before
	_check("WY2-4 fight", _why.fight() and fight_count == 1 and pulses == 2,
		"with a live telegraph two rows drew %d callout and %d body pulses" % [fight_count, pulses])
	hostile.free()
	_fresh()
	events.cause_fired.emit("wrecking_ball", null, AT)
	events.cause_fired.emit("tesla_pylon", null, AT)
	events.cause_fired.emit("pinwheel", null, AT)
	var calm: Array = _why.callouts()
	_check("WY2-4 calm", not _why.fight() and calm.size() == 1, "when calm three rows drew %d callouts" % calm.size())
	_fresh()
	events.player_hit.emit(1.0, "test")
	events.cause_fired.emit("shrapnel_bloom", null, AT)
	events.cause_fired.emit("lightning_rod", null, AT)
	# Nothing new comes up in the second after a hit; the row after it still finds a fight.
	var at_the_hit: int = _why.callouts().size()
	_game.ctx.screen_busy.step(ScreenBusy.HIT_S + DT)
	events.cause_fired.emit("shrapnel_bloom", null, AT)
	events.cause_fired.emit("lightning_rod", null, AT)
	_check("WY2-4 damage is a fight", at_the_hit == 0 and _why.fight() and _why.callouts().size() == 1,
		"at the hit %d, a second later two rows drew %d callout" % [at_the_hit, _why.callouts().size()])

	_fresh()
	# Let the cleared callouts leave the tree, so the counted one keeps the node name "Callout".
	await process_frame
	events.cause_fired.emit("pinwheel", null, AT)
	var counted := WordBudget.count(_game.hud)
	var budget_name := String(Synergies.ROWS["pinwheel"]["name"])
	var budget_words := 0
	for item in counted["items"]:
		if item["node"] == "Callout" and String(item["text"]) == budget_name:
			budget_words += int(item["words"])
	_check("WY2 word budget", _game.flow.in_play() and budget_words == WordBudget.words_in(budget_name) and budget_words > 0,
		"flow in play (%s), the HUD's word count holds the name '%s' as %d words (wanted %d)" % [_game.flow.in_play(), budget_name, budget_words, WordBudget.words_in(budget_name)])

	_fresh()
	var body := Node3D.new()
	_game.add_child(body)
	var cam: Camera3D = _game.camera.cam
	body.global_position = cam.global_position + (-cam.global_basis.z) * 12.0 + cam.global_basis.x * 3.0
	var pulses_at_body: int = _vfx.spawned.get("cause_fired", 0)
	events.cause_fired.emit("tesla_pylon", body, AT)
	var body_piece = _why.callouts()[0] if _why.callouts().size() == 1 else null
	var screen_size: Vector2 = _why.get_viewport_rect().size
	var want_spot := WhyCallout.place(cam.unproject_position(body.global_position + Vector3.UP), WhyCallout.SIZE, screen_size)
	var far_spot := WhyCallout.place(screen_size * 0.5, WhyCallout.SIZE, screen_size)
	var beside_body: bool = body_piece != null and body_piece.position.is_equal_approx(want_spot) and not body_piece.position.is_equal_approx(far_spot)
	var pulse_want: Vector3 = body.global_position + Vector3.UP * 0.8
	var pulse_at := Vector3.INF
	for slot in _vfx._glyphs:
		if slot["t"] < 1.0 and slot["node"].visible and slot["node"].global_position.is_equal_approx(pulse_want):
			pulse_at = slot["node"].global_position
	var pulse_lands: bool = _vfx.spawned.get("cause_fired", 0) - pulses_at_body == 1 and pulse_at.is_equal_approx(pulse_want)
	_check("WY2 real body", beside_body and pulse_lands,
		"callout at %s (wanted %s, the reticle default would be %s), pulse at %s (wanted %s)" % [body_piece.position if body_piece != null else "none", want_spot, far_spot, pulse_at, pulse_want])
	body.free()
	_fresh()

	# A spark on the ball itself: the card steps beside it, never onto it.
	events.cause_fired.emit("tesla_pylon", null, _game.player.shown_position())
	var on_ball = _why.callouts()[0] if _why.callouts().size() == 1 else null
	var ball: Rect2 = _why.ball_box.call()
	_check("WY2 clear of the ball", on_ball != null and ball.has_area() and not Rect2(on_ball.position, WhyCallout.SIZE).intersects(ball),
		"card at %s, ball %s" % [on_ball.position if on_ball != null else "none", ball])

	_fresh()
	var clear_all := true
	for anchor in [SCREEN * 0.5, Vector2(0.0, 0.0), SCREEN, Vector2(SCREEN.x * 0.5 - 100.0, SCREEN.y * 0.5), Vector2(SCREEN.x * 0.5 - 200.0, SCREEN.y * 0.5 - 60.0)]:
		var spot := WhyCallout.place(anchor, WhyCallout.SIZE, SCREEN)
		var zone := Rect2(SCREEN * 0.5 - Vector2.ONE * WhyCallout.RETICLE_CLEAR, Vector2.ONE * WhyCallout.RETICLE_CLEAR * 2.0)
		var inside := Rect2(Vector2.ZERO, SCREEN).encloses(Rect2(spot, WhyCallout.SIZE))
		if Rect2(spot, WhyCallout.SIZE).intersects(zone) or not inside:
			clear_all = false
			print("   placement for %s went to %s" % [anchor, spot])
	_check("WY2 placement", clear_all, "five anchors, including the reticle's own, land on screen and off the reticle")

	for x in [-100, 100]:
		var spot := WhyCallout.place(SCREEN * 0.5 + Vector2(x, 0.0), WhyCallout.SIZE, SCREEN)
		_check("stays on the side that sparked", (spot.x + WhyCallout.SIZE.x * 0.5 - SCREEN.x * 0.5) * x > 0, str(spot))
	var small := Vector2(1280, 720)
	var ticket := Rect2(38, 216, 282, 94)
	var first_box := Rect2(WhyCallout.place(Vector2.ZERO, WhyCallout.SIZE, small, [ticket]), WhyCallout.SIZE)
	var next_box := Rect2(WhyCallout.place(Vector2.ZERO, WhyCallout.SIZE, small, [ticket, first_box]), WhyCallout.SIZE)
	_check("two tricks at the same edge clear the shift note", not ticket.intersects(first_box)
		and not ticket.intersects(next_box) and not first_box.intersects(next_box), str([ticket, first_box, next_box]))
	var arrow := Icons.shape("arrow").get_image()
	var side := arrow.get_width()
	_check("the arrow points from the parts to their result", arrow.get_pixel(roundi(side * 0.86), side >> 1).a > 0.8
		and arrow.get_pixel(roundi(side * 0.86), roundi(side * 0.25)).a < 0.1, str(side))
	var armed_before: int = _vfx.spawned.get("cause_armed", 0)
	var shown_before: int = _banner.shown
	events.cause_armed.emit("wrecking_ball")
	events.cause_armed.emit("glacier_hull")
	_check("WY2-5 armed", _vfx.spawned.get("cause_armed", 0) - armed_before == 3 and _banner.shown == shown_before and _banner.queued() == 0 and not _banner.showing() and _why.callouts().is_empty(),
		"arming drew %d glyphs at the ball (two causes and the link), banner shown %d to %d, %d queued" % [_vfx.spawned.get("cause_armed", 0) - armed_before, shown_before, _banner.shown, _banner.queued()])
	events.synergy_discovered.emit("shrapnel_bloom", "build", true)
	_check("WY2-5 discovery burst", _vfx.spawned.get("synergy_discovered", 0) == 0, "discovery drew %d burst or ring glyphs at the ball" % _vfx.spawned.get("synergy_discovered", 0))

	_banner.dismiss(true)
	_banner.set_process(false)
	_game.ctx.screen_busy.set_process(false)
	_banner.cards = true
	_banner.profile = UiProfile.new(_game.storage_dir)
	var hostile_two := _threat()
	_card_step()
	_banner.show_discovery("Held one", "build", "line", "New synergy", "wy2_a")
	var held_in_fight: bool = _banner.held() and not _banner.showing()
	hostile_two.free()
	for i in 170:
		_card_step()
	var held_before_3s: bool = _banner.held() and not _banner.showing()
	for i in 20:
		_card_step()
	_check("WY2-6 telegraph", held_in_fight and held_before_3s and _banner.showing() and _banner.last_style == "card",
		"raised in a fight it was held (%s), still held 2.83 s after the telegraph ended (%s), on screen after 3.17 s (%s)" % [held_in_fight, held_before_3s, _banner.showing()])
	_banner.dismiss(true)
	# Each case below is about the quiet after danger, not about the rest between two small gifts (gift_cards_test).
	_game.ctx.screen_busy.drop_all()
	_card_step()
	events.player_hit.emit(1.0, "test")
	_banner.show_discovery("Held two", "build", "line", "New synergy", "wy2_b")
	var held_after_hit: bool = _banner.held()
	for i in 170:
		_card_step()
	var held_before: bool = _banner.held()
	for i in 20:
		_card_step()
	_check("WY2-6 damage", held_after_hit and held_before and _banner.showing(),
		"raised just after damage it was held (%s), held at 2.83 s (%s), on screen at 3.17 s (%s)" % [held_after_hit, held_before, _banner.showing()])
	_banner.dismiss(true)
	_game.ctx.screen_busy.drop_all()
	for i in 200:
		_card_step()
	_banner.show_discovery("Calm one", "build", "line", "New synergy", "wy2_c")
	var at_once: bool = _banner.showing()
	_card_step()
	_check("WY2-6 calm", at_once and _banner.showing(), "raised when calm it showed at once (%s) and on the next frame (%s)" % [at_once, _banner.showing()])
	_banner.dismiss(true)
	events.player_hit.emit(1.0, "test")
	_banner.show_discovery("Screens", "build", "line", "New synergy", "wy2_e")
	var held_for_screen: bool = _banner.held()
	_banner.dismiss(true)
	_check("WY2-6 screens clear it", held_for_screen and _banner.queued() == 0 and not _banner.held(), "a held card (%s) is dropped by dismiss: %d queued" % [held_for_screen, _banner.queued()])

	# A retry rewinds the stage: a held card goes without being marked seen.
	_banner.dismiss(true)
	_card_calm()
	events.player_hit.emit(1.0, "test")
	_banner.show_discovery("Held retry", "build", "line", "New synergy", "wy2_retry")
	var held_before_retry: bool = _banner.held()
	events.stage_entered.emit(1, true)
	var gone_after_retry: bool = not _banner.held() and _banner.queued() == 0 and not _banner.showing()
	_card_calm()
	for i in 5:
		_card_step()
	var never_shown: bool = not _banner.showing() and not _banner.profile.discovered("wy2_retry")
	_check("WY2 retry drops a held card", held_before_retry and gone_after_retry and never_shown,
		"held (%s), gone after a retry stage (%s), never shown or marked seen (%s)" % [held_before_retry, gone_after_retry, never_shown])
	_banner.dismiss(true)
	_card_calm()
	events.player_hit.emit(1.0, "test")
	_banner.show_discovery("Held next", "build", "line", "New synergy", "wy2_next")
	events.stage_entered.emit(1, false)
	_check("WY2 a new stage is not a retry", _banner.held(), "a first entry to a stage left the held card (%s)" % _banner.held())
	_banner.dismiss(true)

	# A held card never shows while the tree is paused.
	# The new stage's own story card would hold the screen.
	ClearScreen.now(_game)
	_card_calm()
	paused = true
	_banner.show_discovery("Paused one", "build", "line", "New synergy", "wy2_pause")
	for i in 240:
		_card_step()
	var held_paused: bool = _banner.held() and not _banner.showing() and not _banner.profile.discovered("wy2_pause")
	paused = false
	_card_step()
	_check("WY2 pause holds a card", held_paused and _banner.showing(),
		"after 4 s of paused calm the card was held and unseen (%s); one frame after unpausing it showed (%s)" % [held_paused, _banner.showing()])
	_banner.dismiss(true)

	# One definition of calm: the callout's fight and the card's calm read the same fact.
	_card_calm()
	_fresh()
	var live_threat := _threat()
	_why.step(DT)
	_card_step()
	var agree_live: bool = _why.fight() and not _banner.calm()
	live_threat.free()
	var agree_after := true
	var detail_calm := ""
	var elapsed := 0.0
	for frames in [30, 60, 60, 60]:
		for i in frames:
			_why.step(DT)
			_card_step()
		elapsed += frames * DT
		if _why.fight() == _banner.calm():
			agree_after = false
		detail_calm += " %.1fs:%s/%s" % [elapsed, _why.fight(), _banner.calm()]
	var calm_at_end: bool = not _why.fight() and _banner.calm()
	events.player_hit.emit(1.0, "test")
	var agree_hit: bool = _why.fight() and not _banner.calm()
	_check("WY2 one calm", agree_live and agree_after and calm_at_end and agree_hit,
		"live telegraph agrees (%s); after it ends (fight/calm) %s; calm 3.5 s on (%s); a hit agrees (%s)" % [agree_live, detail_calm, calm_at_end, agree_hit])
	_fresh()
	_card_calm()

	var empty_live: bool = WhyCallout.threat_live(self)
	var null_live: bool = WhyCallout.threat_live(null)
	var queued_threat := _threat()
	var live_before_queue: bool = WhyCallout.threat_live(self)
	queued_threat.queue_free()
	var count_while_queued: int = get_node_count_in_group(Threat.GROUP)
	var live_while_queued: bool = WhyCallout.threat_live(self)
	await process_frame
	_check("WhyCallout.threat_live fast-path and queued-for-deletion guard",
		not null_live and not empty_live and live_before_queue and count_while_queued == 1 and not live_while_queued,
		"null=%s empty=%s live=%s queued_count=%d queued_live=%s" % [null_live, empty_live, live_before_queue, count_while_queued, live_while_queued])

	var source := FileAccess.get_file_as_string("res://src/ui/why_callout.gd")
	var literal := RegEx.create_from_string("Color\\(\\s*[-0-9.]+\\s*,\\s*[-0-9.]+\\s*,\\s*[-0-9.]+")
	_check("WY2-7", literal.search(source) == null and not source.contains("Palette."),
		"why_callout.gd holds %s colour literal and %s Palette reference" % ["a" if literal.search(source) != null else "no", "a" if source.contains("Palette.") else "no"])

	print("why_callout_test: %s" % ["FAIL" if _failures > 0 else "PASS"])
	quit(1 if _failures > 0 else 0)
