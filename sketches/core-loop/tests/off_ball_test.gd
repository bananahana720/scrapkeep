extends SceneTree

# PLANT --plant-lamp-on-ball -> [1600 by 900, lens close, a goal 200 m away goes round in 8 s at 60 Hz: its lamp is there and never on the ball]

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")

# One order on the screen: the ball, then the badge of what hit it, then the keys to press and the message at the top, then the gauge, the tools and the count of cogs, then the
# marks at the edge, then the names over machines. What comes later makes way along the edge, on one side at a time,
# and does not go to and fro when the ball shakes. The wall's key comes at a wall and not on a bank the ball rolls on.

# The gauge and the tool row as the HUD places them at 1600 by 900.
const GAUGE := Rect2(16.0, 696.0, 188.0, 188.0)
const TOOLS := Rect2(216.0, 772.0, 270.0, 100.0)
const SIZE := Vector2(1600, 900)
const COUNT := Rect2(216.0, 690.0, 96.0, 34.0)
const DEPTH := 9.0
# The message at the top, where the goal's lamp hangs.
const MESSAGE := Rect2(675.0, 136.0, 250.0, 44.0)

const T := preload("res://tests/support/t.gd")
# Where the lens stands behind the ball: name, metres above it, metres behind it, its angle, how far above the ball it looks.
const LENSES := [["as it follows", 2.6, 7.6, 70.0, 1.2], ["close", 1.2, 3.9, 80.0, 1.0], ["low", 0.2, 6.0, 75.0, 2.6], ["under the ball", -1.6, 5.0, 75.0, -0.6]]

var _t := T.new("off_ball_test")
var _cam := Camera3D.new()
var _markers


class _Flow:
	var warden = null

	func in_play() -> bool:
		return true

	func state_name() -> String:
		return "gates"


class _Camera:
	var cam: Camera3D


class _Player:
	var at := Vector3.ZERO
	var up := 0.0

	func shown_position() -> Vector3:
		return at

	func mount_face() -> Dictionary:
		return {"point": Vector3.ONE, "normal": Vector3(sqrt(1.0 - up * up), up, 0.0)}


class _Game:
	var flow := _Flow.new()
	var camera := _Camera.new()
	var player := _Player.new()
	var world = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(SIZE)
	root.content_scale_size = Vector2i(SIZE)
	root.add_child(_cam)
	_cam.make_current()
	await process_frame
	var game := _Game.new()
	game.camera.cam = _cam
	_markers = EdgeMarkers.new()
	_markers.game = game
	_markers.set_process(false)
	root.add_child(_markers)
	_markers.corner_rects.assign([GAUGE, TOOLS])
	_markers.gate_points.append(Vector3(-4.0, -2.0, 60.0))
	_t.eq("premise: the picture is 1600 by 900", root.get_visible_rect().size, SIZE)
	for hz: int in [60, 90, 120]:
		for way: float in [1.0, -1.0]:
			_pass_under(hz, way)
		_shake(hz)
	_badge()
	_count()
	for hz: int in [60, 90, 120]:
		_message(hz)
		_key_hint(hz)
	_names()
	_goal_round()
	_markers.free()
	_wall(game)
	_cam.free()
	quit(_t.verdict())


# The ball stands here in the picture.
func _put(at: Vector2) -> void:
	_markers.game.player.at = _cam.project_position(at, DEPTH)


func _lamp(hz: int) -> Rect2:
	var marks: Array = _markers.glided(_markers.markers(SIZE), SIZE, 1.0 / hz).filter(func(mark): return mark.has("dir"))
	if marks.size() != 1:
		return Rect2()
	var mark: Dictionary = marks[0]
	return EdgeMarkers.mark_body(mark)


func _ball() -> Rect2:
	return ScreenRegions.ball_box(_cam, _markers.game.player.at)


# The ball rolls low through the picture in three seconds, across the place of a goal behind the player.
func _pass_under(hz: int, way: float) -> void:
	_put(Vector2(800.0 - way * 600.0, 300.0))
	var home := _lamp(hz)
	_t.check("%d Hz: premise: the lamp stands at the lower edge" % hz, home.has_area() and home.end.y > 700.0, str(home))
	var on := 0
	var longest := 0
	var gone := 0
	var covered := 0
	var sides := 0
	var side := 0.0
	for i in 3 * hz:
		_put(Vector2(home.get_center().x - way * 500.0 + way * 1000.0 * i / (3.0 * hz), 700.0))
		var lamp := _lamp(hz)
		gone += int(not lamp.has_area())
		on = on + 1 if lamp.intersects(_ball()) else 0
		longest = maxi(longest, on)
		covered += int(lamp.intersects(GAUGE) or lamp.intersects(TOOLS))
		var now := signf(roundf(lamp.get_center().x - home.get_center().x))
		sides += int(now != 0.0 and side != 0.0 and now != side)
		side = now if now != 0.0 else side
	var label := "%d Hz, rolling to the %s" % [hz, "right" if way > 0.0 else "left"]
	_t.eq("%s: the lamp is always there" % label, gone, 0)
	_t.eq("%s: and never on the ball" % label, longest, 0)
	_t.check("%s: which it does once" % label, sides == 1, "%d times" % sides)
	_t.eq("%s: never on the gauge or the tools" % label, covered, 0)
	for i in hz:
		_put(Vector2(800.0, 250.0))
		_lamp(hz)
	_t.check("%s: and it goes home when the ball has gone" % label, _lamp(hz).get_center().distance_to(home.get_center()) < 1.0, "%s, home %s" % [_lamp(hz), home])


# The ball hops on the spot where it just touches the lamp's place, and rolls to and fro under its middle.
func _shake(hz: int) -> void:
	_put(Vector2(800.0, 250.0))
	var home := _lamp(hz)
	var half := _ball_half()
	for shake: Array in [["hops", Vector2(home.get_center().x - 20.0, home.position.y - half), Vector2(0.0, 12.0)],
			["sways", Vector2(home.get_center().x, home.get_center().y), Vector2(20.0, 0.0)]]:
		var moves := 0
		var last := 0.0
		for i in 3 * hz:
			_put(shake[1] + shake[2] * sin(TAU * 2.0 * i / hz))
			var aside: Vector2 = _markers.markers(SIZE).filter(func(mark): return mark.has("dir"))[0].aside
			moves += int(signf(aside.x) != last)
			last = signf(aside.x)
		_t.check("%d Hz: a ball that %s moves the lamp once" % [hz, shake[0]], moves == 1, "%d times" % moves)


# A hit under the ball: its badge stands where the lamp was, and the lamp clears both.
func _badge() -> void:
	_put(Vector2(800.0, 250.0))
	var home := _lamp(60)
	_put(Vector2(home.get_center().x, home.position.y - 60.0 - _ball_half()))
	var badge := Rect2(home.get_center() - Vector2(38.0, 38.0), Vector2(76.0, 76.0))
	var hit := [false]
	_markers.before_marks = func() -> Dictionary: return {"over": [_ball(), badge if hit[0] else Rect2()], "corner": [GAUGE, TOOLS]}
	_t.check("premise: without a hit the lamp stands there", _lamp(60).intersects(badge))
	hit[0] = true
	for i in 21:
		_lamp(60)
	_t.check("the badge of a hit is clear of the lamp in a third of a second", not _lamp(60).intersects(badge) and not _lamp(60).intersects(_ball()), "%s, badge %s" % [_lamp(60), badge])
	hit[0] = false
	for i in 30:
		_lamp(60)
	_t.check("and the lamp goes home after it", _lamp(60).get_center().distance_to(home.get_center()) < 1.0, str(_lamp(60)))


# The count of cogs over the tools, wherever the goal behind the player is.
func _count() -> void:
	var shown := [true]
	_markers.before_marks = func() -> Dictionary: return {"over": [_ball()], "corner": [GAUGE, TOOLS] + ([COUNT] if shown[0] else [])}
	_put(Vector2(800.0, 250.0))
	var was: Vector3 = _markers.gate_points[0]
	var on := {true: 0, false: 0}
	for count: bool in [true, false]:
		shown[0] = count
		for x in range(-160, 1):
			_markers.gate_points[0] = Vector3(x, -2.0, 30.0)
			for i in 40:
				_lamp(60)
			on[count] += int(_lamp(60).intersects(COUNT))
	_markers.gate_points[0] = was
	_markers.before_marks = Callable()
	_t.eq("no mark on the count of cogs while it is there", on[true], 0)
	_t.check("and its place is free for one when it has gone", on[false] > 0, "%d places" % on[false])


# A message comes up under the hanging lamp and goes again: the lamp slides off it, stays there and slides home.
func _message(hz: int) -> void:
	var up := [false]
	_markers.before_marks = func() -> Dictionary: return {"over": [_ball(), MESSAGE if up[0] else Rect2()], "corner": [GAUGE, TOOLS]}
	_put(Vector2(800.0, 600.0))
	var was: Vector3 = _markers.gate_points[0]
	for x: float in [-10.0, 0.0, 12.0]:
		_markers.gate_points[0] = Vector3(x, 0.0, -120.0)
		var home := _hanging(hz)
		_t.check("%d Hz: premise: the lamp hangs where the message comes, goal at %d m" % [hz, x], home.intersects(MESSAGE), str(home))
		var last := home
		var step := 0.0
		var on := 0
		var turns := 0
		var way := 0.0
		for i in 3 * hz:
			up[0] = i < 2 * hz
			var lamp := _hanging(hz)
			step = maxf(step, lamp.position.distance_to(last.position))
			on += int(up[0] and i >= hz / 3 and lamp.intersects(MESSAGE))
			var now := signf(roundf(lamp.position.x - last.position.x))
			turns += int(now != 0.0 and now != way)
			way = now if now != 0.0 else way
			last = lamp
		_t.eq("%d Hz: it is off the message in a third of a second" % hz, on, 0)
		_t.check("%d Hz: it slides there and back, once each" % hz, turns == 2 and step <= EdgeMarkers.ASIDE_PXS / hz + 1.5, "%d ways, %.1f px in a tick" % [turns, step])
		_t.eq("%d Hz: and hangs where it was" % hz, last, home)
	_markers.gate_points[0] = was
	_markers.before_marks = Callable()


# A key comes up under or beside the ball, on the mark of one or two places behind the player, or on a machine's head
# there. The key stays; the mark slides off it once, stands still while the key is up, and slides home.
func _key_hint(hz: int) -> void:
	var up := [Rect2()]
	_markers.before_marks = func() -> Dictionary: return {"over": [_ball(), up[0]], "corner": [GAUGE, TOOLS]}
	var goals: Array[Vector3] = _markers.gate_points.duplicate()
	var foe := Node3D.new()
	root.add_child(foe)
	foe.global_position = Vector3(0.0, 0.0, 40.0)
	for behind: String in ["one place", "two places", "a machine", "an open machine"]:
		_markers.gate_points.assign([Vector3(0.0, -2.0, 60.0)] + ([Vector3(3.0, -2.0, 66.0)] if behind == "two places" else []))
		_markers.foe = foe if behind.ends_with("machine") else null
		_markers.foe_stands_open = behind == "an open machine"
		_put(Vector2(800.0, 250.0))
		up[0] = Rect2()
		for i in hz:
			_lamp(hz)
		var home := _lamp(hz)
		for aside: float in [-60.0, 0.0, 60.0]:
			var label := "%d Hz, %s behind, key %d px aside" % [hz, behind, aside]
			var key := Rect2(home.get_center() + Vector2(aside - 60.0, -20.0), Vector2(120.0, 40.0))
			_t.check("%s: premise: the mark is where the key comes" % label, home.intersects(key), str(home))
			var last := home
			var on := 0
			var moved_late := 0
			var turns := 0
			var way := 0.0
			for i in 3 * hz:
				up[0] = key if i < 2 * hz else Rect2()
				var mark := _lamp(hz)
				var now := signf(roundf(mark.position.x - last.position.x))
				turns += int(now != 0.0 and now != way)
				way = now if now != 0.0 else way
				if i >= hz / 3 and i < 2 * hz:
					on += int(mark.intersects(key))
					moved_late += int(now != 0.0)
				last = mark
			_t.eq("%s: it is off the key in a third of a second" % label, on, 0)
			_t.eq("%s: and stands still there" % label, moved_late, 0)
			_t.check("%s: it slides there and back, once each" % label, turns == 2 and last.is_equal_approx(home), "%d ways, %s, home %s" % [turns, last, home])
	_markers.foe = null
	_markers.foe_stands_open = false
	foe.free()
	_markers.gate_points.assign(goals)
	_markers.before_marks = Callable()


# The goal goes once round the ball, slowly and as fast as a player can look about, near and far, with the lens as it
# follows, close, low and under the ball. Its lamp never lies on the ball, also not while it changes sides.
func _goal_round() -> void:
	var goals: Array[Vector3] = _markers.gate_points.duplicate()
	var plant: bool = T.plant_active("--plant-lamp-on-ball")
	var ball := Vector3(0.0, 1.0, 0.0)
	_markers.game.player.at = ball
	var would := 0
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for size: Vector2 in [Vector2(1280, 720), SIZE]:
		root.size = Vector2i(size)
		root.content_scale_size = Vector2i(size)
		var foot := Vector2(0.0, size.y - SIZE.y)
		_markers.before_marks = func() -> Dictionary: return {"over": [Rect2() if plant else _ball()], "corner": [Rect2(GAUGE.position + foot, GAUGE.size), Rect2(TOOLS.position + foot, TOOLS.size)]}
		for lens: Array in LENSES:
			_cam.fov = lens[3]
			_cam.look_at_from_position(ball + Vector3(0.0, lens[1], lens[2]), ball + Vector3(0.0, lens[4], 0.0))
			for far: float in [15.0, 200.0]:
				for seconds: float in [8.0, 1.0, -1.0]:
					for hz: int in [60, 120]:
						_markers.gate_points.assign([ball + Vector3.FORWARD * far])
						for i in hz:
							_markers.glided(_markers.markers(size), size, 1.0 / hz)
						var on := 0
						var gone := 0
						var at := ""
						# Round once, and then still for as long as it takes the lamp to come to rest.
						for i in int(absf(seconds) * hz) + hz:
							var turn := minf(1.0, i / (absf(seconds) * hz)) * signf(seconds) * TAU
							_markers.gate_points[0] = ball + Vector3.FORWARD.rotated(Vector3.UP, turn) * far
							var marks: Array = _markers.markers(size)
							if not marks.is_empty():
								var asks: Rect2 = EdgeMarkers.mark_body(marks[0])
								asks.position -= marks[0].aside
								would += int(asks.intersects(_ball()))
							marks = _markers.glided(marks, size, 1.0 / hz)
							gone += int(marks.size() != 1 and cos(turn) < 0.0)
							if marks.size() == 1 and EdgeMarkers.mark_body(marks[0]).intersects(_ball()):
								on += 1
								at = "%d degrees, lamp %s, ball %s" % [rad_to_deg(turn), EdgeMarkers.mark_body(marks[0]), _ball()]
						_t.check("%d by %d, lens %s, a goal %d m away goes round in %.0f s at %d Hz: its lamp is there and never on the ball" % [size.x, size.y, lens[0], far, seconds, hz],
							on == 0 and gone == 0, "%d frames, without a lamp %d, last %s" % [on, gone, at])
	_t.check("premise: without the ball in the way the lamp would lie there", would > 100, "%d frames" % would)
	root.size = Vector2i(SIZE)
	root.content_scale_size = Vector2i(SIZE)
	_cam.fov = 75.0
	_cam.global_transform = Transform3D.IDENTITY
	_markers.gate_points.assign(goals)
	_markers.before_marks = Callable()


func _hanging(hz: int) -> Rect2:
	var marks: Array = _markers.glided(_markers.markers(SIZE), SIZE, 1.0 / hz).filter(func(mark): return mark.has("lamp"))
	return EdgeMarkers.mark_body(marks[0]) if marks.size() == 1 else Rect2()


func _ball_half() -> float:
	return _ball().size.y * 0.5


func _names() -> void:
	var body := Node3D.new()
	root.add_child(body)
	var rig: Node3D = EliteAffixes.attach_affix_rig(body, "slag_wake")
	EliteAffixes.step_affix_rig(rig, 0.0, 0.5)
	var badge := rig.get_node("ShapeCarrier") as Label3D
	body.global_position += _cam.project_position(Vector2(800.0, 200.0), 14.0) - badge.global_position
	_put(Vector2(800.0, 700.0))
	_markers.markers(SIZE)
	var free := EliteAffixes.name_rect(rig, _cam)
	_t.check("premise: the name is in the picture", badge.is_visible_in_tree() and free.size.x > 60.0 and absf(free.get_center().x - 800.0) < 2.0, str(free))
	var on := 0
	var sides := 0
	var side := 0.0
	for x in range(500, 1101, 3):
		var mark := {"lamp": Vector2(x, free.get_center().y), "scale": 1.0}
		_markers.names_make_way([mark] as Array[Dictionary])
		on += int(Rect2(free.position + Vector2(EliteAffixes.name_shift(rig, _cam), 0.0), free.size).intersects(EdgeMarkers.mark_body(mark)))
		var now := signf(badge.offset.x)
		sides += int(now != 0.0 and side != 0.0 and now != side)
		side = now if now != 0.0 else side
	_t.eq("the lamp is never on a machine's name", on, 0)
	_t.eq("and the name changes its side once while the lamp passes", sides, 1)
	_t.eq("then it stands over its machine again", badge.offset.x, 0.0)
	body.free()


# How far the face looks up: 0 is a wall, 1 is the floor.
func _wall(game) -> void:
	var keys = KeyGlyphs.new()
	keys.game = game
	var seen := []
	for up: float in [0.77, 0.55, 0.1, 0.55, 0.65, 0.55]:
		game.player.up = up
		seen.append(keys._wall().is_finite())
	_t.eq("the wall's key comes at a wall, not on a bank, and does not flicker between", seen, [false, false, true, true, false, false])
	keys.free()
