extends RefCounted

# How one tool looks as an instrument. A tool that is used up and comes back is a tube with a column of
# light, one that charges up is a magic eye that closes.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const Icons := preload("res://src/ui/icons.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const EYES := ["special", "movement", "smash", "ultimate"]
const BARS := 6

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
		return Icons.shape(tool.picture)
	return tool.entry.gear_mark if tool.entry.has("gear_mark") else AbilitySlots.sign_of(tool.entry)


# 1 held over its place, 0 standing in it: it falls, lands at half time and is screwed down.
# How far under its socket a hanging tool still is (1 to 0), and how it is turned: it rises, then it is screwed in.
static func rise(tool: Reading.Tool) -> float:
	var t := clampf(tool.fit / 0.3, 0.0, 1.0)
	return lerpf(1.0, 0.16, t * (2.0 - t)) if t < 1.0 else 0.16 * clampf((Reading.SEATED - tool.fit) / (Reading.SEATED - 0.3), 0.0, 1.0)


static func turned(tool: Reading.Tool) -> float:
	if tool.fit <= 0.3 or tool.fit >= Reading.SEATED:
		return 1.0
	return maxf(0.22, absf(cos((tool.fit - 0.3) / (Reading.SEATED - 0.3) * PI * 3.0)))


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
			tool.picked, tool.picture, snappedf(tool.called, 0.01), snappedf(tool.back, 0.01), snappedf(tool.no, 0.02), snappedf(tool.pulse, 0.02), snappedf(tool.warm, 0.02), snappedf(tool.wake, 0.02), tool.sections.map(func(v: float) -> float: return snappedf(v, 0.02)), tool.plate]


static func tube_light(on: CanvasItem, tool: Reading.Tool, rect: Rect2, there: float) -> void:
	var g := tool.glow * there * standing(tool) * Reading.filament(tool.warm)
	var unit := rect.size.x
	var mid := rect.position + Vector2(unit * 0.5, unit * 0.70)
	var ink := Kit.PHOSPHOR
	if g > 0.02:
		var wide := unit * (1.25 + 0.5 * tool.pulse)
		on.draw_texture_rect(Kit.halo(), Rect2(mid - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false, Color(ink, 0.55 * g * g))
	var side := unit * 0.60
	var face := Rect2(mid - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	# A cold sign is still to be made out: the wire is there, it does not burn.
	on.draw_texture_rect(sign_of(tool), face, false, Color(ink.lerp(Color.WHITE, 0.45 * g), maxf(0.16 * there, g)))
	var foot := rect.position + Vector2(unit * 0.5, unit * 1.46)
	if tool.sections.is_empty() or tool.sections.size() == 1:
		var step := unit * 0.074
		for i in BARS:
			var lit := clampf(tool.fill * BARS - i, 0.0, 1.0) if tool.state != Reading.EMPTY else 0.0
			var bar := Rect2(foot + Vector2(-unit * 0.21, -step * i - step * 0.55), Vector2(unit * 0.42, step * 0.62))
			on.draw_rect(bar, Color(ink, (0.10 + 0.80 * lit * maxf(tool.glow, 0.75) * standing(tool) * Reading.filament(tool.warm)) * there))
	else:
		var n := tool.sections.size()
		var pip := unit * 0.44 / n
		for i in n:
			var bar := Rect2(foot + Vector2(-unit * 0.22 + pip * i + 1.0, -unit * 0.36), Vector2(pip - 2.0, unit * 0.34))
			on.draw_rect(bar, Color(ink, 0.10 * there))
			var heat := there * standing(tool) * Reading.filament(tool.warm)
			var full := tool.sections[i]
			bar.position.y += bar.size.y * (1.0 - full)
			bar.size.y *= full
			on.draw_rect(bar, Color(ink, (0.9 if full >= 1.0 else 0.45) * heat))


static func eye_light(on: CanvasItem, tool: Reading.Tool, mid: Vector2, across: float, there: float) -> void:
	var side := across * 0.60
	var heat := maxf(tool.glow, 0.55 if tool.state == Reading.FILLING and tool.fit > 0.6 else 0.0) * (1.0 + 0.4 * tool.pulse + 0.5 * tool.called) * 0.8 * standing(tool) * Reading.filament(tool.warm)
	on.draw_texture_rect(Kit.halo(), Rect2(mid - Vector2.ONE * side * 0.5, Vector2.ONE * side), false,
		Color(tool.fill, minf(1.0, heat), 1.0 if tool.state == Reading.WORKING else 0.0, there))


# The glow around the one tool the world waits for.
static func call_light(on: CanvasItem, tool: Reading.Tool, box: Rect2) -> void:
	var wide := box.size.x * 1.9
	on.draw_texture_rect(Kit.halo(), Rect2(box.get_center() - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false, Color(Kit.PHOSPHOR, 0.5 * tool.called))


static func cap_sign(on: CanvasItem, tool: Reading.Tool, mid: Vector2, across: float, there: float) -> void:
	var side := across * 0.34
	on.draw_circle(mid, across * 0.20, Color(Kit.PRINT_DARK, there), true, -1.0, true)
	on.draw_texture_rect(sign_of(tool), Rect2(mid - Vector2.ONE * side * 0.5, Vector2.ONE * side), false,
		Color(Kit.PRINT_CREAM, there * standing(tool) * (1.0 if tool.state >= Reading.READY else 0.5)))


static func key_plate(on: CanvasItem, tool: Reading.Tool, at: Vector2) -> void:
	if tool.key > 0.01:
		Keycap.draw(on, at, tool.plate, Color(Kit.PRINT_DARK, tool.key), 24.0 + 8.0 * tool.called)


# The picked tool has a brass tongue under it.
static func pointer(on: CanvasItem, tool: Reading.Tool, at: Vector2) -> void:
	if tool.picked and tool.back < 0.5:
		on.draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -7.0), at + Vector2(-9.0, 6.0), at + Vector2(9.0, 6.0)]), Kit.PRINT_CREAM)
