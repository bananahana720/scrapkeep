extends SceneTree

const Banner := preload("res://src/presentation/codex_banner.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const Hud := preload("res://src/ui/hud.gd")
const CombatCodex := preload("res://src/combat/codex_entries.gd")
const BossCodex := preload("res://src/boss/codex_entries.gd")
const CluePictures := preload("res://src/presentation/clue_pictures.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")

# The first-discovery card says it in pictures, so it is the lower of the two and as wide as the banner.
# Both stand in the middle of the strip of the notices, one at a time (screen_busy.gd), clear of the top,
# prompts and bottom bands and the centre play rect. A long line (the Soaked card's, which a
# player's-eye film caught cut off at "lands as...") shows whole: the card grows down inside the strip
# and holds longer for its extra words. Every text a card can show fits it whole: a part's, a set's. A
# codex entry has pictures instead.

const DIR := "user://discovery_card_size_test/"
const LINE := "Ram fast and everything ahead of you breaks."
const LONG_LINE := "Spillway crews come out of the channel soaked. Arc does 150% to them and everything else lands as normal."
# Line Drive's text before it was shortened: too long for the card, so the fit check can fail.
const OVER_LINE := "Pick 3 and click with a line on a machine: the winch kicks force down the cable and throws it into whatever stands behind. On a wall, the winch hauls you in and nothing can hold you. With no line, the next bite carries it."
# More lines than this would leave the strip.
const FIT_LINES := 4
const SCREEN := Vector2(1600.0, 900.0)
# At 1600 x 900.
const BASE_BANNER_SIZE := Vector2(360.0, 125.0)
const BASE_BANNER_REST := Vector2(620.0, 135.0)

var _failures := 0
var _step := 0
var _settle := 0
var _fake_ms := 50000
var _profile
var _cards
var _off
var _card := Rect2()
var _banner_rect := Rect2()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	DirAccess.remove_absolute(DIR + UiProfile.FILE)
	_profile = UiProfile.new(DIR)
	_cards = _make(true, _profile)
	_off = _make(false, null)


func _make(cards: bool, profile) -> Control:
	var banner = Banner.new()
	banner.now_ms = func() -> int: return _fake_ms
	banner.cards = cards
	banner.profile = profile
	root.add_child(banner)
	return banner


func _process(_delta: float) -> bool:
	if _settle > 0:
		_settle -= 1
		return false
	match _step:
		0:
			_cards.show_discovery("Wrecking Ball", "build", LINE, "New synergy", "wrecking_ball")
			_off.show_discovery("Wrecking Ball", "build", LINE, "New synergy", "wrecking_ball")
			_fake_ms += 500
			_step = 1
			_settle = 2
		1:
			_card = _cards._panel.get_global_rect()
			_banner_rect = _off._panel.get_global_rect()
			var card_rest: Vector2 = _cards.rest_position()
			var banner_rest: Vector2 = _off.rest_position()
			print("screen %s stretch canvas_items; viewport %s" % [SCREEN, _cards.get_viewport_rect().size])
			_check("both laid out", _card.size.y > 0.0 and _banner_rect.size.y > 0.0, "card h %.1f, banner h %.1f" % [_card.size.y, _banner_rect.size.y])
			_check("the card is as wide as the banner and lower", _card.size.y < _banner_rect.size.y and is_equal_approx(_card.size.y, Banner.CARD_HEIGHT) and is_equal_approx(_card.size.x, _banner_rect.size.x), "card %.1f vs banner %.1f" % [_card.size.y, _banner_rect.size.y])
			_check("card panel sits at its rest", _card.position.is_equal_approx(card_rest), "panel %s rest %s" % [_card.position, card_rest])
			var toasts := ScreenRegions.rect("toasts", SCREEN)
			var prompts := ScreenRegions.rect("prompts", SCREEN)
			var column_w := minf(Hud.TOAST_WIDTH, SCREEN.x - 2.0 * Hud.MARGIN)
			var column := Rect2((SCREEN.x - column_w) * 0.5, toasts.position.y, column_w, toasts.size.y)
			var centre := Rect2(column.position.x, toasts.end.y, column_w, prompts.position.y - toasts.end.y)
			var forbidden := {
				"top band": ScreenRegions.rect("top", SCREEN),
				"prompts band": prompts,
				"bottom band": ScreenRegions.rect("bottom", SCREEN),
				"centre play rect": centre,
			}
			print("card rect   %s" % _card)
			print("banner rect %s" % _banner_rect)
			for label in forbidden:
				var r: Rect2 = forbidden[label]
				var hit := _card.intersects(r)
				print("  %-17s %s intersects: %s" % [label, r, hit])
				_check("card clear of %s" % label, not hit, "card %s vs %s" % [_card, r])
			_check("reticle inside centre rect, not under card", centre.has_point(SCREEN * 0.5) and not _card.has_point(SCREEN * 0.5), "reticle %s" % (SCREEN * 0.5))
			_check("card and banner stand in the strip of the notices", column.encloses(_card) and column.encloses(_banner_rect), "card %s, banner %s in %s" % [_card, _banner_rect, column])
			_check("card on screen", Rect2(Vector2.ZERO, SCREEN).encloses(_card), "card %s in %s" % [_card, SCREEN])
			_check("banner unchanged", _banner_rect.size.is_equal_approx(BASE_BANNER_SIZE) and banner_rest.is_equal_approx(BASE_BANNER_REST), "banner size %s rest %s (base %s, %s)" % [_banner_rect.size, banner_rest, BASE_BANNER_SIZE, BASE_BANNER_REST])
			_cards.dismiss(true)
			_cards.show_discovery("Wrecking Ball", "build", LINE, "Synergy", "wrecking_ball")
			_fake_ms += 200
			_step = 2
			_settle = 2
		2:
			_check("a repeat shows nothing", not _cards.showing() and not _cards.visible and _cards.queued() == 0, "showing %s, visible %s, queued %d" % [_cards.showing(), _cards.visible, _cards.queued()])
			_cards.show_discovery("Soaked", "enemy", LONG_LINE, "New entry", "armour_wet")
			_fake_ms += 500
			_step = 3
			_settle = 2
		3:
			var body: Label = _cards._body
			var long_card: Rect2 = _cards._panel.get_global_rect()
			var short_hold: float = Banner.card_hold(LINE)
			var size_px := body.get_theme_font_size("font_size")
			_check("a long line shows whole", _cards.showing() and body.text == LONG_LINE and body.get_line_count() <= FIT_LINES and body.get_visible_line_count() == body.get_line_count() and size_px >= WordBudget.CAPTION_MIN_PX,
				"showing %s, %d lines, %d shown, %d px, '%s'" % [_cards.showing(), body.get_line_count(), body.get_visible_line_count(), size_px, body.text])
			_check("the long card grows down, inside the strip", long_card.position.is_equal_approx(_card.position) and is_equal_approx(long_card.size.x, _card.size.x) and long_card.size.y > _card.size.y and ScreenRegions.rect("toasts", SCREEN).encloses(long_card), "long %s vs %s" % [long_card, _card])
			_check("a short line holds as before", is_equal_approx(short_hold, Banner.CARD_HOLD), "%.2f s vs %.2f" % [short_hold, Banner.CARD_HOLD])
			_check("the long line holds longer, under the cap", _cards._hold > short_hold and _cards._hold <= Banner.CARD_HOLD_MAX and is_equal_approx(_cards._hold, Banner.card_hold(LONG_LINE)), "%.2f s (short %.2f, cap %.2f)" % [_cards._hold, short_hold, Banner.CARD_HOLD_MAX])
			_check("no line holds past the cap", is_equal_approx(Banner.card_hold(LONG_LINE + " " + LONG_LINE + " " + LONG_LINE), Banner.CARD_HOLD_MAX), "%.2f s" % Banner.card_hold(LONG_LINE + " " + LONG_LINE + " " + LONG_LINE))
			# Every text is written to fit the card whole, so none is cut with an ellipsis.
			var over := []
			var texts: Array = Parts.rows().values() + Synergies.ROWS.values()
			for row in texts:
				body.text = row["text"]
				if body.get_line_count() > FIT_LINES:
					over.append(row["name"])
			var bare := (CombatCodex.ENTRIES + BossCodex.ENTRIES + BossCodex.WAKING + BossCodex.MIND).filter(func(entry): return CluePictures.pair(entry["clue"]).is_empty())
			_check("a codex entry's card has pictures", bare.is_empty(), "%s" % [bare.map(func(entry): return entry["id"])])
			body.text = OVER_LINE
			_check("every text of a part or a set fits the card whole", over.is_empty() and texts.size() > 80 and body.get_line_count() > FIT_LINES,
				"%d texts, over %d lines: %s; the old Line Drive text counts %d" % [texts.size(), FIT_LINES, over, body.get_line_count()])
			DirAccess.remove_absolute(DIR + UiProfile.FILE)
			DirAccess.remove_absolute(DIR)
			print("discovery_card_size_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
			quit(0 if _failures == 0 else 1)
			return true
	return false


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])
