extends RefCounted

const Tuning := preload("res://src/movement/tuning.gd")


const BANDS := {
	"top": Vector2(0.0, 0.14),
	"toasts": Vector2(0.15, 0.29),
	"prompts": Vector2(0.62, 0.84),
	"bottom": Vector2(0.86, 1.0),
}
const ORDER := ["top", "toasts", "prompts", "bottom"]
const SIDE_MARGIN := 0.06
# The gauge and the purse beside it stand in the bottom left corner, higher than the bottom band.
const CORNER := Vector2(360.0, 206.0)
const TOAST_ROWS := 1
const MAX_PROMPTS := 3
const PROMPT_WIDTH := 360.0
const PROMPT_GAP := 28.0
const PROMPT_GROUP := "world_prompt"
# What makes way for something keeps this much air beside it. It goes back once there is WAY_OUT between them the
# other way, and changes sides only for a way shorter by WAY_SWITCH.
const WAY_AIR := 6.0
const WAY_OUT := 40.0
const WAY_SWITCH := 60.0


static func rect(region: String, size: Vector2) -> Rect2:
	var band: Vector2 = BANDS[region]
	var x := 0.0
	var w := size.x
	if region == "prompts":
		x = size.x * SIDE_MARGIN
		w = size.x * (1.0 - 2.0 * SIDE_MARGIN)
	return Rect2(x, size.y * band.x, w, size.y * (band.y - band.x))


static func corner(size: Vector2) -> Rect2:
	return Rect2(0.0, size.y - CORNER.y, CORNER.x, CORNER.y)


static func clamp_prompt(at: Vector2, prompt_size: Vector2, size: Vector2) -> Vector2:
	var band := rect("prompts", size)
	var x := clampf(at.x - prompt_size.x * 0.5, band.position.x, maxf(band.position.x, band.end.x - prompt_size.x))
	var y := clampf(at.y - prompt_size.y, band.position.y, maxf(band.position.y, band.end.y - prompt_size.y))
	if Rect2(Vector2(x, y), prompt_size).intersects(corner(size)):
		x = CORNER.x
	return Vector2(x, y)


# The box a ball at `at` fills on the screen, empty while it is behind the camera.
static func ball_box(cam: Camera3D, at: Vector3) -> Rect2:
	if cam == null or not at.is_finite() or cam.is_position_behind(at):
		return Rect2()
	var centre := cam.unproject_position(at)
	var half := centre.distance_to(cam.unproject_position(at + cam.global_basis.x * Tuning.RADIUS))
	return Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)


# The air a body asks for: beside it, and across its way once it has stepped aside.
static func _way_air(axis: Vector2, held: float) -> Vector2:
	return axis * WAY_AIR + (Vector2.ONE - axis) * (WAY_OUT if held != 0.0 else 0.0)


# Whether make_way() would move `body` at all.
static func in_way(body: Rect2, first: Array[Rect2], axis: Vector2, held: float) -> bool:
	var air := _way_air(axis, held)
	var near := body.grow_individual(air.x, air.y, air.x, air.y)
	for box in first:
		if box.intersects(near) and box.has_area():
			return true
	return false


# How far `body` goes along `axis` (right or down) to lie on none of `first`: {side, push}, both 0 while it lies on none.
# To the nearer side, and on the side `held` for as long as the other is not much nearer. `free` says of a place
# whether anything else is in the way there; with neither side free it goes the shorter way.
static func make_way(body: Rect2, first: Array[Rect2], axis: Vector2, held: float, free: Callable) -> Dictionary:
	# Nearly always nothing is in the way, so that is asked first.
	if not in_way(body, first, axis, held):
		return {"side": 0.0, "push": 0.0}
	var air := _way_air(axis, held)
	var rooms: Array[Rect2] = []
	for box in first:
		if box.has_area():
			rooms.append(box.grow_individual(air.x, air.y, air.x, air.y))
	var push := {}
	for side: float in [1.0, -1.0]:
		var way := 0.0
		# Past one of them it can lie on the next.
		for i in rooms.size():
			for room in rooms:
				if room.intersects(Rect2(body.position + axis * way, body.size)):
					way = (room.end - body.position).dot(axis) + 0.5 if side > 0.0 else (room.position - body.end).dot(axis) - 0.5
		push[side] = way
	var side := 1.0 if push[1.0] < -push[-1.0] else -1.0
	if held != 0.0 and absf(push[held]) - absf(push[side]) < WAY_SWITCH:
		side = held
	if not free.call(Rect2(body.position + axis * push[side], body.size)) and free.call(Rect2(body.position + axis * push[-side], body.size)):
		side = -side
	return {"side": side, "push": push[side]}
