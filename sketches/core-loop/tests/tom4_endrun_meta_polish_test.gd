extends SceneTree

const Game := preload("res://src/game.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const CodexBanner := preload("res://src/presentation/codex_banner.gd")
const EndingSequence := preload("res://src/ui/ending_sequence.gd")
const RadioPage := preload("res://src/ui/radio_page.gd")
const JukeboxPage := preload("res://src/ui/jukebox_page.gd")
const LogbookPage := preload("res://src/ui/logbook_page.gd")
const WorkOrdersPage := preload("res://src/ui/work_orders_page.gd")
const CompanionPanel := preload("res://src/ui/companion_panel.gd")
const Radio := preload("res://src/core/radio.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const Companion := preload("res://src/core/companion.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const OffscreenWindow := preload("res://tools/offscreen_window.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("tom4_endrun_meta_polish_test")
var _mutate := ""
var _capture_dir := ""
var _game


class AudioRecorder extends RefCounted:
	var calls: Array = []
	var drop := false

	func play(kind: String, db := 0.0, pitch := 1.0, bus := "SFX", sound_override := "", priority_override := -1) -> bool:
		if drop:
			return false
		calls.append({
			"kind": kind,
			"db": db,
			"pitch": pitch,
			"bus": bus,
			"sound": sound_override,
			"priority": priority_override,
		})
		return true

	func clear() -> void:
		calls.clear()

	func has_sound(sound_id: String, bus := "UI") -> bool:
		return calls.any(func(c: Dictionary): return c["sound"] == sound_id and c["bus"] == bus)


func _initialize() -> void:
	OffscreenWindow.apply(root)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mutate="):
			_mutate = arg.trim_prefix("--mutate=")
		elif arg.begins_with("--capture-dir="):
			_capture_dir = arg.trim_prefix("--capture-dir=")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _set_reduced_motion(on: bool) -> void:
	if _mutate == "ignore-reduced-motion" and on:
		UiTokens.reduced_motion = false
		return
	UiTokens.reduced_motion = on


func _recorder() -> AudioRecorder:
	var rec := AudioRecorder.new()
	rec.drop = _mutate == "silent-click"
	return rec


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await _frames(5)
	_game.ctx.calm = true

	await _test_codex_banner()
	await _test_ending_sequence()
	await _test_radio_page()
	await _test_jukebox_page()
	await _test_logbook_page()
	await _test_work_orders_page()
	await _test_companion_panel()
	if _capture_dir != "":
		await _capture_stills(_capture_dir)

	UiTokens.reduced_motion = false
	EndingSequence.reset_for_tests()
	if is_instance_valid(_game):
		_game.free()
	quit(_t.verdict())


func _save_shot(dir: String, filename: String) -> void:
	await _frames(4)
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(dir.path_join(filename))


func _capture_stills(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var tag := "1080p" if root.size.y >= 1000 else "720p"
	var layer := CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.1, 0.11, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)

	# 1. RadioPage with active OnAirMeter + highlighted playing TrackRow.
	UiTokens.reduced_motion = true
	var radio_page := RadioPage.new()
	radio_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(radio_page)
	var profile = _game.ctx.profile
	var radio := Radio.new()
	var takes := RadioTakes.take_ids()
	for i in mini(4, takes.size()):
		profile.hear_tune(takes[i])
	radio.mixtapes[0]["ids"] = [takes[0], takes[1]]
	radio.station = Radio.MIXTAPE
	radio.track = takes[0]
	radio_page.refresh(profile, radio)
	radio_page.visible = true
	await _save_shot(dir, "radio_page_%s.png" % tag)
	radio_page.queue_free()

	# 2. CodexBanner settled cleanly under reduced_motion.
	var banner := CodexBanner.new()
	banner.cards = true
	layer.add_child(banner)
	var clock_ms := [5000]
	banner.now_ms = func(): return clock_ms[0]
	banner.show_discovery("Spillway Log", "lore", "Waterline marks from the first shift.", "Found", "capture_card_1")
	await _save_shot(dir, "codex_banner_%s.png" % tag)
	banner.queue_free()

	# 3. EndingSequence static credits cut over crater overlook under reduced_motion.
	var seq := EndingSequence.new()
	layer.add_child(seq)
	seq.start(_game, {}, false)
	seq.set_process(false)
	seq.elapsed = EndingSequence.WORLD_SECONDS * 3.0 + 2.0
	seq.advance(0.0)
	await _save_shot(dir, "ending_reduced_motion_%s.png" % tag)
	seq.cancel()
	seq.queue_free()
	layer.queue_free()
	UiTokens.reduced_motion = false


func _test_codex_banner() -> void:
	var rec := _recorder()
	var banner := CodexBanner.new()
	banner.audio = rec
	var clock_ms := [1000]
	banner.now_ms = func(): return clock_ms[0]
	root.add_child(banner)

	_set_reduced_motion(false)
	banner.show_discovery("Relay Shard", "synergy", "Arc links jump twice.", "New synergy", "test_banner_1")
	_t.check("codex banner plays found_chime on UI bus", rec.has_sound("found_chime", "UI"), str(rec.calls))
	var rest_x: float = banner.rest_position().x
	_t.check("codex banner starts offscreen when motion enabled", banner._panel.position.x > rest_x + 1.0, str(banner._panel.position))
	clock_ms[0] = 1170
	banner._process(0.016)
	_t.check("codex banner overshoots during slide-in when motion enabled", banner._panel.position.x < rest_x, "%s vs %s" % [banner._panel.position.x, rest_x])
	banner.dismiss(true)

	rec.clear()
	banner.cards = true
	_set_reduced_motion(true)
	clock_ms[0] = 2000
	banner.show_discovery("Spillway Log", "lore", "Waterline marks from the first shift.", "Found", "test_card_1")
	_t.check("codex card plays lore_found on UI bus", rec.has_sound("lore_found", "UI"), str(rec.calls))
	var rest_rm: Vector2 = banner.rest_position()
	_t.check("codex reduced_motion settles immediately at rest_position with alpha 1",
		banner._panel.position.is_equal_approx(rest_rm) and is_equal_approx(banner._panel.modulate.a, 1.0),
		"%s vs %s a=%s" % [banner._panel.position, rest_rm, banner._panel.modulate.a])
	clock_ms[0] = 2170
	banner._process(0.016)
	_t.check("codex reduced_motion never overshoots mid-in-time",
		banner._panel.position.is_equal_approx(rest_rm),
		"%s vs %s" % [banner._panel.position, rest_rm])

	UiTokens.reduced_motion = false
	banner.free()


func _test_ending_sequence() -> void:
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(3)
	for world in StageDefs.worlds():
		_game.flow.enter_stage(StageDefs.first_of(world), Vector3.ZERO, false)
	await _frames(2)

	var seq := EndingSequence.new()
	root.add_child(seq)
	seq.start(_game, {}, false)
	seq.set_process(false)

	_set_reduced_motion(false)
	seq.elapsed = 1.0
	seq.advance(0.0)
	var cam_a: Vector3 = seq.camera.position
	seq.elapsed = 10.0
	seq.advance(0.0)
	var cam_b: Vector3 = seq.camera.position
	_t.check("ending flyover camera sweeps when motion enabled", cam_a.distance_to(cam_b) > 1.0, "%s -> %s" % [cam_a, cam_b])

	_set_reduced_motion(true)
	seq.elapsed = 0.2
	seq.advance(0.0)
	var rm_cam_a: Vector3 = seq.camera.position
	var rm_cut_a: float = seq._cut.color.a
	seq.elapsed = 6.0
	seq.advance(0.0)
	var rm_cam_b: Vector3 = seq.camera.position
	var rm_copy_a: float = seq._copy.modulate.a
	seq.elapsed = 11.7
	seq.advance(0.0)
	var rm_cam_c: Vector3 = seq.camera.position
	_t.check("ending reduced_motion holds flyover camera steady",
		rm_cam_a.is_equal_approx(rm_cam_b) and rm_cam_b.is_equal_approx(rm_cam_c),
		"%s / %s / %s" % [rm_cam_a, rm_cam_b, rm_cam_c])
	_t.check("ending reduced_motion uses static cut without black fade wash",
		is_zero_approx(rm_cut_a) and is_equal_approx(rm_copy_a, 1.0),
		"cut=%s copy=%s" % [rm_cut_a, rm_copy_a])

	# Crater drop and credits scroll under reduced_motion vs normal motion.
	seq.elapsed = EndingSequence.WORLD_SECONDS * 3.0 + 1.0
	seq.advance(0.0)
	var rm_crater_a: Vector3 = seq.camera.position
	var rm_credits_y_a: float = seq._credits.position.y
	seq.elapsed = EndingSequence.WORLD_SECONDS * 3.0 + 3.0
	seq.advance(0.0)
	var rm_crater_b: Vector3 = seq.camera.position
	var rm_credits_y_b: float = seq._credits.position.y
	_t.check("ending reduced_motion holds crater camera at static overlook",
		rm_crater_a.is_equal_approx(EndingSequence.CRATER_CAM_TO) and rm_crater_a.is_equal_approx(rm_crater_b),
		"%s / %s" % [rm_crater_a, rm_crater_b])
	_t.check("ending reduced_motion holds credits static within a page",
		is_equal_approx(rm_credits_y_a, rm_credits_y_b),
		"%s vs %s" % [rm_credits_y_a, rm_credits_y_b])

	_set_reduced_motion(false)
	seq.elapsed = EndingSequence.WORLD_SECONDS * 3.0 + 1.0
	seq.advance(0.0)
	var norm_crater_a: Vector3 = seq.camera.position
	var norm_credits_y_a: float = seq._credits.position.y
	seq.elapsed = EndingSequence.WORLD_SECONDS * 3.0 + 9.0
	seq.advance(0.0)
	var norm_crater_b: Vector3 = seq.camera.position
	var norm_credits_y_b: float = seq._credits.position.y
	_t.check("ending normal motion drops crater camera and scrolls credits",
		norm_crater_a.distance_to(norm_crater_b) > 5.0 and absf(norm_credits_y_a - norm_credits_y_b) > 20.0,
		"crater %s->%s credits %s->%s" % [norm_crater_a, norm_crater_b, norm_credits_y_a, norm_credits_y_b])

	seq.cancel()
	seq.free()


func _test_radio_page() -> void:
	var rec := _recorder()
	var page := RadioPage.new()
	page.audio = rec
	page.visible = false
	root.add_child(page)

	var profile = _game.ctx.profile
	var radio := Radio.new()
	var takes := RadioTakes.take_ids()
	profile.hear_tune(takes[0])
	profile.hear_tune(takes[1])
	radio.mixtapes[0]["ids"] = [takes[0]]
	radio.station = Radio.LIVE
	page.refresh(profile, radio)
	_t.check("radio on_air indicator is off when not on mixtape", not page.on_air.live)

	radio.station = Radio.MIXTAPE
	radio.track = takes[0]
	page.refresh(profile, radio)
	_t.check("radio on_air indicator is live when tuned to mixtape", page.on_air.live)
	_t.check("radio active TrackRow reflects playing state", page.tape_row(takes[0]).playing)

	_set_reduced_motion(true)
	page.on_air.set_live(true, takes[0])
	var phase_before: float = page.on_air.phase
	page.on_air._process(0.5)
	_t.check("radio OnAirMeter holds static phase under reduced_motion", is_equal_approx(page.on_air.phase, phase_before))
	page.visible = true
	_t.check("radio open transition settles immediately under reduced_motion", is_equal_approx(page.modulate.a, 1.0))

	page.visible = false
	_set_reduced_motion(false)
	page.visible = true
	_t.check("radio open transition animates when motion enabled", page.modulate.a < 1.0, str(page.modulate.a))

	rec.clear()
	page.crate_row(takes[1]).pressed.emit()
	_t.check("radio track click plays menu_confirm", rec.has_sound("menu_confirm", "UI"), str(rec.calls))
	rec.clear()
	page.back.pressed.emit()
	_t.check("radio back click plays menu_back", rec.has_sound("menu_back", "UI"), str(rec.calls))

	UiTokens.reduced_motion = false
	page.free()


func _test_jukebox_page() -> void:
	var rec := _recorder()
	var page := JukeboxPage.new()
	page.audio = rec
	page.visible = false
	root.add_child(page)

	var profile = _game.ctx.profile
	var first_id: String = TuneRows.ids()[0]
	var second_id: String = TuneRows.ids()[1]
	profile.hear_tune(first_id)
	page.refresh(profile, first_id, 1, false)

	_set_reduced_motion(true)
	page.visible = true
	_t.check("jukebox open transition settles immediately under reduced_motion", is_equal_approx(page.modulate.a, 1.0))
	page.deck.arm = 0.0
	var turn_before: float = page.deck.turn
	page.deck._process(0.5)
	_t.check("jukebox turntable snaps arm and skips spin under reduced_motion",
		is_equal_approx(page.deck.arm, 1.0) and is_equal_approx(page.deck.turn, turn_before),
		"arm=%s turn=%s" % [page.deck.arm, page.deck.turn])

	_set_reduced_motion(false)
	page.deck._process(0.5)
	_t.check("jukebox turntable spins when motion enabled", page.deck.turn != turn_before)

	rec.clear()
	page.sleeve(first_id).pressed.emit()
	_t.check("jukebox found sleeve click plays menu_confirm", rec.has_sound("menu_confirm", "UI"), str(rec.calls))
	rec.clear()
	page.detent_button(0).pressed.emit()
	_t.check("jukebox detent click plays menu_move", rec.has_sound("menu_move", "UI"), str(rec.calls))
	rec.clear()
	page.back.pressed.emit()
	_t.check("jukebox back click plays menu_back", rec.has_sound("menu_back", "UI"), str(rec.calls))
	if not profile.has_tune(second_id):
		rec.clear()
		page.sleeve(second_id).pressed.emit()
		_t.check("jukebox unfound sleeve click plays menu_back", rec.has_sound("menu_back", "UI"), str(rec.calls))

	UiTokens.reduced_motion = false
	page.free()


func _test_logbook_page() -> void:
	var rec := _recorder()
	var page := LogbookPage.new()
	page.audio = rec
	page.visible = false
	root.add_child(page)
	page.refresh(_game.codex, _game.ctx.profile, false, [])

	_set_reduced_motion(true)
	page.visible = true
	_t.check("logbook open transition settles immediately under reduced_motion", is_equal_approx(page.modulate.a, 1.0))

	rec.clear()
	page.show_tab("arcs")
	_t.check("logbook tab switch plays menu_move", rec.has_sound("menu_move", "UI"), str(rec.calls))
	if not page.arc_rows.is_empty():
		rec.clear()
		var btn: Button = page.arc_rows.values()[0]
		btn.pressed.emit()
		_t.check("logbook row click plays menu_confirm", rec.has_sound("menu_confirm", "UI"), str(rec.calls))
	rec.clear()
	page.back.pressed.emit()
	_t.check("logbook back click plays menu_back", rec.has_sound("menu_back", "UI"), str(rec.calls))

	UiTokens.reduced_motion = false
	page.free()


func _test_work_orders_page() -> void:
	var rec := _recorder()
	var page := WorkOrdersPage.new()
	page.audio = rec
	page.visible = false
	root.add_child(page)
	page.refresh(_game.ctx.profile, false)

	_set_reduced_motion(true)
	page.visible = true
	_t.check("work orders open transition settles immediately under reduced_motion", is_equal_approx(page.modulate.a, 1.0))

	rec.clear()
	page.show_tab("licenses")
	_t.check("work orders tab switch plays menu_move", rec.has_sound("menu_move", "UI"), str(rec.calls))
	page.show_tab("orders")
	var offers := WorkOrders.shift_offers(_game.ctx.profile, 0, false)
	if not offers.is_empty():
		rec.clear()
		page.press_order(String(offers[0]))
		_t.check("work orders pin/unpin plays menu_confirm", rec.has_sound("menu_confirm", "UI"), str(rec.calls))
	rec.clear()
	page.back.pressed.emit()
	_t.check("work orders back click plays menu_back", rec.has_sound("menu_back", "UI"), str(rec.calls))

	UiTokens.reduced_motion = false
	page.free()


func _test_companion_panel() -> void:
	var rec := _recorder()
	var panel := CompanionPanel.new()
	panel.audio = rec
	panel.setup(_game)
	root.add_child(panel)

	var m := Companion.new()
	m.acquire("primer_coil")
	m.acquire("primer_mesh")
	m.acquire("ram_prow")
	_game.run.companion = m.to_dict()

	_set_reduced_motion(true)
	rec.clear()
	_t.check("companion panel opens with owned pieces", panel.open())
	_t.check("companion panel open plays menu_confirm", rec.has_sound("menu_confirm", "UI"), str(rec.calls))
	_t.check("companion panel open settles immediately under reduced_motion",
		is_equal_approx(panel._column.modulate.a, 1.0) and is_equal_approx(panel._veil.modulate.a, 1.0))

	rec.clear()
	panel.step(1)
	_t.check("companion panel step plays menu_move", rec.has_sound("menu_move", "UI"), str(rec.calls))

	rec.clear()
	panel.pick(0)
	_t.check("companion panel valid seat plays menu_confirm", rec.has_sound("menu_confirm", "UI"), str(rec.calls))

	rec.clear()
	panel.pick(1)
	_t.check("companion panel same-family refusal plays menu_back", rec.has_sound("menu_back", "UI"), str(rec.calls))

	rec.clear()
	panel.empty_sockets()
	_t.check("companion panel empty_sockets plays menu_back", rec.has_sound("menu_back", "UI"), str(rec.calls))

	rec.clear()
	panel.close()
	_t.check("companion panel close plays menu_back", rec.has_sound("menu_back", "UI"), str(rec.calls))

	_set_reduced_motion(false)
	panel.open()
	_t.check("companion panel open animates when motion enabled", panel._column.modulate.a < 1.0, str(panel._column.modulate.a))
	panel.close()

	UiTokens.reduced_motion = false
	panel.free()
