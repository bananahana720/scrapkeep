extends Control

# How a Warden is broken, as one picture without a word. To a player who has never broken two pieces of it, it comes
# as the fight begins and stands longer. To one who has, only after a while without a broken piece. It stands beside
# the fight for a moment, and comes again now and then. Two broken pieces say the player knows. The picture belongs to the
# head a Warden names for itself. A Warden whose last piece goes another way has a second one for it, known once he fell.

const Threat := preload("res://src/combat/threat_grammar.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

signal learned(picture: String)

const META := "head"
const PICTURES := {
	"dam": preload("res://assets/ui/signs/ways/dam_wave.svg"),
	"dam_last": preload("res://assets/ui/signs/ways/dam_last.svg"),
}
const LAST := {"dam": "dam_last"}
# Whoever does not know it yet gets it once the machine has its picture to itself, and long enough to read it.
const NEW_FIRST_S := 0.6
const NEW_SHOWN_S := 5.0
const FIRST_S := 15.0
# A broken piece shows that the player is finding out alone.
const AFTER_PIECE_S := 40.0
const SHOWN_S := 3.0
const AGAIN_S := 25.0
# When it is due it waits this long for the moment it speaks of, such as the wave.
const MOMENT_S := 6.0
# What comes under it moves it to a free place, where it stays this long at least.
const STAY_S := 0.4
# With no free place left it goes. Before it stood this long nobody has read it: then it comes again for the rest.
const READ_S := 2.0
const RETRY_S := 0.4
const KNOWN_AT := 2
const ALL := 3
# The broken piece has its moment first.
const NEW_LAST_S := 1.5
const FADE_S := 0.2
const RISE := 14.0
const PICTURE := Vector2(360.0, 120.0)
const PAD := 14.0
# Where its middle may stand, as shares of the screen, the best place first.
const PLACES: Array[Vector2] = [Vector2(0.77, 0.4), Vector2(0.23, 0.4), Vector2(0.84, 0.6), Vector2(0.84, 0.24), Vector2(0.16, 0.24), Vector2(0.8, 0.76)]
# Room it asks for before it comes, and less before it leaves, so that it never blinks at a border.
const ROOM := 48.0
const ROOM_TIGHT := 20.0
const ROOM_KEPT := 8.0
const MACHINE_M := 7.0
const ROUND := 20

# Whether this player has broken two pieces of the machine with that picture before.
var knows := Callable()
var _new := false
var _stands := SHOWN_S
var _warden: Node3D
var _head := ""
var _pieces := 0
var _wait := FIRST_S
var _age := SHOWN_S
var _here := 0.0
# What is left of a time that was cut short, else nothing.
var _left := 0.0
var _at := Rect2()


func _init() -> void:
	name = "WayPicture"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func shown() -> bool:
	return _age < _stands


func rect() -> Rect2:
	return _at if shown() else Rect2()


# Once a frame while the game is played. `warden` is the one being fought, or null; `taken` lists what
# else stands on the screen, and is asked only while the picture is there or due.
func step(delta: float, warden: Node3D, cam: Camera3D, ball: Rect2, taken: Callable) -> void:
	# A Warden freed with his last piece counts as null, and so as the same as none.
	if warden == null and shown():
		_leave()
	if warden != _warden:
		_warden = warden
		_head = String(warden.get_meta(META, "")) if warden != null else ""
		_pieces = 0
		_new = warden != null and knows.is_valid() and not knows.call(_picture())
		_wait = NEW_FIRST_S if _new else FIRST_S
		_left = 0.0
		_leave()
	if warden == null or cam == null or not PICTURES.has(_picture()):
		return
	var broken: int = warden.chunks_lost()
	if broken != _pieces:
		var before := _picture()
		_pieces = broken
		_wait = AFTER_PIECE_S
		_left = 0.0
		_leave()
		if _pieces == KNOWN_AT:
			learned.emit(before)
		if _picture() != before:
			_new = knows.is_valid() and not knows.call(_picture())
			_wait = NEW_LAST_S if _new else AFTER_PIECE_S
	if _pieces >= (ALL if LAST.has(_head) else KNOWN_AT):
		return
	if shown():
		_age += delta
		_here += delta
		if not shown():
			_done()
		elif _here >= STAY_S and not _free(_at.grow(ROOM_KEPT), cam, ball, taken.call()):
			var other := _place(cam, ball, taken.call())
			if other.has_area():
				_put(other)
			elif _age < (_stands if _new else READ_S):
				_left = maxf(READ_S, _stands - _age)
				_wait = RETRY_S
				_leave()
			else:
				_done()
		queue_redraw()
		return
	_wait -= delta
	if _wait > 0.0 or (not _new and _left <= 0.0 and _wait > -MOMENT_S and not _its_moment()):
		return
	var place := _place(cam, ball, taken.call())
	if place.has_area():
		_stands = _left if _left > 0.0 else NEW_SHOWN_S if _new else SHOWN_S
		_left = 0.0
		_age = 0.0
		_put(place)


func _done() -> void:
	_wait = AGAIN_S
	_new = false
	_leave()


func _put(place: Rect2) -> void:
	_at = place
	_here = 0.0
	queue_redraw()


# The best place with room round it, else one with a little less.
func _place(cam: Camera3D, ball: Rect2, taken: Array[Rect2]) -> Rect2:
	for room: float in [ROOM, ROOM_TIGHT]:
		for place in PLACES:
			var box := Rect2(place * size - PICTURE * 0.5, PICTURE).grow(PAD)
			if _free(box.grow(room), cam, ball, taken):
				return box
	return Rect2()


# The Warden of this fight has fallen. His last piece is never counted here: he is gone before the next picture.
func fell() -> void:
	if LAST.has(_head):
		learned.emit(LAST[_head])


func _picture() -> String:
	return LAST[_head] if _pieces == KNOWN_AT and LAST.has(_head) else _head


# Whether the Warden can be struck now, by its own word. One that never says so has no moment to wait for.
func _its_moment() -> bool:
	var driver = _warden.get("mount_driver")
	if driver == null or not driver.has_method("plate_reading"):
		return true
	return bool(driver.plate_reading(_warden).get("open", true))


func _leave() -> void:
	_age = _stands
	queue_redraw()


func _free(box: Rect2, cam: Camera3D, ball: Rect2, taken: Array[Rect2]) -> bool:
	if box.intersects(ball) or box.intersects(_machine(cam)) or taken.any(func(thing: Rect2) -> bool: return thing.has_area() and box.intersects(thing)):
		return false
	return not on_warning(box, cam)


# Whether a place in the picture lies on ground that is marked red now.
func on_warning(box: Rect2, cam: Camera3D) -> bool:
	return get_tree().get_nodes_in_group(Threat.GROUP).any(func(node: Node) -> bool:
		return node.has_method("descriptor") and _covers(box, _outline(node.descriptor()), cam))


func _machine(cam: Camera3D) -> Rect2:
	return machine_box(_warden, cam)


# Where a Warden stands in the picture, empty when it is behind the camera.
static func machine_box(warden: Node3D, cam: Camera3D) -> Rect2:
	var driver = warden.get("mount_driver")
	var at := warden.global_position
	if driver != null and driver.has_method("drawn_at"):
		at = driver.drawn_at(warden)
	# A chaser that stands in for a Warden has no point of its own to strike.
	elif warden.has_method("family_point_at"):
		at = warden.family_point_at()
	if cam.is_position_behind(at):
		return Rect2()
	var middle := cam.unproject_position(at)
	var reach := middle.distance_to(cam.unproject_position(at + cam.global_basis.x * MACHINE_M))
	return Rect2(middle, Vector2.ZERO).grow(reach)


# The ground a warning lies on, as a line round it.
static func _outline(d: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var centre: Vector3 = d["centre"]
	if d.get("form") == "lane":
		var way: Vector3 = d["dir"]
		var side := Vector3.UP.cross(way).normalized() * float(d["half_width"])
		var near := centre - way * float(d["back"])
		var far := centre + way * float(d["length"])
		# In steps, so that a lane that starts behind the lens still counts from where it is seen.
		for i in ROUND + 1:
			out.append(near.lerp(far, float(i) / ROUND) + side)
		for i in ROUND + 1:
			out.append(far.lerp(near, float(i) / ROUND) - side)
	else:
		for i in ROUND:
			out.append(centre + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / ROUND) * float(d["r_out"]))
	return out


static func _covers(box: Rect2, ground: PackedVector3Array, cam: Camera3D) -> bool:
	var seen := PackedVector2Array()
	for point in ground:
		if not cam.is_position_behind(point):
			seen.append(cam.unproject_position(point))
	if seen.size() < 3:
		return false
	var hull := Geometry2D.convex_hull(seen)
	var corners := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
	return not Geometry2D.intersect_polygons(hull, corners).is_empty()


func _draw() -> void:
	if not shown() or _warden == null:
		return
	var there := smoothstep(0.0, FADE_S, _age) * (1.0 - smoothstep(_stands - FADE_S, _stands, _age))
	var rise := 0.0 if UiTokens.reduced_motion else (1.0 - smoothstep(0.0, FADE_S, _age)) * RISE
	var box := Rect2(_at.position + Vector2(0.0, rise), _at.size)
	UiDraw.steel_plate(self, box, there)
	draw_texture_rect(PICTURES[_picture()], box.grow(-PAD), false, Color(1.0, 1.0, 1.0, there))
