# PLANT --plant-no-credit -> [the radio chip names a marked track's maker while it says the song]
extends SceneTree

const Game := preload("res://src/game.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const JukeboxPage := preload("res://src/ui/jukebox_page.gd")
const RadioPage := preload("res://src/ui/radio_page.gd")
const RadioDial := preload("res://src/ui/radio_dial.gd")
const MusicCreditLine := preload("res://src/ui/music_credit_line.gd")
const EndingSequence := preload("res://src/ui/ending_sequence.gd")
const HelpPage := preload("res://src/ui/help_page.gd")
const Profile := preload("res://src/core/profile.gd")
const Radio := preload("res://src/core/radio.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const Ink := preload("res://tests/support/ink.gd")
const T := preload("res://tests/support/t.gd")

# Music made with ACE Music v1 Flash ships only with the credit its licence asks for
# (licenses/ACE-Music-v1-Flash-Community-License.txt, section 3). A pack says which tool made it
# with "made_with" in its own manifest. Fixture packs stand in for assets/music_ace/: Furnace and
# one radio take are marked, Flood Gates is not, Round Arena names a tool the credits do not know.
#   - the credit follows the mark: a marked record or take credits ACE Music; unmarked, unknown
#     and synth-only ones carry none; a mark that is not a known tool's name (null, a number, an
#     empty string) reads as no mark without a script error, and the mark check flags it; every
#     real pack's mark names a known tool;
#   - NOTICE carries the agreement's own notice sentence, and the credit names and links what
#     the agreement asks;
#   - the closing credits name ACE Music under Music only when a pack on disk is marked;
#   - so does Help, in a credit that stays on every help page and never scrolls away, and whose
#     words count on their own under WordBudget.LICENCE_CAP, never toward the page's cap;
#   - the jukebox and the radio page show a credit, no smaller than their notes, for a marked
#     track on the deck or in focus, and none for an unmarked one, in a row that holds its height;
#   - on all three the credit is a link at least 44 px tall that takes focus, wears the focus
#     ring, and opens its address with a click, Enter or the pad's confirm;
#   - the radio chip in play carries no credit; handed one, the dial draws it by its meter,
#     folded, speaking or swollen, never taller for it;
#   - the cards for a found record or take carry its credit on their second line, two lines in
#     all, and an unmarked one's do not.
# PLANT --plant-plain-packs -> [the jukebox credits a marked record on the deck]

const MARKED := "res://tests/fixtures/music_credit/marked"
const PLAIN := "res://tests/fixtures/music_credit/plain"
const ODD := "res://tests/fixtures/music_credit/odd"
const ODD_PACKS := ["null_mark", "number_mark", "empty_mark"]
const CREDITED := "brindle-p2-furnace"
const TAKE := "take-admirals-ballroom"
const UNMARKED := "event-flood"
const STRANGER := "event-arena"
const ACE := "ace-music-v1-flash"
const STORE := "user://music_credit_test/"

var _t := T.new("music_credit_test")
var _errors := ErrorLog.new()
var _game
var _line := ""
var _name_line := ""
var _about := ""


func _initialize() -> void:
	_use(PLAIN if T.plant_active("--plant-plain-packs") else MARKED)
	_line = MusicCredit.line(MusicCredit.TOOLS[ACE])
	_name_line = MusicCredit.name_line(MusicCredit.TOOLS[ACE])
	_about = MusicCredit.about_line(MusicCredit.TOOLS[ACE])
	_data()
	_notice()
	_roll()
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _use(pack_root: String) -> void:
	MusicCredit.reset_for_tests()
	MusicCredit.pack_root = pack_root


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _data() -> void:
	_t.eq("a marked pack's record credits ACE Music", MusicCredit.line(MusicCredit.of_track(CREDITED)), _line)
	_t.eq("a marked pack's radio take credits ACE Music", MusicCredit.line(MusicCredit.of_track(TAKE)), _line)
	_t.check("an unmarked pack's record carries no credit", MusicCredit.of_track(UNMARKED).is_empty())
	_t.check("a pack marked with a tool the credits do not know carries no credit", MusicCredit.of_track(STRANGER).is_empty())
	_t.eq("Heavyweight resolves the miniboss pack", MusicCredit.manifest_of_track("miniboss"), MusicCredit.PACKS + "miniboss/manifest.json")
	var keep := MusicCredit.pack_root
	_use(ODD)
	OS.add_logger(_errors)
	var odd_read := ODD_PACKS.map(func(pack): return MusicCredit.made_with(MusicCredit.PACKS + pack + "/manifest.json"))
	OS.remove_logger(_errors)
	_t.check("a made_with that is null, a number or empty reads as no mark, with no script error",
		odd_read.all(func(tool): return tool == "") and _errors.count == 0, "%s, %d errors: %s" % [odd_read, _errors.count, _errors.first])
	_t.eq("and the mark check flags each of them", _faults().size(), ODD_PACKS.size())
	_use(MARKED)
	_t.eq("the mark check flags a tool the credits do not know, and passes a known one", _faults(), ["event_arena says \"a-tool-the-credits-do-not-know\""])
	_use("")
	var unknown := _faults()
	_t.check("every real pack's made_with names a tool the credits know", unknown.is_empty(), "%d packs, first %s" % [unknown.size(), unknown.slice(0, 3)])
	_use(keep)


func _faults() -> Array:
	var out := []
	for pack in MusicCredit.pack_folders():
		var fault := MusicCredit.mark_fault(MusicCredit.PACKS + pack + "/manifest.json")
		if fault != "":
			out.append("%s says %s" % [pack, fault])
	out.sort()
	return out


func _notice() -> void:
	var notice := String(MusicCredit.TOOLS[ACE]["notice"])
	var file := FileAccess.get_file_as_string("res://NOTICE")
	_t.check("NOTICE carries the notice sentence the agreement asks for", file.contains(notice))
	var agreement := RegEx.create_from_string("\\s+").sub(FileAccess.get_file_as_string("res://licenses/ACE-Music-v1-Flash-Community-License.txt"), " ", true)
	_t.check("the notice sentence is the agreement's own words", agreement.contains("\"%s\"" % notice))
	var credit: Dictionary = MusicCredit.TOOLS[ACE]
	_t.check("the credit shows and links what the agreement asks",
		agreement.contains("show the text \"%s\" linked to %s" % [credit["name"], credit["link"]])
		and agreement.contains("show the address \"%s\" in full" % credit["address"]))


func _roll() -> void:
	var text := EndingSequence.credits_text()
	var music := ""
	for block in text.split("\n\n"):
		if block.begins_with("Music\n"):
			music = block
	_t.check("the closing credits name ACE Music under Music", _name_line in music.split("\n"), music.replace("\n", " / "))
	_t.check("and keep the victory lap with it", EndingSequence.credits_text({"top_speed": 12.0}).contains(_name_line)
		and EndingSequence.credits_text({"top_speed": 12.0}).contains("Victory lap"))
	var keep := MusicCredit.pack_root
	_use(PLAIN)
	_t.eq("with no marked pack on disk the closing credits stay as written", EndingSequence.credits_text(), EndingSequence.CREDITS)
	_use(keep)


func _run() -> void:
	await _frames(3)
	DirAccess.make_dir_recursive_absolute(STORE)
	var profile := Profile.new(STORE.path_join("profile.json"))
	for id in [CREDITED, UNMARKED, TAKE]:
		profile.hear_tune(id)
	await _jukebox(profile)
	await _radio_page(profile)
	await _help()
	await _chip()
	await _cards()
	MusicCredit.reset_for_tests()
	for file in DirAccess.get_files_at(STORE):
		DirAccess.remove_absolute(STORE.path_join(file))
	DirAccess.remove_absolute(STORE)
	quit(_t.verdict())


func _legible(line: MusicCreditLine, note_px: int) -> bool:
	var px := line.link.get_theme_font_size("font_size")
	return px >= WordBudget.CAPTION_MIN_PX and px >= note_px and line.link.uri == String(MusicCredit.TOOLS[ACE]["link"])


# The credit as a player meets it: at least 44 px tall on screen, focusable with the focus ring,
# and opened by Enter and by the pad's confirm (each sent through the viewport, press and release).
func _pressable(page: String, line: MusicCreditLine) -> void:
	var link := line.link
	var rect := link.get_global_rect()
	var scale := link.get_global_transform_with_canvas().get_scale()
	_t.check("%s: the credit is a target at least 44 px tall" % page, rect.size.y * scale.y >= 44.0 and rect.size.x * scale.x >= 44.0, str(rect.size * scale))
	var ring := link.get_theme_stylebox("focus")
	_t.check("%s: the credit takes focus and wears the focus ring" % page, link.focus_mode == Control.FOCUS_ALL
		and ring is StyleBoxFlat and (ring as StyleBoxFlat).border_width_top >= UiTokens.FOCUS_EDGE)
	var opened := []
	link.opener = func(address: String) -> void: opened.append(address)
	link.grab_focus()
	await _frames(1)
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	var confirm := InputEventJoypadButton.new()
	confirm.button_index = JOY_BUTTON_A
	for event in [enter, confirm]:
		for down in [true, false]:
			var sent: InputEvent = event.duplicate()
			sent.pressed = down
			root.push_input(sent)
			await _frames(1)
	var address := String(MusicCredit.TOOLS[ACE]["link"])
	_t.eq("%s: Enter and the pad's confirm each open the credit's address" % page, opened, [address, address])


func _jukebox(profile) -> void:
	var page := JukeboxPage.new()
	root.add_child(page)
	page.refresh(profile, CREDITED)
	await _frames(1)
	_t.eq("the jukebox credits a marked record on the deck", page.credit_text(), _line)
	_t.check("its credit links to the address and reads no smaller than the note", _legible(page.credit_line, UiTokens.BODY))
	await _pressable("jukebox", page.credit_line)
	var row_h := page.credit_line.get_combined_minimum_size().y
	page.open_shelf(0)
	page.sleeve(UNMARKED).grab_focus()
	await _frames(1)
	_t.eq("a marked record on the deck keeps its credit while focus moves", page.credit_text(), _line)
	page.refresh(profile, UNMARKED)
	await _frames(1)
	_t.eq("an unmarked record on the deck, in focus, shows no credit", page.credit_text(), "")
	_t.eq("the credit row holds its height when empty", page.credit_line.get_combined_minimum_size().y, row_h)
	page.open_shelf(1)
	page.sleeve(CREDITED).grab_focus()
	await _frames(1)
	_t.eq("focusing a found marked record shows its credit", page.credit_text(), _line)
	var early := Profile.new(STORE.path_join("empty.json"))
	var _news := early.hear_tune("roam-1-1")
	page.refresh(early, "")
	page.open_shelf(1)
	page.open_fold("unheard")
	page.sleeve(CREDITED).grab_focus()
	await _frames(1)
	var _held := _t.eq("a marked record not found yet can take the focus", page.focused_id(), CREDITED)
	_t.eq("a marked record not found yet shows no credit", page.credit_text(), "")
	page.queue_free()


func _radio_page(profile) -> void:
	var radio := Radio.new()
	radio.add_to(0, CREDITED)
	radio.add_to(0, UNMARKED)
	radio.station = Radio.MIXTAPE
	radio.track = CREDITED
	var page := RadioPage.new()
	root.add_child(page)
	page.refresh(profile, radio)
	await _frames(1)
	_t.eq("the radio page credits a marked track on the air", page.credit_text(), _line)
	_t.check("its credit links to the address and reads no smaller than the note", _legible(page.credit_line, UiTokens.BODY))
	await _pressable("radio page", page.credit_line)
	page.credit_line.link.grab_focus()
	page.refresh(profile, radio)
	_t.eq("a focused credit holds through a refresh", page.credit_text(), _line)
	radio.track = UNMARKED
	page.refresh(profile, radio)
	page.crate_row(UNMARKED).grab_focus()
	await _frames(1)
	_t.eq("an unmarked track on the air, in focus, shows no credit", page.credit_text(), "")
	page.crate_row(CREDITED).grab_focus()
	await _frames(1)
	_t.eq("focusing a marked track shows its credit", page.credit_text(), _line)
	page.queue_free()


func _help() -> void:
	var help := HelpPage.new()
	help.visible = false
	root.add_child(help)
	help.visible = true
	await _frames(1)
	_t.eq("Help credits ACE Music while a pack on disk is marked", help.credit_text(), _about)
	var line: MusicCreditLine = help.credits.get_child(0) if help.credits.get_child_count() == 1 else null
	_t.check("its credit links to the address and reads no smaller than its captions", line != null and _legible(line, UiTokens.BODY))
	if line != null:
		await _pressable("help", line)
	var with_credit := WordBudget.count(help)
	help.credits.visible = false
	var without := WordBudget.count(help)
	help.credits.visible = true
	_t.check("Help counts the credit as a licence line, under its own cap, apart from the page's words",
		with_credit.licence == WordBudget.words_in(_about) and with_credit.licence <= WordBudget.LICENCE_CAP
		and with_credit.hud == without.hud and without.licence == 0,
		"licence %d of %d, page %d with and %d without" % [with_credit.licence, WordBudget.LICENCE_CAP, with_credit.hud, without.hud])
	var stays := true
	var pages := 0
	while pages == 0 or help.page != 0:
		help.toggle_pictures()
		stays = stays and help.credits.is_visible_in_tree()
		pages += 1
	_t.check("the credit stays on every help page", stays and pages > 2, "%d pages" % pages)
	_t.check("and Help never scrolls it away", help.find_children("*", "ScrollContainer", true, false).is_empty())
	help.visible = false
	var keep := MusicCredit.pack_root
	_use(PLAIN)
	help.visible = true
	await _frames(1)
	_t.check("with no marked pack on disk Help shows no credit and keeps no row for it",
		help.credit_text() == "" and not help.credits.visible)
	_use(keep)
	help.queue_free()


func _chip() -> void:
	var deck = _game.radio_deck
	# The chip in play carries no credit, whatever is on the air: the credit lives on the radio
	# page, the jukebox, Help and the ending.
	deck.applied = {"play": "track", "id": CREDITED}
	var marked: Dictionary = deck.reading()
	_t.check("the radio deck puts no credit on the chip for a marked track", not marked.has("credit"), str(marked))
	deck.applied = {"play": "score", "why": "new_signal"}
	deck.cut_in = CREDITED
	var cut_in: Dictionary = deck.reading()
	_t.check("nor on a cut-in that names one", not cut_in.has("credit")
		and String(cut_in.get("line", "")).ends_with(String(RadioTakes.track(CREDITED)["name"])), str(cut_in))
	deck.cut_in = ""
	# The dial can still draw a credit it is handed.
	var plain := marked.duplicate()
	marked["credit"] = _name_line
	deck.applied = {}
	var stub := StubDeck.new()
	var dial := RadioDial.new()
	dial.deck = stub
	root.add_child(dial)
	stub.read = marked
	_settle(dial)
	_t.check("while the music plays on, the chip is away", not dial.visible and dial.credit_shown() == "", dial.credit_shown())
	marked["line"] = "A new song"
	if "--plant-no-credit" in OS.get_cmdline_user_args():
		marked.erase("credit")
	_settle(dial, RadioDial.PEEK - 1.0)
	_t.check("the radio chip names a marked track's maker while it says the song", dial.credit_shown() == _name_line and dial.says() and not dial.swollen(), dial.credit_shown())
	_t.check("by its meter, no taller than a plain speaking chip", dial.size.y <= RadioDial.CHIP.y + 0.5 and _clear(dial), "%s, words at %s" % [dial.size, Ink.rects(dial.drawn_texts())])
	_t.check("and counts it among its drawn words", _name_line in dial.contrast_words())
	dial.swell()
	_settle(dial, 1.0)
	_t.check("swollen, the chip keeps the credit, no taller than a plain swollen chip", dial.swollen() and dial.credit_shown() == _name_line
		and dial.size.y <= RadioDial.SWOLLEN.y + 0.5 and _clear(dial), "swollen %s, %s, words at %s" % [dial.swollen(), dial.size, Ink.rects(dial.drawn_texts())])
	_settle(dial)
	stub.read = plain
	# The change of line makes the chip speak once more, then it folds.
	_settle(dial, RadioDial.PEEK + 3.0)
	_t.eq("an unmarked track on the air leaves the chip without a credit", dial.credit_shown(), "")
	_t.check("and folded to its plain size", dial.size.distance_to(RadioDial.FOLDED) < 1.0, str(dial.size))
	dial.queue_free()


# Every word the chip draws sits inside the chip, and no two of them meet.
func _clear(dial) -> bool:
	return Ink.clear(Ink.rects(dial.drawn_texts()), Rect2(Vector2.ZERO, dial.size))


# Steps the chip, three seconds by default: past its 0.05 s redraw gate, its resize ease and a swell.
func _settle(dial, seconds := 3.0) -> void:
	for i in roundi(seconds / 0.05):
		dial._process(0.05)


func _cards() -> void:
	var hud = _game.hud
	var audio = _game.audio()
	audio.tune_heard.emit(CREDITED)
	audio.tune_heard.emit(UNMARKED)
	_game.radio_deck.find(TAKE)
	await _frames(1)
	var cards: Array = hud.tune_waiting() + hud.ach_toasts()
	var furnace := String(TuneRows.row(CREDITED)["name"])
	var flood := String(TuneRows.row(UNMARKED)["name"])
	var ballroom := String(RadioTakes.take(TAKE)["name"])
	_t.check("the found card for a marked record carries its credit on its second line", cards.any(func(c): return String(c).begins_with(furnace) and String(c).get_slice_count("\n") == 2 and String(c).ends_with(". " + _line)), str(cards).replace("\\n", " / "))
	_t.check("the found card for a marked radio take carries its credit on its second line", cards.any(func(c): return String(c).begins_with(ballroom) and String(c).get_slice_count("\n") == 2 and String(c).ends_with(". " + _line)), str(cards).replace("\\n", " / "))
	_t.check("the found card for an unmarked record does not", cards.any(func(c): return String(c).begins_with(flood) and not String(c).contains(String(MusicCredit.TOOLS[ACE]["name"]))), str(cards).replace("\\n", " / "))


class StubDeck:
	var read := {}

	func is_live() -> bool:
		return true

	func reading() -> Dictionary:
		return read

	func music_engine():
		return null


class ErrorLog:
	extends Logger
	var count := 0
	var first := ""

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			rationale: String, _editor_notify: bool, _error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1
		if first == "":
			first = rationale
