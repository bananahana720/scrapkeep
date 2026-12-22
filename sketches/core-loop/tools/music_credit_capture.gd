extends SceneTree

# Stills of every surface that shows the ACE Music credit, drawn on the real game at its own canvas
# scaling: every Help page and its credit link in focus, the jukebox and the radio page with a marked
# track and the link in focus, the radio chip folded, mid-swell and swollen with a found card and a
# wide toast up, a "New signal" cut-in to a marked track, and the closing credits. Packs come from a
# fixture where Furnace and one radio take are marked made with ACE Music, so the credit shows
# without marking a real pack. The marked track is held on the air for every play still.
#   gamescope --backend headless -W 1280 -H 720 -- godot --audio-driver Dummy --resolution 1280x720
#     --path sketches/core-loop --script res://tools/music_credit_capture.gd -- --out=<absolute dir>

const Game := preload("res://src/game.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const Radio := preload("res://src/core/radio.gd")
const Intent := preload("res://src/movement/intent.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")

const FIXTURE := "res://tests/fixtures/music_credit/marked"
const CREDITED := "brindle-p2-furnace"
const TAKE := "take-admirals-ballroom"
const UNMARKED := "event-flood"

var _out := ""
var _game
var _notes: Array[String] = []
# What the radio deck is held to on every frame of the play stills: the plan it has applied, the
# score tune it names as cut in, and whether a wide toast is kept up.
var _air := {}
var _cut_in := ""
var _toast_up := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if DisplayServer.get_name() == "headless" or _out == "":
		printerr("music_credit_capture: needs a rendered display and -- --out=<absolute dir>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	MusicCredit.reset_for_tests()
	MusicCredit.pack_root = FIXTURE
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	process_frame.connect(_hold)
	_run.call_deferred()


# The audio drops the radio's hold when the score takes the air, and that clears the deck's plan; the
# play stills put it back before any node reads it this frame.
func _hold() -> void:
	if _air.is_empty():
		return
	var deck = _game.radio_deck
	deck.applied = _air
	deck.cut_in = _cut_in
	if _toast_up and _game.hud.toast_texts().is_empty():
		_game.hud.toast("A pick with a cast time spends nothing if a knock or a second press stops it.")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := _out.path_join(name + ".png")
	image.save_png(path)
	_notes.append("%s (%dx%d)" % [path, image.get_width(), image.get_height()])
	print("music_credit_capture: wrote ", path)


func _put_in(id: String) -> void:
	var hub = _game.camp_hub
	var toward: Vector3 = hub.root.global_position - hub.zone_position(id)
	toward.y = 0.0
	var at: Vector3 = hub.zone_position(id) + toward.normalized() * 1.5
	at.y = 1.3
	_game.player.reset_to(at)
	_game.player.body().global_position = at
	for i in 4:
		await physics_frame


func _link(scope: Node) -> Control:
	for link in scope.find_children("CreditLink", "", true, false):
		if (link as Control).is_visible_in_tree():
			return link
	return null


func _focus_link(scope: Node, label: String) -> void:
	var link := _link(scope)
	if link == null:
		_notes.append("%s: no credit link shown" % label)
		return
	link.grab_focus()
	await _frames(12)
	print("music_credit_capture: %s link '%s' %s focused %s" % [label, link.text, link.get_global_rect(), link.has_focus()])


func _corner(label: String) -> void:
	var hud = _game.hud
	var dial = _game.radio_deck.dial
	print("music_credit_capture: %s chip %s credit '%s' swollen %s, corner %s, toasts %s %s, card %s waiting %s" % [label,
		dial.size, dial.credit_shown(), dial.swollen(), hud.corner_rects(), hud.piece_rects()["toasts"][0],
		hud.toast_texts(), hud.ach_toasts(), hud.tune_waiting()])


func _run() -> void:
	await _frames(30)
	var profile = _game.ctx.profile
	for id in [CREDITED, UNMARKED, "roam-1-1", "boss-brindle"]:
		profile.hear_tune(id)
	var screens = _game.screens
	_game.screen_key(KEY_H)
	await _frames(30)
	var help = _game.find_child("HelpPage", true, false)
	print("music_credit_capture: help credit '%s'" % help.credit_text())
	var page_index := 0
	while page_index == 0 or help.page != 0:
		await _shot("00-help-page-%d" % page_index)
		help.page_button.pressed.emit()
		await _frames(20)
		page_index += 1
	await _focus_link(help, "help")
	await _shot("01-help-link-focused")
	_game.screen_key(KEY_H)
	await _frames(10)
	_game.screen_key(KEY_K)
	await _frames(10)
	await _put_in("jukebox")
	_game.screen_key(KEY_J)
	await _frames(20)
	var page = screens.jukebox_page()
	page.sleeve(CREDITED).grab_focus()
	page.sleeve(CREDITED).pressed.emit()
	await _frames(30)
	print("music_credit_capture: jukebox credit '%s'" % page.credit_text())
	await _focus_link(page, "jukebox")
	await _shot("02-jukebox-marked-on-deck-link-focused")
	page.sleeve(CREDITED).grab_focus()
	page.sleeve(CREDITED).pressed.emit()
	page.sleeve(UNMARKED).grab_focus()
	await _frames(20)
	print("music_credit_capture: jukebox credit unmarked '%s'" % page.credit_text())
	await _shot("03-jukebox-unmarked-in-focus")
	_game.screen_key(KEY_J)
	await _frames(10)

	var radio = _game.radio_deck.radio
	radio.add_to(0, CREDITED)
	radio.add_to(0, UNMARKED)
	await _put_in("radio")
	_game.screen_key(KEY_R)
	await _frames(20)
	var rpage = screens.radio_page()
	rpage.crate_row(CREDITED).grab_focus()
	await _frames(20)
	print("music_credit_capture: radio page credit '%s'" % rpage.credit_text())
	await _focus_link(rpage, "radio page")
	await _shot("04-radio-page-marked-link-focused")
	_game.screen_key(KEY_R)
	await _frames(10)
	_game.screen_key(KEY_K)
	await _frames(10)

	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(240)
	var deck = _game.radio_deck
	var dial = deck.dial
	var hud = _game.hud
	deck.set_process(false)
	radio.station = Radio.MIXTAPE
	radio.track = CREDITED
	_air = {"play": "track", "id": CREDITED, "why": "on_air"}
	while dial.swollen():
		await process_frame
	await _frames(60)
	print("music_credit_capture: deck reading '%s', credit '%s'" % [deck.reading().get("track", ""), deck.reading().get("credit", "")])
	hud.clear_achievement_toasts()
	_toast_up = true
	var take := RadioTakes.take(TAKE)
	hud.take_found(String(take["name"]), Radio.station_name(String(take["station"])), String(take["tier"]),
		MusicCredit.line(MusicCredit.of_track(TAKE)))
	for i in 900:
		await process_frame
		if not hud.ach_toasts().is_empty() and hud.corner_rects().any(func(r): return r["name"] == "plate"):
			break
	await _frames(45)
	_corner("folded")
	await _shot("05-chip-folded-card-toast")
	dial.swell()
	var folded_h: float = dial.FOLDED.y
	var swollen_h: float = dial.target_size().y
	while dial.size.y < folded_h + (swollen_h - folded_h) * 0.35:
		await process_frame
	_corner("mid-swell")
	await _shot("06-chip-mid-swell-card-toast")
	while not dial.size.is_equal_approx(dial.target_size()):
		await process_frame
	await _frames(10)
	_corner("swollen")
	await _shot("07-chip-swollen-card-toast")
	while dial.swollen() or hud.ach_toasts().is_empty():
		await process_frame
	await _frames(30)
	_corner("folded again")
	await _shot("08-chip-folded-card-back")
	_toast_up = false
	hud.clear_achievement_toasts()
	hud.clear_toasts()

	_air = {"play": "score", "id": "", "why": "new_signal"}
	_cut_in = CREDITED
	await _frames(20)
	dial.swell()
	while not dial.size.is_equal_approx(dial.target_size()):
		await process_frame
	await _frames(10)
	print("music_credit_capture: cut-in reading line '%s', credit '%s'" % [deck.reading().get("line", ""), deck.reading().get("credit", "")])
	_corner("new signal")
	await _shot("09-new-signal-cut-in-marked")
	_air = {}
	_cut_in = ""
	deck.cut_in = ""
	deck.set_process(true)

	var lap := {"top_speed": 41.0, "best_air": 2.4, "rim_laps": 3}
	var layer := CanvasLayer.new()
	layer.layer = 10
	root.add_child(layer)
	var seq = (load("res://src/ui/ending_sequence.gd") as Script).new()
	layer.add_child(seq)
	var began := Time.get_ticks_usec()
	seq.start(_game, lap)
	print("music_credit_capture: ending start took %d usec" % (Time.get_ticks_usec() - began))
	for at in [0.3, 0.42, 0.54]:
		seq.elapsed = seq.WORLD_SECONDS * 3.0 + at * seq.CREDITS_SECONDS
		seq.advance(0.0)
		await _frames(4)
		await _shot("10-credits-roll-%02d" % int(at * 100))
	MusicCredit.reset_for_tests()
	for note in _notes:
		print("music_credit_capture: ", note)
	quit(0)
