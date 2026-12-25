extends RefCounted

const SIZE := 64
const SHAPES := {
	"ring": "ring", "diamond": "diamond", "square": "square", "chevron": "chevron", "arrow": "arrow",
	"burst": "burst", "bar": "bar", "star": "star", "tag": "tag", "cross": "cross", "wave": "wave",
	"core": "core", "lane": "lane", "none": "disc", "disc": "disc", "bolt": "bolt", "double_chevron": "double_chevron",
	"shield": "shield", "clamp": "clamp", "burst_ring": "burst_ring", "rings": "rings", "launch": "launch", "target": "target",
	"ball": "ball", "wall": "wall", "hook": "hook", "smash": "smash", "slam": "slam",
	"cog": "cog", "machine": "machine", "crate": "crate", "prize": "prize", "mast": "mast", "flood": "flood", "trap": "trap",
	"boost": "boost", "brake": "brake", "plus": "plus", "rail": "rail", "cable": "cable",
	"barrel": "barrel", "chevron_right": "chevron_right", "reel": "reel",
}

static var _shapes: Dictionary[String, Texture2D] = {}


static func reset_for_tests() -> void:
	_shapes.clear()


static func shape(name: String) -> Texture2D:
	if not _shapes.has(name):
		_shapes[name] = raster(SHAPES.get(name, "disc"))
	return _shapes[name]


static func raster(glyph: String) -> ImageTexture:
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var half := SIZE * 0.5
	for y in SIZE:
		for x in SIZE:
			var p := Vector2((x + 0.5 - half) / half, -(y + 0.5 - half) / half)
			var d := distance(glyph, p)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(0.5 - d * half, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


static func distance(glyph: String, p: Vector2) -> float:
	match glyph:
		"ring":
			return _ring(p, Vector2.ZERO, 0.6, 0.14)
		"disc":
			return p.length() - 0.6
		"ring_dot":
			return minf(_ring(p, Vector2.ZERO, 0.65, 0.12), p.length() - 0.22)
		"disc_ring":
			return minf(p.length() - 0.4, _ring(p, Vector2.ZERO, 0.75, 0.08))
		"rings":
			return minf(_ring(p, Vector2.ZERO, 0.35, 0.1), _ring(p, Vector2.ZERO, 0.75, 0.1))
		"diamond":
			return (absf(p.x) + absf(p.y)) - 0.8
		"square":
			return _box(p, Vector2.ZERO, Vector2(0.62, 0.62))
		"chevron":
			return _chevron(p)
		"chevron_right":
			return _chevron(Vector2(p.y, p.x))
		"double_chevron":
			var q := Vector2(p.y, p.x)
			return minf(_chevron(q + Vector2(0.0, 0.3)), _chevron(q - Vector2(0.0, 0.3)))
		"boost":
			# What pushes: a nozzle on the back of the ball, and fire out of it.
			var flare := lerpf(0.36, 0.20, clampf((p.x + 0.02) / 0.26, 0.0, 1.0))
			var nozzle := maxf(maxf(-0.02 - p.x, p.x - 0.24), (absf(p.y) - flare) * 0.9)
			var fire := minf(_tongue(p, 0.0, -0.98, 0.15), minf(_tongue(p, 0.27, -0.68, 0.09), _tongue(p, -0.27, -0.68, 0.09)))
			return minf(minf(p.distance_to(Vector2(0.56, 0.0)) - 0.38, nozzle), fire)
		"brake":
			# The ball held by a chock.
			var chock := maxf(maxf(-0.48 - p.y, p.x - 0.90), (p - Vector2(0.14, -0.48)).dot(Vector2(-0.739, 0.674)))
			return minf(p.distance_to(Vector2(-0.34, 0.02)) - 0.46, minf(chock, _box(p, Vector2(0.0, -0.70), Vector2(0.92, 0.09))))
		"arrow":
			return minf(_seg(p, Vector2(-0.8, 0.0), Vector2(0.68, 0.0), 0.14), _chevron(Vector2(p.y, p.x - 0.43)))
		"burst":
			var best := 99.0
			for i in 3:
				var angle := PI * i / 3.0
				best = minf(best, _seg(p, Vector2(cos(angle), sin(angle)) * -0.85, Vector2(cos(angle), sin(angle)) * 0.85, 0.1))
			return best
		"burst_ring":
			return minf(distance("burst", p * 1.6), _ring(p, Vector2.ZERO, 0.8, 0.08))
		"bar":
			return _box(p, Vector2.ZERO, Vector2(0.8, 0.18))
		"star":
			var angle := atan2(p.y, p.x) - PI * 0.5
			var r := 0.5 + 0.32 * cos(5.0 * angle)
			return (p.length() - r) * 0.8
		"cross":
			return minf(_seg(p, Vector2(-0.6, -0.6), Vector2(0.6, 0.6), 0.14), _seg(p, Vector2(-0.6, 0.6), Vector2(0.6, -0.6), 0.14))
		"wave":
			var band := absf(p.y - 0.28 * sin(p.x * PI * 1.5)) - 0.16
			return maxf(band, absf(p.x) - 0.85)
		"core":
			return minf((absf(p.x) + absf(p.y)) - 0.42, _ring(p, Vector2.ZERO, 0.75, 0.09))
		"knob":
			return minf(minf(_ring(p, Vector2.ZERO, 0.75, 0.09), p.length() - 0.16), _seg(p, Vector2.ZERO, Vector2(0.44, 0.62), 0.09))
		"plus":
			return minf(_box(p, Vector2.ZERO, Vector2(0.7, 0.22)), _box(p, Vector2.ZERO, Vector2(0.22, 0.7)))
		"arch":
			var posts := minf(_box(p, Vector2(-0.55, -0.2), Vector2(0.14, 0.6)), _box(p, Vector2(0.55, -0.2), Vector2(0.14, 0.6)))
			return minf(posts, _box(p, Vector2(0.0, 0.5), Vector2(0.72, 0.14)))
		"clock":
			var hands := minf(_seg(p, Vector2.ZERO, Vector2(0.0, 0.45), 0.08), _seg(p, Vector2.ZERO, Vector2(0.32, 0.0), 0.08))
			return minf(_ring(p, Vector2.ZERO, 0.72, 0.1), hands)
		"hook":
			# An eye, a shank and two barbed claws: one bent stroke alone reads as the letter J, so as a key.
			var side := Vector2(absf(p.x), p.y)
			var shank := minf(_ring(p, Vector2(0.0, 0.62), 0.19, 0.09), _seg(p, Vector2(0.0, 0.4), Vector2(0.0, -0.6), 0.1))
			var claws := maxf(_ring(p, Vector2(0.0, -0.12), 0.54, 0.1), p.y + 0.12)
			var barbs := minf(_seg(side, Vector2(0.54, 0.06), Vector2(0.34, -0.2), 0.08), _seg(side, Vector2(0.54, 0.06), Vector2(0.76, -0.2), 0.08))
			return minf(minf(shank, claws), barbs)
		"triangle":
			var q := Vector2(absf(p.x), p.y + 0.3)
			return maxf(q.x * 0.87 + q.y * 0.5 - 0.55, -q.y - 0.15)
		"bolt":
			var a := _seg(p, Vector2(0.3, 0.8), Vector2(-0.2, 0.05), 0.12)
			var b := _seg(p, Vector2(-0.2, 0.05), Vector2(0.2, -0.05), 0.12)
			return minf(minf(a, b), _seg(p, Vector2(0.2, -0.05), Vector2(-0.3, -0.8), 0.12))
		"barrel":
			return minf(_box(p, Vector2(0.15, 0.1), Vector2(0.65, 0.16)), _box(p, Vector2(-0.35, -0.25), Vector2(0.14, 0.35)))
		"turret":
			return minf(_box(p, Vector2(0.0, -0.3), Vector2(0.12, 0.55)), p.distance_to(Vector2(0.0, 0.35)) - 0.3)
		"wing":
			return minf(_seg(p, Vector2(-0.85, -0.1), Vector2(0.0, 0.3), 0.1), _seg(p, Vector2(0.0, 0.3), Vector2(0.85, -0.1), 0.1))
		"reel":
			# The winch of the key at the ball: a drum between two flanges, slit where the rope turns, and the rope's end
			# with its hook.
			var drum := _box(p, Vector2(-0.42, 0.12), Vector2(0.34, 0.36))
			for x: float in [-0.53, -0.31]:
				drum = maxf(drum, 0.05 - absf(p.x - x - (p.y - 0.12) * 0.15))
			var flanges := minf(_box(p, Vector2(-0.84, 0.12), Vector2(0.10, 0.66)), _box(p, Vector2(0.0, 0.12), Vector2(0.10, 0.66)))
			var rope := minf(_seg(p, Vector2(0.0, 0.28), Vector2(0.80, 0.28), 0.095), _seg(p, Vector2(0.80, 0.28), Vector2(0.80, -0.30), 0.095))
			var hook := maxf(_ring(p, Vector2(0.55, -0.30), 0.25, 0.095), p.y + 0.30)
			return minf(minf(drum, flanges), minf(rope, minf(hook, _seg(p, Vector2(0.30, -0.30), Vector2(0.30, -0.20), 0.095))))
		"smash":
			var shaft := _seg(p, Vector2(0.0, 0.8), Vector2(0.0, -0.2), 0.13)
			var head := _chevron(Vector2(p.x, -(p.y + 0.15)))
			return minf(minf(shaft, head), _box(p, Vector2(0.0, -0.78), Vector2(0.8, 0.09)))
		"slam":
			# A weight falling onto a plate: the block, the two lines it leaves behind, the plate under it.
			var side := Vector2(absf(p.x), p.y)
			var block := maxf(absf(p.y + 0.04) - 0.3, (side.x - 0.52 + (p.y + 0.04) * 0.45) * 0.91)
			var fall := _seg(side, Vector2(0.24, 0.84), Vector2(0.24, 0.46), 0.08)
			return minf(minf(block, fall), _box(p, Vector2(0.0, -0.7), Vector2(0.84, 0.14)))
		"launch":
			var q := p.rotated(-PI * 0.25)
			return distance("arrow", q)
		"clamp":
			return minf(_ring(p, Vector2.ZERO, 0.7, 0.12), distance("cross", p * 1.5))
		"beacon":
			return minf(_ring(p, Vector2.ZERO, 0.72, 0.1), p.length() - 0.3)
		"vault":
			return minf(_box_ring(p, Vector2(0.55, 0.55), 0.1), p.length() - 0.2)
		"hoop":
			return minf(_ring(p, Vector2.ZERO, 0.75, 0.1), (absf(p.x) + absf(p.y)) - 0.35)
		"weight":
			return minf(_ring(p, Vector2(0.0, 0.42), 0.25, 0.09), _box(p, Vector2(0.0, -0.25), Vector2(0.62, 0.42)))
		"heap":
			var base := minf(p.distance_to(Vector2(-0.32, -0.3)), p.distance_to(Vector2(0.32, -0.3)))
			return minf(base, p.distance_to(Vector2(0.0, 0.24))) - 0.29
		"cog":
			var angle := atan2(p.y, p.x)
			var r := 0.55 + 0.14 * clampf(cos(8.0 * angle) * 4.0, -1.0, 1.0)
			return maxf(p.length() - r, -(p.length() - 0.2))
		"tag":
			return maxf(_box(p, Vector2(0.1, 0.0), Vector2(0.72, 0.45)), -(p.distance_to(Vector2(-0.35, 0.0)) - 0.13))
		"shield":
			return maxf(_box(p, Vector2(0.0, 0.05), Vector2(0.6, 0.72)), absf(p.x) * 0.8 - p.y * 0.6 - 0.45)
		"target":
			return minf(_ring(p, Vector2(0.2, -0.2), 0.45, 0.08), p.distance_to(Vector2(-0.55, 0.55)) - 0.18)
		# The halves of a combination: what the player did, and what it met.
		"ball":
			var streaks := minf(_seg(p, Vector2(-0.88, 0.34), Vector2(-0.5, 0.34), 0.08), minf(_seg(p, Vector2(-0.9, 0.0), Vector2(-0.62, 0.0), 0.08), _seg(p, Vector2(-0.88, -0.34), Vector2(-0.5, -0.34), 0.08)))
			return minf(streaks, maxf(p.distance_to(Vector2(0.25, 0.0)) - 0.6, -_ring(p, Vector2(0.25, 0.0), 0.34, 0.07)))
		"wall":
			var bricks := 99.0
			for row in 3:
				for column in 3:
					var at := Vector2(-0.62 + column * 0.62 + (0.0 if row % 2 == 0 else 0.31), -0.52 + row * 0.52)
					bricks = minf(bricks, _box(p, at, Vector2(0.25, 0.2)))
			return maxf(bricks, absf(p.x) - 0.88)
		# The pictures on the signs by the road: what waits there, in one silhouette.
		"machine":
			var q := Vector2(absf(p.x), p.y)
			var head := maxf(_box(q, Vector2(0.0, 0.1), Vector2(0.62, 0.5)), -(q.distance_to(Vector2(0.3, 0.2)) - 0.17))
			var teeth := minf(_box(q, Vector2(0.17, -0.62), Vector2(0.09, 0.2)), _box(q, Vector2(0.47, -0.62), Vector2(0.09, 0.2)))
			return minf(minf(head, teeth), _box(q, Vector2(0.82, 0.12), Vector2(0.1, 0.24)))
		"crate":
			var lid := _box(p, Vector2(0.0, 0.5), Vector2(0.84, 0.18))
			var box := _box(p, Vector2(0.0, -0.28), Vector2(0.7, 0.44))
			return minf(lid, maxf(box, -_box(p, Vector2(0.0, -0.06), Vector2(0.17, 0.17))))
		"prize":
			return minf(distance("machine", (p - Vector2(0.0, 0.34)) / 0.62) * 0.62, distance("crate", (p + Vector2(0.0, 0.56)) / 0.44) * 0.44)
		"mast":
			var q := Vector2(absf(p.x), p.y)
			var waves := maxf(minf(_ring(p, Vector2(0.0, 0.42), 0.42, 0.08), _ring(p, Vector2(0.0, 0.42), 0.76, 0.08)), absf(p.y - 0.42) - q.x * 0.8)
			var legs := minf(_seg(q, Vector2(0.0, 0.42), Vector2(0.42, -0.86), 0.08), _seg(q, Vector2.ZERO, Vector2(0.28, -0.42), 0.07))
			return minf(minf(waves, p.distance_to(Vector2(0.0, 0.42)) - 0.17), legs)
		"flood":
			var crest := absf(p.y + 0.62 - 0.12 * sin(p.x * PI * 2.2)) - 0.12
			var second := absf(p.y + 0.18 - 0.12 * sin(p.x * PI * 2.2)) - 0.12
			return minf(maxf(minf(crest, second), absf(p.x) - 0.86), minf(p.distance_to(Vector2(0.24, 0.5)) - 0.3, _seg(p, Vector2(-0.8, 0.5), Vector2(-0.3, 0.5), 0.07)))
		"trap":
			var q := Vector2(absf(p.x), p.y)
			# Two jaws, closing on a crate.
			q.y = absf(q.y)
			var jaw := _box(q, Vector2(0.0, 0.8), Vector2(0.84, 0.12))
			for x: float in [0.0, 0.52]:
				var t := Vector2(absf(q.x - x), 0.72 - q.y)
				jaw = minf(jaw, maxf(t.x * 0.8 + t.y * 0.6 - 0.2, -t.y))
			return minf(jaw, distance("crate", p / 0.36) * 0.36)
		"rail":
			# The ball on a track, sleepers under it.
			var sleepers := _box(Vector2(absf(absf(p.x) - 0.42) - 0.21, p.y), Vector2(0.0, -0.68), Vector2(0.09, 0.14))
			return minf(p.distance_to(Vector2(0.0, 0.26)) - 0.5, minf(_box(p, Vector2(0.0, -0.44), Vector2(0.9, 0.1)), sleepers))
		"cable":
			# The ball hung from a cable that runs down.
			var line := minf(_seg(p, Vector2(-0.86, 0.82), Vector2(0.86, 0.5), 0.09), _seg(p, Vector2(0.0, 0.66), Vector2(0.0, 0.2), 0.08))
			return minf(p.distance_to(Vector2(0.0, -0.26)) - 0.5, line)
		"lane":
			return minf(_box(p, Vector2(-0.15, 0.0), Vector2(0.6, 0.2)), _chevron(Vector2(p.y, p.x - 0.55)))
		"mouse_left", "mouse_right", "mouse_wheel":
			return _mouse(glyph, p)
		"pips_1", "pips_2", "pips_3":
			var count := int(glyph.right(1))
			var best := 99.0
			for i in count:
				var x := (float(i) - (count - 1) * 0.5) * 0.55
				best = minf(best, (absf(p.x - x) + absf(p.y)) - 0.26)
			return best
	return p.length() - 0.7


static func _ring(p: Vector2, c: Vector2, r: float, w: float) -> float:
	return absf(p.distance_to(c) - r) - w


static func _box(p: Vector2, c: Vector2, half: Vector2) -> float:
	var d := (p - c).abs() - half
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)


static func _box_ring(p: Vector2, half: Vector2, w: float) -> float:
	return absf(_box(p, Vector2.ZERO, half)) - w


# One tongue of fire, from x -0.12 back to `tip`; it waves, and more so towards its end.
static func _tongue(p: Vector2, y: float, tip: float, wide: float) -> float:
	var t := clampf((p.x + 0.14) / (tip + 0.14), 0.0, 1.0)
	var wave := 0.10 * sin((p.x + 0.12) * 9.0) * clampf(-(p.x + 0.12) * 1.6, 0.0, 1.0)
	var half := wide * sqrt(1.0 - t) * (1.0 + 0.4 * sin(t * PI))
	return maxf((absf(p.y - y * (1.0 + 0.5 * t) - wave) - half) * 0.8, maxf(p.x + 0.12, tip - p.x))


static func _seg(p: Vector2, a: Vector2, b: Vector2, w: float) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t) - w


static func _chevron(p: Vector2) -> float:
	return minf(_seg(p, Vector2(-0.6, -0.3), Vector2(0.0, 0.3), 0.14), _seg(p, Vector2(0.0, 0.3), Vector2(0.6, -0.3), 0.14))


static func _mouse(glyph: String, p: Vector2) -> float:
	var body := absf(_box(p, Vector2.ZERO, Vector2(0.42, 0.7)) - 0.1) - 0.07
	var split := _seg(p, Vector2(-0.52, 0.1), Vector2(0.52, 0.1), 0.05)
	var d := minf(body, split)
	match glyph:
		"mouse_left":
			d = minf(d, _box(p, Vector2(-0.24, 0.42), Vector2(0.2, 0.28)))
		"mouse_right":
			d = minf(d, _box(p, Vector2(0.24, 0.42), Vector2(0.2, 0.28)))
		"mouse_wheel":
			d = minf(d, _box(p, Vector2(0.0, 0.42), Vector2(0.07, 0.22)))
	return d
