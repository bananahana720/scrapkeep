extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const Screens := preload("res://src/ui/screens.gd")
const ClassRow := preload("res://src/ui/class_row.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

const ROSTER := ["pylon_engineer", "runner_gunner", "demolitions_caster", "tarn", "tally", "remembered_cannon", "line_splicer"]
const REWARDS := {"tarn": "brindle_routed", "tally": "ledger_balanced", "remembered_cannon": "mind_quieted",
	"demolitions_caster": "dig_rescued", "line_splicer": "patch_spliced"}
const SCREEN := Vector2(1600.0, 900.0)
const CARD_WORDS := 13
const SCREEN_WORDS := 75

var _t := T.new("roster_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _settle(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()


# Pilot select opens on the first pilot the profile can take (PF-40); these checks read the cards at rest, so the
# focus is let go first.
func _open_select() -> void:
	_game.flow.open_class_select()
	_game.screens._on_flow_changed("class_select")
	await _settle(0.7)
	root.gui_release_focus()
	await _settle(0.7)


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	# The row has to hold every pilot, so each one's body counts as ready here.
	for def in _game.flow.classes:
		def.body_ready = true
	var ids: Array = ClassDef.all().map(func(d): return d.id)
	_t.check("R1 roster in landed order", ids == ROSTER and ClassDef.all().size() == ROSTER.size(), "%s" % [ids])
	_check_rewards(ids)
	_check_kits()
	await _open_select()
	_check_words(_game.screens.class_cards())
	await _check_dpad(_game.screens.class_cards())
	await _check_locked_keys()
	for id in ROSTER:
		_game.ctx.profile.unlock_pilot(id)
	await _open_select()
	var cards: Array = _game.screens.class_cards()
	_check_fit(cards)
	_check_words(cards)
	_check_rows(cards, "R8", "seven cards")
	await _check_open_cards(cards)
	await _check_dpad(cards)
	_check_preview_floor()
	await _check_four()
	await _check_wide()
	await _check_keys()
	print("roster_test: %d checks" % _t.checks)
	_game.free()
	quit(_t.verdict())


func _check_dpad(cards: Array) -> void:
	root.gui_release_focus()
	await _frames(2)
	for i in 6:
		Push.pad(root, JOY_BUTTON_DPAD_RIGHT)
		await _frames(2)
	_t.check("R5 six D-pad Rights reach the sixth card", cards.size() == ROSTER.size() and cards[5].has_focus(),
		"focus %s" % [cards.map(func(c): return c.has_focus())])
	Push.pad(root, JOY_BUTTON_DPAD_RIGHT)
	await _frames(2)
	_t.check("R5 Right reaches Patch after Cannon", cards.size() == ROSTER.size() and cards[6].has_focus())


func _check_rewards(ids: Array) -> void:
	_t.eq("R2 nothing pending", Achievements.PENDING_PILOTS, [])
	var rewarded := {}
	for row_id in Achievements.ROWS:
		var pilot := String(Achievements.ROWS[row_id].get("reward", {}).get("pilot", ""))
		if pilot != "":
			rewarded[pilot] = int(rewarded.get(pilot, 0)) + 1
	var once := true
	for def in ClassDef.all():
		if not def.starter:
			once = once and Achievements.for_pilot(def.id) != "" and int(rewarded.get(def.id, 0)) == 1
	_t.check("R2 every non-starter is one row's reward", once, "rewards %s" % [rewarded])
	var pairs := {}
	for id in REWARDS:
		pairs[id] = Achievements.for_pilot(id)
	_t.eq("R2 reward pairs", pairs, REWARDS)
	_t.eq("R2 rows validate", Achievements.validate(Achievements.ROWS, Achievements.bus_signals(), ids, Cosmetics.ids()), [])


func _check_kits() -> void:
	for def in ClassDef.all():
		var slots := [def.weapon_id, def.movement_id, def.special_id, def.smash_id]
		var nodes := UpgradeTree.nodes(def.id).size()
		_t.check("R3 %s kit and tree" % def.id, slots.all(func(s): return AbilityState.ABILITIES.has(s)) and nodes == 30 and not Harmony.motif(def.motif).is_empty(),
			"slots %s, %d tree nodes, motif %s has no Harmony row: %s" % [slots, nodes, def.motif, Harmony.motif(def.motif).is_empty()])
	var warned: Array = ROSTER.filter(func(id): return UpgradeTree.unknown_warned.has(id))
	_t.eq("R3 no roster pilot is an unknown tree", warned, [])


func _check_fit(cards: Array) -> void:
	_t.check("R6 seven cards", cards.size() == ROSTER.size(), "%d cards" % cards.size())
	var screen := Rect2(Vector2.ZERO, SCREEN).grow(0.5)
	var widest := (SCREEN.x - 120.0 - 6.0 * 12.0) / 7.0 + 1.0
	var taken := 0.0
	var chosen := 0
	var inside := true
	var apart := true
	var narrow := true
	var cells_out := []
	var names_out := []
	var detail := PackedStringArray()
	for i in cards.size():
		var card: ClassCard = cards[i]
		var rect: Rect2 = card.get_global_rect()
		inside = inside and screen.encloses(rect)
		taken += card.size.x
		if card.size.x > widest:
			chosen += 1
			narrow = narrow and is_equal_approx(card.size.x, ClassRow.OPEN_WIDTH)
		for j in range(i + 1, cards.size()):
			apart = apart and not rect.grow(-0.5).intersects(cards[j].get_global_rect().grow(-0.5))
		var room := rect.grow(0.5)
		if card.move_rows().is_empty() or card.is_open() and not card.move_rows().all(func(c): return room.encloses(c.get_global_rect())):
			cells_out.append("%s card %s cells %s" % [card.def.get("id"), rect, card.move_rows().map(func(c): return c.get_global_rect())])
		var label: Label = card.name_label()
		if label == null or not room.encloses(label.get_global_rect()):
			names_out.append("%s %s" % [card.def.get("id"), label.get_global_rect() if label != null else null])
		detail.append("%s %.1f px, name %d px" % [card.def.get("id"), card.size.x, label.get_theme_font_size("font_size") if label != null else 0])
	_t.check("R6 every card inside the screen", inside, ", ".join(detail))
	_t.check("R6 no two cards overlap", apart, ", ".join(detail))
	_t.check("R6 one card is wide and the rest are at most the seven-card width", narrow and chosen == 1
		and taken <= 7.0 * widest, "limit %.1f px: %s" % [widest, ", ".join(detail)])
	_t.check("R6 every move inside the chosen card", cells_out.is_empty(), "outside: %s" % [cells_out])
	_t.check("R6 every name inside its card", names_out.is_empty(), "outside: %s" % [names_out])


# The floor of the chosen card (its rect less its bottom pad), the spread of the bottoms of the moves
# across the row, and the preview heights at rest. Returns the verdicts and a detail line.
func _row_measures(cards: Array) -> Dictionary:
	var floors_ok := true
	var lo := INF
	var hi := -INF
	var preview_ok := true
	var same := true
	var first := -1.0
	var per := PackedStringArray()
	for card: ClassCard in cards:
		var floor_y: float = card.get_global_rect().end.y - ClassCard.PAD
		var bottom := -INF
		for c in card.move_rows():
			bottom = maxf(bottom, c.get_global_rect().end.y)
		floors_ok = floors_ok and (bottom <= floor_y + 0.5 or not card.is_open())
		lo = minf(lo, bottom)
		hi = maxf(hi, bottom)
		var h: float = card.preview.custom_minimum_size.y
		var drawn: float = card.preview.get_global_rect().size.y
		preview_ok = preview_ok and h >= ClassCard.PREVIEW_MIN and h <= ClassCard.PREVIEW_H and drawn >= ClassCard.PREVIEW_MIN - 0.5
		if first < 0.0:
			first = h
		same = same and absf(h - first) <= 0.01
		per.append("%s floor %.1f moves end %.1f preview %.1f (drawn %.1f) width %.1f" % [card.def.get("id"), floor_y, bottom, h, drawn, card.size.x])
	var detail := "; ".join(per)
	print("  rows: ", detail)
	return {"floors": floors_ok, "edge": hi - lo <= 0.5 and not cards.is_empty(), "preview": preview_ok and same, "detail": detail,
		"spread": hi - lo}


func _check_rows(cards: Array, tag: String, label: String) -> void:
	var m := _row_measures(cards)
	_t.check("%s the moves end inside the chosen card" % tag, m["floors"] and not cards.is_empty(), "%s: %s" % [label, m["detail"]])
	_t.check("%s one bottom edge for the moves" % tag, m["edge"], "%s: spread %.2f px" % [label, m["spread"]])
	_t.check("%s one preview height in [%d, %d]" % [tag, int(ClassCard.PREVIEW_MIN), int(ClassCard.PREVIEW_H)], m["preview"], "%s: %s" % [label, m["detail"]])


# The move names show on the open card only, so that is where they have to fit.
func _check_moves(card: ClassCard) -> void:
	var room: Rect2 = card.get_global_rect().grow(0.5)
	var skills := 0
	for cell in card.move_rows():
		for caption: Label in cell.find_children("*", "Label", true, false):
			skills += 1
			var px := caption.get_theme_font_size("font_size")
			var width := caption.get_theme_font("font").get_multiline_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			_t.check("%s %s fits at caption size" % [card.def.get("id"), caption.text],
				caption.is_visible_in_tree() and px >= WordBudget.CAPTION_MIN_PX and caption.get_line_count() == 1
				and caption.get_visible_line_count() == 1 and width <= caption.size.x + 0.5 and room.encloses(caption.get_global_rect()),
				"%d px, needs %.1f of %.1f, %d lines" % [px, width, caption.size.x, caption.get_line_count()])
	_t.eq("%s shows four labelled moves" % card.def.get("id"), skills, 4)


func _check_open_cards(cards: Array) -> void:
	for card in cards:
		card.grab_focus()
		await _settle(0.7)
		_check_moves(card)
	root.gui_release_focus()
	await _settle(0.7)


# R9: the preview never gives up more than PREVIEW_H - PREVIEW_MIN, and a zero ask changes nothing.
func _check_preview_floor() -> void:
	var tight = ClassCard.new(ClassDef.by_id("tally"), "key_5", 236.0)
	tight.shrink_preview(500.0)
	var tight_h: float = tight.preview.custom_minimum_size.y
	var loose = ClassCard.new(ClassDef.by_id("tally"), "key_5", 236.0)
	loose.shrink_preview(0.0)
	var loose_h: float = loose.preview.custom_minimum_size.y
	_t.check("R9 preview floor holds", tight_h == ClassCard.PREVIEW_MIN and loose_h == ClassCard.PREVIEW_H,
		"shrink 500 -> %.1f (floor %.1f), shrink 0 -> %.1f (rest %.1f)" % [tight_h, ClassCard.PREVIEW_MIN, loose_h, ClassCard.PREVIEW_H])
	tight.free()
	loose.free()


# R10: four cards in one row, both halves of the roster, then the full six again.
func _check_four() -> void:
	var all: Array = _game.flow.classes.duplicate()
	var screen := Rect2(Vector2.ZERO, SCREEN).grow(0.5)
	for keep in [[0, 1, 2, 3], [2, 3, 4, 5], [3, 4, 5, 6]]:
		_game.flow.classes.clear()
		for i in keep:
			_game.flow.classes.append(all[i])
		await _open_select()
		var cards: Array = _game.screens.class_cards()
		var inside := true
		var apart := true
		var narrow := true
		for i in cards.size():
			var rect: Rect2 = cards[i].get_global_rect()
			inside = inside and screen.encloses(rect)
			narrow = narrow and cards[i].size.x <= Screens.CARD_MAX + 0.5
			for j in range(i + 1, cards.size()):
				apart = apart and not rect.grow(-0.5).intersects(cards[j].get_global_rect().grow(-0.5))
		var m := _row_measures(cards)
		_t.check("R10 four cards %s fit" % [keep], cards.size() == 4 and inside and apart and narrow and m["floors"] and m["edge"] and m["preview"],
			"%d cards, inside %s, apart %s, narrow %s, floor %s, edge %.2f px, preview %s: %s" % [cards.size(), inside, apart, narrow,
				m["floors"], m["spread"], m["preview"], m["detail"]])
	_game.flow.classes.clear()
	_game.flow.classes.append_array(all)
	await _open_select()
	_t.check("R10 the seven cards come back", _game.screens.class_cards().size() == ROSTER.size(), "%d cards" % _game.screens.class_cards().size())


# R11: at a screen wide enough that seven cards' natural width passes CARD_MAX, the cap binds and
# every card is exactly CARD_MAX wide. The 1600 px checks above never reach the cap.
func _check_wide() -> void:
	var before := root.content_scale_size
	var wide := Vector2i(3200, 1800)
	root.content_scale_size = wide
	await _frames(2)
	await _open_select()
	var cards: Array = _game.screens.class_cards()
	var natural := (float(wide.x) - 2.0 * Screens.SIDE - 6.0 * Screens.CARD_GAP_TIGHT) / 7.0
	var capped := true
	var widths := []
	for card in cards:
		capped = capped and absf(card.size.x - Screens.CARD_MAX) <= 0.5
		widths.append("%.1f" % card.size.x)
	_t.check("R11 seven cards at %dx%d all sit at the card cap" % [wide.x, wide.y], cards.size() == ROSTER.size() and natural > Screens.CARD_MAX and capped,
		"natural %.1f px, cap %.1f px, widths %s" % [natural, Screens.CARD_MAX, ", ".join(widths)])
	root.content_scale_size = before
	await _frames(2)
	await _open_select()


func _check_words(cards: Array) -> void:
	var per: Array = cards.map(func(c): return WordBudget.count(c)["hud"])
	_t.check("R7 every card rests at %d words or fewer" % CARD_WORDS, per.all(func(n): return n <= CARD_WORDS), "%s" % [per])
	var screen: int = WordBudget.count(_game.screens)["hud"]
	_t.check("R7 the screen rests at %d words or fewer" % SCREEN_WORDS, screen > 0 and screen <= SCREEN_WORDS, "%d words, per card %s" % [screen, per])


func _check_locked_keys() -> void:
	_game.screen_key(KEY_6)
	await _frames(3)
	_t.eq("R4 KEY_6 on a locked sixth card stays on class select", _game.flow.state_name(), "class_select")
	_game.screen_key(KEY_7)
	await _frames(3)
	_t.eq("R4 KEY_7 keeps a locked Patch on pilot select", _game.flow.state_name(), "class_select")


func _check_keys() -> void:
	_game.screen_key(KEY_5)
	await _frames(3)
	_t.eq("R4 KEY_5 starts the fifth pilot", _game.run.class_id(), ROSTER[4])
	_game.run.damage(99999.0, "test")
	await _frames(12)
	_game.screen_key(KEY_C)
	_game.screens._on_flow_changed("class_select")
	await _settle(0.7)
	_game.screen_key(KEY_6)
	await _frames(3)
	_t.eq("R4 KEY_6 starts the sixth pilot", _game.run.class_id(), ROSTER[5])
	_game.run.damage(99999.0, "test")
	await _frames(12)
	await _open_select()
	_game.screen_key(KEY_7)
	await _frames(3)
	_t.eq("R4 KEY_7 starts Patch", _game.run.class_id(), ROSTER[6])
