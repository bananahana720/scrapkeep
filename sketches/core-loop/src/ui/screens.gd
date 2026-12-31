extends CanvasLayer

const UiDraw := preload("res://src/ui/ui_draw.gd")
const RESULTS_ODDS_PATH := "res://src/ui/results_odds.gd"
const BUILD_READOUT_PATH := "res://src/ui/build_readout.gd"
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")

const Palette := preload("res://src/core/palette.gd")
const SUMMARY_ROWS_PATH := "res://src/ui/summary_rows.gd"
const EVENT_KINDS_PATH := "res://src/core/event_kinds.gd"
const ICONS_PATH := "res://src/ui/icons.gd"
const Wordmark := preload("res://src/ui/wordmark.gd")
const Makers := preload("res://src/ui/makers.gd")
const TitleSign := preload("res://src/ui/title_sign.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const LineScroll := preload("res://src/ui/line_scroll.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const CLASS_CARD_PATH := "res://src/ui/class_card.gd"
const HELP_PAGE_PATH := "res://src/ui/help_page.gd"
const ACHIEVEMENTS_PAGE_PATH := "res://src/ui/achievements_page.gd"
const WORK_ORDERS_PAGE_PATH := "res://src/ui/work_orders_page.gd"
const LOGBOOK_PAGE_PATH := "res://src/ui/logbook_page.gd"
const SCRAPBOOK_STORE_PATH := "res://src/core/scrapbook_store.gd"
const SETTINGS_PAGES_PATH := "res://src/ui/settings_pages.gd"
const CAMP_MENU_PATH := "res://src/ui/camp_menu.gd"
const JUKEBOX_PAGE_PATH := "res://src/ui/jukebox_page.gd"
const RADIO_PAGE_PATH := "res://src/ui/radio_page.gd"
const Tuning := preload("res://src/movement/tuning.gd")
const Worlds := preload("res://src/core/worlds.gd")
const ENDING_SEQUENCE_PATH := "res://src/ui/ending_sequence.gd"
const EndingPrep := preload("res://src/ui/ending_prep.gd")
const PrologueRows := preload("res://src/core/prologue_rows.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const DEATH_TIPS_PATH := "res://src/core/death_tips.gd"
const DEATH_CAUSE_PATH := "res://src/core/death_cause.gd"
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const CHASE_PLATE_PATH := "res://src/ui/chase_plate.gd"
const PageShell := preload("res://src/ui/page_shell.gd")
const RESULTS_PILOT_PATH := "res://src/ui/results_pilot.gd"
const VICTORY_SEAL_PATH := "res://src/ui/victory_seal.gd"
const REWARD_CEREMONY_PATH := "res://src/presentation/reward_ceremony.gd"
const KEEP_CLEAR_GROUP := "word_keep_clear"
const TITLE_OBJECTIVE := "A machine runs your world \"perfectly\". Take it back. Get heavy, break the Wardens, smash their cores."
const CAMP_LINE_GROUP := "camp_line"
const DAWN_YARD_PATH := "res://assets/ui/title/card.webp"
# The picture gives way to the live view of the same place, so that whoever stands there does not pop up.
const PICTURE_FADE_S := 0.5


const FADE_IN := 0.3
const FADE_OUT := 0.25
const CLICK_GUARD := 0.5
const CARD_GAP := 24.0
const CARD_GAP_TIGHT := 12.0
const CARD_MAX := 420.0
const ClassRow := preload("res://src/ui/class_row.gd")
const SIDE := 60.0
const LEVEL_TRIES := 6
const ACTION_GAP := UiTokens.GAP_M
const NARROW_W := 1280.0
const MENU_STATES := ["title", "class_select", "dead", "victory", "summary"]
const END_STATES := ["dead", "summary"]
const TITLE := "SCRAPKEEP"
const STAMP_FROM := 1.35
# How long the page of a won world stands before it makes room for a choice.
const WON_PAGE_S := 2.0
const STAMP_TIME := 0.18
const STAMP_TILT := -6.0
const ENDING_HOLD := 1.0
const PILOT_LINE := "Loose cannons, all of them. Pick one."
const COMIC_PAGE_PATH := "res://src/ui/comic_page.gd"
const COMIC_HEIGHT := 0.5
const STAT_WORD_FONT := UiTokens.BODY
const COMIC_MAX_HEIGHT := 540.0
const COMIC_BODY_LINES := 3
const COMIC_MIN_HEIGHT := 240.0
const TIP_FONT := UiTokens.BODY
const TIP_HEAD_FONT := UiTokens.BODY
const TIP_WIDTH := 300.0
const TIP_GAP := UiTokens.GAP_XL
const TIP_SERIAL := 33
const LATCH_CUE_AFTER := 0.5
const LATCH_DIM := 0.12
const BODY_WIDTH := 1000.0
# How far the plate behind a block of numbers reaches past it.
const PLATE_PAD := Vector2(UiTokens.GAP_XXL, UiTokens.GAP_L + UiTokens.GAP_XS)
# The run ledger's window onto its lines; the rest scrolls.
const LEDGER_WINDOW := 116.0
# A won run's page keeps this much of the screen clear above its title and under its buttons, which is
# 24 px on a 720 high window.
const WON_FOOT := 30.0
# A won run's numbers stand on the place just left, dimmed enough to read them.
const WON_VEIL := 0.7
const MEMO_FONT := UiTokens.BODY
const MEMO_SERIAL := 48
# The controller buttons game.pad_screen_key() reads on each page. The title's is its first row, set in _action().
const PAD_ACTIONS := {
	"dead": {"new": "pad_a", "class": "pad_y", "replay": "pad_x"},
	"summary": {"supper": "pad_a", "again": "pad_a", "class": "pad_b", "camp": "pad_y"},
}
# Keys that move focus. The jukebox and the radio page leave them to their own controls.
const FOCUS_KEYS := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_TAB]

var game
var _victory_boss := {}
var _victory_trophy := ""
var _seal: Control
var _results_pilot: Control
var _veil_wait := 0.0
var _won_page_s := INF
var _still_wait := false

var _dawn_backdrop: Control
var _dawn_fade: Tween
var _dawn_sparks: Wordmark.Sparks
var _veil: ColorRect
var _content: VBoxContainer
var _title: Label
var _wordmark: TextureRect
var _mark: Label
var _body: Label
var _memo_stack: VBoxContainer
var _memo: PanelContainer
var _memo_words: Label
var _body_tail: Label
var _tip: Control
var _tip_said := ""
var _chase: Control
var _latch_cue
var _latch_held := 0.0
var _latch_glyph := ""
var _results: HBoxContainer
var _stats: HBoxContainer
var _recap: PanelContainer
var _choices: ClassRow
var _comic_row: HBoxContainer
var _actions: HFlowContainer
var _refusal: Label
var _play_status_box: VBoxContainer
var _play_status_label: Label
var _play_status_bar: ProgressBar
var _primary_action_text := ""
var _footer
var _pilot_controls: HBoxContainer
var _more: ChoiceButton
var _breath_row: Button
var _help_node
var _help:
	get: return _ensure_help()
var _achievements_node
var _achievements:
	get: return _ensure_achievements()
var _work_orders_node
var _work_orders:
	get: return _ensure_work_orders()
var _logbook_node
var _logbook:
	get: return _ensure_logbook()
var _settings_node
var _settings:
	get: return _ensure_settings()
var _camp_node
var _camp:
	get: return _ensure_camp()
var _jukebox_node
var _jukebox:
	get: return _ensure_jukebox()
var _radio_node
var _radio:
	get: return _ensure_radio()
var _walking := false
var _walk_page: Control
var _walk_on_close := Callable()
var _page_stack: Array[String] = []
var _companion_hooked := false
var _screen_busy_hooked := false
var _hud_hooked := false
var _run_moments_hooked := false
var _ending: VBoxContainer
var _home_after_ending := false
var _ending_title: Label
var _ending_body: Label
var _ending_left := 0.0
var ending_sequence
var _ending_prep: EndingPrep
var _guard := 0.0
var _tween: Tween
var _stamp_tween: Tween
var _title_shade: ShaderMaterial
var _sign: TitleSign
var _play_plate: Wordmark.PlayPlate
var _title_more: Wordmark.MoreChoices
var _title_sparks: Wordmark.Sparks
var _state := ""
var prologue_enabled := true
var _prologue_line := -1
var _level_tries := 0
var _deck: Array = []
var _deck_for: Array = []
var ui_profile
var _preview_script: Script
var _presenting: Control
var _boarding := -1
var _shot: TextureRect
var _deck_lock := {}
var _deal_wait := 0.0
const DEAL_AFTER := 0.6
var _glyph_device := ""


func setup(game_ref) -> void:
	game = game_ref
	ui_profile = game.hud.profile if game.hud != null else preload("res://src/ui/ui_profile.gd").new(game.storage_dir)
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(KEEP_CLEAR_GROUP)
	_build_dawn_backdrop()
	_veil = ColorRect.new()
	_veil.color = Color(Palette.CHARCOAL, 0.84)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	Makers.read_flags()
	if Makers.title != "":
		_sign = TitleSign.new()
		_sign.hide()
		add_child(_sign)
	_title_shade = Wordmark.sidebar()
	_title_sparks = Wordmark.Sparks.new(true)
	_title_sparks.hide()
	_veil.add_child(_title_sparks)

	_content = VBoxContainer.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", 24)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_title = _label(UiTokens.DISPLAY)
	_content.add_child(_title)
	_wordmark = Wordmark.dress(_title)
	_wordmark.material = Wordmark.forge()
	_wordmark.visible = false
	_content.minimum_size_changed.connect(_clamp_content)
	get_viewport().size_changed.connect(_fit_name)
	_mark = _label(UiTokens.HEADING)
	_mark.add_theme_color_override("font_color", Palette.AMBER)
	_mark.visible = false
	_content.add_child(_mark)
	_body = _label(UiTokens.LABEL)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(BODY_WIDTH, 0.0)
	_body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(_body)
	_build_memo()
	_results = _row(UiTokens.GAP_XXXL)
	_content.add_child(_results)
	_stats = _row(UiTokens.GAP_XL)
	_results.add_child(_stats)
	_recap = PanelContainer.new()
	_recap.name = "RunLedger"
	_recap.visible = false
	_results.add_child(_recap)
	_comic_row = _row(TIP_GAP)
	_content.add_child(_comic_row)
	_choices = ClassRow.new()
	_choices.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_choices)
	_actions = HFlowContainer.new()
	_actions.alignment = FlowContainer.ALIGNMENT_CENTER
	_actions.add_theme_constant_override("h_separation", ACTION_GAP)
	_actions.add_theme_constant_override("v_separation", ACTION_GAP)
	_actions.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_actions)
	_refusal = _label(UiTokens.BODY)
	_refusal.add_theme_color_override("font_color", Palette.SAND)
	_refusal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_refusal.custom_minimum_size = Vector2(420.0, 0.0)
	_refusal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_refusal.visible = false
	_content.add_child(_refusal)
	_build_play_status()
	_title_more = Wordmark.MoreChoices.new()
	_title_more.add_theme_font_size_override("font_size", UiTokens.HEADING)
	_title_more.add_theme_font_override("font", UiFonts.bold())
	_title_more.hide()
	_title_more.pressed.connect(_open_title_choices)
	_content.add_child(_title_more)
	_pilot_controls = _row(UiTokens.GAP_XL)
	_pilot_controls.visible = false
	_content.add_child(_pilot_controls)
	_footer = CreditsHint.new()
	_pilot_controls.add_child(_footer)
	_more = ChoiceButton.new("prologue_next", Glyphs.of("interact"), "More")
	_more.focus_mode = Control.FOCUS_NONE
	_more.pressed.connect(advance_prologue)
	_pilot_controls.add_child(_more)
	_pilot_controls.custom_minimum_size.y = _more.get_combined_minimum_size().y
	prologue_enabled = not game.bot_driven
	bind_screen_busy()
	_breath_row = ChoiceButton.new("breath", "key_b", "")
	_breath_row.pressed.connect(_press.bind("key_b"))
	_breath_row.visible = false
	_breath_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(_breath_row)
	if not game.has_method("use_staged_boot") or not game.use_staged_boot():
		_ensure_camp()
	bind_hud()
	_ending = VBoxContainer.new()
	_ending.alignment = BoxContainer.ALIGNMENT_CENTER
	_ending.add_theme_constant_override("separation", 24)
	_ending.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ending.visible = false
	_ending_title = _label(UiTokens.DISPLAY)
	_ending.add_child(_ending_title)
	_ending_body = _label(UiTokens.LABEL)
	_ending_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ending_body.custom_minimum_size = Vector2(1000.0, 0.0)
	_ending_body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ending.add_child(_ending_body)
	_content.add_child(_ending)
	_latch_cue = CreditsHint.new()
	_latch_cue.visible = false
	add_child(_latch_cue)
	_ending_prep = EndingPrep.new()
	add_child(_ending_prep)
	_ending_prep.setup(game)
	game.events.flow_changed.connect(_on_flow_changed)
	game.events.run_started.connect(func(_class_id):
		_victory_boss = {}
		_victory_trophy = "")
	bind_run_moments()


func _build_dawn_backdrop() -> void:
	_dawn_backdrop = Control.new()
	_dawn_backdrop.name = "DawnBackdrop"
	_dawn_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dawn_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dawn_backdrop.visible = false
	add_child(_dawn_backdrop)
	if ResourceLoader.exists(DAWN_YARD_PATH):
		var yard := TextureRect.new()
		yard.texture = load(DAWN_YARD_PATH)
		yard.set_anchors_preset(Control.PRESET_FULL_RECT)
		yard.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		yard.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		yard.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dawn_backdrop.add_child(yard)
	else:
		var base := ColorRect.new()
		base.color = Palette.CHARCOAL
		base.set_anchors_preset(Control.PRESET_FULL_RECT)
		base.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dawn_backdrop.add_child(base)
	_dawn_sparks = Wordmark.Sparks.new()
	_dawn_backdrop.add_child(_dawn_sparks)


func _build_play_status() -> void:
	_play_status_box = VBoxContainer.new()
	_play_status_box.name = "PlayStatus"
	_play_status_box.add_theme_constant_override("separation", UiTokens.GAP_XS)
	_play_status_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_play_status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_status_box.visible = false
	_play_status_label = _label(UiTokens.BODY)
	_play_status_label.add_theme_color_override("font_color", Palette.SAND)
	_play_status_label.text = "Loading"
	_play_status_box.add_child(_play_status_label)
	_play_status_bar = ProgressBar.new()
	_play_status_bar.show_percentage = false
	_play_status_bar.min_value = 0.0
	_play_status_bar.max_value = 100.0
	_play_status_bar.value = 0.0
	_play_status_bar.custom_minimum_size = Vector2(Wordmark.BUTTON.x, 8.0)
	_play_status_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var rail := StyleBoxFlat.new()
	rail.bg_color = Palette.CHARCOAL.darkened(0.45)
	_play_status_bar.add_theme_stylebox_override("background", rail)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Palette.AMBER
	_play_status_bar.add_theme_stylebox_override("fill", fill)
	_play_status_box.add_child(_play_status_bar)
	_content.add_child(_play_status_box)


func bind_screen_busy() -> void:
	if _screen_busy_hooked or game == null or game.ctx == null or game.ctx.screen_busy == null:
		return
	_screen_busy_hooked = true
	game.ctx.screen_busy.add_source(prologue_showing)
	game.ctx.screen_busy.add_source(_title_more.is_visible_in_tree)


func bind_hud() -> void:
	if _hud_hooked or game == null or game.hud == null:
		return
	_hud_hooked = true
	game.hud.visibility_changed.connect(_sync_walk_hud)


func bind_run_moments() -> void:
	if _run_moments_hooked or game == null or game.run_moments == null:
		return
	_run_moments_hooked = true
	game.run_moments.page_ready.connect(_show_comic_page)


func on_title_stage_ready() -> void:
	if _dawn_backdrop.visible and _boarding < 0:
		_dawn_fade = create_tween()
		_dawn_fade.tween_property(_dawn_backdrop, "modulate:a", 0.0, PICTURE_FADE_S)
		_dawn_fade.tween_callback(_end_dawn_fade)
	_layout_backdrop()


func _end_dawn_fade() -> void:
	if _dawn_fade != null:
		_dawn_fade.kill()
	_dawn_fade = null
	_dawn_backdrop.modulate.a = 1.0
	_layout_backdrop()


func sync_play_waiting(waiting: bool, progress: float, label := "") -> void:
	if _play_status_box == null:
		return
	var show := waiting and ((_state == "title" and _actions.visible) or _boarding >= 0)
	_play_status_box.visible = show
	if show:
		_play_status_label.text = label if label != "" else "Loading"
		_play_status_bar.value = clampf(progress, 0.0, 1.0) * 100.0
	var primary := _primary_title_button()
	if primary != null:
		if waiting:
			primary.text = "Starting"
			primary.disabled = true
		elif _primary_action_text != "":
			primary.text = _primary_action_text
	if not waiting:
		_update_enabled()


func _primary_title_button() -> Button:
	if _state != "title":
		return null
	var cont := button_for("continue")
	return cont if cont != null else button_for("start")


func _focus_title_primary() -> void:
	if _state != "title" or _walking or not _actions.visible or overlay_open():
		return
	var primary := _primary_title_button()
	if primary != null and is_instance_valid(primary) and not primary.disabled:
		primary.grab_focus()


func _page_visible(node) -> bool:
	return node != null and is_instance_valid(node) and bool(node.visible)


func _hide_page(node) -> void:
	if node != null and is_instance_valid(node):
		node.visible = false


func _ensure_help() -> Variant:
	if _help_node == null:
		_help_node = (load(HELP_PAGE_PATH) as Script).new()
		_help_node.tuning = game.tuning
		_help_node.visible = false
		_help_node.back.pressed.connect(_back_from_help)
		_content.add_child(_help_node)
	return _help_node


func _ensure_achievements() -> Variant:
	if _achievements_node == null:
		_achievements_node = (load(ACHIEVEMENTS_PAGE_PATH) as Script).new()
		_achievements_node.visible = false
		_achievements_node.back.pressed.connect(toggle_achievements)
		_achievements_node.work_orders_requested.connect(_open_work_orders_from_achievements)
		_achievements_node.logbook_requested.connect(_open_logbook_from_achievements)
		_content.add_child(_achievements_node)
	return _achievements_node


func _ensure_work_orders() -> Variant:
	if _work_orders_node == null:
		_work_orders_node = (load(WORK_ORDERS_PAGE_PATH) as Script).new()
		_work_orders_node.visible = false
		_work_orders_node.back_requested.connect(toggle_work_orders)
		_content.add_child(_work_orders_node)
	return _work_orders_node


func _ensure_logbook() -> Variant:
	if _logbook_node == null:
		_logbook_node = (load(LOGBOOK_PAGE_PATH) as Script).new()
		_logbook_node.visible = false
		_logbook_node.back.pressed.connect(toggle_logbook)
		_content.add_child(_logbook_node)
	return _logbook_node


func _ensure_settings() -> Variant:
	if _settings_node == null:
		_settings_node = (load(SETTINGS_PAGES_PATH) as Script).new()
		_settings_node.visible = false
		_settings_node.setup(game, "key_esc")
		_settings_node.back_requested.connect(toggle_settings)
		_content.add_child(_settings_node)
		if _breath_row != null and _breath_row.get_parent() == _content:
			_content.move_child(_settings_node, _breath_row.get_index())
	return _settings_node


func _ensure_camp() -> Variant:
	if _camp_node == null:
		_camp_node = (load(CAMP_MENU_PATH) as Script).new()
		_camp_node.visible = false
		_camp_node.button_for("launch").pressed.connect(_press.bind("key_space"))
		_camp_node.button_for("work_orders").pressed.connect(toggle_work_orders)
		_camp_node.button_for("logbook").pressed.connect(toggle_logbook)
		_camp_node.button_for("achievements").pressed.connect(_press.bind("key_a"))
		_camp_node.button_for("settings").pressed.connect(toggle_settings)
		_camp_node.back.pressed.connect(_press.bind("key_k"))
		_camp_node.companion_button().pressed.connect(walk_companion)
		_camp_node.button_for("jukebox").pressed.connect(_press.bind("key_j"))
		_camp_node.button_for("radio").pressed.connect(_press.bind("key_r"))
		_content.add_child(_camp_node)
		_camp_node.customize.game = game
		_camp_node.customize.back_requested.connect(_sync_walk)
	return _camp_node


func _ensure_jukebox() -> Variant:
	if _jukebox_node == null:
		_jukebox_node = (load(JUKEBOX_PAGE_PATH) as Script).new()
		_jukebox_node.visible = false
		_jukebox_node.sleeve_chosen.connect(_spin_toggle)
		_jukebox_node.play_button.pressed.connect(_spin_focused)
		for i in 3:
			_jukebox_node.detent_button(i).pressed.connect(_press.bind("key_%d" % (i + 1)))
		_jukebox_node.back.pressed.connect(_press.bind("key_j"))
		_content.add_child(_jukebox_node)
	return _jukebox_node


func _ensure_radio() -> Variant:
	if _radio_node == null:
		_radio_node = (load(RADIO_PAGE_PATH) as Script).new()
		_radio_node.visible = false
		_radio_node.track_chosen.connect(_radio_track)
		_radio_node.tape_chosen.connect(func(i: int): radio_key(KEY_1 + i))
		_radio_node.new_button.pressed.connect(_press.bind("key_n"))
		_radio_node.shuffle_button.pressed.connect(_press.bind("key_x"))
		_radio_node.tune_button.pressed.connect(_press.bind("key_t"))
		_radio_node.back.pressed.connect(_press.bind("key_r"))
		_content.add_child(_radio_node)
	return _radio_node


func keep_clear_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not visible or not _content.visible or _content.modulate.a < 0.05:
		return out
	for piece in [_title, _mark]:
		if piece.is_visible_in_tree():
			out.append(piece.get_global_rect())
	for piece in _content.get_children():
		if piece != _title and piece != _mark and piece is Control and piece.is_visible_in_tree():
			out.append(piece.get_global_rect())
	return out


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _build_memo() -> void:
	_memo_stack = VBoxContainer.new()
	_memo_stack.name = "MemoStack"
	_memo_stack.add_theme_constant_override("separation", UiTokens.GAP_S)
	_memo_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_memo_stack.visible = false
	_content.add_child(_memo_stack)
	var plate = ScrapFrame.hand_plate(UiTokens.Hand.OLD_WORKS, MEMO_SERIAL)
	plate.bg_color = Color(plate.bg_color, 0.0)
	plate.fade = 0.0
	plate.content_margin_left = UiTokens.GAP_L
	plate.content_margin_right = UiTokens.GAP_L
	plate.content_margin_top = UiTokens.GAP_S
	plate.content_margin_bottom = UiTokens.GAP_L
	_memo = PanelContainer.new()
	_memo.name = "ForemanMemo"
	_memo.add_theme_stylebox_override("panel", plate)
	PageShell.attach_plate_backing(_memo, UiTokens.Hand.OLD_WORKS)
	_memo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_memo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_memo_stack.add_child(_memo)
	_memo_words = _label(MEMO_FONT)
	_memo_words.add_theme_font_override("font", UiFonts.face(UiTokens.Hand.OLD_WORKS))
	_memo_words.add_theme_color_override("font_color", UiTokens.HANDS[UiTokens.Hand.OLD_WORKS].ink)
	_memo.add_child(_memo_words)
	_body_tail = _label(UiTokens.LABEL)
	_body_tail.name = "BodyTail"
	_body_tail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_tail.custom_minimum_size = Vector2(BODY_WIDTH, 0.0)
	_body_tail.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_memo_stack.add_child(_body_tail)


func _show_memo(memo: String, tail: String) -> void:
	_memo_words.text = memo
	_body_tail.text = tail if memo != "" else ""
	_body_tail.visible = _body_tail.text != ""
	_memo_stack.visible = memo != ""
	if _body_tail.visible:
		_balance(_body_tail, BODY_WIDTH)


func memo_text() -> String:
	return _memo_words.text if _memo_stack.visible else ""


func memo_plate() -> PanelContainer:
	return _memo


func said_body() -> String:
	var parts := PackedStringArray()
	for piece in [_body.text, memo_text(), _body_tail.text if _memo_stack.visible else ""]:
		if piece != "":
			parts.append(piece)
	return "\n".join(parts)


func _row(separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", separation)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


func _on_flow_changed(state: String) -> void:
	_page_stack.clear()
	var carry := _seal != null and _state == "victory" and _seal.is_visible_in_tree()
	if _seal != null:
		_seal.hide()
		_seal.queue_free()
		_seal = null
		_title.add_theme_font_override("font", UiFonts.bold())
		_body.remove_theme_constant_override("outline_size")
	if _results_pilot != null:
		_results_pilot.queue_free()
		_results_pilot = null
	if _walking:
		_stop_walk()
	if is_instance_valid(ending_sequence):
		ending_sequence.cancel()
		ending_sequence.queue_free()
		ending_sequence = null
		# A supper broken off takes its way to the title with it.
		_home_after_ending = false
	_content.visible = true
	_veil.visible = true
	_state = state
	_boarding = -1
	if _shot != null:
		_content.remove_child(_shot)
		_shot.queue_free()
		_shot = null
	_recap.visible = state in END_STATES
	PageShell.clear_children(_recap)
	_play_plate = null
	_title_more.hide()
	_hide_page(_help_node)
	_hide_page(_achievements_node)
	_hide_page(_work_orders_node)
	_hide_page(_logbook_node)
	_hide_page(_settings_node)
	_hide_page(_camp_node)
	_hide_page(_jukebox_node)
	_hide_page(_radio_node)
	_ending.visible = false
	_ending_left = 0.0
	_prologue_line = -1
	_pilot_controls.visible = false
	_more.visible = false
	_breath_row.visible = false
	_refusal.text = ""
	if _play_status_box != null:
		_play_status_box.visible = false
	_primary_action_text = ""
	_tip = null
	_tip_said = ""
	_chase = null
	_latch_held = 0.0
	_mark.visible = false
	_unstamp()
	_results.visible = true
	_stats.visible = true
	_comic_row.visible = true
	_choices.visible = state == "class_select"
	_actions.visible = true
	_fit_actions()
	for row in [_stats, _comic_row, _choices, _actions]:
		for child in row.get_children():
			row.remove_child(child)
			if child in _deck:
				child.reset()
			else:
				child.queue_free()
	_deal_wait = DEAL_AFTER
	match state:
		"title":
			game.flow.saved_run()
			_show(TITLE, Palette.AMBER, TITLE_OBJECTIVE)
			for row in [_results, _comic_row]:
				row.visible = false
			if game.flow.continue_ready:
				_action("continue", "key_space", "Continue")
				_action("start", "key_n", "New run")
			else:
				_action("start", "key_space", "New run" if game.flow.saved_run_cause != "" else "Play")
				if game.ctx.profile != null and game.ctx.profile.last_pilot() != "":
					_action("pilot", "key_p", "Choose pilot")
			_action("camp", "key_k", "Camp")
			_action("settings", "key_g", "Settings")
			_action("help", "key_h", "Help")
			_action("achievements", "key_a", "Achievements")
			if game.ctx.profile != null and not game.ctx.profile.companion().is_empty():
				_action("companion", "key_m", "Companion")
			_action("quit", "key_esc", "Quit")
			var stage_live: bool = game.presentation != null and game.presentation.get("title_stage") != null
			var reduced: bool = game.reduced_motion_on() if game.has_method("reduced_motion_on") else (game.camera != null and game.camera.reduced_motion)
			if stage_live and game.has_meta(&"intro_hold") and not game.flow.continue_ready and game.flow.saved_run_cause == "" and not reduced:
				_set_compact_title(true)
			_stamp()
			_announce_ready()
			if game.flow.saved_run_cause != "":
				_refusal.text = "The saved run would not load. %s" % continue_refusal()
				button_for("start").grab_focus()
		"class_select":
			_show("", Palette.SAND, PILOT_LINE)
			for row in [_results, _comic_row, _actions]:
				row.visible = false
			while _deal_card():
				pass
			var previous: Control = null
			_choices.rest()
			for card in _deck:
				_choices.seat(card)
				card.bind_profile(game.ctx.profile, game.tuning != null and game.tuning.sitting())
				_lock_card(card)
				if card.locked:
					if previous != null and card.position.y > previous.position.y:
						previous.focus_neighbor_right = previous.get_path_to(card)
						card.focus_neighbor_left = card.get_path_to(previous)
					previous = card
			_queue_level()
			_sync_class_select_glyphs()
			_pilot_controls.visible = true
			if _prologue_due():
				ui_profile.mark_seen(PrologueRows.ID)
				_prologue_line = 0
				_show_prologue_line()
			_open_first_pilot()
		"dead":
			var said: String = game.flow.death_cause
			var memo := ""
			if said != "" and game.flow.death_tip != "":
				memo = String((load(DEATH_CAUSE_PATH) as Script).call("memo", game.run.run_seed, game.run.stage, said, game.ctx.profile, _journal_pages(), game.run))
			var tip_line := String((load(DEATH_TIPS_PATH) as Script).call("shown", game.flow.death_tip)) if game.flow.death_tip != "" else ""
			if memo == "" and tip_line != "":
				said += "\n" + tip_line
			_show("SCRAPPED", Palette.SODIUM, said.strip_edges() if said.strip_edges() != "" else "Hull broken")
			_summary_stats()
			_show_chase()
			_show_memo(memo, tip_line)
			_action("new", "key_n", "New run")
			_action("class", "key_c", "Choose pilot")
			if not game.run.companion.is_empty():
				_action("companion", "key_m", "Companion")
			if game.flow.can_replay_final_stage():
				_action("replay", "key_t", "Replay stage %d" % game.ctx.stages.local(game.flow.final_stage()))
			_guard = CLICK_GUARD
		"lap":
			if _victory_trophy != "" and is_instance_valid(game.flow.lap):
				game.flow.lap.pin_trophy(_victory_trophy)
		"victory":
			var boss := _beaten_boss()
			_victory_boss = boss
			_victory_trophy = String((load(REWARD_CEREMONY_PATH) as Script).call("victory_trophy", game.ctx))
			if _victory_trophy != "":
				_seal = (load(VICTORY_SEAL_PATH) as Script).new(_victory_trophy)
				_veil.add_child(_seal)
			_show(String(boss.get("title", "BOSS ROUTED")), (load(EVENT_KINDS_PATH) as Script).call("color", "boss_defeated"), String(boss.get("victory", "")))
			_mark.text = String(boss.get("stamp", ""))
			if _mark.text != "" and _seal == null:
				_mark.visible = true
				_stamp(_mark)
		"summary":
			var body := String(game.run.summary()["class"])
			if game.flow.run_won and _victory_trophy != "":
				_seal = (load(VICTORY_SEAL_PATH) as Script).new(_victory_trophy)
				_veil.add_child(_seal)
				var reduced_summary: bool = game.reduced_motion_on() if game.has_method("reduced_motion_on") else (game.camera != null and game.camera.reduced_motion)
				_seal.pin(_comic_row, carry and not UiTokens.reduced_motion and not reduced_summary)
			var memo := ""
			var done := "" if game.flow.run_won else Worlds.done_before(game.ctx.stages.world_of(game.run.stage))
			if done != "":
				body += "\n" + done
			if not game.flow.run_won and game.flow.death_cause != "":
				body += "\n" + game.flow.death_cause
				if game.flow.death_tip != "":
					memo = String((load(DEATH_CAUSE_PATH) as Script).call("memo", game.run.run_seed, game.run.stage, game.flow.death_cause, game.ctx.profile, _journal_pages(), game.run))
			var after := PackedStringArray()
			if game.ctx.dev:
				var odds := String((load(RESULTS_ODDS_PATH) as Script).call("text", game.run.summary().trade_pockets))
				if odds != "":
					after.append(odds)
			var epitaph := String(_victory_boss.get("epitaph", ""))
			if epitaph != "":
				after.append(epitaph)
			var ending: bool = game.flow.won_final() and not _victory_boss.is_empty()
			if not ending:
				_victory_boss = {}
			var board := _board_line()
			if board != "":
				after.append(board)
			if memo == "" and not after.is_empty():
				body += "\n" + "\n".join(after)
			_show("RUN COMPLETE" if game.flow.run_won else "RUN OVER", (load(EVENT_KINDS_PATH) as Script).call("color", "run_ended"), body)
			_show_memo(memo, "\n".join(after))
			if not game.flow.run_won and game.flow.death_tip != "":
				_show_tip(game.flow.death_tip)
			_show_chase()
			_summary_stats()
			if not game.flow.supper_due:
				_show_results_pilot()
			if game.flow.supper_due:
				# The won run ends on people, so its numbers lead on to supper and nowhere else.
				_action("supper", "key_enter", "To supper")
				# The ride ends on a press of the jump button, which is this page's accept button too.
				_guard = CLICK_GUARD
			else:
				_action("again", "key_n", "New run")
				_action("class", "key_c", "Choose pilot")
				if not game.run.companion.is_empty():
					_action("companion", "key_m", "Companion")
				_action("camp", "key_k", "Camp")
				if ending:
					_open_ending()
	_veil_wait = game.flow.victory_veil if state == "victory" and "victory_veil" in game.flow else 0.0
	_still_wait = state in END_STATES and game.run_moments != null and game.run_moments.still_pending()
	if _veil_wait > 0.0 or _still_wait or state not in MENU_STATES or _morning_tells():
		_hide_menu()
	else:
		_won_page_s = 0.0
		_fade(true)
	_update_enabled()


func _show_results_pilot() -> void:
	for def in game.flow.classes:
		if def.id == game.run.class_id():
			_results_pilot = (load(RESULTS_PILOT_PATH) as Script).new(def, game.flow.run_won, game.ctx.profile)
			_veil.add_child(_results_pilot)
			return


func _hide_menu() -> void:
	if _tween != null:
		_tween.kill()
	_veil.modulate.a = 0.0
	_content.modulate.a = 0.0
	visible = false


func _step_still_wait() -> void:
	if not _still_wait or game.run_moments.still_pending():
		return
	_still_wait = false
	if _state in END_STATES and not _morning_tells():
		_fade(true)


func _morning_tells() -> bool:
	var morning = game.get("next_morning")
	return morning != null and morning.tells(_state)


# The page with the numbers, which a lost run shows only when it is asked for.
func show_end_page() -> void:
	if _state in END_STATES:
		_still_wait = false
		_fade(true)
		_update_enabled()


func hide_end_page() -> void:
	if _state in END_STATES:
		_hide_menu()


# Asked every tick by a choice that comes after the win: the page of the won world is read first, then it leaves, and
# true says the screen is free.
func clear_won_page() -> bool:
	if _state != "victory":
		return true
	if _veil_wait > 0.0 and not game.flow.win_still_telling() or _won_page_s < WON_PAGE_S:
		return false
	_veil_wait = 0.0
	if not visible:
		return true
	if _won_page_s < INF:
		_won_page_s = INF
		_fade(false)
	elif _tween == null or not _tween.is_running():
		_hide_menu()
	return not visible


func _step_veil_wait(delta: float) -> void:
	if not get_tree().paused:
		_won_page_s += delta
	if _veil_wait <= 0.0 or get_tree().paused:
		return
	_veil_wait -= delta
	# "World reclaimed" is the last beat of a win: it follows the trophy and the new crew member.
	# It darkens the picture, so where the player still rolls through the scene of the win, or out of it, it stays away.
	if _state == "victory" and (game.flow.win_still_telling() or game.flow.roams() or game.flow.win_left()):
		# Held just short of due, so it comes on the first frame after the telling ends.
		_veil_wait = maxf(_veil_wait, 0.001)
		return
	if _veil_wait <= 0.0 or game.flow.victory_veil <= 0.0 or _state != "victory":
		_veil_wait = 0.0
		if _state == "victory":
			_won_page_s = 0.0
			_fade(true)
			_stamp()


func continue_refusal() -> String:
	if game.flow.saved_run_cause == "":
		return ""
	if game.has_method("continue_refusal"):
		var said := String(game.continue_refusal())
		if said != "":
			return said
	if game.flow.store != null and String(game.flow.store.last_error) != "":
		return String(game.flow.store.last_error)
	return game.flow.saved_run_why


func refusal_text() -> String:
	return _refusal.text if _refusal.visible else ""


func prologue_due() -> bool:
	return _prologue_due()


# The first run starts without the pilot page. Whoever takes the note here says it over the radio.
func take_prologue() -> bool:
	if not _prologue_due():
		return false
	ui_profile.mark_seen(PrologueRows.ID)
	return true


func fade_for_launch() -> void:
	_fade(false)


# After a scene that hid the menus: only a menu comes back.
func show_again() -> void:
	visible = _state in MENU_STATES


func _prologue_due() -> bool:
	if not prologue_enabled:
		return false
	return ui_profile != null and not ui_profile.seen(PrologueRows.ID)


func prologue_showing() -> bool:
	return _prologue_line >= 0


func prologue_line() -> int:
	return _prologue_line


func _show_prologue_line() -> void:
	var row: Dictionary = PrologueRows.ROWS[_prologue_line]
	_show("", Palette.SAND, "%s: %s" % [row["speaker"], row["text"]])
	_more.text = "Done" if _prologue_line == PrologueRows.ROWS.size() - 1 else "More"
	_more.visible = true


func advance_prologue() -> void:
	if not prologue_showing():
		return
	_prologue_line += 1
	if _prologue_line >= PrologueRows.ROWS.size():
		end_prologue()
	else:
		_show_prologue_line()


func end_prologue() -> void:
	if prologue_showing():
		_prologue_line = -1
		_more.visible = false
		_show("", Palette.SAND, PILOT_LINE)


func _prologue_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return false
	if event.is_action_pressed("cl_interact") and not event.is_action_pressed("ui_accept"):
		advance_prologue()
		return true
	if event.is_action_pressed("cl_fire") or event.is_action_pressed("cl_harpoon"):
		end_prologue()
	return false


func toggle_help() -> void:
	_close_camp_silently()
	if _state != "title" or _page_visible(_achievements_node) or _page_visible(_settings_node) or _page_visible(_work_orders_node) or _page_visible(_logbook_node):
		return
	var opening: bool = not _page_visible(_help_node)
	if opening:
		_actions.visible = false
		_show("", Palette.AMBER, "")
		_help.visible = true
		_help.page_button.grab_focus()
	else:
		_hide_page(_help_node)
		_actions.visible = true
		_show(TITLE, Palette.AMBER, TITLE_OBJECTIVE)
		_focus_title_primary()
	_fade(true)


func _back_from_help() -> void:
	if _page_visible(_help_node) and _help_node.page > 0:
		_help_node.show_page(0)
		_help_node.page_button.grab_focus()
		return
	toggle_help()


func help_open() -> bool:
	return _page_visible(_help_node)


func toggle_achievements() -> void:
	_close_camp_silently()
	if _state != "title" or _page_visible(_help_node) or _page_visible(_settings_node) or _page_visible(_work_orders_node) or _page_visible(_logbook_node):
		return
	var opening: bool = not _page_visible(_achievements_node)
	if opening:
		_actions.visible = false
		_show("", Palette.AMBER, "")
		_achievements.visible = true
		_achievements.refresh(game.ctx.profile, game.progress, game.tuning != null and game.tuning.sitting())
		_achievements.back.set_key("key_esc")
		_sync_walk()
	else:
		_hide_page(_achievements_node)
		_actions.visible = true
		_back_to_base()
		_focus_title_primary()
	_fade(true)


func toggle_work_orders() -> void:
	_close_camp_silently()
	if _state != "title" or _page_visible(_help_node) or _page_visible(_achievements_node) or _page_visible(_settings_node) or _page_visible(_logbook_node):
		return
	var opening: bool = not _page_visible(_work_orders_node)
	if opening:
		_actions.visible = false
		_show("", Palette.AMBER, "")
		_work_orders.active_tab = "contracts" if _walking else "orders"
		_work_orders.visible = true
		_work_orders.refresh(game.ctx.profile, game.tuning != null and game.tuning.sitting())
		_sync_walk()
		_work_orders.focus_first()
	else:
		_hide_page(_work_orders_node)
		if not _page_stack.is_empty() and _page_stack[-1] == "achievements":
			_page_stack.pop_back()
			toggle_achievements()
			return
		_actions.visible = true
		_back_to_base()
		_focus_title_primary()
	_fade(true)


func toggle_logbook() -> void:
	_close_camp_silently()
	if _state != "title" or _page_visible(_help_node) or _page_visible(_achievements_node) or _page_visible(_settings_node) or _page_visible(_work_orders_node):
		return
	var opening: bool = not _page_visible(_logbook_node)
	if opening and game.has_method("gameplay_ready") and not game.gameplay_ready():
		game.request_play("logbook")
		return
	if opening:
		_actions.visible = false
		_show("", Palette.AMBER, "")
		_logbook.visible = true
		_logbook.refresh(game.ctx.codex, game.ctx.profile, game.tuning != null and game.tuning.sitting(), _journal_pages())
		_sync_walk()
		_logbook.focus_first()
	else:
		_hide_page(_logbook_node)
		if not _page_stack.is_empty() and _page_stack[-1] == "achievements":
			_page_stack.pop_back()
			toggle_achievements()
			return
		_actions.visible = true
		_back_to_base()
		_focus_title_primary()
	_fade(true)


func _open_work_orders_from_achievements() -> void:
	_page_stack.append("achievements")
	_hide_page(_achievements_node)
	toggle_work_orders()


func _open_logbook_from_achievements() -> void:
	_page_stack.append("achievements")
	_hide_page(_achievements_node)
	toggle_logbook()


func _journal_pages() -> Array:
	var dir: String = game.storage_dir if game != null and game.get("storage_dir") != null else ""
	if dir == "":
		return []
	return (load(SCRAPBOOK_STORE_PATH) as Script).new(dir).summaries()


func toggle_settings() -> void:
	_close_camp_silently()
	if _state != "title" or _page_visible(_help_node) or _page_visible(_achievements_node) or _page_visible(_work_orders_node) or _page_visible(_logbook_node):
		return
	var opening: bool = not _page_visible(_settings_node)
	if opening:
		_actions.visible = false
		_show("", Palette.AMBER, "")
		_settings.visible = true
		_settings.refresh()
		_settings.focus("fullscreen")
		refresh_lab_row()
		_sync_walk()
	else:
		_hide_page(_settings_node)
		_actions.visible = true
		_breath_row.visible = false
		_back_to_base()
		_focus_title_primary()
	_fade(true)


func toggle_camp() -> void:
	if _state != "title" or _page_visible(_help_node) or _page_visible(_achievements_node) or _page_visible(_settings_node) or _page_visible(_work_orders_node) or _page_visible(_logbook_node):
		return
	if _walking:
		if not walk_live():
			return
		_end_walk()
		return
	if game.has_method("gameplay_ready") and not game.gameplay_ready():
		game.request_play("camp")
		return
	if game.has_method("wait_for_camp") and game.wait_for_camp():
		return
	_begin_walk()


# The page over Camp takes a while to make, so Camp has it made while it goes up.
func prepare_camp_page() -> void:
	_ensure_camp()


func _begin_walk() -> void:
	_walking = true
	_camp.set_walk(true)
	_camp.refresh(game)
	var audio = _audio()
	if audio != null:
		audio.camp_theme(true)
	_actions.visible = false
	_show("CAMP", Palette.AMBER, "")
	game.camp_hub.enter_walk()
	_hook_companion()
	get_viewport().gui_release_focus()
	_sync_walk()
	_fade(true)


func _end_walk() -> void:
	_stop_walk()
	_hide_page(_camp_node)
	_actions.visible = true
	_show(TITLE, Palette.AMBER, TITLE_OBJECTIVE)
	get_viewport().gui_release_focus()
	_fade(true)


func _stop_walk() -> void:
	if not _walking:
		return
	_walking = false
	var audio = _audio()
	if audio != null:
		audio.camp_theme(false)
	if is_instance_valid(_walk_page):
		_walk_page.visible = false
	_walk_page = null
	_walk_on_close = Callable()
	game.camp_hub.leave_walk()
	_camp.set_walk(false)
	_veil.visible = true
	_title.visible = true
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	game.walk_input(false)


func walking() -> bool:
	return _walking


func stop_walk_for_launch() -> void:
	_stop_walk()


func walk_live() -> bool:
	return _walking and not page_open()


func page_open() -> bool:
	if _page_visible(_help_node) or _page_visible(_achievements_node) or _page_visible(_work_orders_node) or _page_visible(_logbook_node) or _page_visible(_settings_node) or _page_visible(_jukebox_node) or _page_visible(_radio_node):
		return true
	if _camp_node != null and _camp_node.customize != null and _camp_node.customize.visible:
		return true
	var workshop = game.get_node_or_null("Workshop")
	if workshop != null and workshop.companion_panel.is_open():
		return true
	return is_instance_valid(_walk_page)


func _sync_walk_hud() -> void:
	if not _walking:
		return
	var shown: bool = walk_live() and game.hud != null and game.hud.visible
	var customizing: bool = _camp_node != null and _camp_node.customize != null and _camp_node.customize.visible
	var audio = game.audio()
	if audio != null:
		audio.camp_activity("overlay", page_open())
	game.camp_hub.set_prompts_visible(shown)
	for card in get_tree().get_nodes_in_group(CAMP_LINE_GROUP):
		card.visible = shown
	_camp.visible = shown or customizing


func _sync_walk() -> void:
	if not _walking:
		return
	var live := walk_live()
	game.walk_input(live)
	_sync_walk_hud()
	_veil.visible = not live
	_title.visible = not live and _title.text != ""
	_content.alignment = BoxContainer.ALIGNMENT_END if live else BoxContainer.ALIGNMENT_CENTER
	_layout_backdrop()


func _back_to_base() -> void:
	if _walking:
		_actions.visible = false
		_show("CAMP", Palette.AMBER, "")
		_sync_walk()
	else:
		_show(TITLE, Palette.AMBER, TITLE_OBJECTIVE)


func open_walk_page(page: Control, on_close := Callable()) -> void:
	if not walk_live():
		return
	if page.get_parent() == null:
		_content.add_child(page)
	page.visible = true
	_walk_page = page
	_walk_on_close = on_close
	_actions.visible = false
	_show("", Palette.AMBER, "")
	_sync_walk()
	_fade(true)


func close_walk_page() -> void:
	if not is_instance_valid(_walk_page):
		_walk_page = null
		return
	var page := _walk_page
	var after := _walk_on_close
	_walk_page = null
	_walk_on_close = Callable()
	page.visible = false
	if after.is_valid():
		after.call()
	_back_to_base()
	_fade(true)


func walk_page() -> Control:
	return _walk_page


func walk_key(key: int) -> bool:
	if key == KEY_K:
		toggle_camp()
		return true
	if key == KEY_O and game.camp_hub.press_station("dispatch"):
		return true
	return game.camp_hub.press_key(key)


func walk_customize() -> void:
	if _camp.customize == null:
		return
	_camp.customize._open_from_camp()
	if _camp.customize.visible:
		_show("", Palette.AMBER, "")
		_sync_walk()
		_fade(true)


func walk_companion() -> void:
	var workshop = game.workshop()
	_walking = false
	_camp.visible = false
	var opened: bool = workshop.open_companion()
	_walking = true
	_camp.visible = not opened
	_sync_walk()
	if not opened:
		game.hud.toast(String((load(CAMP_MENU_PATH) as Script).get("NO_PIECES")))


func _hook_companion() -> void:
	if _companion_hooked:
		return
	_companion_hooked = true
	game.workshop().companion_panel.closed.connect(_sync_walk)


func _close_camp_silently() -> void:
	var audio = _audio()
	if audio != null:
		audio.camp_theme(false)
	if _page_visible(_jukebox_node):
		_close_jukebox()
	_hide_page(_radio_node)
	if _walking or not _page_visible(_camp_node):
		return
	_hide_page(_camp_node)
	_actions.visible = true
	get_viewport().gui_release_focus()


func open_camp_from_summary() -> void:
	game.flow.show_title()
	toggle_camp()


func camp_open() -> bool:
	return _walking or _page_visible(_camp_node)


func toggle_jukebox() -> void:
	if _page_visible(_jukebox_node):
		_close_jukebox()
		if _walking:
			_back_to_base()
			_fade(true)
			return
		_camp.visible = true
		_camp.refresh(game)
		_show("CAMP", Palette.AMBER, "")
		_camp.button_for("jukebox").grab_focus()
		_fade(true)
		return
	if not _page_visible(_camp_node):
		return
	_hide_page(_camp_node)
	_jukebox.visible = true
	_refresh_jukebox()
	_show("MOSS'S JUKEBOX", Palette.AMBER, "")
	_jukebox.focus_first()
	_sync_walk()
	_fade(true)


func _close_jukebox() -> void:
	_hide_page(_jukebox_node)
	var audio = _audio()
	if audio != null:
		audio.stop_spin()


func jukebox_open() -> bool:
	return _page_visible(_jukebox_node)


func jukebox_page() -> Variant:
	return _jukebox


func jukebox_key(key: int) -> bool:
	if key in FOCUS_KEYS:
		return false
	match key:
		KEY_J, KEY_ESCAPE:
			toggle_jukebox()
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if _jukebox.credit_line.focused():
				return false
			_spin_focused()
		KEY_1, KEY_2, KEY_3:
			var audio = _audio()
			if audio != null:
				audio.set_spin_detent(key - KEY_1)
			_refresh_jukebox()
	return true


# Plays or stops the record in focus, or the one spinning while focus is on no found record.
func _spin_focused() -> void:
	var id: String = _jukebox.focused_id()
	var audio = _audio()
	if audio != null and audio.spinning != "" and not _jukebox.is_found(id):
		id = audio.spinning
	_spin_toggle(id)


func _spin_toggle(id: String) -> void:
	var audio = _audio()
	if audio == null or id == "":
		return
	if audio.spinning == id:
		audio.stop_spin()
	elif _jukebox.is_found(id) and audio.spin(id):
		audio.play("bay_jukebox", 0.0, 1.0, "UI")
	_refresh_jukebox()


func _refresh_jukebox() -> void:
	var audio = _audio()
	var sitting: bool = game.tuning != null and game.tuning.sitting()
	_jukebox.refresh(game.ctx.profile, audio.spinning if audio != null else "", audio.spin_detent if audio != null else 2, sitting)


func _audio() -> Variant:
	return game.audio()


func toggle_radio() -> void:
	if _page_visible(_radio_node):
		_hide_page(_radio_node)
		_save_radio()
		if _walking:
			_back_to_base()
			_fade(true)
			return
		_camp.visible = true
		_camp.refresh(game)
		_show("CAMP", Palette.AMBER, "")
		_camp.button_for("radio").grab_focus()
		_fade(true)
		return
	if not _page_visible(_camp_node) or game.get("radio_deck") == null:
		return
	_hide_page(_camp_node)
	_radio.visible = true
	_radio.refresh(game.ctx.profile, game.radio_deck.radio)
	_show("", Palette.AMBER, "")
	_radio.focus_first()
	_sync_walk()
	_fade(true)


func radio_open() -> bool:
	return _page_visible(_radio_node)


func radio_page() -> Variant:
	return _radio


func radio_key(key: int) -> bool:
	if key in FOCUS_KEYS:
		return false
	var radio = game.radio_deck.radio
	var focused: String = _radio.focused_id()
	match key:
		KEY_R, KEY_ESCAPE:
			toggle_radio()
			return true
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if _radio.credit_line.focused():
				return false
			if focused != "":
				_radio_track(focused.substr(2), focused[0] == "t")
			return true
		KEY_COMMA, KEY_PERIOD:
			if focused.begins_with("t:"):
				radio.nudge(radio.mixtape, focused.substr(2), -1 if key == KEY_COMMA else 1)
		KEY_N:
			var made: int = radio.new_mixtape()
			if made >= 0:
				radio.mixtape = made
		KEY_X:
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			radio.shuffle_mixtape(radio.mixtape, rng)
		KEY_T:
			radio.tune(radio.MIXTAPE)
		_:
			if key >= KEY_1 and key < KEY_1 + radio.mixtapes.size():
				radio.mixtape = key - KEY_1
			else:
				return true
	_radio.refresh(game.ctx.profile, radio)
	if focused != "":
		_radio.focus(focused[0] == "t", focused.substr(2))
	return true


func _radio_track(id: String, on_tape: bool) -> void:
	var radio = game.radio_deck.radio
	if on_tape:
		radio.remove_from(radio.mixtape, id)
	elif not radio.add_to(radio.mixtape, id):
		radio.remove_from(radio.mixtape, id)
	var audio = _audio()
	if audio != null:
		audio.play("flow_changed", 0.0, 1.0, "UI")
	_radio.refresh(game.ctx.profile, radio)
	_radio.focus(on_tape, id)


func _save_radio() -> void:
	if game.get("radio_deck") != null:
		game.radio_deck._save()


func camp_page() -> Variant:
	return _camp


func settings_open() -> bool:
	return _page_visible(_settings_node)


func settings_page() -> Variant:
	return _settings


func achievements_open() -> bool:
	return _page_visible(_achievements_node)


func achievements_page() -> Variant:
	return _achievements


func work_orders_open() -> bool:
	return _page_visible(_work_orders_node)


func help_page() -> Variant:
	return _ensure_help()


func work_orders_page() -> Variant:
	return _work_orders


func logbook_open() -> bool:
	return _page_visible(_logbook_node)


func logbook_page() -> Variant:
	return _logbook


func _open_first_pilot() -> void:
	for card in class_cards():
		if not card.locked:
			_focus_card.call_deferred(card)
			return


func _focus_card(card) -> void:
	if is_instance_valid(card) and card is Control and card.is_inside_tree() and card.is_visible_in_tree() and get_viewport().gui_get_focus_owner() == null:
		card.grab_focus()


func refresh_lab_row() -> void:
	_breath_row.visible = _page_visible(_settings_node) and game.dev and game.tuning.option(Tuning.MUSIC_KEY) == "ace"
	_breath_row.text = "Music dynamics %s" % game.tuning.option(Tuning.BREATH_KEY)


func overlay_open() -> bool:
	return _page_visible(_help_node) or _page_visible(_settings_node) or _page_visible(_achievements_node) or _page_visible(_work_orders_node) or _page_visible(_logbook_node) or _page_visible(_camp_node) or _walking or _page_visible(_jukebox_node) or _page_visible(_radio_node) or ending_open()


# A press already on its way when the page opened must not take it: keys wait as the buttons do.
func accepts_yet() -> bool:
	return _guard <= 0.0


func ending_open() -> bool:
	return _ending.visible or (is_instance_valid(ending_sequence) and ending_sequence.active)


func _ending_sequence_script() -> Script:
	var script := load(ENDING_SEQUENCE_PATH) as Script
	if script == null:
		push_warning("screens: ending sequence script did not load")
	return script


# The one the last fight set out, or a new one. Either way it is the last thing on the page.
func _open_sequence(script: Script) -> void:
	ending_sequence = _ending_prep.take_sequence()
	if ending_sequence == null:
		ending_sequence = script.new()
		add_child(ending_sequence)
	move_child(ending_sequence, -1)


# What the supper shows of the run in hand: who ran, and who they got home.
func supper_company() -> Dictionary:
	var script := _ending_sequence_script()
	return script.call("company", game) if script != null else {}


# `owed` is the supper of a run that was left, as the profile kept it.
func start_ending_sequence(owed := {}) -> void:
	if is_instance_valid(ending_sequence):
		return
	var script := _ending_sequence_script()
	if script == null:
		return
	_ending.visible = false
	_content.visible = false
	_veil.visible = false
	if game.hud != null:
		game.hud.hold_achievement_toasts()
	_ending_left = ENDING_HOLD
	_open_sequence(script)
	ending_sequence.finished.connect(_close_ending)
	ending_sequence.start(game, owed.get("lap", game.flow.lap_stats), false, owed)


# The supper that closes a won run. When it ends the player is back at the title.
func start_supper(owed := {}) -> void:
	_home_after_ending = true
	start_ending_sequence(owed)
	if not is_instance_valid(ending_sequence):
		_close_ending()


func start_ending_prelude() -> void:
	if is_instance_valid(ending_sequence):
		return
	var script := _ending_sequence_script()
	if script == null or Worlds.ends_untold(game.ctx.stages.world_of(game.run.stage)):
		game.flow.start_lap()
		return
	# A win still being told holds the victory banner back, and these screens stay hidden with it.
	_veil_wait = 0.0
	if _tween != null:
		_tween.kill()
	visible = true
	_content.visible = false
	_veil.visible = false
	if game.hud != null:
		game.hud.hold_achievement_toasts()
	_ending_left = ENDING_HOLD
	_open_sequence(script)
	ending_sequence.finished.connect(_close_prelude)
	ending_sequence.start(game, {}, true)


func _close_prelude() -> void:
	if is_instance_valid(ending_sequence):
		ending_sequence.queue_free()
		ending_sequence = null
	game.flow.start_lap()


func _open_ending() -> void:
	_ending_title.text = String(Worlds.ENDING["title"])
	_ending_title.add_theme_color_override("font_color", (load(EVENT_KINDS_PATH) as Script).call("color", "run_ended"))
	var ending_lines := PackedStringArray()
	for row in Worlds.ROWS:
		ending_lines.append_array(PackedStringArray(row.get("ending_log", [])))
	var home: Array = _ending_sequence_script().call("home_pilots", game)
	ending_lines.append_array(PackedStringArray(Worlds.ending_close(home)))
	_ending_body.text = "\n".join(ending_lines) + "\n\n" + String(Worlds.ENDING["sign"])
	_ending.visible = true
	_ending_left = ENDING_HOLD
	for node in [_title, _body, _results, _stats, _comic_row, _actions]:
		node.visible = false


func _close_ending() -> void:
	if is_instance_valid(ending_sequence):
		ending_sequence.queue_free()
		ending_sequence = null
	_content.visible = true
	_veil.visible = true
	_ending.visible = false
	_victory_boss = {}
	_title.visible = true
	_body.visible = _body.text != ""
	_results.visible = true
	_stats.visible = true
	_comic_row.visible = true
	_actions.visible = true
	if _home_after_ending:
		_home_after_ending = false
		game.flow.show_title()
		return
	game.arm_summary_latch()
	_fade(true)
	_update_enabled()


func _ending_closes(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.pressed
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return false
	var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	return key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]


func _input(event: InputEvent) -> void:
	if _state == "title" and game.presentation != null:
		var stage = game.presentation.get("title_stage")
		if stage != null and (not event is InputEventJoypadMotion or absf(event.axis_value) > 0.2):
			stage.reset_intro_idle()
			if _title_more.visible and _title_navigation(event):
				var enter := event.is_action_pressed("ui_down") and button_for("start").has_focus()
				_open_title_choices(enter)
				if enter:
					get_viewport().set_input_as_handled()
					return
	if _boarding >= 0:
		if _backs(event):
			game.flow.show_title()
		get_viewport().set_input_as_handled()
		return
	if game.launch_take != null and game.launch_take.busy():
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(ending_sequence) and ending_sequence.active:
		ending_sequence.handle(event)
		get_viewport().set_input_as_handled()
		return
	if _ending.visible:
		if _ending_left <= 0.0 and _ending_closes(event):
			_close_ending()
			get_viewport().set_input_as_handled()
		return
	if prologue_showing() and _prologue_input(event):
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_walk_page):
		if _backs(event):
			close_walk_page()
			get_viewport().set_input_as_handled()
		return
	if _page_visible(_settings_node):
		if _settings_node.handle(event):
			get_viewport().set_input_as_handled()
		return
	if _page_visible(_work_orders_node) or _page_visible(_logbook_node):
		if _backs(event):
			if _page_visible(_work_orders_node):
				toggle_work_orders()
			else:
				toggle_logbook()
			get_viewport().set_input_as_handled()
		return
	if _page_visible(_radio_node) or _page_visible(_jukebox_node):
		if _backs(event):
			if _page_visible(_radio_node):
				toggle_radio()
			else:
				toggle_jukebox()
			get_viewport().set_input_as_handled()
		return
	if _page_visible(_camp_node):
		var start: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
		if start or (_backs(event) and not (_walking and event is InputEventJoypadButton)):
			toggle_camp()
			get_viewport().set_input_as_handled()
		return
	if overlay_open() and event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_A and _page_visible(_help_node):
			var focused := get_viewport().gui_get_focus_owner()
			if focused != null and _help_node.is_ancestor_of(focused):
				return
		if event.button_index == JOY_BUTTON_B:
			if _page_visible(_help_node):
				_back_from_help()
			else:
				toggle_achievements()
		if event.button_index == JOY_BUTTON_A or event.button_index == JOY_BUTTON_B:
			get_viewport().set_input_as_handled()
		return
	if _state == "class_select" and event is InputEventJoypadButton and _backs(event):
		game.flow.show_title()
		get_viewport().set_input_as_handled()
		return
	if _pad_enters_title(event):
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var code: int = event.physical_keycode
	var quit := button_for("quit")
	if code == KEY_C and _state == "summary":
		if not game.workshop().companion_panel.is_open():
			_press("key_c")
	elif code == KEY_O and _state == "title" and not overlay_open() and not _page_visible(_settings_node):
		toggle_work_orders()
	elif code == KEY_L and _state == "title" and not overlay_open() and not _page_visible(_settings_node):
		toggle_logbook()
	elif code == KEY_ESCAPE and (_page_visible(_help_node) or _page_visible(_achievements_node)):
		if _page_visible(_help_node):
			_back_from_help()
		else:
			toggle_achievements()
	elif code == KEY_ESCAPE and _state == "title" and quit != null:
		quit.grab_focus()
	elif code == KEY_ESCAPE and _state in ["class_select", "dead", "victory"]:
		if _state == "class_select":
			game.flow.show_title()
		elif _state == "dead":
			open_camp_from_summary()
	elif quit != null and quit.has_focus() and code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		quit.pressed.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func _backs(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.pressed and event.button_index == JOY_BUTTON_B
	return event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE


func _pad_enters_title(event: InputEvent) -> bool:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion) or overlay_open():
		return false
	if not _state in ["title", "dead", "summary"] or get_viewport().gui_get_focus_owner() != null:
		return false
	for action in ["ui_down", "ui_up", "ui_left", "ui_right"]:
		if event.is_action_pressed(action):
			for child in _actions.get_children():
				if child is Button and child.focus_mode != Control.FOCUS_NONE and not child.disabled:
					child.grab_focus()
					return true
	return false


func _show(title: String, color: Color, body: String) -> void:
	var named := title == TITLE and _wordmark.texture != null
	if _seal != null:
		_title.add_theme_font_override("font", UiFonts.face(UiTokens.Hand.KEEPER))
		if _state == "victory":
			_body.add_theme_constant_override("outline_size", 4)
	_title.text = title
	_title.visible = title != ""
	_title.add_theme_color_override("font_color", Color.TRANSPARENT if named else color)
	_title.add_theme_color_override("font_outline_color", Palette.CHARCOAL)
	_title.add_theme_constant_override("outline_size", 0 if named else 4)
	_wordmark.visible = named
	_title.custom_minimum_size = Vector2.ZERO
	_body.text = body
	_body.visible = body != ""
	_body.add_theme_font_size_override("font_size", UiTokens.CAPTION if named else UiTokens.LABEL)
	if named:
		_body.custom_minimum_size.x = 400.0
		if _sign != null:
			_body.add_theme_font_size_override("font_size", Makers.CAPTION)
			_body.add_theme_color_override("font_color", Makers.PRINT)
			_body.add_theme_constant_override("outline_size", 0)
	elif _sign != null:
		_body.remove_theme_color_override("font_color")
		_body.remove_theme_constant_override("outline_size")
	else:
		_balance(_body, BODY_WIDTH)
	if named != (_body.get_index() > _refusal.get_index()):
		_content.move_child(_body, _refusal.get_index() if named else _mark.get_index() + 1)
	_show_memo("", "")


func _balance(label: Label, widest: float) -> void:
	var font_size := label.get_theme_font_size("font_size")
	var whole := UiFonts.bold().get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var lines := ceili(whole / widest)
	label.custom_minimum_size.x = widest if lines <= 1 else minf(widest, whole / lines + font_size * 2.0)


func _action(id: String, key: String, words: String) -> void:
	var button := ChoiceButton.new(id, key, words)
	match id:
		"quit":
			button.pressed.connect(func(): if not game.test_mode: get_tree().quit())
		"companion":
			button.pressed.connect(func(): game.workshop().open_companion())
		_:
			button.pressed.connect(_press.bind(key))
	var primary: bool = id == "continue" or (id == "start" and not game.flow.continue_ready)
	button.pad_key = "pad_a" if _state == "title" and primary else String(PAD_ACTIONS.get(_state, {}).get(id, ""))
	if _state in END_STATES and id in ["new", "again"]:
		button.add_theme_font_size_override("font_size", UiTokens.HEADING)
		if Makers.pages == "":
			Wordmark.play_button(button, Palette.AMBER, Palette.CHARCOAL)
		button.title_row(true)
		if Makers.pages != "":
			button.custom_minimum_size = Wordmark.BUTTON
			var plate := PageShell.attach_plate_backing(button, UiTokens.Hand.KEEPER)
			plate.primary_chrome = true
			plate.show()
			for word: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				button.add_theme_color_override(word, Makers.PRINT)
	elif primary:
		_primary_action_text = words
		button.add_theme_font_size_override("font_size", UiTokens.HEADING)
		_play_plate = Wordmark.play_button(button, Palette.AMBER, Palette.CHARCOAL)
	else:
		button.add_theme_font_size_override("font_size", UiTokens.BODY)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _state == "title":
		button.custom_minimum_size.x = Wordmark.BUTTON.x
		button.title_row(primary)
		if not primary and _sign == null:
			button.draw.connect(Wordmark.draw_latch.bind(button))
		if _sign != null:
			if primary and _play_plate != null:
				_play_plate.hide()
			TitleSign.dress(button, primary)
	_actions.add_child(button)


func _press(key: String) -> void:
	var code := OS.find_keycode_from_string(Keycap.label(key))
	game.screen_key(code)


func _beaten_boss() -> Dictionary:
	return game.flow.boss_row(game.ctx.stages.world_of(game.run.stage))


func _show_comic_page(page: Dictionary) -> void:
	if _state != "summary" or not ResourceLoader.exists(COMIC_PAGE_PATH):
		return
	var comic: Control = load(COMIC_PAGE_PATH).new()
	comic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_comic_row.add_child(comic)
	if _seal == null:
		_comic_row.move_child(comic, 0)
	if is_instance_valid(_chase):
		_comic_row.move_child(_chase, 0)
	_fit_comic()
	comic.show_page(page)


func _fit_comic() -> void:
	var comic := comic_page()
	if comic == null:
		return
	var line_h := _body.get_line_height() + _body.get_theme_constant("line_spacing")
	var height := comic_height(_screen().y, _body.get_line_count() + _memo_lines(line_h), line_h)
	height = minf(height, maxf(COMIC_MIN_HEIGHT, _screen().y - 470.0))
	if game.flow.run_won:
		var rest := _content.get_combined_minimum_size().y - _comic_row.get_combined_minimum_size().y
		height = maxf(COMIC_MIN_HEIGHT, minf(height, _screen().y - 2.0 * WON_FOOT - rest))
	comic.custom_minimum_size = Vector2(height * 0.75, height)


func _memo_lines(line_h: float) -> int:
	if not _memo_stack.visible:
		return 0
	var plate := _memo.get_combined_minimum_size().y + _content.get_theme_constant("separation")
	if _body_tail.visible:
		plate += _memo_stack.get_theme_constant("separation")
	return ceili(plate / maxf(1.0, line_h)) + (_body_tail.get_line_count() if _body_tail.visible else 0)


static func comic_height(screen_h: float, body_lines: int, line_h: float) -> float:
	return maxf(COMIC_MIN_HEIGHT, minf(COMIC_MAX_HEIGHT, screen_h * COMIC_HEIGHT) - maxi(0, body_lines - COMIC_BODY_LINES) * line_h)


func comic_page() -> Control:
	for child in _comic_row.get_children():
		if child != _tip and child != _chase and (_seal == null or not _seal.reserves(child)):
			return child
	return null


func _show_tip(tip: String) -> void:
	var plate = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, TIP_SERIAL)
	plate.tape = 0.5
	plate.bg_color = Color(plate.bg_color, 0.0)
	plate.fade = 0.0
	plate.content_margin_left = 16.0
	plate.content_margin_right = 16.0
	plate.content_margin_top = 16.0
	plate.content_margin_bottom = 14.0
	_tip = PanelContainer.new()
	_tip.add_theme_stylebox_override("panel", plate)
	PageShell.attach_plate_backing(_tip, UiTokens.Hand.KEEPER)
	_tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(column)
	var death_tips := load(DEATH_TIPS_PATH) as Script
	var head := _label(TIP_HEAD_FONT)
	head.text = String(death_tips.get("HEAD")).to_upper()
	head.add_theme_color_override("font_color", Palette.AMBER)
	column.add_child(head)
	var words := _label(TIP_FONT)
	words.text = tip
	words.add_theme_color_override("font_color", Palette.SAND)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = TIP_WIDTH
	column.add_child(words)
	_tip_said = String(death_tips.call("shown", tip))
	_comic_row.add_child(_tip)


func _show_chase() -> void:
	if is_instance_valid(_chase):
		_comic_row.remove_child(_chase)
		_chase.queue_free()
	_chase = null
	var codex = game.ctx.get("codex")
	var sitting: bool = game.tuning != null and game.tuning.sitting()
	var chase_plate := load(CHASE_PLATE_PATH) as Script
	var read: Dictionary = chase_plate.call("reading", game.ctx.profile, game.ctx.stages.world_of(game.run.stage),
		func(id): return codex != null and codex.known(id), sitting, game.flow.run_won)
	if bool(chase_plate.call("shows", read)):
		_chase = chase_plate.new(read)
		var chase_style = _chase.get_theme_stylebox("panel")
		if chase_style != null and "bg_color" in chase_style:
			chase_style.bg_color = Color(chase_style.bg_color, 0.0)
		if chase_style != null and "fade" in chase_style:
			chase_style.fade = 0.0
		PageShell.attach_plate_backing(_chase, UiTokens.Hand.KEEPER)
		_comic_row.add_child(_chase)
		_comic_row.move_child(_chase, 0)
	if not game.events.run_ended.is_connected(_on_run_ended_chase):
		game.events.run_ended.connect(_on_run_ended_chase, CONNECT_ONE_SHOT | CONNECT_DEFERRED)


func _on_run_ended_chase(_won: bool) -> void:
	if _state in END_STATES:
		_show_chase()


func chase_text() -> String:
	return _chase.text() if is_instance_valid(_chase) and _chase.visible else ""


func _board_line() -> String:
	var progress = game.get("progress")
	if progress == null:
		return ""
	if String(progress.board_line) == "" and not game.events.run_ended.is_connected(_on_run_ended_board):
		game.events.run_ended.connect(_on_run_ended_board, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	return String(progress.board_line)


func _on_run_ended_board(_won: bool) -> void:
	var progress = game.get("progress")
	if _state != "summary" or progress == null or String(progress.board_line) == "":
		return
	var line := String(progress.board_line)
	if said_body().contains(line):
		return
	if _memo_stack.visible:
		_body_tail.text = line if _body_tail.text == "" else _body_tail.text + "\n" + line
		_body_tail.visible = true
		_balance(_body_tail, BODY_WIDTH)
	else:
		_body.text += "\n" + line
	_fit_comic()


static func summary_chips(s: Dictionary, stage_count: int) -> Array:
	return (load(SUMMARY_ROWS_PATH) as Script).call("rows", s, stage_count)


func _run_ledger() -> void:
	var run = game.run
	var stages: Object = game.ctx.stages
	var world := Worlds.row(stages.call("world_of", run.stage))
	var build: Dictionary = (load(BUILD_READOUT_PATH) as Script).call("describe", run.parts, run.extra)
	var links := PackedStringArray(build.synergies)
	for link in build.cross_synergies:
		links.append(link.name)
	var plate: StyleBox
	var chosen: StyleBox
	if Makers.pages != "":
		plate = PageShell.hand_nine_patch(UiTokens.Hand.KEEPER)
		chosen = PageShell.hand_nine_patch(UiTokens.Hand.KEEPER, UiTokens.GAP_L, UiTokens.GAP_M, Color(1.35, 1.3, 1.2))
	else:
		var flat := UiTokens.plate(Palette.COPPER, 2)
		flat.bg_color = Palette.CHARCOAL.lerp(Palette.COPPER, 0.09)
		flat.border_width_left = 5
		plate = flat
		var bright: StyleBoxFlat = flat.duplicate()
		bright.border_color = UiTokens.TEXT
		chosen = bright
	_recap.add_theme_stylebox_override("panel", plate)
	# A won run's box is as tall as what is in it: its page has a comic page and three buttons to hold.
	var held := 0.0 if game.flow.run_won else LEDGER_WINDOW + plate.get_margin(SIDE_TOP) + plate.get_margin(SIDE_BOTTOM)
	_recap.custom_minimum_size = Vector2(396.0, held)
	_recap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var scroll := LineScroll.new()
	scroll.focus_entered.connect(func(): _recap.add_theme_stylebox_override("panel", chosen))
	scroll.focus_exited.connect(func(): _recap.add_theme_stylebox_override("panel", plate))
	_recap.add_child(scroll)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var head := _row(UiTokens.GAP_S)
	column.add_child(head)
	var icons := load(ICONS_PATH) as Script
	var crest := TextureRect.new()
	crest.texture = icons.call("texture", icons.call("class_icon_id", run.class_id()))
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.custom_minimum_size = Vector2(26, 26)
	head.add_child(crest)
	var pilot := String(run.summary()["class"])
	var stage := "%s   •   %s   /   Stage %d/%d" % [pilot, world.get("name", "Works"), run.stage, game.flow.run_stage_count()]
	head.add_child(UiDraw.label(UiTokens.CAPTION, Palette.AMBER, stage))
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 2.0
	rule.color = Color(Palette.AMBER, 0.65)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)
	var damage := "%d hull damage   •   %d cogs earned" % [roundi(run.metrics.get("hull_damage", 0.0)), run.earned_cogs]
	column.add_child(UiDraw.label(UiTokens.CAPTION, Palette.LEDGER_CREAM, damage, HORIZONTAL_ALIGNMENT_LEFT))
	var fitted := HFlowContainer.new()
	fitted.add_theme_constant_override("h_separation", UiTokens.GAP_S)
	column.add_child(fitted)
	var panels_list: Array = Array(run.panels) if run != null else []
	var nothing_fitted: bool = build.parts.is_empty() and panels_list.is_empty()
	fitted.add_child(UiDraw.label(UiTokens.CAPTION, Palette.SAND, "Parts    None fitted" if nothing_fitted else "Parts"))
	for item in build.parts:
		var chip := _row(UiTokens.GAP_XS)
		var icon := TextureRect.new()
		var key := preload("res://src/build/parts.gd").icon_of(item.id)
		icon.texture = icons.call("texture", key)
		icon.modulate = icons.call("tint", key, Palette.SAND)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(20, 20)
		chip.add_child(icon)
		chip.add_child(UiDraw.label(UiTokens.CAPTION, Palette.LEDGER_CREAM, item.title))
		fitted.add_child(chip)
	var panels_script := preload("res://src/build/panels.gd")
	var marks_script := preload("res://src/ui/equipment_marks.gd")
	var seen_panels := {}
	for pid in panels_list:
		var pkey := String(pid)
		seen_panels[pkey] = int(seen_panels.get(pkey, 0)) + 1
	for pkey in seen_panels:
		var prow: Dictionary = panels_script.ROWS.get(pkey, {})
		if prow.is_empty():
			continue
		var chip := _row(UiTokens.GAP_XS)
		var mark_tex: Texture2D = marks_script.for_id(pkey)
		if mark_tex != null:
			var picon := TextureRect.new()
			picon.texture = mark_tex
			picon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			picon.custom_minimum_size = Vector2(20, 20)
			chip.add_child(picon)
		var count: int = seen_panels[pkey]
		var pname := String(prow.get("name", pkey)) + (" ×%d" % count if count > 1 else "")
		chip.add_child(UiDraw.label(UiTokens.CAPTION, Palette.LEDGER_CREAM, pname))
		fitted.add_child(chip)
	var joined := "◆ " + "   ◆ ".join(links) if not links.is_empty() else "◇ None triggered"
	var text := UiDraw.label(UiTokens.CAPTION, Palette.AMBER, "Synergies    " + joined, HORIZONTAL_ALIGNMENT_LEFT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(text)
	# The window ends under the last line that fits whole, so no line is cut through; the rest scrolls.
	scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	column.sort_children.connect(func(): _end_on_a_line.call_deferred(scroll, column))


func _end_on_a_line(scroll, column) -> void:
	if is_instance_valid(scroll) and is_instance_valid(column):
		scroll.custom_minimum_size.y = LineScroll.whole_lines(column, LEDGER_WINDOW)
		_fit_comic()


func _summary_stats() -> void:
	_run_ledger()
	_stats.add_theme_constant_override("separation", UiTokens.GAP_XXXL + UiTokens.GAP_L)
	var summary_rows := load(SUMMARY_ROWS_PATH) as Script
	for block in summary_rows.call("grouped", summary_chips(game.run.summary(), game.flow.run_stage_count()), game.flow.run_won):
		var group := VBoxContainer.new()
		group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		group.add_theme_constant_override("separation", UiTokens.GAP_S)
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		PageShell.attach_plate_backing(group, UiTokens.Hand.KEEPER, 0.0, PLATE_PAD)
		if block[0] != "":
			var head := _label(STAT_WORD_FONT)
			head.text = block[0]
			head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			head.add_theme_color_override("font_color", Palette.AMBER)
			group.add_child(head)
			var rule := ColorRect.new()
			rule.custom_minimum_size = Vector2(0.0, 2.0)
			rule.color = Color(Palette.COPPER, 0.65)
			rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
			group.add_child(rule)
		var cells := _row(UiTokens.GAP_M)
		for chip in block[1]:
			cells.add_child(_stat_cell(chip))
		group.add_child(cells)
		_stats.add_child(group)


func _stat_cell(chip: Array) -> VBoxContainer:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 0)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _row(8)
	var icons := load(ICONS_PATH) as Script
	var icon := TextureRect.new()
	icon.texture = icons.call("texture", chip[0])
	icon.modulate = icons.call("tint", chip[0], Palette.SAND)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(36.0, 36.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var value := _label(UiTokens.HEADING)
	value.add_theme_font_override("font", UiFonts.mono())
	value.text = chip[1]
	row.add_child(value)
	cell.add_child(row)
	var word := _label(STAT_WORD_FONT)
	word.text = String(chip[2]).to_upper()
	word.add_theme_color_override("font_color", Color(Palette.SAND, 0.7))
	cell.add_child(word)
	return cell


func _stamp(target: Label = null) -> void:
	if target == null:
		target = _title
	var reduced: bool = game.reduced_motion_on() if game.has_method("reduced_motion_on") else (game.camera != null and game.camera.reduced_motion)
	if reduced:
		return
	_stamp_tween = create_tween()
	_stamp_tween.tween_callback(func():
		target.pivot_offset = target.size / 2.0
		target.scale = Vector2.ONE * STAMP_FROM
		target.rotation = deg_to_rad(STAMP_TILT))
	_stamp_tween.set_parallel(true)
	_stamp_tween.tween_property(target, "scale", Vector2.ONE, STAMP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stamp_tween.tween_property(target, "rotation", 0.0, STAMP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static var _ready_announced := false


static func reset_for_tests() -> void:
	_ready_announced = false


func _announce_ready() -> void:
	if _ready_announced:
		return
	_ready_announced = true
	print(ready_line(Time.get_ticks_msec()))


func ready_line(ms: int) -> String:
	var open: int = game.flow.roster().filter(game.pilot_choosable).size()
	var launch_set: String = game.tuning.option("profile") if game.tuning != null else "default"
	return "SCRAPKEEP_MENU_READY ms=%d profile=%s pilots=%d/%d stages=%d" % [ms, launch_set, open, game.flow.roster().size(), game.flow.run_stage_count()]


func _unstamp() -> void:
	if _stamp_tween != null:
		_stamp_tween.kill()
		_stamp_tween = null
	for label in [_title, _mark]:
		label.scale = Vector2.ONE
		label.rotation = 0.0


func _fade(show: bool) -> void:
	_layout_backdrop()
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	if show:
		visible = true
		_content.modulate.a = 0.0
		_tween.tween_property(_veil, "modulate:a", 1.0, FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var delay := float((load(VICTORY_SEAL_PATH) as Script).get("REVEAL_DELAY")) if _seal != null and _seal.is_processing() else 0.0
		_tween.tween_property(_content, "modulate:a", 1.0, FADE_IN).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return
	_tween.tween_property(_veil, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(_content, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func():
		if not game.flow.state_name() in MENU_STATES:
			visible = false)


func _layout_backdrop() -> void:
	var title := _state == "title" and _actions.visible and not _walking
	var title_menu := _state == "title" and not _walking
	var stage_live: bool = game.presentation != null and game.presentation.get("title_stage") != null
	if _dawn_backdrop != null:
		_dawn_backdrop.visible = _boarding >= 0 or ((title_menu or _state == "class_select") and (not stage_live or _dawn_fade != null))
	if not title and _title_more.visible:
		_set_compact_title(false)
	_title_shade.set_shader_parameter("compact", _title_more.visible)
	_title_sparks.visible = _title_more.visible
	var width := Wordmark.POSTER_WIDTH if _title_more.visible else Wordmark.COLUMN
	_veil.anchor_right = width if title else 1.0
	_veil.color = Wordmark.BACKDROP if title else (Color(Palette.CHARCOAL, 0.72) if title_menu else Color(Palette.CHARCOAL, 0.84))
	if _state == "dead":
		_veil.color = Color(Palette.CHARCOAL.darkened(0.42), 0.90)
	_veil.material = _title_shade if title else null
	if _sign != null:
		_sign.visible = title
		if title:
			_veil.color = Color.TRANSPARENT
			_veil.material = null
			_title_sparks.hide()
			_wordmark.hide()
			_sign.carry(_actions, _body)
	if title:
		_fit_name()
	else:
		_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if _seal != null and _state == "victory":
			_veil.color = Color((load(VICTORY_SEAL_PATH) as Script).get("INK"), 0.22)
			_content.anchor_top = 0.62
		elif _seal != null:
			_veil.color = Color((load(VICTORY_SEAL_PATH) as Script).get("INK"), 0.91)
		# The number plates reach past their rows; a won run's page gives them more room than a lost one.
		var won_page: bool = _state == "summary" and game.flow.run_won
		if won_page:
			_veil.color = Color((load(VICTORY_SEAL_PATH) as Script).get("INK"), WON_VEIL)
		var gap := float(UiTokens.GAP_L if won_page else UiTokens.GAP_S)
		_content.add_theme_constant_override("separation", int(gap) if _state in END_STATES else 24)
		if not _walking:
			_content.alignment = BoxContainer.ALIGNMENT_CENTER


func _fit_name() -> void:
	if _state == "title" and _actions.visible and not _walking:
		if _sign != null:
			TitleSign.fit(_content, _title)
		else:
			Wordmark.fit_menu(_content, _title, _title_more.visible)


func _clamp_content() -> void:
	if _content == null:
		return
	if _content.offset_right > _content.offset_left:
		_content.offset_right = _content.offset_left
	if _content.offset_bottom > _content.offset_top:
		_content.offset_bottom = _content.offset_top


# The player's text size, as far as the open page fits the screen. A page only ever gets smaller while it is open, so a
# page that answers the screen's size cannot swing to and fro.
func _fit_text() -> void:
	if game.text_size <= 1.0:
		return
	var open := _content.is_visible_in_tree()
	var page := 0
	if open:
		for child: Node in _content.get_children():
			if child is Control and (child as Control).visible:
				page = hash([page, child.get_instance_id()])
	if page != _text_page or game.text_size != _text_wish:
		_text_page = page
		_text_wish = game.text_size
		SettingsStore.hold_text_size(get_tree().root, _text_wish, _text_wish)
	if not open:
		return
	var need := _content.get_combined_minimum_size() + Vector2(0.0, UiTokens.GAP_XL)
	var screen := _screen()
	var fit := minf(screen.x / maxf(need.x, 1.0), screen.y / maxf(need.y, 1.0))
	if fit < 1.0:
		SettingsStore.hold_text_size(get_tree().root, _text_wish, get_tree().root.content_scale_factor * fit)


func _fit_actions() -> void:
	var title := _state == "title"
	_actions.custom_minimum_size.x = (TitleSign.WIDTH if _sign != null else Wordmark.BUTTON.x) if title else minf(_screen().x, NARROW_W) - 2.0 * SIDE
	_actions.add_theme_constant_override("v_separation", (TitleSign.POST_ROW_GAP if _sign != null and Makers.title == "post" else 6) if title else ACTION_GAP)


func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1600.0, 900.0)


var _screens_play_accum := 0.0
var _text_page := 0
var _text_wish := 1.0


func _process(delta: float) -> void:
	_fit_text()
	if _state == "title" and game.gameplay_ready() and not overlay_open():
		game.flow.serve_owed_supper()
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	var horde_on := root != null and bool(root.get_meta("horde_active", false))
	if horde_on and not visible and not (_state in MENU_STATES) and not ending_open() and _guard <= 0.0 and delta > 0.0:
		_screens_play_accum += delta
		if _screens_play_accum < 0.064:
			return
		delta = _screens_play_accum
		_screens_play_accum = 0.0
	else:
		_screens_play_accum = 0.0
	_guard = maxf(0.0, _guard - delta)
	_step_veil_wait(delta)
	_step_still_wait()
	if _seal != null and _state == "victory":
		var ceremony = game.presentation.get("ceremony") if game.presentation != null else null
		_seal.visible = ceremony == null or not ceremony.active()
	if ending_open():
		_ending_left = maxf(0.0, _ending_left - delta)
		if game.bot_driven and _ending_left <= 0.0:
			if is_instance_valid(ending_sequence):
				ending_sequence.skip()
			else:
				_close_ending()
	_step_latch_cue(delta)
	if not visible and not (_state in MENU_STATES):
		return
	_deal_cards(delta)
	if _state == "class_select":
		if _preview_script == null and (not game.has_method("gameplay_ready") or game.gameplay_ready()):
			_preview_script = load("res://src/ui/class_preview.gd")
		if _preview_script != null:
			_prepare_chosen()
	if _glyph_device != Glyphs.device:
		_sync_class_select_glyphs()
	_step_title(delta)
	_update_enabled()


func _step_dawn(delta: float, reduced: bool) -> void:
	if _dawn_backdrop.visible:
		_dawn_sparks.visible = not reduced
		if not reduced:
			_dawn_sparks.advance(delta)


func _step_title(delta: float) -> void:
	var reduced: bool = game.reduced_motion_on() if game.has_method("reduced_motion_on") else (game.camera != null and game.camera.reduced_motion)
	if _state == "class_select":
		_step_dawn(delta, reduced)
		return
	if _state != "title" or _play_plate == null:
		return
	var stage = game.presentation.get("title_stage") if game.presentation != null else null
	Wordmark.thump(_wordmark, stage.thump() if _wordmark.visible and stage != null else 0.0, _title_more.visible)
	_play_plate.breathe(delta, reduced)
	if game.has_method("gameplay_load_progress"):
		_play_plate.show_progress(game.gameplay_load_progress())
	_step_dawn(delta, reduced)
	if _title_more.visible and reduced:
		_set_compact_title(false)
		_layout_backdrop()
	elif _title_more.visible:
		_title_sparks.advance(delta)
		if _title_more.modulate.a < 1.0 and not game.has_meta(&"intro_hold"):
			_invite(move_toward(_title_more.modulate.a, 1.0, delta * 4.0))


func unseal_title(progress: float) -> void:
	if _state != "title" or not _title_more.visible:
		return
	_wordmark.visible = progress >= 1.0
	_invite(smoothstep(0.51, 0.95, progress))


func _invite(amount: float) -> void:
	_title_more.modulate.a = amount
	_play_plate.invite(amount)


func _title_navigation(event: InputEvent) -> bool:
	if event is InputEventAction and event.action.begins_with("ui_"):
		return event.pressed and not event.is_action("ui_accept")
	if event is InputEventKey and event.pressed and not event.echo and not event.is_action("ui_accept"):
		return true
	return event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up") or _backs(event)


func _open_title_choices(focus_camp := true) -> void:
	game.presentation.title_stage.skip_deck()
	_set_compact_title(false)
	_layout_backdrop()
	if focus_camp:
		button_for("camp").grab_focus()


func _set_compact_title(compact: bool) -> void:
	_title_more.visible = compact
	_wordmark.visible = _title.text == TITLE and _wordmark.texture != null
	_invite(0.0 if compact else 1.0)
	for button in _actions.get_children():
		button.visible = not compact or button.has_meta("primary")
	_body.visible = not compact and _body.text != ""


func _update_enabled() -> void:
	var live := _state in MENU_STATES and _state != "victory" and _guard <= 0.0
	if _state == "summary" and game != null and game.summary_shut():
		live = false
	var waiting: bool = _state == "title" and game != null and game.has_method("play_pending") and game.play_pending()
	var primary := _primary_title_button() if waiting else null
	for row in [_choices, _actions]:
		for child in row.get_children():
			(child as BaseButton).disabled = not live or child == primary
	_title_more.disabled = not live
	_refusal.visible = _state == "title" and _actions.visible and _refusal.text != ""


func _sync_class_select_glyphs() -> void:
	_glyph_device = Glyphs.device
	for card in _deck:
		if card != null and card.has_method("sync_glyphs"):
			card.sync_glyphs()
	if _state == "class_select" and _footer != null:
		_footer.setup([{"cap": "pad_a", "say": "A"}, {"say": "start"}] if Glyphs.is_pad() else [{"cap": "key_enter", "say": "Enter"}, {"say": "start"}])
	_more.set_key(Glyphs.of("interact"))


func _step_latch_cue(delta: float) -> void:
	var latched: bool = _state == "summary" and game.summary_latched and not ending_open()
	_latch_held = _latch_held + delta if latched else 0.0
	var glyph: String = game.held_glyph() if latched and _latch_held >= LATCH_CUE_AFTER else ""
	if glyph != _latch_glyph:
		_latch_glyph = glyph
		_latch_cue.setup(latch_cue_parts(glyph))
	_latch_cue.visible = glyph != ""
	_actions.modulate.a = LATCH_DIM if _latch_cue.visible else 1.0
	if _latch_cue.visible:
		var cue_size: Vector2 = _latch_cue.custom_minimum_size
		_latch_cue.size = cue_size
		_latch_cue.position = _actions.global_position + (_actions.size - cue_size) * 0.5


func latch_pressed() -> void:
	_latch_held = maxf(_latch_held, LATCH_CUE_AFTER)


static func latch_cue_parts(glyph: String) -> Array:
	if glyph == "":
		return []
	if not (glyph.begins_with("key_") or glyph.begins_with("pad_")):
		return [{"say": "Let go to continue"}]
	return [{"say": "Let go of"}, {"cap": glyph, "say": Keycap.label(glyph)}, {"say": "to continue"}]


func latch_cue_text() -> String:
	return _latch_cue.text() if _latch_cue.visible else ""


func tip_text() -> String:
	return _tip_said if is_instance_valid(_tip) and _tip.visible else ""


func button_for(action: String) -> Button:
	if action == "prologue_next":
		return _more if prologue_showing() else null
	if action == "back":
		if _page_visible(_settings_node):
			return _settings_node.back
		if _page_visible(_work_orders_node):
			return _work_orders_node.back
		if _page_visible(_logbook_node):
			return _logbook_node.back
		if _page_visible(_camp_node):
			return _camp_node.back
		if _page_visible(_jukebox_node):
			return _jukebox_node.back
		if _page_visible(_radio_node):
			return _radio_node.back
		return _achievements_node.back if _page_visible(_achievements_node) else _help.back
	if action == "breath":
		return _breath_row if _breath_row.visible else null
	for child in _actions.get_children():
		if child.action == action:
			return child
	return null


func class_cards() -> Array:
	return _choices.get_children()


func _card_gap(count: int) -> float:
	return CARD_GAP if count <= 4 else CARD_GAP_TIGHT


func _card_width(count: int) -> float:
	return minf(CARD_MAX, (_screen().x - 2.0 * SIDE - (count - 1) * _card_gap(count)) / maxf(1.0, count))


func roster_ready() -> bool:
	return not _deck.is_empty() and _deck.size() == game.flow.roster().size()


func roster_visible() -> bool:
	return roster_ready() and _choices.is_visible_in_tree() and _content.modulate.a >= 0.5 and _deck[0].size.x > 0.0


func prepare_card() -> void:
	_deal_card()


func prepare_preview(script: Script) -> void:
	_preview_script = script
	if _state == "title" and not _deck.is_empty():
		_present(_deck[0])


func _present(card: Control) -> void:
	if is_instance_valid(_presenting) and _presenting != card:
		_presenting.retire_preview()
	_presenting = card
	card.prepare_preview(_preview_script, game.get("first_draws"))


func _prepare_chosen() -> void:
	if _boarding >= 0:
		if _shot.get_child_count() == 0:
			var chosen: Control = _deck[_boarding]
			_present(chosen)
			chosen.move_to_shot(_shot)
		return
	if not _choices.visible:
		return
	for card in _deck:
		if card.is_open():
			_present(card)
			return


func release_cockpit() -> Control:
	var shot := _shot
	_shot = null
	_boarding = -1
	return shot


# Where a pilot's card lies in the deck. A card that is still to come is dealt now; -1 is a pilot with no card.
func _seat_of(def: Resource) -> int:
	var here := func(card): return card.def == def
	var seat := _deck.find_custom(here)
	while seat < 0 and _deal_card():
		seat = _deck.find_custom(here)
	return seat


func wait_for_park(index: int) -> void:
	var seat := _seat_of(game.flow.classes[index])
	if seat < 0 or _boarding == seat:
		return
	_boarding = seat
	end_prologue()
	_choices.hide()
	_shot = Boarding.new()
	_shot.name = "Boarding"
	_shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_shot.texture = _deck[seat].portrait_texture()
	_shot.custom_minimum_size = Vector2(760, 500)
	_shot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_shot)
	_shot.set_process(not game.reduced_motion_on())
	_content.move_child(_shot, _choices.get_index())
	_body.hide()
	_end_dawn_fade()
	_dawn_backdrop.show()
	_footer.setup([{"cap": "key_esc", "say": "Esc"}, {"say": "back"}], [{"cap": "pad_b", "say": "B"}, {"say": "back"}])


func _deal_card() -> bool:
	var classes: Array = game.flow.roster()
	var pilots: Array = classes.filter(game.pilot_choosable)
	var waiting: Array = classes.filter(func(def): return def not in pilots)
	var seats := ceili(waiting.size() * 0.5)
	var columns := pilots.size() + seats
	var width := floorf(_card_width(columns))
	var wanted := [classes.duplicate(), pilots, width]
	if wanted != _deck_for:
		_drop_deck()
		_deck_for = wanted
		_choices.configure(columns, width, _card_gap(columns))
	if _deck.size() >= classes.size():
		return false
	var class_card := load(CLASS_CARD_PATH) as Script
	var card_height := float(class_card.get("HEIGHT"))
	var def = classes[_deck.size()]
	var gap := _card_gap(columns)
	var compact: bool = waiting.size() > 1 and def in waiting
	var height := (card_height - CARD_GAP_TIGHT) * 0.5 if compact else card_height
	var card = class_card.new(def, "key_%d" % (_deck.size() + 1), width, height)
	var column := pilots.find(def) if waiting.size() > 1 else _deck.size()
	var row := 0
	if column < 0:
		var seat := waiting.find(def)
		column = pilots.size() + seat % seats
		row = int(seat >= seats)
	_choices.custom_minimum_size = Vector2(columns * (width + gap) - gap, card_height)
	card.column = column
	card.size = card.custom_minimum_size
	card.span(_choices.closed_width(), _choices.open_width())
	card.position = Vector2(column * (width + gap), row * (height + CARD_GAP_TIGHT))
	card.pressed.connect(_press.bind(card.key))
	_deck.append(card)
	_lock_card(card)
	return true


func _lock_card(card) -> void:
	var class_card := load(CLASS_CARD_PATH) as Script
	var lock := [not game.pilot_choosable(card.def), String(class_card.call("unlock_hint", card.def, game.progress))]
	if _deck_lock.get(card) != lock:
		_deck_lock[card] = lock
		card.set_locked(lock[0], lock[1])


func _drop_deck() -> void:
	for card in _deck:
		if is_instance_valid(card) and card.get_parent() == null:
			card.free()
	_deck.clear()
	_deck_lock.clear()
	_deck_for = []


func _deal_cards(delta: float) -> void:
	if _state != "title" or game.flow == null:
		return
	if game.has_method("gameplay_ready") and not game.gameplay_ready():
		return
	_deal_wait = maxf(0.0, _deal_wait - delta)
	var stage = game.presentation.get("title_stage") if game.presentation != null else null
	if stage != null:
		if visible and _actions.visible and not _page_visible(_settings_node) and not overlay_open():
			stage.step_intro_idle(delta)
		else:
			stage.reset_intro_idle()
	if _deal_wait > 0.0 or (stage != null and stage.intro_playing()):
		return
	if _deck.size() < game.flow.roster().size():
		_deal_card()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_drop_deck()


func _level_text(row: Array) -> void:
	for pick in [func(c): return c.name_label(), func(c): return c.role_label(), func(c): return c.fantasy_label()]:
		var tallest := 0.0
		for card in row:
			tallest = maxf(tallest, pick.call(card).get_combined_minimum_size().y)
		for card in row:
			pick.call(card).custom_minimum_size.y = tallest


func _queue_level() -> void:
	_level_tries = LEVEL_TRIES
	if not get_tree().process_frame.is_connected(_level_cards):
		get_tree().process_frame.connect(_level_cards)


# Godot Containers sort after physics ticks or at frame end, so on tickless frames process_frame fires before first layout.
func _level_cards() -> void:
	var row := class_cards()
	var ready: bool = not row.is_empty() and row.all(func(c): return c.laid_out())
	_level_tries -= 1
	if not ready and _level_tries > 0:
		return
	get_tree().process_frame.disconnect(_level_cards)
	if not ready:
		return
	_level_text(row.filter(func(c): return c.role_label() != null))
	var spill: float = row.reduce(func(m, c): return maxf(m, c.overflow()), 0.0)
	for card in row:
		card.shrink_preview(spill)


func body_text() -> String:
	var lines := PackedStringArray()
	if _body.text != "":
		lines.append(said_body())
		if tip_text() != "":
			lines.append(tip_text())
		lines.append("")
	for card in _choices.get_children():
		lines.append("%s   %s" % [Keycap.label(card.key), card.words().to_lower()])
	for button in _actions.get_children():
		lines.append("%s   %s" % [Keycap.label(button.key), button.text.to_lower()])
	if refusal_text() != "":
		lines.append("")
		lines.append(refusal_text())
	return "\n".join(lines)


# Lamps run down both launch rails even while the 3D cockpit is being fitted.
class Boarding extends TextureRect:
	var travel := 0.0

	func _input(event: InputEvent) -> void:
		if is_visible_in_tree() and get_child_count() == 1 and get_child(0).look_input(event):
			get_viewport().set_input_as_handled()

	func _process(delta: float) -> void:
		travel = fmod(travel + delta * 7.0, 12.0)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(-5, -5, size.x + 10, size.y + 10), Palette.AMBER, false, 4.0)
		for side in [-1.0, 1.0]:
			var x: float = -28.0 if side < 0 else size.x + 28.0
			for i in 12:
				var at := Vector2(x, size.y * (i + 0.5) / 12.0)
				var glow := clampf(1.0 - fposmod(travel - i, 12.0) / 4.0, 0.0, 1.0)
				var tint := Color(Palette.AMBER, 0.25 + glow * 0.75)
				draw_polyline(PackedVector2Array([at + Vector2(-11, -7), at + Vector2(0, 5), at + Vector2(11, -7)]), tint, 5.0, true)
