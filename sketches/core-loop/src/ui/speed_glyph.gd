extends Control

const SpeedTier := preload("res://src/movement/speed_tier.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")


const CHEVRON := float(UiTokens.GAP_XL)
const STEP := float(UiTokens.GAP_L)
const SLOTS := 3
const UNLIT_ALPHA := 0.28
const PAD_X := float(UiTokens.GAP_M)
const PAD_Y := float(UiTokens.GAP_S)

var tier := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(PAD_X * 2.0 + CHEVRON + STEP * (SLOTS - 1), PAD_Y * 2.0 + CHEVRON)
	size = custom_minimum_size


func set_tier(value: int) -> void:
	if value != tier:
		tier = value
		queue_redraw()


func drawn_marks() -> bool:
	return visible


func _draw() -> void:
	var fleet_fill := UiTokens.hand_fill(UiTokens.Hand.FLEET)
	UiDraw.hand_plate(self, Rect2(Vector2.ZERO, size), UiTokens.Hand.FLEET)
	var lit := UiTokens.lift_contrast(SpeedTier.COLORS[clampi(tier, 0, SpeedTier.COLORS.size() - 1)], fleet_fill, 4.5)
	var out_pts := PackedVector2Array()
	var fill_pts := PackedVector2Array()
	var fill_cols := PackedColorArray()
	var hi_pts := PackedVector2Array()
	var hi_col := lit.lightened(0.32)
	for i in SLOTS:
		var active := i < tier
		var tint := lit if active else Color(UiTokens.TEXT, UNLIT_ALPHA)
		var x := PAD_X + i * STEP + CHEVRON * 0.25
		var y := PAD_Y
		var p0 := Vector2(x, y + CHEVRON * 0.14)
		var p1 := Vector2(x + CHEVRON * 0.44, y + CHEVRON * 0.5)
		var p2 := Vector2(x, y + CHEVRON * 0.86)
		out_pts.append(p0)
		out_pts.append(p1)
		out_pts.append(p1)
		out_pts.append(p2)
		fill_pts.append(p0)
		fill_pts.append(p1)
		fill_pts.append(p1)
		fill_pts.append(p2)
		fill_cols.append(tint)
		fill_cols.append(tint)
		if active:
			hi_pts.append(p0)
			hi_pts.append(p1)
	draw_multiline(out_pts, UiDraw.OUTLINE, 8.0, true)
	draw_multiline_colors(fill_pts, fill_cols, 4.5, true)
	if not hi_pts.is_empty():
		draw_multiline(hi_pts, hi_col, 1.6, true)
