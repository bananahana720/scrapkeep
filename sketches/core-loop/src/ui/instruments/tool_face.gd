extends RefCounted

# How one tool looks as an instrument. A tool that is used up and comes back is a tube with a column of
# light, one that charges up is a magic eye that closes.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ToolMeaning := preload("res://src/ui/instruments/tool_meaning.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const EYES := ["special", "movement", "smash", "ultimate"]
const BARS := 6
# The signs, as shares of the instrument they stand in. They are read at arm's length at 1280 x 720.
const TUBE_SIGN := 0.68
const EYE_SIGN := 0.38
const EYE_HUB := 0.215
const FUSE_CELLS := 3
const WAIT_RING := 26.0
const WAIT_PIECES := 8
const WAIT_GAP := 0.16
const FUSE_GAP := 4.0

static var _add: CanvasItemMaterial


class Layer extends Node2D:
	var _paint: Callable

	func _init(paint: Callable) -> void:
		_paint = paint

	func _draw() -> void:
		_paint.call(self)


static func reset_for_tests() -> void:
	_add = null


static func additive() -> CanvasItemMaterial:
	if _add == null:
		_add = CanvasItemMaterial.new()
		_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add


# How bright a tool stands there: all but one step back while the world waits for that one.
static func standing(tool: Reading.Tool) -> float:
	return (1.0 - 0.62 * tool.back) * tool.wake


static func kind(tool: Reading.Tool) -> String:
	return "eye" if tool.slot in EYES else "tube"


static func sign_of(tool: Reading.Tool) -> Texture2D:
	if tool.picture != "":
		return ToolMeaning.sign_of(tool.picture)
	return tool.entry.gear_mark if tool.entry.has("gear_mark") else AbilitySlots.sign_of(tool.entry)


# How far under its socket a hanging tool still is (1 to 0), and how it is turned: it rises, then it is screwed in.
static func rise(tool: Reading.Tool) -> float:
	var t := clampf(tool.fit / 0.3, 0.0, 1.0)
	return lerpf(1.0, 0.16, t * (2.0 - t)) if t < 1.0 else 0.16 * clampf((Reading.SEATED - tool.fit) / (Reading.SEATED - 0.3), 0.0, 1.0)


static func turned(tool: Reading.Tool) -> float:
	if tool.fit <= 0.3 or tool.fit >= Reading.SEATED:
		return 1.0
	return maxf(0.22, absf(cos((tool.fit - 0.3) / (Reading.SEATED - 0.3) * PI * 3.0)))


# 1 held over its place, 0 standing in it: it falls, lands at half time and is screwed down.
static func drop(tool: Reading.Tool) -> float:
	var t := clampf(tool.fit / 0.5, 0.0, 1.0)
	return 1.0 - t * t


static func jolt(tool: Reading.Tool) -> Vector2:
	if tool.fit >= Reading.SEATED and tool.fit < 1.0:
		var t := (tool.fit - Reading.SEATED) / (1.0 - Reading.SEATED)
		return Vector2(0.0, sin(t * TAU * 1.5) * 4.0 * (1.0 - t))
	return Vector2(sin(tool.no * 60.0) * 3.0 * tool.no, 0.0)


# Everything a drawing is made from, in steps one can see. The same list draws nothing anew.
static func signature(reading: Reading, room: Vector2) -> Array:
	var out := [room]
	for tool in reading.tools:
		out.append_array(mark(tool))
	return out


# The same for one tool.
static func mark(tool: Reading.Tool) -> Array:
	return [tool.slot, tool.state, snappedf(tool.fill, 0.01), snappedf(tool.glow, 0.01), snappedf(tool.fit, 0.001), snappedf(tool.key, 0.05),
			tool.picked, snappedf(tool.left, 0.03), tool.picture, snappedf(tool.called, 0.01), snappedf(tool.back, 0.01), snappedf(tool.no, 0.02), snappedf(tool.pulse, 0.02), snappedf(tool.warm, 0.02), snappedf(tool.wake, 0.02), tool.sections, tool.plate]


# What a tube shows, on the pipe and at the ball alike: both ask here and nowhere else.
static func parts(tool: Reading.Tool) -> int:
	return maxi(1, tool.sections.size())


# How much stands in one of its parts, 0 to 1.
static func level(tool: Reading.Tool, i := 0) -> float:
	return tool.sections[i] if tool.sections.size() > 1 else tool.fill


# Whether that part can be used now: its column burns, any other is cold.
static func whole(tool: Reading.Tool, i := 0) -> bool:
	return tool.is_lit() and level(tool, i) >= 1.0


# How bright a tube burns. Lit is one thing and dark another: what refills does not glow before it is there. A ready
# tool that rests or steps back is dimmer, never dark.
static func burn(tool: Reading.Tool) -> float:
	return smoothstep(0.35, 0.9, tool.glow) * standing(tool) * Reading.filament(tool.warm) if tool.is_lit() else 0.0


static func tube_light(on: CanvasItem, tool: Reading.Tool, rect: Rect2, there: float) -> void:
	var g := burn(tool) * there
	var unit := rect.size.x
	var mid := rect.position + Vector2(unit * 0.5, unit * 0.68)
	var ink := Kit.PHOSPHOR
	if g > 0.02:
		var wide := unit * (1.25 + 0.5 * tool.pulse)
		on.draw_texture_rect(Kit.halo(), Rect2(mid - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false, Color(ink, 0.55 * g * g))
	var side := unit * TUBE_SIGN
	var face := Rect2(mid - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	# A cold sign is still to be made out: the wire is there, it does not burn.
	on.draw_texture_rect(sign_of(tool), face, false, Color(ink.lerp(Color.WHITE, 0.45 * g), maxf(0.16 * there, g)))
	var foot := rect.position + Vector2(unit * 0.5, unit * 1.46)
	if parts(tool) == 1:
		var step := unit * 0.074
		for i in BARS:
			var lit := clampf(level(tool) * BARS - i, 0.0, 1.0)
			var bar := Rect2(foot + Vector2(-unit * 0.21, -step * i - step * 0.55), Vector2(unit * 0.42, step * 0.62))
			on.draw_rect(bar, _column(tool, whole(tool), lit, there))
	else:
		var n := parts(tool)
		var pip := unit * 0.44 / n
		for i in n:
			var bar := Rect2(foot + Vector2(-unit * 0.22 + pip * i + 1.0, -unit * 0.36), Vector2(pip - 2.0, unit * 0.34))
			on.draw_rect(bar, Color(ink, 0.10 * there))
			var full := level(tool, i)
			bar.position.y += bar.size.y * (1.0 - full)
			bar.size.y *= full
			on.draw_rect(bar, _column(tool, whole(tool, i), 1.0 if full >= 1.0 else 0.5, there))


# One piece of the column of light, burning or cold.
static func _column(tool: Reading.Tool, hot: bool, lit: float, there: float) -> Color:
	var heat := standing(tool) * Reading.filament(tool.warm)
	return Color(Kit.PHOSPHOR if hot else Kit.PHOSPHOR_COLD, (0.10 + 0.80 * lit * heat) * there)


static func eye_light(on: CanvasItem, tool: Reading.Tool, mid: Vector2, across: float, there: float) -> void:
	var side := across * 0.60
	var heat := maxf(tool.glow if tool.is_lit() else 0.0, 0.30 if tool.state == Reading.FILLING and tool.fit > 0.6 else 0.0) * (1.0 + 0.4 * tool.pulse + 0.5 * tool.called) * 0.8 * standing(tool) * Reading.filament(tool.warm)
	on.draw_texture_rect(Kit.halo(), Rect2(mid - Vector2.ONE * side * 0.5, Vector2.ONE * side), false,
		Color(level(tool), minf(1.0, heat), 1.0 if tool.state == Reading.WORKING else 0.0, there))


# The glow around the one tool the world waits for.
static func call_light(on: CanvasItem, tool: Reading.Tool, box: Rect2) -> void:
	var wide := box.size.x * 1.9
	on.draw_texture_rect(Kit.halo(), Rect2(box.get_center() - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false, Color(Kit.PHOSPHOR, 0.5 * tool.called))


static func cap_sign(on: CanvasItem, tool: Reading.Tool, mid: Vector2, across: float, there: float) -> void:
	var side := across * EYE_SIGN
	on.draw_circle(mid, across * EYE_HUB, Color(Kit.PRINT_DARK, there), true, -1.0, true)
	on.draw_texture_rect(sign_of(tool), Rect2(mid - Vector2.ONE * side * 0.5, Vector2.ONE * side), false,
		Color(Kit.PRINT_CREAM, there * standing(tool) * (1.0 if tool.is_lit() else 0.35)))


# The number a tool is taken with stays on it, printed small, while the cap that says "press now" is away: dark or loaded,
# the card still tells which one it is.
static func number(tool: Reading.Tool) -> String:
	var said := Keycap.label(tool.plate) if tool.plate != "" else ""
	return said if said.is_valid_int() else ""


static func number_print(on: CanvasItem, tool: Reading.Tool, at: Vector2) -> void:
	var said := number(tool)
	var shows := 1.0 - tool.key
	if said == "" or shows < 0.02:
		return
	var font := UiFonts.bold()
	var fs := Keycap.font_size(30.0)
	var foot := at + Vector2(-UiFonts.width(said, fs) * 0.5, (font.get_ascent(fs) - font.get_descent(fs)) * 0.5 - 1.0)
	on.draw_string_outline(font, foot, said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(Kit.PRINT_DARK, shows))
	on.draw_string(font, foot, said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Kit.PRINT_CREAM, shows))


static func key_plate(on: CanvasItem, tool: Reading.Tool, at: Vector2) -> void:
	if tool.key > 0.01:
		Keycap.draw(on, at, tool.plate, Color(Kit.PRINT_DARK, tool.key), 24.0 + 8.0 * tool.called)


# The holder of the gun in hand: a brass cradle that grips it from below. It belongs to the gun and never comes or goes
# by itself, so it is no news.
static func cradle(on: CanvasItem, tool: Reading.Tool, box: Rect2) -> void:
	if not tool.picked or tool.back >= 0.5:
		return
	if tool.left > 0.0:
		# Only for a while: no cradle, a fuse. The neighbours would cover half of a cradle here.
		fuse(on, Vector2(box.get_center().x, box.end.y + 6.0), Vector2(50.0, 9.0), tool.left)
		return
	var out := box.size.x * 0.03
	var up := box.size.y * 0.30
	var a := Vector2(box.position.x - out, box.end.y - up)
	var b := Vector2(box.end.x + out, box.end.y - up)
	var line := PackedVector2Array([a + Vector2(5.0, 0.0), a, Vector2(a.x, box.end.y - 4.0), Vector2(a.x + 5.0, box.end.y + 1.0),
		Vector2(b.x - 5.0, box.end.y + 1.0), Vector2(b.x, box.end.y - 4.0), b, b - Vector2(5.0, 0.0)])
	var day := Kit.tint().lerp(Color.WHITE, 0.4)
	on.draw_polyline(line, Kit.PRINT_DARK, 8.0, true)
	on.draw_polyline(line, Kit.BRASS * day, 5.0, true)
	on.draw_polyline(line, Kit.PRINT_CREAM * day, 1.5, true)


# How long the picked tool stays in hand: a cell for every second, and they go out one after the other.
# The answer to a press that came too early: a ring round the tool's key that closes as the tool fills. Whole, it is ready.
static func wait_ring(on: CanvasItem, tool: Reading.Tool, mid: Vector2) -> void:
	on.draw_circle(mid, WAIT_RING + 6.0, Kit.PRINT_DARK, true, -1.0, true)
	# In pieces, and a piece burns only once it is whole: until the tool is back there is a gap to see.
	var whole := int(clampf(level(tool), 0.0, 0.999) * WAIT_PIECES)
	var step := TAU / WAIT_PIECES
	for i in WAIT_PIECES:
		var from := -TAU * 0.25 + step * i + WAIT_GAP * 0.5
		on.draw_arc(mid, WAIT_RING, from, from + step - WAIT_GAP, 8, Kit.PHOSPHOR if i < whole else Color(Kit.PRINT_CREAM, 0.22), 6.0, true)
	if tool.plate == "" or Keycap.is_mouse(tool.plate):
		return
	var said := Keycap.label(tool.plate)
	var font := UiFonts.bold()
	var fs := Keycap.font_size(30.0)
	if UiFonts.width(said, fs) > WAIT_RING * 1.6:
		fs = maxi(UiTokens.CAPTION, int(fs * WAIT_RING * 1.6 / UiFonts.width(said, fs)))
	on.draw_string(font, mid + Vector2(-UiFonts.width(said, fs) * 0.5, (font.get_ascent(fs) - font.get_descent(fs)) * 0.5), said,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Kit.PRINT_CREAM, 0.75))


static func fuse(on: CanvasItem, mid: Vector2, room: Vector2, left: float) -> void:
	var from := mid - room * 0.5
	on.draw_rect(Rect2(from, room).grow(3.0), Kit.PRINT_DARK)
	var wide := (room.x - FUSE_GAP * (FUSE_CELLS - 1)) / FUSE_CELLS
	for i in FUSE_CELLS:
		var cell := Rect2(from + Vector2((wide + FUSE_GAP) * i, 0.0), Vector2(wide, room.y))
		on.draw_rect(cell, Color(Kit.PRINT_CREAM, 0.18))
		cell.size.x *= clampf(left * FUSE_CELLS - i, 0.0, 1.0)
		on.draw_rect(cell, Kit.PRINT_CREAM)
