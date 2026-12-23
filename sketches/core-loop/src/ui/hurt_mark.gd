extends Control

# What just took health or armour, and from where: a red arc round the ball on the side of whoever
# dealt it, with their shape in the middle. A blow from all sides closes the ring. A little one is shorter, thinner
# and sooner gone than a lot (DamageRule.hurt). One at a time, the heaviest stays. What hits from ahead in plain sight
# needs no mark, and neither does a blow that took no health.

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


# {centre, radius, way, half, disc, picture} on the screen, empty while nothing stands.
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
	var radius := maxf(ball_px * RING + RING_PAD, RING_MIN)
	# At the foot of the picture the arc comes nearer rather than leave it.
	var room := Rect2(Vector2.ZERO, size).grow(-disc - EDGE)
	if room.has_point(centre):
		if way.y > 0.0:
			radius = minf(radius, (room.end.y - centre.y) / way.y)
		if absf(way.x) > 0.0:
			radius = minf(radius, ((room.end.x - centre.x) if way.x > 0.0 else (centre.x - room.position.x)) / absf(way.x))
	return {"centre": centre, "radius": radius, "way": way, "half": PI if not from.is_finite() else (HALF.y if heavy else HALF.x) * (LITTLE_LENGTH if _little else 1.0), "disc": disc,
		"picture": picture, "stroke": stroke}


func rect() -> Rect2:
	var at := shape()
	if at.is_empty():
		return Rect2()
	var middle: Vector2 = at.centre + at.way * at.radius
	return Rect2(middle - Vector2.ONE * at.disc, Vector2.ONE * at.disc * 2.0)


func _draw() -> void:
	var at := shape()
	if at.is_empty():
		return
	var there := smoothstep(0.0, IN_S, _age) * (1.0 - smoothstep(seconds() - OUT_S, seconds(), _age))
	var grow := 1.0 if UiTokens.reduced_motion else lerpf(FROM_SCALE, 1.0, smoothstep(0.0, IN_S, _age))
	var radius: float = at.radius * grow
	var turn: float = at.way.angle()
	var stroke: float = at.stroke
	var under := UNDER * stroke / STROKE
	var skip: float = (at.disc + stroke * 0.5 + GAP) / radius
	for side: float in [-1.0, 1.0]:
		var near := turn + side * skip
		var far := turn + side * maxf(at.half, skip + 0.12)
		_arc(at.centre, radius, near, far, stroke + under, Color(UiTokens.INK, 0.7 * there))
		_arc(at.centre, radius, near, far, stroke, Color(Palette.HAZARD, there))
	var middle: Vector2 = at.centre + at.way * radius
	draw_circle(middle, at.disc + (stroke + under) * 0.5, Color(UiTokens.INK, 0.7 * there), true, -1.0, true)
	draw_circle(middle, at.disc, Color(UiTokens.STEEL_FILL, there), true, -1.0, true)
	draw_arc(middle, at.disc, 0.0, TAU, 48, Color(Palette.HAZARD, there), stroke, true)
	FoeShapes.draw_on(self, id, middle, at.picture, there)


func _arc(centre: Vector2, radius: float, a: float, b: float, width: float, color: Color) -> void:
	draw_arc(centre, radius, a, b, 40, color, width, true)
	for end: float in [a, b]:
		draw_circle(centre + Vector2.from_angle(end) * radius, width * 0.5, color, true, -1.0, true)
