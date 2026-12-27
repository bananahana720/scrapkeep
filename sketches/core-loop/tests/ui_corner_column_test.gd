# PLANT --plant-no-credit -> [C7 a marked chip, folded, carries its credit]
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const T := preload("res://tests/support/t.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")

# The top-right corner holds the radio chip in play, and the unlock plate (achievement, record,
# radio take) and the field note pill once the run is over or on a menu: an unlock note never comes
# up over play. They were pinned to fixed heights in one corner: a plate drew over the chip, and the
# pill landed on a two-line plate's second line. C1: in play the chip is alone and the plate and the
# pill wait. C2: each piece ends inside the screen's right edge. C3: on a menu, where the chip is
# away, the plate takes the top slot. C4: the plate, two lines tall, ends inside the top band
# (screen_regions.gd). C5: after the run the plate and the pill each come up, one at a time: the plate on the
# end page, and the pill, which asks for a key that page does not answer, once it is left.
# C7: a marked track on the air. The chip carries its credit folded and swollen, and on every frame
# of a dial turn, with a wide toast up, stays inside the top band and clear of the toast column.

var _t := T.new("ui_corner_column_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	await physics_frame
	# The corner, not a fight: plates wait out a warden fight (entrance_closeup_test O3).
	game.ctx.calm = true
	var hud = game.hud
	var screen: Vector2 = root.get_visible_rect().size

	hud.take_found("Lights On, Late Set", "Moss's Back Room", "b-side")
	await _frames(4)
	var menu: Array = hud.corner_rects()
	_t.check("C3 on a menu the plate is alone in the top slot", menu.size() == 1 and menu[0]["name"] == "plate"
			and is_equal_approx(menu[0]["rect"].position.y, hud.ACH_TOP), str(menu))
	hud.clear_achievement_toasts()

	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.source = Intent.Scripted.new()
	await _frames(4)
	# The cold open has the floor first (plates and the pill wait for a flourish's reading matter); this is about the corner.
	game.presentation.flourish.stop_all()
	hud.take_found("Lights On, Late Set", "Moss's Back Room", "b-side")
	game.codex.lore_found.emit("lore.spillway.note.shift")
	var bound: float = ScreenBusy.SETTLE + hud.ACH_TOTAL + hud.LORE_TOTAL + 1.0
	var waited := 0.0
	var early: Array = []
	while waited < bound:
		await process_frame
		waited += game.get_process_delta_time()
		early.append_array(hud.corner_rects().map(func(r): return r["name"]).filter(func(n): return n != "chip"))
	_t.check("C1 in play no plate or pill comes up; both wait for the run's end", early.is_empty() and not hud.tune_waiting().is_empty(),
		"came up %s, %d take waiting" % [early.slice(0, 3), hud.tune_waiting().size()])

	await _marked(game, screen)

	game.flow.end_run_summary(false)
	var with_plate: Array = []
	var with_pill: Array = []
	var together := false
	var pill_on_page := false
	waited = 0.0
	bound = ScreenBusy.SETTLE * 2.0 + hud.ACH_TOTAL * float(hud.tune_waiting().size() + hud.ach_waiting().size() + 1) + hud.LORE_TOTAL + 2.0
	while waited < bound and (with_plate.is_empty() or with_pill.is_empty()):
		await process_frame
		waited += game.get_process_delta_time()
		var now: Array = hud.corner_rects()
		var now_names: Array = now.map(func(r): return r["name"])
		together = together or (now_names.has("plate") and now_names.has("pill"))
		if now_names == ["plate"] and with_plate.is_empty():
			with_plate = now
		if now_names == ["pill"] and with_pill.is_empty():
			with_pill = now
		if game.flow.state_name() == "summary":
			pill_on_page = pill_on_page or now_names.has("pill")
			if not with_plate.is_empty():
				game.flow.show_title()
	_t.check("C5 after the run the plate and the pill each come up, one at a time", not with_plate.is_empty() and not with_pill.is_empty() and not together,
		"plate %s, pill %s, together %s, %.2f s of %.2f" % [with_plate, with_pill, together, waited, bound])
	_t.check("C5 the pill stays off the end page", not pill_on_page and not with_plate.is_empty(), "pill on the page %s" % pill_on_page)
	for rects in [with_plate, with_pill]:
		var what: String = rects[0]["name"] if rects.size() == 1 else "none"
		var rect: Rect2 = rects[0]["rect"] if rects.size() == 1 else Rect2()
		_t.check("C2 the %s ends inside the screen" % what, rect.size.x > 1.0 and rect.end.x <= screen.x and rect.position.x >= 0.0, str(rects))
	var band: Rect2 = ScreenRegions.rect("top", screen)
	var plate_end: float = with_plate[0]["rect"].end.y if with_plate.size() == 1 else INF
	_t.check("C4 a two-line plate ends inside the top band", plate_end <= band.end.y, "plate ends %.1f, band ends %.1f" % [plate_end, band.end.y])
	quit(_t.verdict())


func _marked(game, screen: Vector2) -> void:
	var hud = game.hud
	var dial = game.radio_deck.dial
	var credit := MusicCredit.name_line(MusicCredit.TOOLS["ace-music-v1-flash"])
	while dial.swollen():
		await process_frame
	dial.deck = _Marked.new(game.radio_deck, credit)
	var band: Rect2 = ScreenRegions.rect("top", screen)
	var seen := {"folded": false, "swollen": false}
	var faults: Array = []
	var lowest := 0.0
	var toast_rect := Rect2()
	var waited := 0.0
	while waited < dial.SWELL * 2.0:
		# A song's name waits while a toast is up, so the toast comes once the chip has said it.
		if seen["folded"] and hud.toast_texts().is_empty():
			hud.toast("A pick with a cast time spends nothing if a knock or a second press stops it.")
		await process_frame
		waited += game.get_process_delta_time()
		var toasts: Array = hud.piece_rects()["toasts"]
		toast_rect = toasts[0] if not toasts.is_empty() else Rect2()
		if dial.credit_shown() == credit and not dial.swollen() and not seen["folded"]:
			seen["folded"] = true
			# The player turns the dial: that opens the chip over whatever else is up.
			dial.swell(true)
		seen["swollen"] = seen["swollen"] or (dial.swollen() and dial.size.y > dial.FOLDED.y + 40.0 and dial.credit_shown() == credit)
		for piece in hud.corner_rects():
			var rect: Rect2 = piece["rect"]
			lowest = maxf(lowest, rect.end.y)
			if rect.end.y > band.end.y or rect.intersects(toast_rect) or rect.end.x > screen.x:
				faults.append("%s %s, band ends %.1f, toasts %s" % [piece["name"], rect, band.end.y, toast_rect])
	_t.check("C7 a marked chip, folded, carries its credit", seen["folded"])
	_t.check("C7 swollen, it still carries the credit", seen["swollen"])
	_t.check("C7 on every frame the chip ends inside the screen and the top band, clear of the toasts", faults.is_empty() and toast_rect.size.x > 0.0,
		"lowest foot %.1f, band ends %.1f, toasts %s, %d faults, first %s" % [lowest, band.end.y, toast_rect, faults.size(), faults.slice(0, 2)])
	dial.deck = game.radio_deck


# The live deck's reading with a music credit on the air, as a marked track gives it.
class _Marked:
	var deck
	var credit := ""

	func _init(live, said: String) -> void:
		deck = live
		credit = said

	func is_live() -> bool:
		return deck.is_live()

	func music_engine():
		return deck.music_engine()

	# The chip names a maker while it says a song, so the station announces one here.
	func reading() -> Dictionary:
		var read: Dictionary = deck.reading().duplicate()
		read["credit"] = "" if "--plant-no-credit" in OS.get_cmdline_user_args() else credit
		read["line"] = "A new song"
		return read
