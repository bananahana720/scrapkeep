extends Control

# What just took health or armour, and who did it: a red arc round the ball on the side of whoever dealt it, and the
# machine itself. While that is in the picture, red splinters fly off it: a warning closes in on a place, this is over
# and flies apart. While it is not, its face stands at the edge of the picture and points at it. Both go when the same
# machine starts its next warning, or when any warning comes from that side: what comes is before what was, and is drawn
# over it as well. What has no body carries its shape in the middle of the arc, and from all sides it
# closes the ring. A little blow's mark is shorter, thinner and sooner gone than a lot (DamageRule.hurt). One at a time,
# the last one. A blow that took no health has none. No picture ever lies on the ball.

const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const Palette := preload("res://src/core/palette.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const DangerMark := preload("res://src/ui/danger_mark.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")

const SECONDS := 1.2
const IN_S := 0.09
const OUT_S := 0.25
const FROM_SCALE := 1.35
# The stroke of the loop round the machine that ended a run.
const STROKE := 7.0
const UNDER := 5.0
# The dark edge of the arc, on each side and at both ends. On red water it is all that tells the arc from the ground, so
# a little blow's arc keeps all of it.
const RIM := 4.0
# Charcoal would be as bright as dark red water.
const RIM_INK := UiDraw.OUTLINE
# Half the arc and the picture's size: a light blow, then a heavy one.
const HALF := Vector2(0.66, 1.1)
const PICTURE := Vector2(52.0, 72.0)
# What a little blow keeps of the length, the thickness, the picture and the time.
const LITTLE_LENGTH := 0.55
const LITTLE_THICKNESS := 0.5
const LITTLE_PICTURE := 0.65
const LITTLE_SECONDS := 0.6
# Clear steel between the picture and the red.
const CLEAR := 0.03
const GAP := 7.0
# Outside the health arc a badly hurt ball wears.
const RING := 1.5
const RING_PAD := 26.0
const RING_MIN := 88.0
const EDGE := 12.0
# The bare ball's cage, in metres. Parts and armour can stand out further.
const CAGE_M := Tuning.RADIUS * 1.32
# At the screen's edge the picture moves along the ring by up to this much, and takes the other way round
# only when that is shorter by TURN_HOLD.
const TURN_MOST := 2.2
const TURN_HOLD := 0.5
const TURN_STEP := 0.05
# Nearer than this on the ground, it came from below or from all sides.
const UNDER_BALL_M := 1.2
# This close to straight ahead and in the picture, the player saw it.
const AHEAD := 0.86
# The splinters round the machine: how long they stand, how many, how far out in its own size, and in pixels.
const SPLINTERS_S := 0.7
const SPLINTERS := 8
const SPLINTER_FROM := 0.8
const SPLINTER_OUT := 1.15
const SPLINTER_ROOM := Vector2(42.0, 170.0)
const SPLINTER_LONG := Vector2(36.0, 70.0)
const SPLINTER_HALF := 0.24
# A warning this near to the arc's middle comes from the same side.
const SAME_SIDE := 1.2
# A body that does not say how big it is.
const BODY_M := 2.5
# The point of the face at the edge, and how far back in the picture the machine is before the face goes.
const POINT := 22.0
const BACK_IN := 40.0

var game
# Whether nothing stands between the camera and a place.
var in_sight := Callable()
# The sides on the screen that a blow is coming from now.
var warned_from := Callable()
# The gauge and the tools in the corner, which the face at the edge goes round.
var corner_rects: Array[Rect2] = []
var id := ""
var heavy := false
var weight := 0.0
# Where it came from, or INF for all sides.
var from := Vector3.INF
# Whether the standing one took only a little.
var _little := false
var _age := SECONDS
var _ball_m := CAGE_M
# Which way round the picture went last, 1 or -1.
var _turned := 0.0
# Who dealt it, null for what has no body, and which life of that body: the dead of a crowd come back as other machines.
var _by: WeakRef
var _life := 0
var _tick := -1
var _out_of_picture := false
var _was_winding := false
var _was_warning := 0


func setup(game_ref) -> void:
	game = game_ref
	name = "HurtMark"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.events.player_blow.connect(take)
	game.events.stage_entered.connect(func(_stage: int, _retry: bool): clear())


func shown() -> bool:
	return _age < seconds()


## How long the standing mark stays.
func seconds() -> float:
	return SECONDS * (LITTLE_SECONDS if _little else 1.0)


func clear() -> void:
	_age = SECONDS
	weight = 0.0
	_by = null
	queue_redraw()


## The machine that dealt the standing blow, null when it had no body, is dead or is gone.
func striker() -> Node3D:
	var body = _by.get_ref() if _by != null and shown() else null
	if not body is Node3D or not body.is_inside_tree() or _life_of(body) != _life:
		return null
	return null if body.has_method("is_dead") and body.is_dead() else body


static func _life_of(body: Node3D) -> int:
	return body.life() if body != null and body.has_method("life") else 0


## The machine whose face stands at the edge of the picture now, else null.
func faces() -> Node3D:
	return striker() if _away() else null


func take(blow: Dictionary) -> void:
	if not game.flow.in_play():
		return
	var level := LandingBook.hurt_of(game.run, blow)
	if level == DamageRule.Hurt.NONE:
		return
	var little := level == DamageRule.Hurt.LITTLE
	var cost := float(blow["hull"])
	var place: Vector3 = blow["side"]
	var ball: Vector3 = game.player.shown_position()
	var by = blow.get("by")
	var body: Node3D = by if is_instance_valid(by) and by is Node3D and by.is_inside_tree() else null
	if body != null:
		place = body.global_position
	if place.is_finite() and Vector2(place.x - ball.x, place.z - ball.z).length() < UNDER_BALL_M:
		place = Vector3.INF
	if body == null and place.is_finite() and _seen_ahead(place, ball):
		return
	var next := FoeShapes.id_of(String(blow["source"]), by if is_instance_valid(by) else null)
	var again := shown() and next == id and _of(body)
	# The last one wins, and within one step the dearer one. What burns or soaks the ball bit by bit hides no machine.
	var tick := int(blow.get("frame", -1))
	var dearer := (_little and not little) or (_little == little and cost >= weight)
	var wins := not shown() or (dearer if tick >= 0 and tick == _tick else not (little and body == null and striker() != null))
	if not wins and not again:
		return
	# A little one from the same machine does not shrink what stands.
	_little = little and (_little or not again)
	weight = maxf(weight, cost) if again else cost
	heavy = bool(blow.get("marked", false)) or (again and heavy)
	id = next
	_tick = tick
	if not again:
		_ball_m = maxf(CAGE_M, game.build.shell_reach())
		_turned = 0.0
		_out_of_picture = false
	from = place
	_by = weakref(body) if body != null else null
	_life = _life_of(body)
	_was_winding = _winding(body)
	_was_warning = _warning(body)
	# The same thing hitting on keeps its mark standing, it does not come in anew.
	_age = minf(_age, IN_S) if again else 0.0
	queue_redraw()


# Whether the standing blow is this machine's too.
func _of(body: Node3D) -> bool:
	if body == null or _by == null:
		return body == null and _by == null
	return _by.get_ref() == body and _life == _life_of(body)


func _seen_ahead(place: Vector3, ball: Vector3) -> bool:
	var cam: Camera3D = game.camera.cam
	if cam == null or cam.is_position_behind(place) or -DangerMark.ground_dir(cam, ball, place).y < AHEAD:
		return false
	return Rect2(Vector2.ZERO, size).has_point(cam.unproject_position(place)) and (not in_sight.is_valid() or in_sight.call(cam, place))


func _process(delta: float) -> void:
	if not shown():
		return
	_age += delta
	if not game.flow.in_play() or _strikes_again():
		_age = SECONDS
	elif _warned_here():
		_age = maxf(_age, seconds() - OUT_S)
	if not shown():
		weight = 0.0
		_by = null
	queue_redraw()


func _warned_here() -> bool:
	var sides: Array = warned_from.call() if warned_from.is_valid() else []
	if sides.is_empty():
		return false
	var at := shape()
	return not at.is_empty() and sides.any(func(side: Vector2) -> bool: return at.half >= PI or absf(at.way.angle_to(side)) < SAME_SIDE)


# Whether the machine began another warning since it hit.
func _strikes_again() -> bool:
	var body := striker()
	var winding := _winding(body)
	var warning := _warning(body)
	var fresh := (winding and not _was_winding) or (warning != 0 and warning != _was_warning)
	_was_winding = winding
	_was_warning = warning
	return fresh


static func _winding(body: Node3D) -> bool:
	return body != null and body.has_method("winding_up") and body.winding_up()


static func _warning(body: Node3D) -> int:
	var mark = body.telegraph() if body != null and body.has_method("telegraph") else null
	return mark.get_instance_id() if is_instance_valid(mark) else 0


static func _size_of(body: Node3D) -> float:
	var own = body.get("radius")
	return float(own) if own is float and own > 0.0 else BODY_M


# Whether the machine is out of the picture. It has to come well back in before that ends.
func _away() -> bool:
	var body := striker()
	var cam: Camera3D = game.camera.cam if body != null else null
	if cam == null:
		return false
	var room := Rect2(Vector2.ZERO, size).grow(-BACK_IN if _out_of_picture else 0.0)
	var at := _middle_of(body)
	_out_of_picture = cam.is_position_behind(at) or not room.has_point(cam.unproject_position(at))
	return _out_of_picture


static func _middle_of(body: Node3D) -> Vector3:
	return body.global_position + Vector3.UP * _size_of(body) * 0.5


# {centre, reach} of the splinters on the screen, empty while there are none.
func splinters() -> Dictionary:
	var body := striker()
	if body == null or _age >= minf(SPLINTERS_S, seconds()) or _away():
		return {}
	var cam: Camera3D = game.camera.cam
	var at := _middle_of(body)
	var centre := cam.unproject_position(at)
	var reach := centre.distance_to(cam.unproject_position(at + cam.global_basis.x * _size_of(body)))
	return {"centre": centre, "reach": clampf(reach, SPLINTER_ROOM.x, SPLINTER_ROOM.y)}


# {tip, dir, middle} of the face at the edge of the picture, empty while the machine is in it. `at` is shape().
func _edge_face(at: Dictionary) -> Dictionary:
	var body := faces()
	if body == null:
		return {}
	var cam: Camera3D = game.camera.cam
	var middle := size * 0.5
	var place := _middle_of(body)
	var dir: Vector2 = DangerMark.ground_dir(cam, game.player.shown_position(), place) if cam.is_position_behind(place) else (cam.unproject_position(place) - middle).normalized()
	if dir.length() < 0.001:
		dir = Vector2.DOWN
	var tip := EdgeMarkers.edge_point(EdgeMarkers.view_rect(size), middle, dir, corner_rects)
	var face: Vector2 = tip - dir * (at.disc + POINT)
	# Where the ball stands low in the picture, the face goes beside its ring.
	var need: float = at.radius + at.disc + GAP
	var off: Vector2 = face - at.centre
	if off.length() < need:
		var side := 1.0 if off.x >= 0.0 else -1.0
		face.x = at.centre.x + side * sqrt(maxf(0.0, need * need - off.y * off.y))
	return {"tip": face + dir * (at.disc + POINT), "dir": dir, "middle": face}


# {centre, radius, way, seat, half, disc, picture} on the screen, empty while nothing stands. `way` is where
# it came from, `seat` where the picture stands.
func shape() -> Dictionary:
	var cam: Camera3D = game.camera.cam if game != null and shown() else null
	var ball: Vector3 = game.player.shown_position() if cam != null else Vector3.ZERO
	if cam == null or cam.is_position_behind(ball):
		return {}
	var centre := cam.unproject_position(ball)
	var ball_px := centre.distance_to(cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS))
	var picture := (PICTURE.y if heavy else PICTURE.x) * (LITTLE_PICTURE if _little else 1.0)
	var stroke := STROKE * (LITTLE_THICKNESS if _little else 1.0)
	var disc := picture * (FoeShapes.REACH + CLEAR) + stroke * 0.5
	var body := striker()
	if body != null and from.is_finite():
		from = body.global_position
	var way := DangerMark.ground_dir(cam, ball, from) if from.is_finite() else Vector2.DOWN
	var radius := maxf(maxf(ball_px * RING + RING_PAD, RING_MIN), ball_px * _ball_m / Tuning.RADIUS + disc + UNDER + GAP)
	# A machine that died of its own blow leaves the arc alone: its face would claim it stands somewhere else.
	var bodied := _by != null
	var turn := 0.0 if bodied else _turn(centre, way * radius, Rect2(Vector2.ZERO, size).grow(-disc - EDGE))
	return {"centre": centre, "radius": radius, "way": way, "seat": way.rotated(turn), "half": PI if not from.is_finite() else (HALF.y if heavy else HALF.x) * (LITTLE_LENGTH if _little else 1.0),
		"disc": disc, "picture": picture, "stroke": stroke, "rim": RIM, "bodied": bodied}


# How far round the ring the picture has to go to be whole on the screen.
func _turn(centre: Vector2, arm: Vector2, room: Rect2) -> float:
	if room.has_point(centre + arm):
		return 0.0
	var best := 0.0
	for side: float in [1.0, -1.0]:
		var turn := _turn_to(centre, arm, room, side)
		if turn != 0.0 and (best == 0.0 or absf(turn) + (TURN_HOLD if _turned == -side else 0.0) < absf(best) + (TURN_HOLD if _turned == side else 0.0)):
			best = turn
	_turned = signf(best)
	return best


func _turn_to(centre: Vector2, arm: Vector2, room: Rect2, side: float) -> float:
	var short := 0.0
	while short < TURN_MOST:
		var enough := short + TURN_STEP
		if room.has_point(centre + arm.rotated(enough * side)):
			for i in 6:
				var middle := (short + enough) * 0.5
				if room.has_point(centre + arm.rotated(middle * side)):
					enough = middle
				else:
					short = middle
			return enough * side
		short = enough
	return 0.0


## Where its picture stands, no area while it has none.
func rect() -> Rect2:
	var at := shape()
	if at.is_empty():
		return Rect2()
	var edge := _edge_face(at)
	if at.bodied and edge.is_empty():
		return Rect2()
	var middle: Vector2 = edge.middle if at.bodied else at.centre + at.seat * at.radius
	return Rect2(middle - Vector2.ONE * at.disc, Vector2.ONE * at.disc * 2.0)


## The middle of the arc round the ball, where words and keys would lie on it. No area while nothing stands.
func arc_rect() -> Rect2:
	var at := shape()
	return Rect2(at.centre + at.way * at.radius, Vector2.ZERO).grow(at.disc) if not at.is_empty() else Rect2()


func _draw() -> void:
	var at := shape()
	if at.is_empty():
		return
	var there := smoothstep(0.0, IN_S, _age) * (1.0 - smoothstep(seconds() - OUT_S, seconds(), _age))
	var grow := 1.0 if UiTokens.reduced_motion else lerpf(FROM_SCALE, 1.0, smoothstep(0.0, IN_S, _age))
	var radius: float = at.radius * grow
	var turn: float = at.way.angle()
	var seat: float = at.way.angle_to(at.seat)
	var stroke: float = at.stroke
	var skip: float = 0.0 if at.bodied else (at.disc + stroke * 0.5 + GAP) / radius
	# Both halves' edge first, or the second one's would cut the red in two.
	for coat: Array in [[stroke + 2.0 * at.rim, Color(RIM_INK, RIM_INK.a * there)], [stroke, Color(Palette.HAZARD, there)]]:
		for side: float in [-1.0, 1.0]:
			var near := turn + seat + side * skip
			var far := turn + (seat + side * PI if at.half >= PI else side * maxf(at.half, side * seat + skip + 0.12))
			_arc(at.centre, radius, near, far, coat[0], coat[1])
	var middle: Vector2 = at.centre + at.seat * radius
	if at.bodied:
		_draw_splinters(there)
		var edge := _edge_face(at)
		if edge.is_empty():
			return
		middle = edge.middle
		var across: Vector2 = edge.dir.orthogonal() * at.disc * 0.8
		var root: Vector2 = middle + edge.dir * at.disc * 0.5
		var point := PackedVector2Array([edge.tip, root + across, root - across])
		draw_polyline(point + PackedVector2Array([edge.tip]), Color(RIM_INK, RIM_INK.a * there), at.rim * 2.0, true)
		draw_colored_polygon(point, Color(Palette.HAZARD, there))
	draw_circle(middle, at.disc + stroke * 0.5 + at.rim, Color(RIM_INK, RIM_INK.a * there), true, -1.0, true)
	draw_circle(middle, at.disc, Color(UiTokens.STEEL_FILL, there), true, -1.0, true)
	draw_arc(middle, at.disc, 0.0, TAU, 48, Color(Palette.HAZARD, there), stroke, true)
	FoeShapes.draw_on(self, id, middle, at.picture, there)


func _arc(centre: Vector2, radius: float, a: float, b: float, width: float, color: Color) -> void:
	draw_arc(centre, radius, a, b, 40, color, width, true)
	for end: float in [a, b]:
		draw_circle(centre + Vector2.from_angle(end) * radius, width * 0.5, color, true, -1.0, true)


func _draw_splinters(there: float) -> void:
	var at := splinters()
	if at.is_empty():
		return
	var life := _age / minf(SPLINTERS_S, seconds())
	var flown := 1.0 if UiTokens.reduced_motion else 1.0 - pow(1.0 - life, 3.0)
	var alpha := there * (1.0 - smoothstep(0.6, 1.0, life))
	var near: float = at.reach * lerpf(SPLINTER_FROM, SPLINTER_OUT, flown)
	var long := clampf(at.reach * 0.7, SPLINTER_LONG.x, SPLINTER_LONG.y) * (LITTLE_PICTURE if _little else 1.0)
	for i in SPLINTERS:
		# Uneven, as things break.
		var way := Vector2.from_angle(TAU * (i + 0.28 * sin(i * 2.4)) / SPLINTERS)
		var reach := long * (1.0 if i % 2 == 0 else 0.6)
		_splinter(at.centre + way * (near - 2.0), way, reach + 5.0, 2.5, Color(UiTokens.INK, 0.7 * alpha))
		_splinter(at.centre + way * near, way, reach, 0.0, Color(Palette.HAZARD, alpha))


func _splinter(root: Vector2, way: Vector2, long: float, wider: float, color: Color) -> void:
	var half := way.orthogonal() * (long * SPLINTER_HALF + wider)
	draw_colored_polygon(PackedVector2Array([root - half, root + way * long, root + half]), color)
