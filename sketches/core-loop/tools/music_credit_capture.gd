extends SceneTree

# Stills of every surface that shows the ACE Music credit, drawn on the real game: every Help page,
# the jukebox, the radio page, the radio chip and a found card in play, and the closing credits. Packs come
# from a fixture where Furnace and one radio take are marked made with ACE Music, so the credit
# shows without marking a real pack.
#   gamescope --backend headless -W 1920 -H 1080 -- godot --audio-driver Dummy --resolution 1920x1080
#     --path sketches/core-loop --script res://tools/music_credit_capture.gd -- --out=<absolute dir>

const Game := preload("res://src/game.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const Radio := preload("res://src/core/radio.gd")
const Intent := preload("res://src/movement/intent.gd")

const FIXTURE := "res://tests/fixtures/music_credit/marked"
const CREDITED := "brindle-p2-furnace"
const TAKE := "take-admirals-ballroom"
const UNMARKED := "event-flood"

var _out := ""
var _game
var _notes: Array[String] = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if DisplayServer.get_name() == "headless" or _out == "":
		printerr("music_credit_capture: needs a rendered display and -- --out=<absolute dir>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	root.content_scale_size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	MusicCredit.reset_for_tests()
	MusicCredit.pack_root = FIXTURE
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := _out.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	_notes.append(path)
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
	await _shot("01-jukebox-marked-on-deck")
	page.sleeve(CREDITED).pressed.emit()
	page.sleeve(UNMARKED).grab_focus()
	await _frames(20)
	print("music_credit_capture: jukebox credit unmarked '%s'" % page.credit_text())
	await _shot("02-jukebox-unmarked-in-focus")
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
	await _shot("03-radio-page-marked-in-focus")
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
	deck.tune(Radio.MIXTAPE)
	for i in 120:
		await process_frame
	var said: Dictionary = deck.reading()
	if String(said.get("track", "")) != CREDITED:
		_notes.append("radio did not air Furnace on its own (track '%s', line '%s'); planner paused with Furnace held on the deck for the chip and card stills" % [said.get("track", ""), said.get("line", "")])
		deck.set_process(false)
		deck.applied = {"play": "track", "id": CREDITED}
		await _frames(90)
	print("music_credit_capture: deck reading credit '%s'" % deck.reading().get("credit", ""))
	await _shot("04-radio-chip-marked-on-air")
	deck.find(TAKE)
	var hud = _game.hud
	for i in 900:
		await process_frame
		if not hud.ach_toasts().is_empty() and i > 30:
			await _frames(45)
			break
	print("music_credit_capture: card %s, waiting %s" % [hud.ach_toasts(), hud.tune_waiting()])
	await _shot("05-found-card-marked")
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
		await _shot("06-credits-roll-%02d" % int(at * 100))
	MusicCredit.reset_for_tests()
	for note in _notes:
		print("music_credit_capture: ", note)
	quit(0)
