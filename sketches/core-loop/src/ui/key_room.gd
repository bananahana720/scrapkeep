extends RefCounted

# Where a key may stand beside the ball: never across a machine.

# A place needs this much room to be taken, and this much to be kept, so a machine walking along its
# edge does not make the key jump.
const ROOM := 28.0
const ROOM_KEPT := 4.0
# A machine drawn smaller than this, or farther off, has nothing to hide.
const SMALL := 28.0
const FAR_M := 70.0
# Arms and lamps stand out past the body it collides with.
const ARMS := 1.2


# What the machines round the ball cover on the screen.
static func machines(cam: Camera3D, ball: Vector3, bodies: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for body in bodies:
		if is_instance_valid(body) and body is Node3D and body.global_position.distance_squared_to(ball) <= FAR_M * FAR_M:
			var box := box_of(cam, body)
			if box.size.y >= SMALL:
				out.append(box)
	return out


static func box_of(cam: Camera3D, body: Node3D) -> Rect2:
	var at := body.global_position
	if not body.is_visible_in_tree() or cam.is_position_behind(at):
		return Rect2()
	var middle := cam.unproject_position(at)
	var metre := middle.distance_to(cam.unproject_position(at + cam.global_basis.x)) * ARMS
	var half := Vector2(_metres(body, "radius"), _metres(body, "half_height")) * metre
	return Rect2(middle - half, half * 2.0)


static func _metres(body: Node3D, what: String) -> float:
	var metres = body.get(what)
	return float(metres) if metres is float else 1.5


# Which place a key takes. The first is the one it wants: it leaves that once a machine is at it, goes
# back when there is room again, and until then stays where it went. -1: every one is covered.
static func pick(places: Array[Rect2], kept: int, taken: Array[Rect2]) -> int:
	if _free(places[0], taken, ROOM_KEPT if kept == 0 else ROOM):
		return 0
	if kept > 0 and _free(places[kept], taken, ROOM_KEPT):
		return kept
	for i in range(1, places.size()):
		if _free(places[i], taken, ROOM):
			return i
	return -1


# For a key that has to be seen now: the place that covers least, but none across `never` (the ball, the
# red mark, the machine about to strike). With those everywhere, the last place.
static func least(places: Array[Rect2], taken: Array[Rect2], never: Array[Rect2]) -> int:
	var best := places.size() - 1
	var least_px := INF
	for i in places.size():
		if blocked(places[i], never):
			continue
		var px := 0.0
		for rect in taken:
			px += places[i].intersection(rect).get_area()
		if px < least_px:
			least_px = px
			best = i
	return best


static func blocked(place: Rect2, never: Array[Rect2]) -> bool:
	return not _free(place, never, 0.0)


# The same place, as much lower as it takes to be off `never`.
static func lowered(place: Rect2, never: Array[Rect2], floor_y: float) -> Rect2:
	for rect in never:
		if place.intersects(rect):
			place.position.y = maxf(place.position.y, rect.end.y)
	place.position.y = minf(place.position.y, floor_y - place.size.y)
	return place


# The same place, as much higher as it takes to lie on none of `boxes`.
static func above(place: Rect2, boxes: Array[Rect2]) -> Rect2:
	for _pass in boxes.size():
		for box in boxes:
			if place.intersects(box):
				place.position.y = box.position.y - place.size.y
	return place


# The same place, moved down or up until it has room beside every one of `words`.
static func past(place: Rect2, words: Array[Rect2], down: bool) -> Rect2:
	for _pass in words.size():
		for rect in words:
			if place.grow(ROOM).intersects(rect):
				place.position.y = rect.end.y + ROOM + 1.0 if down else rect.position.y - ROOM - 1.0 - place.size.y
	return place


static func _free(place: Rect2, taken: Array[Rect2], room: float) -> bool:
	var wide := place.grow(room)
	return not taken.any(func(rect: Rect2): return wide.intersects(rect))
