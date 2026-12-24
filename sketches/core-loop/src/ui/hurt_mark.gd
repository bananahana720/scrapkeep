extends Control

# What just took health or armour, and from where: a red arc round the ball on the side of whoever
# dealt it, with their shape in the middle. A blow from all sides closes the ring. A little one is shorter, thinner
# and sooner gone than a lot (DamageRule.hurt). One at a time, the heaviest stays. What hits from ahead in plain sight
# needs no mark, and neither does a blow that took no health. The picture never lies on the ball.

const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const Palette := preload("res://src/core/palette.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const StopRing := preload("res://src/ui/stop_ring.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const SECONDS := 1.2
const IN_S := 0.09
const OUT_S := 0.25
const FROM_SCALE := 1.35
# The stroke of the loop round the machine that ended a run.
const STROKE := 7.0
const UNDER := 5.0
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
const ARC_STEPS := 12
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

var game
# Whether nothing stands between the camera and a place.
var in_sight := Callable()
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


func setup(game_ref) -> void:
	game = game_ref
	name = "HurtMark"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.events.player_blow.connect(take)


func shown() -> bool:
	return _age < seconds()


## How long the standing mark stays.
func seconds() -> float:
	return SECONDS * (LITTLE_SECONDS if _little else 1.0)


func clear() -> void:
	_age = SECONDS
	weight = 0.0
	queue_redraw()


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
	if place.is_finite() and Vector2(place.x - ball.x, place.z - ball.z).length() < UNDER_BALL_M:
		place = Vector3.INF
	if place.is_finite() and _seen_ahead(place, ball):
		return
	var by = blow.get("by")
	var next := FoeShapes.id_of(String(blow["source"]), by if is_instance_valid(by) else null)
	var again := shown() and next == id
	# A lot wins over a little whatever each took, and within one step the dearer one wins.
	var wins := not shown() or (_little and not little) or (_little == little and cost >= weight)
	if not wins and not again:
		return
	if wins or not again:
		_little = little
	weight = maxf(weight, cost) if again else cost
	heavy = bool(blow.get("marked", false)) or (again and heavy)
	id = next
	if not again:
		_ball_m = maxf(CAGE_M, game.build.shell_reach())
		_turned = 0.0
	from = place
	# The same thing hitting on keeps its mark standing, it does not come in anew.
	_age = minf(_age, IN_S) if again else 0.0
	queue_redraw()


func _seen_ahead(place: Vector3, ball: Vector3) -> bool:
	var cam: Camera3D = game.camera.cam
	if cam == null or cam.is_position_behind(place) or -StopRing.ground_dir(cam, ball, place).y < AHEAD:
		return false
	return Rect2(Vector2.ZERO, size).has_point(cam.unproject_position(place)) and (not in_sight.is_valid() or in_sight.call(cam, place))


func _process(delta: float) -> void:
	if not shown():
		return
	_age += delta
	if not game.flow.in_play():
		_age = SECONDS
	if not shown():
		weight = 0.0
	queue_redraw()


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
	var way := StopRing.ground_dir(cam, ball, from) if from.is_finite() else Vector2.DOWN
	var radius := maxf(maxf(ball_px * RING + RING_PAD, RING_MIN), ball_px * _ball_m / Tuning.RADIUS + disc + UNDER + GAP)
	var turn := _turn(centre, way * radius, Rect2(Vector2.ZERO, size).grow(-disc - EDGE))
	return {"centre": centre, "radius": radius, "way": way, "seat": way.rotated(turn), "half": PI if not from.is_finite() else (HALF.y if heavy else HALF.x) * (LITTLE_LENGTH if _little else 1.0),
		"disc": disc, "picture": picture, "stroke": stroke}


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


func rect() -> Rect2:
	var at := shape()
	return _picture_box(at) if not at.is_empty() else Rect2()


static func _picture_box(at: Dictionary) -> Rect2:
	var middle: Vector2 = at.centre + at.seat * at.radius
	return Rect2(middle - Vector2.ONE * at.disc, Vector2.ONE * at.disc * 2.0)


# The picture with its whole arc, as one box.
func whole_rect() -> Rect2:
	var at := shape() if shown() else {}
	if at.is_empty():
		return Rect2()
	var picture := _picture_box(at)
	var arc := Rect2(at.centre + Vector2.from_angle(_span(at, at.radius, -1.0).x) * at.radius, Vector2.ZERO)
	for side: float in [-1.0, 1.0]:
		var ends := _span(at, at.radius, side)
		for i in ARC_STEPS + 1:
			arc = arc.expand(at.centre + Vector2.from_angle(lerpf(ends.x, ends.y, float(i) / ARC_STEPS)) * at.radius)
	return picture.merge(arc.grow(at.stroke * 0.5 + UNDER))


# Where the arc on one side of the picture begins and ends, in radians.
static func _span(at: Dictionary, radius: float, side: float) -> Vector2:
	var turn: float = at.way.angle()
	var seat: float = at.way.angle_to(at.seat)
	var skip: float = (at.disc + at.stroke * 0.5 + GAP) / radius
	return Vector2(turn + seat + side * skip, turn + (seat + side * PI if at.half >= PI else side * maxf(at.half, side * seat + skip + 0.12)))


func _draw() -> void:
	var at := shape()
	if at.is_empty():
		return
	var there := smoothstep(0.0, IN_S, _age) * (1.0 - smoothstep(seconds() - OUT_S, seconds(), _age))
	var grow := 1.0 if UiTokens.reduced_motion else lerpf(FROM_SCALE, 1.0, smoothstep(0.0, IN_S, _age))
	var radius: float = at.radius * grow
	var stroke: float = at.stroke
	var under := UNDER * stroke / STROKE
	for side: float in [-1.0, 1.0]:
		var ends := _span(at, radius, side)
		_arc(at.centre, radius, ends.x, ends.y, stroke + under, Color(UiTokens.INK, 0.7 * there))
		_arc(at.centre, radius, ends.x, ends.y, stroke, Color(Palette.HAZARD, there))
	var middle: Vector2 = at.centre + at.seat * radius
	draw_circle(middle, at.disc + (stroke + under) * 0.5, Color(UiTokens.INK, 0.7 * there), true, -1.0, true)
	draw_circle(middle, at.disc, Color(UiTokens.STEEL_FILL, there), true, -1.0, true)
	draw_arc(middle, at.disc, 0.0, TAU, 48, Color(Palette.HAZARD, there), stroke, true)
	FoeShapes.draw_on(self, id, middle, at.picture, there)


func _arc(centre: Vector2, radius: float, a: float, b: float, width: float, color: Color) -> void:
	draw_arc(centre, radius, a, b, 40, color, width, true)
	for end: float in [a, b]:
		draw_circle(centre + Vector2.from_angle(end) * radius, width * 0.5, color, true, -1.0, true)
