extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")


const GAP_XS := 4
const GAP_S := 8
const GAP_M := 12
const GAP_L := 16
const GAP_XL := 24
const GAP_XXL := 32
const GAP_XXXL := 48
const SPACE := [0, GAP_XS, GAP_S, GAP_M, GAP_L, GAP_XL, GAP_XXL, GAP_XXXL]

const CAPTION := WordBudget.CAPTION_MIN_PX
const BODY := 18
const LABEL := 22
const HEADING := 32
const DISPLAY := 56
const TYPE := [CAPTION, BODY, LABEL, HEADING, DISPLAY]

const INK := Palette.CHARCOAL
const TEXT := Palette.LEDGER_CREAM
const ACCENT := Palette.AMBER
const LINE := Color("6f7776")
const STEEL_EDGE := Palette.STEEL_RIM
const STEEL_FILL := Palette.STEEL_PLATE
# Second rank words on steel.
const STEEL_QUIET := Palette.STEEL_QUIET
# The warning red, light enough to be read as words on a plate.
const ALERT := Color("ff5a48")
const COLORS := [INK, TEXT, ACCENT, LINE, ALERT]
const THEME_PATH := "res://assets/ui/scrapkeep_theme.tres"

const PLATE_ALPHA := 0.92
const DISABLED_ALPHA := 0.45
const TARGET := 56.0
const RADIUS := 6
static var reduced_motion: bool:
	get:
		return MotionPrefs.reduced_motion
	set(value):
		MotionPrefs.reduced_motion = value
const EDGE := 2
const FOCUS_EDGE := 3
const NINE_PATCH_MARGIN := 32.0
const NINE_PATCH_TEXTURES := {
	Hand.KEEPER: "res://assets/textures/ui/nb3_plate_keeper.png",
	Hand.FLEET: "res://assets/textures/ui/nb3_plate_fleet.png",
	Hand.OLD_WORKS: "res://assets/textures/ui/nb3_plate_old_works.png",
	Hand.ROGUE: "res://assets/textures/ui/nb3_plate_rogue.png",
}
const HAND_VARIATIONS := {
	Hand.KEEPER: "KeeperPlate",
	Hand.FLEET: "FleetPlate",
	Hand.OLD_WORKS: "OldWorksPlate",
	Hand.ROGUE: "RoguePlate",
}


const QUIET_ALPHA := 0.7


static func quiet(color := TEXT) -> Color:
	return Color(color, QUIET_ALPHA)


static func disabled(color: Color) -> Color:
	return Color(color, DISABLED_ALPHA)


const STEEL_HAND := {"fill": STEEL_FILL, "edge": STEEL_EDGE, "ink": Palette.LEDGER_CREAM, "quiet": STEEL_QUIET,
	"caption": CAPTION, "tilt": 0.0, "trans": Tween.TRANS_QUAD}
const OLD_WORKS_HAND := {"fill": STEEL_FILL, "edge": STEEL_EDGE, "ink": Palette.LEDGER_CREAM, "quiet": STEEL_QUIET,
	"seam": STEEL_EDGE, "kindness_seam": Palette.KINDNESS, "caption": CAPTION, "tilt": 0.0, "trans": Tween.TRANS_QUAD}

enum Hand { KEEPER, FLEET, OLD_WORKS, ROGUE }

# Every maker's boards are the same enamel on steel now; the picture and the words say whose it is.
const HANDS := {
	Hand.KEEPER: STEEL_HAND,
	Hand.FLEET: STEEL_HAND,
	Hand.OLD_WORKS: OLD_WORKS_HAND,
	Hand.ROGUE: STEEL_HAND,
}


static var _nine_patch_cache := {}
static var _texture_cache := {}


static func reset_for_tests() -> void:
	_nine_patch_cache.clear()
	_texture_cache.clear()


static func hand_fill(which: int) -> Color:
	return HANDS[which].fill


static func hand_edge(which: int) -> Color:
	return HANDS[which].edge


static func lift_contrast(fg: Color, bg: Color, floor := 4.5, toward := Palette.LEDGER_CREAM) -> Color:
	if contrast(fg, bg) >= floor:
		return fg
	var target := toward if contrast(toward, bg) >= contrast(Color.WHITE, bg) else Color.WHITE
	var lo := 0.0
	var hi := 1.0
	for _i in 10:
		var mid := (lo + hi) * 0.5
		if contrast(fg.lerp(target, mid), bg) >= floor:
			hi = mid
		else:
			lo = mid
	return Color(fg.lerp(target, hi), fg.a)


static func hand(which: int) -> Dictionary:
	var row: Dictionary = HANDS[which].duplicate()
	if reduced_motion:
		row.tilt = 0.0
		row.trans = Tween.TRANS_LINEAR
	return row


static func plate(edge: Color, width := EDGE, fill := true) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = fill
	box.bg_color = Color(INK, PLATE_ALPHA)
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(RADIUS)
	box.corner_detail = 1
	box.content_margin_left = GAP_L
	box.content_margin_right = GAP_L
	box.content_margin_top = GAP_S
	box.content_margin_bottom = GAP_S
	return box


static func nine_patch_path(which: int) -> String:
	return String(NINE_PATCH_TEXTURES.get(which, NINE_PATCH_TEXTURES[Hand.KEEPER]))


static func nine_patch_texture(which: int) -> Texture2D:
	if _texture_cache.has(which):
		return _texture_cache[which]
	var path := nine_patch_path(which)
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_texture_cache[which] = tex
	return tex


static func nine_patch(which: int, width := EDGE, fill := true) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = nine_patch_texture(which)
	box.draw_center = fill
	box.texture_margin_left = NINE_PATCH_MARGIN
	box.texture_margin_right = NINE_PATCH_MARGIN
	box.texture_margin_top = NINE_PATCH_MARGIN
	box.texture_margin_bottom = NINE_PATCH_MARGIN
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	box.content_margin_left = GAP_XXL
	box.content_margin_right = GAP_XXL
	box.content_margin_top = GAP_XL
	box.content_margin_bottom = GAP_XL
	var extra := maxf(0.0, float(width - EDGE))
	if extra > 0.0:
		box.set_expand_margin_all(extra)
	return box


static func nine_patch_cached(which: int, width := EDGE, fill := true) -> StyleBoxTexture:
	var key := Vector3i(which, width, 1 if fill else 0)
	if not _nine_patch_cache.has(key):
		_nine_patch_cache[key] = nine_patch(which, width, fill)
	return _nine_patch_cache[key]


static func focus_ring(left := float(GAP_L)) -> StyleBoxFlat:
	var box := plate(TEXT, FOCUS_EDGE, false)
	box.content_margin_left = left
	box.set_expand_margin_all(FOCUS_EDGE + 1.0)
	return box


static func theme() -> Theme:
	var t := Theme.new()
	# Every word without a font of its own takes this one, also the words that stand in the world.
	t.default_font = UiFonts.bold()
	t.default_font_size = BODY
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(INK, 0.85))
	for kind in ["Button", "CheckBox", "OptionButton"]:
		t.set_font_size("font_size", kind, LABEL)
		t.set_color("font_color", kind, TEXT)
		t.set_color("font_hover_color", kind, TEXT)
		t.set_color("font_focus_color", kind, TEXT)
		t.set_color("font_pressed_color", kind, ACCENT)
		t.set_color("font_disabled_color", kind, disabled(TEXT))
		t.set_stylebox("normal", kind, plate(LINE))
		t.set_stylebox("hover", kind, plate(TEXT))
		t.set_stylebox("pressed", kind, plate(ACCENT, FOCUS_EDGE))
		t.set_stylebox("disabled", kind, plate(disabled(LINE)))
		t.set_stylebox("focus", kind, focus_ring())
	for bar in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(INK, PLATE_ALPHA)
		track.set_corner_radius_all(RADIUS)
		track.set_content_margin_all(GAP_XS)
		t.set_stylebox("scroll", bar, track)
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var grab := StyleBoxFlat.new()
			grab.bg_color = {"grabber": LINE, "grabber_highlight": TEXT, "grabber_pressed": ACCENT}[state]
			grab.set_corner_radius_all(RADIUS)
			grab.set_content_margin_all(GAP_XS)
			t.set_stylebox(state, bar, grab)
	var panel := plate(LINE)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	for which in HAND_VARIATIONS:
		var variation: String = HAND_VARIATIONS[which]
		var row: Dictionary = HANDS[which]
		t.set_type_variation(variation, "PanelContainer")
		t.set_stylebox("panel", variation, nine_patch(which))
		t.set_color("font_color", variation, row.ink)
		t.set_color("font_outline_color", variation, Color(row.fill, 0.9))
	_add_container_variations(t)
	_add_typography_variations(t)
	_add_control_variations(t)
	return t


static func _add_container_variations(t: Theme) -> void:
	for pair: Array in [
		["StackTight", 0], ["StackXS", GAP_XS], ["StackS", GAP_S],
		["StackM", GAP_M], ["StackL", GAP_L], ["StackXL", GAP_XL],
	]:
		var vname: String = pair[0]
		t.set_type_variation(vname, "VBoxContainer")
		t.set_constant("separation", vname, int(pair[1]))
	for pair: Array in [
		["RowXS", GAP_XS], ["RowS", GAP_S], ["RowM", GAP_M],
		["RowL", GAP_L], ["RowXL", GAP_XL], ["RowXXXL", GAP_XXXL],
	]:
		var vname: String = pair[0]
		t.set_type_variation(vname, "HBoxContainer")
		t.set_constant("separation", vname, int(pair[1]))
	for spec: Array in [
		["GridM", GAP_M, GAP_M],
		["GridXL", GAP_XL, GAP_M],
	]:
		var gname: String = spec[0]
		t.set_type_variation(gname, "GridContainer")
		t.set_constant("h_separation", gname, int(spec[1]))
		t.set_constant("v_separation", gname, int(spec[2]))
	t.set_type_variation("FlowS", "HFlowContainer")
	t.set_constant("h_separation", "FlowS", GAP_S)
	t.set_type_variation("FlowM", "HFlowContainer")
	t.set_constant("h_separation", "FlowM", GAP_M)
	t.set_constant("v_separation", "FlowM", GAP_M)


static func _add_typography_variations(t: Theme) -> void:
	t.set_type_variation("LabelDisplay", "Label")
	t.set_font_size("font_size", "LabelDisplay", DISPLAY)
	t.set_type_variation("LabelHeading", "Label")
	t.set_font_size("font_size", "LabelHeading", HEADING)
	t.set_type_variation("LabelLabel", "Label")
	t.set_font_size("font_size", "LabelLabel", LABEL)
	t.set_type_variation("LabelBody", "Label")
	t.set_font_size("font_size", "LabelBody", BODY)
	t.set_color("font_color", "LabelBody", Palette.SAND)
	t.set_constant("line_spacing", "LabelBody", GAP_XS)
	t.set_type_variation("LabelCaption", "Label")
	t.set_font_size("font_size", "LabelCaption", CAPTION)
	t.set_color("font_color", "LabelCaption", Palette.SAND)
	t.set_type_variation("LabelMonoHeading", "Label")
	t.set_font("font", "LabelMonoHeading", UiFonts.mono())
	t.set_font_size("font_size", "LabelMonoHeading", HEADING)
	t.set_type_variation("HudLabel", "Label")
	t.set_color("font_outline_color", "HudLabel", Color(0.0, 0.0, 0.0, 0.85))
	t.set_constant("outline_size", "HudLabel", 6)
	for pair: Array in [
		["HudLabelCaption", CAPTION],
		["HudLabelBody", BODY],
		["HudLabelLabel", LABEL],
	]:
		var hname: String = pair[0]
		t.set_type_variation(hname, "HudLabel")
		t.set_font_size("font_size", hname, int(pair[1]))


static func _add_control_variations(t: Theme) -> void:
	t.set_type_variation("RowButton", "Button")
	t.set_font_size("font_size", "RowButton", BODY)
	t.set_color("font_color", "RowButton", Palette.SAND)
	t.set_color("font_hover_color", "RowButton", TEXT)
	t.set_color("font_pressed_color", "RowButton", TEXT)
	t.set_color("font_focus_color", "RowButton", TEXT)
	t.set_color("font_disabled_color", "RowButton", quiet())
	t.set_type_variation("RowButtonCaption", "RowButton")
	t.set_font_size("font_size", "RowButtonCaption", CAPTION)
	t.set_constant("h_separation", "RowButtonCaption", GAP_M)
	t.set_type_variation("ChoiceButtonHeading", "Button")
	t.set_font_size("font_size", "ChoiceButtonHeading", HEADING)
	t.set_type_variation("ChoiceButtonBody", "Button")
	t.set_font_size("font_size", "ChoiceButtonBody", BODY)
	t.set_type_variation("HandTabButton", "Button")
	t.set_color("font_color", "HandTabButton", Palette.SAND)
	t.set_color("font_hover_color", "HandTabButton", TEXT)
	t.set_color("font_pressed_color", "HandTabButton", ACCENT)
	t.set_color("font_focus_color", "HandTabButton", TEXT)
	var meter_bg := StyleBoxFlat.new()
	meter_bg.bg_color = INK.darkened(0.50)
	var meter_fill := StyleBoxFlat.new()
	meter_fill.bg_color = ACCENT
	t.set_type_variation("MeterBar", "ProgressBar")
	t.set_stylebox("background", "MeterBar", meter_bg)
	t.set_stylebox("fill", "MeterBar", meter_fill)
	var toast_plate := StyleBoxFlat.new()
	toast_plate.bg_color = Color(STEEL_FILL, 0.99)
	toast_plate.border_color = STEEL_EDGE
	toast_plate.set_border_width_all(1)
	toast_plate.set_corner_radius_all(RADIUS)
	toast_plate.shadow_size = 2
	toast_plate.shadow_color = Color(0.07, 0.055, 0.043, 0.92)
	toast_plate.content_margin_left = GAP_L
	toast_plate.content_margin_right = GAP_L
	toast_plate.content_margin_top = GAP_S
	toast_plate.content_margin_bottom = GAP_S
	t.set_type_variation("HudToastPlate", "PanelContainer")
	t.set_stylebox("panel", "HudToastPlate", toast_plate)
	var ach_plate := nine_patch(Hand.KEEPER)
	ach_plate.texture_margin_left = 18.0
	ach_plate.texture_margin_right = 18.0
	ach_plate.texture_margin_top = 6.0
	ach_plate.texture_margin_bottom = 6.0
	ach_plate.content_margin_left = GAP_XXL
	ach_plate.content_margin_right = GAP_XXL
	ach_plate.content_margin_top = GAP_S
	ach_plate.content_margin_bottom = GAP_S
	t.set_type_variation("HudAchPlate", "PanelContainer")
	t.set_stylebox("panel", "HudAchPlate", ach_plate)
	var lore_plate := nine_patch(Hand.KEEPER)
	lore_plate.texture_margin_left = 18.0
	lore_plate.texture_margin_right = 18.0
	lore_plate.texture_margin_top = 8.0
	lore_plate.texture_margin_bottom = 8.0
	lore_plate.content_margin_left = GAP_XL
	lore_plate.content_margin_right = GAP_XL
	lore_plate.content_margin_top = GAP_M
	lore_plate.content_margin_bottom = GAP_M
	t.set_type_variation("HudLorePlate", "PanelContainer")
	t.set_stylebox("panel", "HudLorePlate", lore_plate)
	var call_plate := nine_patch(Hand.FLEET)
	call_plate.content_margin_left = GAP_XXL
	call_plate.content_margin_right = GAP_XXL
	call_plate.content_margin_top = GAP_L
	call_plate.content_margin_bottom = GAP_L
	t.set_type_variation("HudCallPlate", "PanelContainer")
	t.set_stylebox("panel", "HudCallPlate", call_plate)
	var pill_plate := plate(Palette.SLATE, 0)
	pill_plate.content_margin_left = 14
	pill_plate.content_margin_right = 16
	pill_plate.content_margin_top = GAP_S
	pill_plate.content_margin_bottom = GAP_S
	t.set_type_variation("HudSandboxPill", "PanelContainer")
	t.set_stylebox("panel", "HudSandboxPill", pill_plate)
	t.set_type_variation("CopperSocket", "PanelContainer")
	t.set_stylebox("panel", "CopperSocket", plate(Palette.COPPER, EDGE))


# Runs past its end a little and settles: how a card or a tile lands.
static func spring_snap(x: float, reduced := false) -> float:
	if reduced:
		return 1.0
	var u := clampf(x, 0.0, 1.0)
	var inv := 1.0 - u
	return 1.0 - inv * inv * inv + 0.08 * sin(u * PI) * inv


static func contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _luminance(c: Color) -> float:
	var lin := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)
