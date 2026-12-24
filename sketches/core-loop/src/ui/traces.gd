extends RefCounted

# What a pilot who is not here yet left behind in the empty slot: one trace each, made by a hand, a claw or a fire.

const CHALK := Color(0.93, 0.89, 0.78, 0.30)
const SOOT := Color(0.03, 0.02, 0.02, 0.55)
const STEEL := Color(0.74, 0.73, 0.70, 0.95)
const SHADE := Color(0.0, 0.0, 0.0, 0.5)

const KINDS := {
	"pylon_engineer": "pads",
	"runner_gunner": "digger",
	"demolitions_caster": "feather",
	"tarn": "gouges",
	"tally": "nail",
	"remembered_cannon": "burn",
	"line_splicer": "wire",
}


static func of(id: String) -> String:
	return KINDS.get(id, "nail")


# `r` is half the height of the trace.
static func draw(canvas: CanvasItem, at: Vector2, r: float, kind: String) -> void:
	canvas.draw_set_transform(at, 0.0, Vector2.ONE * r)
	match kind:
		"pads":
			canvas.draw_colored_polygon(_oval(Vector2(0.0, 0.36), Vector2(0.40, 0.32)), CHALK)
			for toe: Vector2 in [Vector2(-0.52, -0.08), Vector2(-0.2, -0.42), Vector2(0.2, -0.42), Vector2(0.52, -0.08)]:
				canvas.draw_colored_polygon(_oval(toe, Vector2(0.15, 0.22)), CHALK)
		"digger":
			# A broad palm with five long claws, pressed in dust.
			canvas.draw_colored_polygon(_oval(Vector2(0.0, 0.52), Vector2(0.52, 0.36)), CHALK)
			for i in 5:
				var way := Vector2.from_angle(deg_to_rad(-90.0 + (i - 2) * 24.0))
				var toe := Vector2(0.0, 0.52) + way * Vector2(0.72, 0.56)
				canvas.draw_colored_polygon(_oval(toe, Vector2(0.115, 0.115)), CHALK)
				var side := way.orthogonal() * 0.06
				var root := toe + way * 0.17
				canvas.draw_colored_polygon(PackedVector2Array([root - side, root + side, root + way * 0.30 + side * 0.5, root + way * 0.62 - side * 0.9]), CHALK)
		"feather":
			canvas.draw_polyline(PackedVector2Array([Vector2(-0.5, 0.95), Vector2(-0.12, 0.25), Vector2(0.42, -0.9)]), STEEL, 0.05, true)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-0.2, 0.45), Vector2(-0.42, 0.0), Vector2(-0.16, -0.5), Vector2(0.42, -0.95), Vector2(0.48, -0.3), Vector2(0.22, 0.2)]), CHALK)
		"gouges":
			for i in 4:
				var x := -0.66 + i * 0.42
				var cut := PackedVector2Array([Vector2(x + 0.30, -0.95 + absf(i - 1.5) * 0.14), Vector2(x + 0.12, 0.0), Vector2(x - 0.18, 0.95 - absf(i - 1.5) * 0.2), Vector2(x - 0.02, 0.0)])
				canvas.draw_colored_polygon(cut, SOOT)
				canvas.draw_polyline(PackedVector2Array([cut[0], cut[1], cut[2]]), CHALK, 0.035, true)
		"burn":
			# Ash round the scorch, so black shows on a dark slot.
			canvas.draw_colored_polygon(_rough(1.12), Color(CHALK, 0.13))
			for ring in 5:
				canvas.draw_colored_polygon(_rough(1.0 - ring * 0.15), Color(SOOT, 0.24))
			for i in 9:
				var way := Vector2.from_angle(i * TAU / 9.0 + 0.3)
				canvas.draw_line(way * 0.9, way * (1.12 + 0.14 * (i % 3)), Color(SOOT, 0.4), 0.06, true)
			canvas.draw_arc(Vector2.ZERO, 0.46, 0.0, TAU, 40, Color(0.80, 0.42, 0.20, 0.5), 0.045, true)
		"wire":
			_nail(canvas, Vector2(0.0, -0.62))
			var loop := PackedVector2Array()
			for i in 61:
				var t := i / 60.0
				loop.append(Vector2(sin(t * TAU * 2.0) * (0.34 + 0.1 * t), -0.16 - cos(t * TAU * 2.0) * 0.46 + t * 0.22))
			loop.append(Vector2(0.34, 0.92))
			canvas.draw_polyline(loop, SHADE, 0.13, true)
			canvas.draw_polyline(loop, Color(0.70, 0.42, 0.24, 0.95), 0.075, true)
		_:
			# The paler patch says something hung here for years.
			canvas.draw_rect(Rect2(-0.52, -0.5, 1.04, 1.3), Color(CHALK, 0.10))
			_nail(canvas, Vector2(0.0, -0.62))
	canvas.draw_set_transform(Vector2.ZERO)


static func _nail(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_line(at, at + Vector2(0.16, 0.34), SHADE, 0.11, true)
	canvas.draw_circle(at, 0.13, STEEL, true, -1.0, true)
	canvas.draw_circle(at + Vector2(-0.03, -0.03), 0.06, Color.WHITE, true, -1.0, true)


static func _oval(at: Vector2, half: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 28:
		out.append(at + Vector2.from_angle(i * TAU / 28.0) * half)
	return out


static func _rough(r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 36:
		var a := i * TAU / 36.0
		out.append(Vector2.from_angle(a) * r * (1.0 + 0.07 * sin(a * 5.0 + 1.0) + 0.05 * sin(a * 11.0)))
	return out
