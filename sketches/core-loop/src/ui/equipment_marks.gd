extends "res://src/presentation/equipment_atlas.gd"

const Icons := preload("res://src/ui/icons.gd")
const Palette := preload("res://src/core/palette.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")


static func forged_stamps(id: String) -> PackedStringArray:
	if not ItemGen.is_generated(id):
		return PackedStringArray()
	var recipe := ItemGen.parse(id)
	if recipe.is_empty():
		return PackedStringArray()
	return PackedStringArray(["el_" + recipe.element if recipe.element != "" else "", "trg_" + recipe.trigger])


static func draw_stamps(canvas: Control, box: Rect2, stamps: PackedStringArray, side: float, alpha := 1.0) -> void:
	for i in stamps.size():
		var id := stamps[i]
		if id.is_empty():
			continue
		var hub := Vector2(box.position.x if i == 0 else box.end.x, box.end.y)
		var rect := Rect2(hub - Vector2.ONE * side * 0.5, Vector2.ONE * side)
		UiDraw.badge_circle(canvas, hub, side * 0.62, Palette.CHARCOAL, Color(Palette.COPPER, alpha))
		UiDraw.icon(canvas, Icons.texture(id), rect.grow(-2.0), Icons.tint(id, Color(Palette.SAND, alpha)))


# One recipe, whether it just fired beside a target or formed above the ball.
static func draw_pair(canvas: Control, left: Vector2, parts: Array, result: Texture2D, ink: Color, pop := 0.0) -> void:
	var white := Color(Color.WHITE, ink.a)
	for i in 2:
		var at := left + Vector2.RIGHT * (15.0 + 50.0 * i)
		canvas.draw_texture_rect(parts[i], Rect2(at - Vector2.ONE * 15, Vector2.ONE * 30), false, white)
	var join := left + Vector2.RIGHT * 40.0
	for direction in [Vector2.RIGHT, Vector2.DOWN]:
		canvas.draw_line(join - direction * 5.0, join + direction * 5.0, ink, 2.4, true)
	var tip := left + Vector2.RIGHT * 103.0
	canvas.draw_line(tip - Vector2.RIGHT * 18.0, tip, ink, 2.5, true)
	canvas.draw_polyline(PackedVector2Array([tip - Vector2(7, 7), tip, tip - Vector2(7, -7)]), ink, 2.5, true)
	var hub := left + Vector2.RIGHT * 130.0
	var radius := 19.0 + 3.0 * pop
	canvas.draw_circle(hub, radius, Color(ink, 0.19 * ink.a))
	canvas.draw_arc(hub, radius, 0.0, TAU, 24, ink, 1.8, true)
	canvas.draw_texture_rect(result, Rect2(hub - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, white)


static func chip(id: String, side: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = for_id(id)
	icon.custom_minimum_size = Vector2.ONE * side
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.visible = icon.texture != null
	var stamps := forged_stamps(id)
	if not stamps.is_empty():
		var box := Rect2(Vector2.ZERO, Vector2.ONE * side).grow(-side * 0.12)
		icon.draw.connect(draw_stamps.bind(icon, box, stamps, minf(side * 0.36, 18.0)))
	return icon
