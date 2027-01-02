extends SceneTree
# smoke: timeout=180s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Synergies := preload("res://src/build/synergies.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const CausePlate := preload("res://src/ui/cause_plate.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const TakeOff := preload("res://tests/support/take_off.gd")

# Waking a told-on-wake maker trick says so (world 1 design pass, 9 Nov: "Finishing a part set
# shows nothing"; the former three-part sets are maker tricks since systems audit pass D). The
# second distinct piece of a maker, gained in play, raises one "Set complete" banner with the
# trick's name, its one line and its own picture, on the steel plate every message has.
# 1. One piece raises nothing; the second raises build.set_completed once, with the trick's row.
# 2. The trick's emblem carries completion with the same name and line. The kicker is spoken.
# 3. A third piece, and selling a piece and taking it back, raise nothing: once per run.
# 4. A recompute with no gain (a resume or a retry restoring a held trick) raises nothing.
# 5. In cards mode the first showing ever is the card and the next run's is the small banner,
#    with its line and the set's own picture; an ordinary repeat discovery still shows nothing.
# 6. The set's banner goes ahead of first-find cards still waiting.

# Two Mind-glass pieces wake Live Wire (focus_lens stays out: with live_line it evolves), then a third.
const WIRE := ["live_line", "galvanic_rounds"]
const FOURTH := "chain_arc"
const SET := "live_wire"
const DIR := "user://set_banner_test/"

var _t := preload("res://tests/support/t.gd").new("set_banner_test")
var _game
var _raised: Array = []


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.world.set_physics_process(false)
	_game.world.activities.set_physics_process(false)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await physics_frame
	ClearScreen.now(_game)
	_check()
	_game.free()
	quit(_t.verdict())


func _check() -> void:
	var run = _game.run
	var build = _game.ctx.build
	var banner = _game.presentation.banner
	var row: Dictionary = Synergies.ROWS[SET]
	# A fresh profile, so the first showing is the first ever.
	DirAccess.make_dir_recursive_absolute(DIR)
	DirAccess.remove_absolute(DIR + UiProfile.FILE)
	banner.profile = UiProfile.new(DIR)
	banner.cards = true
	banner.dismiss(true)
	build.set_completed.connect(func(set_id: String, title: String, text: String, color: Color):
		_raised.append([set_id, title, text, color]))
	var shown_before: int = banner.shown
	run.add_part(WIRE[0], "test")
	_t.check("one piece raises nothing", _raised.is_empty() and not banner._queue.any(func(item): return item[6] == "set:" + SET),
		"raised %s" % [_raised])
	run.add_part(WIRE[1], "test")
	_t.check("the second piece raises the trick once, with its row", _raised == [[SET, row["name"], row["text"], row["color"]]],
		"raised %s" % [_raised])
	# One find card is up (the first part's, the piece that finished the set) and the rest wait. In the
	# screen's one line (screen_busy.gd, wave 36 ruling) the set goes first among the waiting cards and
	# never takes the card on screen off: its banner and chime land next, not two cards later.
	var busy = _game.ctx.screen_busy
	var line: Array = busy.waiting()
	var finds_after: bool = line.size() > 1 and line.slice(1).all(func(key: String): return key.begins_with("part:") or key.begins_with("find:"))
	_t.check("the set goes ahead of the waiting part cards", busy.showing().ends_with(WIRE[0]) and not line.is_empty() and line[0] == "set:" + SET and finds_after
		and banner._queue[0][6] == "set:" + SET,
		"on screen %s, line %s, banner queue %s" % [busy.showing(), line, banner._queue.map(func(item): return item[6])])
	# The find card up ends (its turn is over); the set is next.
	_game.presentation.ceremony.view.card = {}
	_game.presentation.ceremony._release_slot()
	banner.dismiss(false)
	busy.done(busy.showing())
	var guard := 0
	while banner.last_title != row["name"] and guard < 8:
		guard += 1
		banner.dismiss(false)
		banner.show_next()
	var panel: PanelContainer = banner.find_children("*", "PanelContainer", true, false).front()
	var category: Label = panel.find_child("Category", true, false)
	var detail: Label = panel.find_child("Description", true, false)
	var card_mark: Texture2D = banner.emblem()
	var expected := EquipmentMarks.for_id(SET)
	_t.check("the banner names the set, beside its own picture, on the one steel plate", guard == 1 and banner.showing() and banner.last_title == row["name"]
		and detail.text == row["text"] and not category.visible
		and panel.accessibility_name.begins_with("SET COMPLETE") and card_mark is AtlasTexture
		and card_mark.atlas == expected.atlas and card_mark.region == expected.region
		and _on_steel(panel) and _own_picture(expected) and banner.shown > shown_before,
		"title '%s', card image %s, edge %s" % [banner.last_title, card_mark, panel.get_theme_stylebox("panel").border_color])
	_t.check("the first showing ever is the card", banner.last_style == "card" and banner.profile.discovered("set:" + SET),
		"style '%s'" % banner.last_style)
	run.add_part(FOURTH, "test")
	var _wire_off := TakeOff.part(run, build, WIRE[1])
	run.add_part(WIRE[1], "test")
	_t.check("a third piece and a re-bought piece raise nothing more", _raised.size() == 1, "raised %d" % _raised.size())
	# A resume or retry: the woken list starts again and the held parts recompute with no gain.
	build._woken.clear()
	build.recompute()
	_t.check("a recompute with no gain raises nothing", _raised.size() == 1, "raised %d" % _raised.size())
	# The next run completes the set again: the small banner, not nothing.
	banner.dismiss(true)
	var shown_mid: int = banner.shown
	_game.presentation._on_set_completed(SET, row["name"], row["text"], row["color"])
	_t.check("a later run's completion shows the small banner", banner.showing() and banner.last_style == "banner"
		and banner.last_title == row["name"] and banner.shown == shown_mid + 1, "style '%s', shown %d to %d" % [banner.last_style, shown_mid, banner.shown])
	var picture: Texture2D = banner.emblem()
	_t.check("the small banner keeps the full line and the set's own picture, on the one steel plate", detail.visible and detail.text == row["text"]
		and detail.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and detail.max_lines_visible == -1
		and picture is AtlasTexture and picture.atlas == expected.atlas and picture.region == expected.region
		and _on_steel(panel) and _own_picture(expected) and not category.visible,
		"icon %s, edge %s" % [picture, panel.get_theme_stylebox("panel").border_color])
	banner.dismiss(true)
	banner.show_discovery(row["name"], "build", row["text"], "Synergy", "set:" + SET)
	_t.check("an ordinary repeat discovery still shows nothing", not banner.showing() and banner.queued() == 0,
		"showing %s, queued %d" % [banner.showing(), banner.queued()])


func _on_steel(panel: PanelContainer) -> bool:
	return panel.get_theme_stylebox("panel").border_color.is_equal_approx(CausePlate.ground().border_color)


# The picture tells one set from another, so no two sets may share it.
func _own_picture(picture: AtlasTexture) -> bool:
	return Synergies.ROWS.keys().all(func(id: String) -> bool:
		var other := EquipmentMarks.for_id(id) as AtlasTexture
		return id == SET or other == null or other.atlas != picture.atlas or other.region != picture.region)
