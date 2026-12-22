extends SceneTree

# The grapple's mark on a wall: it keeps its share of the picture at any distance, never
# covers the ball, tells aim from hold by shape, and its lamp dies near the lens.
# `--plant-mark-cover` leaves the mark solid in front of the ball, and the cover check fails.

const GrappleMark := preload("res://src/presentation/grapple_mark.gd")
const GrappleSockets := preload("res://src/presentation/grapple_sockets.gd")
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
	checks.check("%d Hz aiming, the halves stand apart" % rate, half.position.x > 1.0 and other.position.x < -1.0, str(half.position.x))
	for frame in roundi(rate * 0.05):
		mark.step(delta, true, true, ball, false)
	checks.check("%d Hz the bite is a snap, not a jump" % rate, half.position.x > 0.2 and half.position.x < 1.0, str(half.position.x))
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
	checks.check("a wall in reach wears the ring", GrappleSockets.marks_world(wall))
	wall["socket"] = Vector3.ONE
	checks.check("a cable eye wears its own jaws", not GrappleSockets.marks_world(wall))
	checks.check("no aim wears none", not GrappleSockets.marks_world(Augments.no_aim()))
