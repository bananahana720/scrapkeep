extends Control

# How a Warden is broken, as one picture without a word, for a player who has not found out: once in a fight it stands
# beside it for a moment, when what it shows is about to begin. It goes as soon as the player does it, and stays away
# while anything else wants to be read. The picture belongs to the head a Warden names for itself.

const Threat := preload("res://src/combat/threat_grammar.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const META := "head"
# In parts of the picture's width: `scene` is what stands still, `roller` the ball with its trail, `middle` the middle of the
# ball in that, and `path` the way it rolls through the scene.
# `moment` is the word in the Warden's own reading for the time it may come, `done` the one for a player who does it.
const PICTURES := {
	"dam": {"art": preload("res://assets/ui/signs/ways/dam_wave.svg"), "moment": "counts", "done": "coming",
		"scene": Rect2(0.0, 0.0, 240.0, 120.0), "roller": Rect2(0.0, 121.0, 96.0, 50.0), "middle": Vector2(70.0, 25.0),
		"path": [Vector2(74.0, 88.0), Vector2(90.0, 86.0), Vector2(108.0, 76.0), Vector2(128.0, 58.0), Vector2(146.0, 38.0)]},
}
const SHOWN_S := 3.0
# Pushed away sooner than this nobody has seen it, and it may come once more.
const READ_S := 1.0
# It rolls once in this time, into the eye, and starts again.
const ROLLS_S := 1.4
const FADE_S := 0.2
const RISE := 14.0
const PICTURE := Vector2(264.0, 132.0)
const PAD := 14.0
# Where its middle may stand, as shares of the screen, the best place first.
const PLACES: Array[Vector2] = [Vector2(0.77, 0.4), Vector2(0.23, 0.4), Vector2(0.84, 0.6), Vector2(0.84, 0.24), Vector2(0.16, 0.24), Vector2(0.8, 0.76)]
# Room it asks for before it comes, and less before it leaves, so that it never blinks at a border.
const ROOM := 48.0
const ROOM_KEPT := 8.0
const MACHINE_M := 7.0
const GATE_M := 11.0
const ROUND := 20

var _warden: Node3D
var _told := false
var _age := SHOWN_S
var _at := Rect2()


func _init() -> void:
	name = "WayPicture"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func shown() -> bool:
	return _age < SHOWN_S


func rect() -> Rect2:
	return _at if shown() else Rect2()


# Once a frame while the game is played. `warden` is the one being fought, or null; `taken` lists what else stands on the
# screen, and is asked only while the picture is there or due. `busy` says that something else is up to be read.
func step(delta: float, warden: Node3D, cam: Camera3D, ball: Rect2, taken: Callable, busy: bool) -> void:
	if warden != _warden:
		_warden = warden
		_told = false
		_leave()
	if warden == null or cam == null or _row().is_empty():
		return
	var word := _word()
	if warden.chunks_lost() > 0 or bool(word.get(_row().done, false)):
		_told = _told or shown() or warden.chunks_lost() > 0
		if shown():
			_leave()
		return
	if shown():
		_age += delta
		if not shown():
			_told = true
		elif busy or not _free(_at.grow(ROOM_KEPT), cam, ball, taken.call(), word):
			_told = _age >= READ_S
			_leave()
		queue_redraw()
		return
	if _told or busy or not bool(word.get(_row().moment, false)):
		return
	var others: Array[Rect2] = taken.call()
	for place in PLACES:
		var box := Rect2(place * size - PICTURE * 0.5, PICTURE).grow(PAD)
		if _free(box.grow(ROOM), cam, ball, others, word):
			_at = box
			_age = 0.0
			queue_redraw()
			return


func _row() -> Dictionary:
	return PICTURES.get(String(_warden.get_meta(META, "")), {}) if _warden != null else {}


# What the Warden says about its fight now.
func _word() -> Dictionary:
	var driver = _warden.get("mount_driver")
	return driver.plate_reading(_warden) if driver != null and driver.has_method("plate_reading") else {}


func _leave() -> void:
	_age = SHOWN_S
	queue_redraw()


func _free(box: Rect2, cam: Camera3D, ball: Rect2, taken: Array[Rect2], word: Dictionary) -> bool:
	if box.intersects(ball) or box.intersects(_round(cam, _warden.family_point_at(), MACHINE_M)):
		return false
	# What the picture shows has to stay in sight beside it.
	if word.has("gate") and box.intersects(_round(cam, word.gate, GATE_M)):
		return false
	if taken.any(func(thing: Rect2) -> bool: return thing.has_area() and box.intersects(thing)):
		return false
	for node in get_tree().get_nodes_in_group(Threat.GROUP):
		if node.has_method("descriptor") and _covers(box, _outline(node.descriptor()), cam):
			return false
	return true


func _round(cam: Camera3D, at: Vector3, metres: float) -> Rect2:
	if cam.is_position_behind(at):
		return Rect2()
	var middle := cam.unproject_position(at)
	var reach := middle.distance_to(cam.unproject_position(at + cam.global_basis.x * metres))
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
	var there := smoothstep(0.0, FADE_S, _age) * (1.0 - smoothstep(SHOWN_S - FADE_S, SHOWN_S, _age))
	var rise := 0.0 if UiTokens.reduced_motion else (1.0 - smoothstep(0.0, FADE_S, _age)) * RISE
	var box := Rect2(_at.position + Vector2(0.0, rise), _at.size)
	UiDraw.steel_plate(self, box, there)
	var row := _row()
	var frame := box.grow(-PAD)
	# The drawing may be stored larger than its own units.
	var stored: float = row.art.get_width() / row.scene.size.x
	draw_texture_rect_region(row.art, frame, Rect2(row.scene.position * stored, row.scene.size * stored), Color(1.0, 1.0, 1.0, there))
	var scaled: float = frame.size.x / row.scene.size.x
	var on := rolled(row.path, 0.35 if UiTokens.reduced_motion else fposmod(_age / ROLLS_S, 1.0))
	draw_set_transform(frame.position + on.origin * scaled, on.get_rotation(), Vector2.ONE * scaled)
	draw_texture_rect_region(row.art, Rect2(-row.middle, row.roller.size), Rect2(row.roller.position * stored, row.roller.size * stored), Color(1.0, 1.0, 1.0, there))
	draw_set_transform(Vector2.ZERO)


# Where the ball is on its way and which way it rolls, `u` from 0 to 1. It gets faster towards the end.
static func rolled(path: Array, u: float) -> Transform2D:
	var way := Curve2D.new()
	for point: Vector2 in path:
		way.add_point(point)
	var gone := way.get_baked_length() * lerpf(u, u * u, 0.4)
	var at := way.sample_baked(gone)
	var next := way.sample_baked(gone + 1.0)
	return Transform2D((next - at).angle() if next.distance_to(at) > 0.1 else (path[-1] - path[-2]).angle(), at)
