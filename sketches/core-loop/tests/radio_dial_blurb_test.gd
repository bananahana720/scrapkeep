extends SceneTree

const RadioDial := preload("res://src/ui/radio_dial.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const Ink := preload("res://tests/support/ink.gd")

# PF-34 (w37 film 012): the swollen radio plate cut its station's blurb mid-word ("Moss's stock
# of the house band, played however th"). Every station's blurb wraps at a word onto at most
# BLURB_LINES lines, the last line ends inside the plate, and the swollen plate still ends inside
# the top band at the project's 1600 x 900.
# The chip is measured, never read from its constants: on every station, with and without a
# music credit on the air, at every frame of a dial turn (folded, growing, swollen, shrinking),
# the chip ends inside the top band, every word it draws sits inside it, and no two words meet.

var _t := preload("res://tests/support/t.gd").new("radio_dial_blurb_test")


class _Station:
	var line := "First tune"
	var read := {}

	func is_live() -> bool:
		return true

	func music_engine():
		return null

	func reading() -> Dictionary:
		return read if not read.is_empty() else {"line": line}


func _initialize() -> void:
	var font := UiFonts.bold()
	var line_h := font.get_height(UiTokens.CAPTION)
	var worst := 0
	var long := ""
	for id in RadioTakes.station_ids():
		var blurb := String(RadioTakes.station(id).get("blurb", ""))
		var lines := RadioDial.blurb_lines(blurb)
		if lines > worst:
			worst = lines
			long = blurb
	_t.check("planted: the longest blurb does not fit one line", font.get_string_size(long, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.CAPTION).x > RadioDial.SWOLLEN.x - 24.0, long)
	_t.check("every station's blurb fits its lines, wrapped at a word", worst >= 1 and worst <= RadioDial.BLURB_LINES, "%d lines: %s" % [worst, long])
	var bottom := RadioDial.BLURB_Y + (RadioDial.BLURB_LINES - 1) * line_h + font.get_descent(UiTokens.CAPTION)
	_t.check("the last blurb line ends inside the plate", bottom <= RadioDial.SWOLLEN.y, "line foot %.1f, plate %.1f" % [bottom, RadioDial.SWOLLEN.y])
	_turns.call_deferred()


# One dial turn per station, plain and credited, each stepped frame by frame from fold to fold
# at 60, 90 and 120 Hz.
func _turns() -> void:
	var credit := ""
	for tool in MusicCredit.TOOLS:
		var said := MusicCredit.name_line(MusicCredit.TOOLS[tool])
		if said.length() > credit.length():
			credit = said
	var top := ScreenRegions.rect("top", root.get_visible_rect().size)
	var worst := {"foot": 0.0, "where": ""}
	var bad: Array = []
	var frames := 0
	for hz in [60, 90, 120]:
		for credited in [false, true]:
			for id in RadioTakes.station_ids():
				var station := _Station.new()
				station.read = {"station": id, "call": "CALL", "dial": "88.1", "name": String(RadioTakes.station(id).get("name", id)),
					"line": "New signal: Lights On, Late Set", "color": "AMBER", "credit": credit if credited else ""}
				var dial := RadioDial.new()
				dial.deck = station
				root.add_child(dial)
				var dt: float = 1.0 / hz
				dial._process(dt)
				dial.swell()
				var swelled := false
				var named := false
				for i in ceili((RadioDial.SWELL + 2.0) * hz):
					dial._process(dt)
					frames += 1
					named = named or dial.credit_shown() == credit
					swelled = swelled or dial.size.y > RadioDial.FOLDED.y + 1.0
					var plate := Rect2(dial.position, dial.size)
					var where := "%s%s at %d Hz, %s" % [id, " credited" if credited else "", hz, plate]
					if plate.end.y > worst["foot"]:
						worst = {"foot": plate.end.y, "where": where}
					if not Ink.clear(Ink.rects(dial.drawn_texts()), Rect2(Vector2.ZERO, dial.size)):
						bad.append("%s words %s" % [where, Ink.rects(dial.drawn_texts())])
				if credited and not named:
					bad.append("%s never showed its credit" % id)
				if not swelled:
					bad.append("%s never swelled" % id)
				dial.free()
	_t.check("at every frame of a dial turn, plain or credited, the chip ends inside the top band", worst["foot"] <= top.end.y,
		"lowest foot %.1f at %s, band ends %.1f, %d frames" % [worst["foot"], worst["where"], top.end.y, frames])
	_t.check("and every word it draws sits inside it, no two meeting", bad.is_empty(), "%d bad: %s" % [bad.size(), bad.slice(0, 2)])
	_peek.call_deferred()


func _peek() -> void:
	var dial := RadioDial.new()
	var station := _Station.new()
	var crew := {"speaking": true}
	dial.hold_peek = func(): return crew.speaking
	dial.deck = station
	root.add_child(dial)
	await process_frame
	await process_frame
	station.line = "Next tune"
	var elapsed := 0.0
	var quiet := true
	while elapsed < RadioDial.PEEK + 0.2:
		await process_frame
		elapsed += dial.get_process_delta_time()
		quiet = quiet and not dial.visible and not dial.says()
	_t.check("an automatic song change stays folded through a long crew line", quiet)
	crew.speaking = false
	for i in 12:
		await process_frame
	_t.check("the waiting name gets its turn even after a full peek has passed", dial.says() and not dial.swollen())
	crew.speaking = true
	for i in 12:
		await process_frame
	_t.check("another line folds an automatic peek", not dial.says())
	dial.swell()
	_t.check("turning the dial yourself always opens it", dial.says() and dial.swollen())
	dial.free()
	quit(_t.verdict())
