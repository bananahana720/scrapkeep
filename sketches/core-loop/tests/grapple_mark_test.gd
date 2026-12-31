extends SceneTree
# guards: src/presentation/grapple_mark.gd _half_mesh _piece _bow

# The grapple's mark on a wall: it keeps its share of the picture at any distance, never
# covers the ball, tells aim from hold by shape, and its lamp dies near the lens.
# `--plant-mark-cover` leaves the mark solid in front of the ball, and the cover check fails.

const GrappleMark := preload("res://src/presentation/grapple_mark.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Augments := preload("res://src/movement/augments.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")
const ScreenInk := preload("res://tools/screen_ink.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const PICTURE := Vector2i(1600, 900)
# The share of the ball's disc the mark may hold.
const COVER_LIMIT := 0.025

var checks := T.new("grapple_mark_test")
var plant := T.plant_active("--plant-mark-cover")
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = PICTURE
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.make_current()
	await process_frame
	OwnFx.reset_for_tests()
	_check_size()
	_check_ball()
	_check_edge()
	for rate in [60, 90, 120]:
		_check_states(rate)
	_check_lamp()
	_check_which_aims()
	_check_too_far()
	_check_no_cross()
	OwnFx.reset_for_tests()
	quit(checks.verdict())


func _mark(point: Vector3, ball: Vector3, holding := false, seconds := 0.5) -> GrappleMark:
	var mark := GrappleMark.new()
	root.add_child(mark)
	mark.seat(point, Vector3.BACK)
	for frame in roundi(seconds * 60.0):
		mark.step(1.0 / 60.0, true, holding, ball, true)
	return mark


func _solids(mark: Node3D) -> Array:
	return ["Starboard", "Port", "Light"].map(func(n): return mark.get_node(n)).filter(func(part): return part.visible)


# Each visible solid part's triangles on the picture, three points apiece.
func _drawn(mark: Node3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for part: MeshInstance3D in _solids(mark):
		for vertex in ScreenInk.faces(part.mesh):
			out.append(_cam.unproject_position(part.global_transform * vertex))
	return out


# The share of the ball's disc that lies under the mark.
func _cover(mark: Node3D, ball: Vector3) -> float:
	var at := _cam.unproject_position(ball)
	var radius := at.distance_to(_cam.unproject_position(ball + Vector3.UP * Tuning.RADIUS))
	var drawn := _drawn(mark)
	var inside := 0
	var under := 0
	var x := -radius
	while x <= radius:
		var y := -radius
		while y <= radius:
			var spot := at + Vector2(x, y)
			if x * x + y * y <= radius * radius:
				inside += 1
				for i in range(0, drawn.size(), 3):
					if Geometry2D.point_is_inside_triangle(spot, drawn[i], drawn[i + 1], drawn[i + 2]):
						under += 1
						break
			y += 2.0
		x += 2.0
	return float(under) / maxi(1, inside)


func _check_size() -> void:
	var behind := Vector3(0, 0, 20)
	for distance: float in [3.0, 8.0, 20.0, 35.0, 60.0]:
		for holding: bool in [false, true]:
			var mark := _mark(Vector3(distance * 0.3, 0.0, -distance), behind, holding)
			var drawn := _drawn(mark)
			var box := Rect2(drawn[0], Vector2.ZERO)
			for point in drawn:
				box = box.expand(point)
			var share := maxf(box.size.x, box.size.y) / PICTURE.y
			checks.check("%.0f m %s: 1.5%% to 5%% of the picture's height" % [distance, "holding" if holding else "aiming"],
				share >= 0.015 and share <= 0.05, "%.2f%%" % (share * 100.0))
			mark.free()


func _check_ball() -> void:
	var ball := Vector3(0, -1.0, -9.0)
	# In front of the ball, on its upper edge where the crosshair rests, and far behind it.
	for point: Vector3 in [Vector3(0, -0.39, -3.5), Vector3(0, 0.0, -9.0 + Tuning.RADIUS), Vector3(0, -2.2, -20.0)]:
		var mark := _mark(point, ball)
		if plant:
			mark.free()
			mark = _mark(point, Vector3(0, 0, 20))
		var cover := _cover(mark, ball)
		checks.check("a mark at %s keeps off the ball" % point, cover <= COVER_LIMIT, "%.1f%% of its disc" % (cover * 100.0))
		if not plant:
			checks.check("a mark at %s thins there and puts its glow out" % point, mark.thin and not mark.get_node("Glow").visible)
		mark.free()
	# The measure itself: a solid mark set in front of the ball is caught.
	var solid := _mark(Vector3(4.0, 0.0, -3.5), ball)
	checks.check("clear of the ball the mark is solid", not solid.thin)
	solid.global_position = Vector3(0, -0.39, -3.5)
	var caught := _cover(solid, ball)
	checks.check("planted: a solid mark in front of the ball is over the limit", caught > COVER_LIMIT, "%.1f%%" % (caught * 100.0))
	solid.free()


# Carried out and back across the edge of its room, with a jitter, it changes once each way.
func _check_edge() -> void:
	var mark := _mark(Vector3(0, 0, -10), Vector3(0, -5.0, -9.0))
	var flips := 0
	var was := mark.thin
	for i in 400:
		var drop := 5.0 - 5.0 * sin(PI * i / 400.0) + (0.03 if i % 2 == 0 else -0.03)
		mark.step(1.0 / 60.0, true, false, Vector3(0, -drop, -9.0), true)
		if mark.thin != was:
			flips += 1
			was = mark.thin
	checks.eq("one change going in and one coming out", flips, 2)
	mark.free()


func _check_states(rate: int) -> void:
	var delta := 1.0 / rate
	var ball := Vector3(0, 0, 20)
	var mark := GrappleMark.new()
	root.add_child(mark)
	mark.seat(Vector3(2, 0, -12), Vector3.BACK)
	var half := mark.get_node("Starboard") as MeshInstance3D
	var other := mark.get_node("Port") as MeshInstance3D
	for frame in rate / 2:
		mark.step(delta, true, false, ball, false)
	var aiming := half.position.x
	checks.check("%d Hz in reach, a seam stands between the halves" % rate, aiming > 0.15 and aiming < 0.4 and other.position.x < -0.15, str(aiming))
	mark.step(delta, true, true, ball, false)
	checks.check("%d Hz the bite is a snap, not a jump" % rate, half.position.x > 0.02 and half.position.x < aiming, str(half.position.x))
	for frame in roundi(rate * 0.25):
		mark.step(delta, true, true, ball, false)
	checks.check("%d Hz holding, they meet as one ring" % rate, absf(half.position.x) < 0.01 and mark.visible, str(half.position.x))
	var held := mark.global_basis.get_scale().x
	for frame in roundi(rate * 0.1):
		mark.step(delta, false, false, ball, false)
	checks.check("%d Hz let go, they fly apart and shrink" % rate, mark.visible and half.position.x > 1.0
		and mark.global_basis.get_scale().x < held, "%.2f %.3f/%.3f" % [half.position.x, mark.global_basis.get_scale().x, held])
	for frame in roundi(rate * 0.15):
		mark.step(delta, false, false, ball, false)
	checks.check("%d Hz then it is gone" % rate, not mark.visible)
	mark.step(delta, true, true, ball, true)
	checks.check("%d Hz with less motion the bite is at once" % rate, absf(half.position.x) < 0.01)
	mark.free()


func _lamp(mark: Node3D) -> float:
	return (mark.get_node("Glow") as MeshInstance3D).material_override.albedo_color.a


func _check_lamp() -> void:
	var away := Vector3(0, 0, 20)
	var near := _mark(Vector3(1.0, 0, -3.0), away)
	var far := _mark(Vector3(5.0, 0, -18.0), away)
	checks.check("the lamp is out near the lens and lit further off", is_zero_approx(_lamp(near)) and _lamp(far) > 0.2,
		"%.2f %.2f" % [_lamp(near), _lamp(far)])
	var lit := _lamp(far)
	var ball := Rect2(Vector2(PICTURE) * 0.5, Vector2.ZERO).grow(100.0)
	OwnFx.step(0.5, ball, [ball] as Array[Rect2])
	far.step(1.0 / 60.0, true, false, away, true)
	checks.check("a warning at the ball turns the lamp down", _lamp(far) < lit * 0.5, "%.2f of %.2f" % [_lamp(far), lit])
	OwnFx.reset_for_tests()
	near.free()
	far.free()


func _check_which_aims() -> void:
	var wall := {"state": Augments.AIM_REACH, "point": Vector3.ZERO}
	checks.check("a wall in reach wears the ring", Harpoon.marks_surface(wall))
	wall["socket"] = Vector3.ONE
	checks.check("a cable eye wears its own jaws", not Harpoon.marks_surface(wall))
	checks.check("no aim wears none", not Harpoon.marks_surface(Augments.no_aim()))


# How much of the circle is painted, in 72 steps, seen straight on.
func _painted(mark: Node3D) -> Array[bool]:
	var out: Array[bool] = []
	out.resize(72)
	for part: MeshInstance3D in [mark.get_node("Starboard"), mark.get_node("Port")]:
		var faces: PackedVector3Array = ScreenInk.faces(part.mesh)
		for i in range(0, faces.size(), 3):
			var turns := []
			for corner in 3:
				var spot: Vector3 = part.transform * faces[i + corner]
				if Vector2(spot.x, spot.y).length() > GrappleMark.RING * 0.8:
					var turn := atan2(spot.y, spot.x)
					turns.append(turn if turns.is_empty() else turns[0] + angle_difference(turns[0], turn))
			if turns.is_empty():
				continue
			for step in range(int(floor(turns.min() / TAU * 72.0)), int(floor(turns.max() / TAU * 72.0)) + 1):
				out[posmod(step, 72)] = true
	return out


func _pieces(painted: Array[bool]) -> int:
	var out := 0
	for i in painted.size():
		if painted[i] and not painted[i - 1] and not painted[i - 2] and not painted[i - 3]:
			out += 1
	return out


# Too far away is another shape, not a paler ring: two short brackets with more gap than paint.
func _check_too_far() -> void:
	var away := Vector3(0, 0, 20)
	var mark := _mark(Vector3(2, 0, -12), away)
	var whole := _pieces(_painted(mark))
	mark.far = true
	mark.step(1.0 / 60.0, true, false, away, true)
	var brackets := _painted(mark)
	checks.eq("too far away the ring is two brackets", _pieces(brackets), 2)
	checks.check("with more gap than paint", brackets.count(true) * 2 < brackets.size(), "%d of %d" % [brackets.count(true), brackets.size()])
	checks.check("in reach it is not", whole <= 2, str(whole))
	mark.step(1.0 / 60.0, true, true, away, true)
	checks.check("a hook that holds makes it whole whatever was said before", _pieces(_painted(mark)) <= 2)
	mark.free()


const PIXELS := 40


# The mark as a silhouette PIXELS wide on black, turned this way. `light_only` leaves its dark facets out.
func _silhouette(mark: Node3D, turned: Basis, light_only: bool) -> PackedByteArray:
	var triangles := []
	var reach := 0.0
	for part: MeshInstance3D in [mark.get_node("Starboard"), mark.get_node("Port")]:
		var arrays := part.mesh.surface_get_arrays(0)
		var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in range(0, spots.size(), 3):
			var flat := []
			for corner in 3:
				var spot: Vector3 = turned * (part.transform * spots[i + corner])
				flat.append(Vector2(spot.x, spot.y))
				reach = maxf(reach, flat[corner].length())
			if not light_only or colors[i].get_luminance() > 0.5:
				triangles.append(flat)
	var out := PackedByteArray()
	out.resize(PIXELS * PIXELS)
	var pixel := 2.0 * reach / PIXELS
	for triangle: Array in triangles:
		var box := Rect2(triangle[0], Vector2.ZERO).expand(triangle[1]).expand(triangle[2])
		var low := ((box.position + Vector2.ONE * reach) / pixel).floor()
		var high := ((box.end + Vector2.ONE * reach) / pixel).floor()
		for y in range(maxi(0, int(low.y)), mini(PIXELS - 1, int(high.y)) + 1):
			for x in range(maxi(0, int(low.x)), mini(PIXELS - 1, int(high.x)) + 1):
				if Geometry2D.point_is_inside_triangle((Vector2(x, y) + Vector2.ONE * 0.5) * pixel - Vector2.ONE * reach, triangle[0], triangle[1], triangle[2]):
					out[y * PIXELS + x] = 1
	return out


# A cross, dark in light or light in dark, at any turn: four arms of one tone from the middle out, and the
# other tone in all four corners between them, for longer than the edge of a round ring is ragged at
# this size. Four pieces round a circle read as the same thing.
func _crossed(picture: PackedByteArray) -> bool:
	var tone := func(turn: float, far: float) -> int:
		var at := Vector2.ONE * PIXELS * 0.5 + Vector2.from_angle(turn) * far
		return picture[clampi(int(at.y), 0, PIXELS - 1) * PIXELS + clampi(int(at.x), 0, PIXELS - 1)]
	for step in 18:
		var turn := deg_to_rad(step * 5.0)
		for arm in 2:
			var deep := 0
			for far in range(1, PIXELS / 2):
				if range(4).any(func(i): return tone.call(turn + i * PI * 0.5, float(far)) != arm):
					break
				deep = deep + 1 if range(4).all(func(i): return tone.call(turn + PI * 0.25 + i * PI * 0.5, float(far)) != arm) else 0
				if far >= 4 and deep >= 3:
					return true
	return false


# No form of the mark may read as a cross in a circle, on any ground and from any side.
func _check_no_cross() -> void:
	var away := Vector3(0, 0, 20)
	for turned: Array in [["straight on", Basis.IDENTITY], ["from the side", Basis(Vector3.UP, deg_to_rad(40.0))], ["from below", Basis(Vector3.RIGHT, deg_to_rad(40.0))]]:
		for form: String in ["too far", "in reach", "holding", "let go"]:
			var mark := _mark(Vector3(2, 0, -12), away, form == "holding")
			mark.far = form == "too far"
			mark.step(1.0 / 60.0, true, form == "holding", away, true)
			if form == "let go":
				mark.step(0.06, false, false, away, false)
			for light_only: bool in [false, true]:
				checks.check("no cross %s, %s%s" % [form, turned[0], ", light parts" if light_only else ""], not _crossed(_silhouette(mark, turned[1], light_only)))
			mark.free()
	# The measure itself: four teeth in a ring and four short pieces are both caught, a plain ring is not.
	var teeth := PackedByteArray()
	var pieces := PackedByteArray()
	var ring := PackedByteArray()
	for i in PIXELS * PIXELS:
		var at := Vector2(i % PIXELS, i / PIXELS) + Vector2.ONE * (0.5 - PIXELS * 0.5)
		var corner := absf(angle_difference(fposmod(at.angle(), PI * 0.5), PI * 0.25))
		var rim := at.length() > 15.0 and at.length() < 20.0
		ring.append(int(rim))
		pieces.append(int(rim and corner < 0.35))
		teeth.append(int(rim or at.length() > 6.0 and at.length() < 15.0 and corner < 0.35))
	checks.eq("planted: four teeth and four pieces are crosses, a ring is none", [_crossed(teeth), _crossed(pieces), _crossed(ring)], [true, true, false])
