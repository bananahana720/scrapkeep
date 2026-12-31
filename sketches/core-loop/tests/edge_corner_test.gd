# PLANT --plant-no-glide -> [60 Hz: and never across the picture]
# PLANT --plant-no-corner -> [16:9: the lamp is never on the gauge or the tools]
# PLANT --plant-lamp-hops -> [60 Hz: in a turn it never hops to the other side of the spike]
# PLANT --plant-lamp-over -> [the lamp is on no red spike], [a machine's head is on no red spike]
# PLANT --plant-on-ball -> [60 Hz: a goal behind the player hangs its lamp clear of the ball]
# PLANT --plant-reads-from-afar -> [a far lantern on a building leaves the lamp on the screen up]
# PLANT --plant-far-one-burns -> [and has no flare meanwhile]
# PLANT --plant-looks-away -> [near and in the picture it burns alone, out of it the lamp is back]
# PLANT --plant-wide-shake -> [between the two distances nothing changes]
# PLANT --plant-stays-hung -> [a yard mast and a gate's lamp after it are seen from afar]
# PLANT --plant-no-names -> [the hanging lamp covers no shop sign], [and its cable crosses none]
# PLANT --plant-under-sign -> [and its cable crosses none]
# PLANT --plant-sign-stays -> [and hangs in its own place while there is none]
extends SceneTree
# guards: src/ui/edge_markers.gd markers glided edge_point setup hang_under under_ball _beside_names _step_mast
# guards: src/world/goal_mast.gd hang_from seen

const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const GoalMast := preload("res://src/world/goal_mast.gd")
const T := preload("res://tests/support/t.gd")

# A mark at the edge goes round the gauge and the tools in the corner: never on them, and without a
# jump while the player turns, on every shape of screen. The canvas is 1600 by 900 and grows with the shape.

# The gauge and the tool row as the HUD places them at 1600 by 900.
const GAUGE := Rect2(16.0, 696.0, 188.0, 188.0)
const TOOLS := Rect2(216.0, 772.0, 270.0, 100.0)
const SHAPES := {"16:9": Vector2(1600, 900), "16:10": Vector2(1600, 1000), "4:3": Vector2(1600, 1200),
	"21:9": Vector2(2133, 900), "32:9": Vector2(3200, 900)}
const TURN_DEG := 0.02
# A turn this small moves the point by at most about 4 px along the longest edge. More is a jump.
const STEP_PX := 6.0

# On a building the goal's lantern is a lantern from near and only a dot from far.
const NEAR_M := 60.0
const FAR_M := 130.0


# Just enough of a game for one goal with a mast.
class Park extends Object:
	var flow := self
	var ctx := self
	var stages := self
	var world := self
	var terrain := self
	var run := self
	var player := self
	var stage := 1
	var map := "park_pit"
	var build: Node = null
	var warden: Node3D = null
	var sealed := false
	var beacon := Node3D.new()
	var goal_mast := GoalMast.new()
	var ball := Vector3.ZERO

	func of(_stage: int) -> Dictionary:
		return {"map": map}

	func in_play() -> bool:
		return true

	func state_name() -> String:
		return "stage"

	func height(_x: float, _z: float) -> float:
		return 0.0

	func shown_position() -> Vector3:
		return ball


class Marks extends EdgeMarkers:
	func targets() -> Array[Dictionary]:
		return [{"at": game.beacon.global_position, "kind": "beacon_charge_changed", "state": "beacon_open", "icon": "obj_beacon"}]

	func step_mast(delta: float) -> void:
		_step_mast(delta)


func _initialize() -> void:
	var t := T.new("edge_corner_test")
	var plant := "--plant-no-corner" in OS.get_cmdline_user_args()
	for shape: String in SHAPES:
		var size: Vector2 = SHAPES[shape]
		var down := Vector2(0.0, size.y - 900.0)
		var pieces: Array[Rect2] = [Rect2(GAUGE.position + down, GAUGE.size), Rect2(TOOLS.position + down, TOOLS.size)]
		var corner: Array[Rect2] = []
		if not plant:
			corner.assign(pieces)
		var view := EdgeMarkers.view_rect(size)
		var worst := 0.0
		var hidden := 0
		var heads := 0
		var before := Vector2.INF
		for i in roundi(360.0 / TURN_DEG) + 1:
			var dir := Vector2.from_angle(deg_to_rad(i * TURN_DEG))
			var tip := EdgeMarkers.edge_point(view, size * 0.5, dir, corner)
			var lamp := EdgeMarkers.LAMP_SIZE * EdgeMarkers.LAMP_FAR
			var body := Rect2(tip - dir * EdgeMarkers.LAMP_POINT * EdgeMarkers.LAMP_FAR - lamp * 0.5, lamp).expand(tip)
			hidden += int(body.intersects(pieces[0]) or body.intersects(pieces[1]))
			var disc := Rect2(tip - dir * (EdgeMarkers.HEAD_DISC + EdgeMarkers.HEAD_POINT), Vector2.ZERO).grow(EdgeMarkers.HEAD_DISC).expand(tip)
			heads += int(pieces.any(func(piece: Rect2): return disc.intersects(piece.grow(EdgeMarkers.CORNER_ROOM))))
			if before.is_finite():
				worst = maxf(worst, before.distance_to(tip))
			before = tip
		t.eq("%s: the lamp is never on the gauge or the tools" % shape, hidden, 0)
		t.eq("%s: a machine's head keeps %d px of air from them" % [shape, EdgeMarkers.CORNER_ROOM], heads, 0)
		t.check("%s: and never jumps" % shape, worst < STEP_PX, "%.2f px in one step of the turn" % worst)
	var middle := Vector2(800, 450)
	var wide := EdgeMarkers.view_rect(middle * 2.0)
	var both: Array[Rect2] = [GAUGE, TOOLS]
	var none: Array[Rect2] = []
	for dir: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.LEFT, Vector2(1, 1).normalized()]:
		t.eq("away from the corner the edge is the edge, %s" % dir, EdgeMarkers.edge_point(wide, middle, dir, both), EdgeMarkers.edge_point(wide, middle, dir, none))
	for hz: int in [60, 90, 120]:
		_behind(t, hz, both)
	_round_the_spike(t, wide, middle, both)
	for hz: int in [60, 90, 120]:
		_player_turns(t, hz, wide, middle, both)
		_under_the_ball(t, hz, wide, both)
		_shaking_spike(t, hz)
	# A node has a place in the world only once the tree runs.
	await process_frame
	_one_lamp(t)
	quit(t.verdict())


# A red spike beside the ball, all the way round, with the goal nearly the same way: the lamp stands aside for it, stays where it
# went while the spike trembles and is back in its own place once the spike is gone.
func _round_the_spike(t: T, view: Rect2, centre: Vector2, corner: Array[Rect2]) -> void:
	var none: Array[Rect2] = []
	var ball := centre + Vector2(0.0, 130.0)
	for head: bool in [false, true]:
		var over := 0
		var met := 0
		var hops := 0
		var far := 0.0
		for i in 720:
			var way := Vector2.from_angle(TAU * i / 720.0)
			for off: float in [-0.3, -0.1, 0.0, 0.1, 0.3]:
				var dir := way.rotated(off)
				var spike: Array[Rect2] = [Rect2(ball + way * 140.0, Vector2.ZERO).expand(ball + way * 230.0).grow(18.0), Rect2(ball + way * 262.0, Vector2.ZERO).grow(36.0)]
				var hears := none if T.plant_active("--plant-lamp-over") else spike
				met += int(_covers(EdgeMarkers.edge_point(view, centre, dir, corner), dir, head, spike))
				var turn := EdgeMarkers.round_danger(view, centre, dir, 20.0, corner, hears, 0.0, head)
				far = maxf(far, absf(turn))
				over += int(_covers(EdgeMarkers.edge_point(view, centre, dir.rotated(turn), corner), dir, head, spike))
				var held := turn
				var moves := 0
				for j in 6:
					var trembles: Array[Rect2] = []
					for box in hears:
						trembles.append(Rect2(box.position + Vector2.ONE * (2.0 if j % 2 == 0 else -2.0), box.size))
					var now := EdgeMarkers.round_danger(view, centre, dir, 20.0, corner, trembles, held, head)
					moves += int(now != held)
					held = now
				hops += int(moves > 1)
				if EdgeMarkers.round_danger(view, centre, dir, 20.0, corner, none, held, head) != 0.0:
					over += 1
		var what := "a machine's head" if head else "the lamp"
		@warning_ignore("return_value_discarded")
		t.check("%s meets the spike in this test" % what, met > 20, "%d times" % met)
		@warning_ignore("return_value_discarded")
		t.eq("%s is on no red spike" % what, over, 0)
		@warning_ignore("return_value_discarded")
		t.eq("%s goes aside once at most for a spike that trembles" % what, hops, 0)
		@warning_ignore("return_value_discarded")
		t.check("%s stays near its place" % what, far < EdgeMarkers.ROUND_MOST, "%.2f" % far)


# The player turns while the spike stands: goal and spike go round the picture together. The lantern stays on its side of the spike.
func _player_turns(t: T, hz: int, view: Rect2, centre: Vector2, corner: Array[Rect2]) -> void:
	var ball := centre + Vector2(0.0, 130.0)
	var stood := 0
	var hops := 0
	var over := 0
	for speed: float in [45.0, 90.0, 180.0, -90.0]:
		for i in 72:
			for off: float in [-0.25, -0.1, 0.1, 0.25]:
				var held := 0.0
				var aside := false
				for frame in roundi(1.5 * hz):
					var way := Vector2.from_angle(TAU * i / 72.0 + deg_to_rad(speed) * frame / hz)
					var dir := way.rotated(off)
					var spike: Array[Rect2] = [Rect2(ball + way * 140.0, Vector2.ZERO).expand(ball + way * 230.0).grow(18.0), Rect2(ball + way * 262.0, Vector2.ZERO).grow(36.0)]
					var before := 0.0 if T.plant_active("--plant-lamp-hops") else held
					var now := EdgeMarkers.round_danger(view, centre, dir, 20.0, corner, spike, before, false)
					aside = aside or now != 0.0
					hops += int(held * now < 0.0)
					over += int(_covers(EdgeMarkers.edge_point(view, centre, dir.rotated(now), corner), dir, false, spike))
					held = now
				stood += int(aside)
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: the lamp stands aside in some turns" % hz, stood > 20, "%d turns" % stood)
	@warning_ignore("return_value_discarded")
	t.eq("%d Hz: in a turn it never hops to the other side of the spike" % hz, hops, 0)
	@warning_ignore("return_value_discarded")
	t.eq("%d Hz: and is never on it" % hz, over, 0)


func _covers(tip: Vector2, dir: Vector2, head: bool, spike: Array[Rect2]) -> bool:
	var body := EdgeMarkers.edge_footprint(tip, dir, 20.0, head)
	if not head:
		var lamp := EdgeMarkers.HUNG_SIZE * EdgeMarkers.LAMP_FAR
		body = body.merge(Rect2(tip - dir * EdgeMarkers.LAMP_POINT * EdgeMarkers.LAMP_FAR - lamp * 0.5, lamp))
	return spike.any(func(box: Rect2) -> bool: return box.intersects(body))


# The goal passes behind the ball: its way flips from one side of the picture to the other.
func _behind(t: T, hz: int, corner: Array[Rect2]) -> void:
	var marks := EdgeMarkers.new()
	marks.corner_rects = corner
	var size := Vector2(1600, 900)
	var view := EdgeMarkers.view_rect(size)
	var row := func(dir: Vector2) -> Array[Dictionary]:
		return [{"at": EdgeMarkers.edge_point(view, size * 0.5, dir, corner), "dir": dir, "size": 20.0}] as Array[Dictionary]
	var right := Vector2(1.0, 0.05).normalized()
	var left := Vector2(-1.0, 0.06).normalized()
	var first: Vector2 = marks.glided(row.call(right), size, 1.0 / hz)[0].at
	t.eq("%d Hz: a lamp that was not there stands where it belongs at once" % hz, first, row.call(right)[0].at)
	var at := first
	var longest := 0.0
	var inside := 0
	var took := 0
	while took < hz and at.distance_to(row.call(left)[0].at) > 0.01:
		var now: Vector2 = marks.glided(row.call(left), size, 9.0 if "--plant-no-glide" in OS.get_cmdline_user_args() else 1.0 / hz)[0].at
		longest = maxf(longest, at.distance_to(now) * hz / 60.0)
		inside += int(view.grow(-1.0).has_point(now) and not corner.any(func(piece: Rect2): return piece.grow(EdgeMarkers.CORNER_AIR + 1.0).has_point(now)))
		at = now
		took += 1
	t.near("%d Hz: it is over in a quarter of a second" % hz, float(took) / hz, 0.25, 1.5 / hz)
	t.eq("%d Hz: along the edge all the way" % hz, inside, 0)
	t.check("%d Hz: and never across the picture" % hz, longest < 520.0, "%.0f px in a sixtieth of a second" % longest)
	marks.glided([] as Array[Dictionary], size, 1.0 / hz)
	t.eq("%d Hz: after the goal was in the picture it starts anew" % hz, marks.glided(row.call(right), size, 1.0 / hz)[0].at, first)
	# A player who turns as fast as they can never waits for it.
	var behind := 0.0
	for i in hz:
		var dir := right.rotated(deg_to_rad(240.0) * i / hz)
		behind = maxf(behind, dir.angle_to(marks.glided(row.call(dir), size, 1.0 / hz)[0].dir))
	t.near("%d Hz: in an ordinary turn it is where the goal is" % hz, behind, 0.0, 0.001)
	marks.free()


# The goal is behind the player and the way to it swings from side to side, with the ball near, far, high and low in the picture.
func _under_the_ball(t: T, hz: int, view: Rect2, corner: Array[Rect2]) -> void:
	var size := Vector2(1600, 900)
	var met := 0
	var over := 0
	var out := 0
	var longest := 0.0
	for place: Vector3 in [Vector3(800, 560, 95), Vector3(800, 600, 125), Vector3(870, 640, 110), Vector3(720, 580, 125)]:
		var marks := EdgeMarkers.new()
		marks.corner_rects = corner
		var middle := Vector2(place.x, place.y)
		var before := Vector2.INF
		for frame in 4 * hz:
			var dir := Vector2.from_angle(PI * 0.5 + 0.9 * sin(TAU * frame / (4.0 * hz)))
			var row: Array[Dictionary] = [{"at": EdgeMarkers.edge_point(view, size * 0.5, dir, corner), "dir": dir, "scale": EdgeMarkers.LAMP_FAR}]
			met += int(_on_ball(row[0], middle, place.z))
			if not T.plant_active("--plant-on-ball"):
				marks.hang_under(row, middle, place.z, size, 1.0 / hz)
			over += int(_on_ball(row[0], middle, place.z))
			var tip: Vector2 = row[0].at
			out += int(tip.y > size.y - EdgeMarkers.UNDER_EDGE)
			if before.is_finite():
				longest = maxf(longest, before.distance_to(tip) * hz / 60.0)
			before = tip
		marks.free()
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: the lamp would meet the ball in this test" % hz, met > hz, "%d times" % met)
	@warning_ignore("return_value_discarded")
	t.eq("%d Hz: a goal behind the player hangs its lamp clear of the ball" % hz, over, 0)
	@warning_ignore("return_value_discarded")
	t.eq("%d Hz: and in the picture" % hz, out, 0)
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: it goes round the ball without a jump" % hz, longest < 40.0, "%.1f px in a sixtieth of a second" % longest)


# A spike's edge shakes over the border of the lamp's place under the ball, as a machine that circles does. The lamp makes way
# once, stays away, and comes down again once the spike is gone, at a pace all the way.
func _shaking_spike(t: T, hz: int) -> void:
	var marks := EdgeMarkers.new()
	var spike: Array[Rect2] = []
	marks.danger_rooms = func() -> Array[Rect2]: return spike
	var tips: Array[float] = []
	for frame in 6 * hz:
		spike.clear()
		if frame >= hz and frame < 4 * hz:
			spike.append(Rect2(823.0 + (frame % 2) * 6.0, 700.0, 80.0, 100.0))
		var row: Array[Dictionary] = [{"at": Vector2(800, 800), "dir": Vector2.DOWN, "scale": 1.0}]
		marks.hang_under(row, Vector2(800, 680), 110.0, Vector2(1600, 900), 1.0 / hz)
		var tip: Vector2 = row[0].at
		tips.append(tip.y)
	marks.free()
	var longest := 0.0
	var turns := 0
	var way := 0.0
	for i in range(1, tips.size()):
		var step := tips[i] - tips[i - 1]
		longest = maxf(longest, absf(step) * hz)
		if step != 0.0 and signf(step) != way:
			way = signf(step)
			turns += 1
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: the lamp under the ball makes way for a red spike and comes back" % hz, tips[hz - 1] > 850.0 and tips[3 * hz] == 800.0 and tips[-1] == tips[hz - 1], "%s %s %s" % [tips[hz - 1], tips[3 * hz], tips[-1]])
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: once, for a spike that shakes, and without a jump" % hz, turns == 2 and longest < 1100.0, "%d turns, %.0f px a second" % [turns, longest])


func _on_ball(mark: Dictionary, middle: Vector2, rim: float) -> bool:
	var box := EdgeMarkers.lamp_box(mark.at, mark.dir, mark.scale)
	return middle.clamp(box.position, box.end).distance_to(middle) < rim - 1.0


func _one_lamp(t: T) -> void:
	var park := Park.new()
	var marks := Marks.new()
	var cam := Camera3D.new()
	marks.game = park
	for node: Node in [park.beacon, park.goal_mast, cam, marks]:
		root.add_child(node)
	marks.set_process(false)
	cam.make_current()
	var place: Dictionary = GoalMast.HANGS.park_pit
	park.beacon.position = place.hangs
	_on_a_building(t, park, marks, cam)
	_beside_signs(t, park, marks, cam)
	for node: Node in [park.beacon, park.goal_mast, cam, marks]:
		node.free()
	park.free()


# The lamp on the screen, 1 for up and 0 for gone, after a second at this distance from the lantern.
func _lamp_from(metres: float, park: Park, marks: Marks, cam: Camera3D, looks := Vector3.BACK, seconds := 1.0) -> float:
	for frame in roundi(seconds * 60.0):
		park.ball = park.goal_mast.lamp_at() + Vector3.FORWARD * metres
		cam.look_at_from_position(park.ball, park.ball + looks)
		marks.step_mast(1.0 / 60.0)
	var up := marks.markers(root.get_visible_rect().size).filter(func(mark: Dictionary) -> bool: return mark.has("lamp") or mark.has("at"))
	return 0.0 if up.is_empty() else float(up[0].get("strength", 1.0))


func _hang_anew(park: Park, marks: Marks) -> void:
	park.goal_mast.leave()
	park.map = "park_pit"
	marks.step_mast(0.0)


func _flare(park: Park) -> Node3D:
	return park.goal_mast.find_child("Flare", true, false)


func _burns(park: Park) -> bool:
	return _flare(park).is_visible_in_tree()


func _on_a_building(t: T, park: Park, marks: Marks, cam: Camera3D) -> void:
	_hang_anew(park, marks)
	if T.plant_active("--plant-reads-from-afar"):
		park.goal_mast.leave()
		park.goal_mast.stand_over(GoalMast.HANGS.park_pit.hangs, Vector3.FORWARD)
	var far := _lamp_from(FAR_M, park, marks, cam)
	@warning_ignore("return_value_discarded")
	t.eq("a far lantern on a building leaves the lamp on the screen up", [root.get_visible_rect().has_point(cam.unproject_position(park.goal_mast.lamp_at())), far], [true, 1.0])
	_hang_anew(park, marks)
	@warning_ignore("return_value_discarded")
	_lamp_from(FAR_M, park, marks, cam)
	if T.plant_active("--plant-far-one-burns"):
		_flare(park).visible = true
	@warning_ignore("return_value_discarded")
	t.eq("and has no flare meanwhile", _burns(park), false)
	_hang_anew(park, marks)
	var near := [_lamp_from(NEAR_M, park, marks, cam, Vector3.LEFT if T.plant_active("--plant-looks-away") else Vector3.BACK), _burns(park), _lamp_from(NEAR_M, park, marks, cam, Vector3.LEFT)]
	@warning_ignore("return_value_discarded")
	t.eq("near and in the picture it burns alone, out of it the lamp is back", near, [0.0, true, 1.0])
	# To and fro just inside the two distances, once from far and once from near.
	var reach := Vector2(70.0, 105.0) if T.plant_active("--plant-wide-shake") else GoalMast.HUNG_READS_M + Vector2(1.0, -1.0)
	var changes := []
	for from: float in [FAR_M, NEAR_M]:
		var before := _lamp_from(from, park, marks, cam)
		var changed := 0
		for i in 12:
			changed += int(_lamp_from(reach.x if i % 2 == 0 else reach.y, park, marks, cam, Vector3.BACK, 0.4) != before or _burns(park) != (before == 0.0))
		changes.append([before, changed])
	@warning_ignore("return_value_discarded")
	t.eq("between the two distances nothing changes", changes, [[1.0, 0], [0.0, 0]])
	var after := []
	for stands: String in ["yard", "gate"]:
		_hang_anew(park, marks)
		@warning_ignore("return_value_discarded")
		_lamp_from(FAR_M, park, marks, cam)
		if stands == "yard":
			park.goal_mast.leave()
			park.map = "park_dam"
			marks.step_mast(0.0)
		else:
			park.goal_mast.stand_over(Vector3(0.0, 0.0, 300.0), Vector3.FORWARD)
		if T.plant_active("--plant-stays-hung"):
			park.goal_mast.leave()
			park.goal_mast.hang_from(GoalMast.HANGS.park_pit)
		park.ball = park.goal_mast.lamp_at() + Vector3.FORWARD * FAR_M
		cam.look_at_from_position(park.ball, park.ball + Vector3.BACK)
		after.append([park.goal_mast.seen(cam, 0.0), _burns(park)])
	@warning_ignore("return_value_discarded")
	t.eq("a yard mast and a gate's lamp after it are seen from afar", after, [[true, true], [true, true]])


# The far lantern stands in the picture, and with it the lamp on its cable. A shop's sign comes up at that place, small and
# large, a little to every side, and goes again.
func _beside_signs(t: T, park: Park, marks: Marks, cam: Camera3D) -> void:
	_hang_anew(park, marks)
	@warning_ignore("return_value_discarded")
	_lamp_from(FAR_M, park, marks, cam)
	var size := root.get_visible_rect().size
	var own := _hung_box(marks, size)
	var place := Vector2(cam.unproject_position(park.beacon.global_position).x, EdgeMarkers.view_rect(size).position.y + EdgeMarkers.LAMP_SIZE.y * EdgeMarkers.LAMP_FAR * 0.5).round()
	var met := 0
	var covered := []
	var crossed := []
	var moved := [own.get_center()]
	for extent: Vector2 in [Vector2(90.0, 40.0), Vector2(280.0, 82.0)]:
		for off: Vector2 in [Vector2.ZERO, Vector2(-60.0, 0.0), Vector2(60.0, 0.0), Vector2(0.0, 45.0), Vector2(0.0, -30.0)]:
			var shop := Rect2(own.get_center() + off - extent * 0.5, extent)
			met += int(own.intersects(shop))
			marks.name_rects.assign([] if T.plant_active("--plant-no-names") else [shop])
			var lamp := _hung_box(marks, size)
			if lamp.intersects(shop):
				covered.append(shop)
			if T.plant_active("--plant-under-sign"):
				lamp.position = Vector2(own.position.x, shop.end.y)
			if _cable(lamp).intersects(shop):
				crossed.append(shop)
			if not T.plant_active("--plant-sign-stays"):
				marks.name_rects.clear()
			moved.append(_hung_box(marks, size).get_center())
	@warning_ignore("return_value_discarded")
	t.eq("the hanging lamp covers no shop sign", [met, covered], [10, []])
	@warning_ignore("return_value_discarded")
	t.eq("and its cable crosses none", crossed, [])
	marks.name_rects.assign([Rect2(own.end + Vector2(40.0, 0.0), Vector2(280.0, 82.0))])
	moved.append(_hung_box(marks, size).get_center())
	@warning_ignore("return_value_discarded")
	t.check("and hangs in its own place while there is none", moved.all(func(at: Vector2) -> bool: return at.is_equal_approx(place)), "%s, not %s" % [moved, place])


# Where the hanging lamp is once it has slid there.
func _hung_box(marks: Marks, size: Vector2) -> Rect2:
	for mark in marks.glided(marks.markers(size), size, 9.0):
		if mark.has("lamp"):
			var hung: Vector2 = EdgeMarkers.HUNG_SIZE * float(mark.scale)
			var at: Vector2 = mark.lamp
			return Rect2(at - hung * 0.5, hung)
	return Rect2()


# The cable over a lamp that covers this, as it is drawn.
func _cable(lamp: Rect2) -> Rect2:
	var scaled := lamp.size.x / EdgeMarkers.HUNG_SIZE.x
	var low := lamp.get_center() - Vector2(0.0, EdgeMarkers.LAMP_SIZE.y * scaled * 0.45)
	return Rect2(low - Vector2(2.0, EdgeMarkers.CABLE), Vector2(4.0, EdgeMarkers.CABLE))
