extends Control

# How the ball is doing, on one round of steel: the arc round the heart is health, the plates
# bolted on outside it are armour, there or gone. With little left the arc turns brick red, the
# heart breaks and beats, steam blows from the seams, and the same arc is laid round the ball. Lit
# red is never used here: that light means a blow is coming.
# The arc also says why it changes: a gift swells where it was filled, mending by itself breathes at
# the arc's end, and what a blow took stays a moment, cut off from the rest.

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const FACE := preload("res://assets/ui/signs/gauge_face.svg")

const FACE_SIZE := Vector2(162.0, 162.0)
const EXTENT := 182.0
const LOW_HEALTH := 0.25
const TOP := -PI * 0.5
const ARC_R := 49.0
const ARC_W := 17.0
# The last of the health is still a mark one can see.
const LEAST := 0.02
const HEART_W := 47.0
const PLATES := 6
const PLATE_IN := 70.0
const PLATE_OUT := 88.0
const PLATE_GAP := 0.07
const LOST_S := 0.5
const LOST_SPEED := 1.6
# A scratch takes less than one can see, so the lost piece is never drawn shorter than this.
const LOST_LEAST := 0.035
const CUT := 0.05
const GIFT_S := 0.4
const SWELL := 13.0
# From a piece knocked off a Warden to here.
const SPARK_S := 0.35
const SPARK_R := 8.0
const SPARK_TAIL := 6
const SPARK_BOW := 0.22
const BREATH_S := 1.1
const BREATH_FADE := 5.0
# Mending comes in a trickle: this long without a drop and it has stopped.
const MEND_REST := 0.25
const KNOB := Vector2(10.0, 14.0)
# Two thumps and a rest.
const BEAT_S := 1.0
const GROW := 0.08
const SPLIT := Vector2(0.10, 0.08)
# Where a seam blows: its angle and its strength.
const JETS := [Vector2(-1.12, 1.0), Vector2(-2.2, 0.85), Vector2(-0.3, 0.65)]
const PUFFS := 4
const PUFF_S := 1.1
const STEAM_FROM := 82.0
const STEAM_REACH := 40.0
const RING_REACH := 1.5
const RING_MIN := 46.0
# Steam and slow mending are drawn anew this often, everything else only when it has changed.
const SLOW_HZ := 30.0

var _whole := _heart()
var _halves := _broken(_whole)

var fraction := -1.0
var cap := 1.0
var armour := -1.0
var _hp := 0.0
var _lost := 0.0
var _lost_wait := 0.0
var _gift_due := false
var _gift_from := 0.0
# Below zero while its spark is still on the way.
var _gift_age := GIFT_S
var _spark_from := Vector2.INF
var _mend_wait := 0.0
var _breath := 0.0
var _clock := 0.0
var _had_armour := false
# How wide the ball looks: only wanted while health is low.
var _ball_px := 0.0
var _changed := false
var _tick := -1

# From the back to the front. The heart's beat scales `_round` as a whole, which draws nothing anew.
var _halo := Layer.new("Halo", _draw_round_ball)
var _round := Node2D.new()
var _steam := Layer.new("Steam", _draw_steam)
var _body := Layer.new("Body", _draw_body)
var _arcs := Layer.new("Arcs", _draw_arcs)
var _middle := Layer.new("Heart", _draw_heart)
var _flying := Layer.new("Spark", _draw_spark)


# One part of the gauge. It is drawn anew only when the state it is drawn from has changed.
class Layer extends Node2D:
	var _paint: Callable
	var _state := []

	func _init(part: String, paint: Callable) -> void:
		name = part
		_paint = paint

	func hold(state: Array) -> void:
		if state != _state:
			_state = state
			queue_redraw()

	func _draw() -> void:
		_paint.call(self)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(EXTENT, EXTENT)
	size = custom_minimum_size
	for layer: Node2D in [_steam, _body, _arcs, _middle]:
		_round.add_child(layer)
	for part: Node2D in [_halo, _round, _flying]:
		part.visible = false
		add_child(part)


func set_health(current: float, available: float, held: float) -> void:
	# Read against the whole hull; the part a held hull cannot reach is blanked off.
	var full := maxf(1.0, available + held)
	var share := clampf(current / full, 0.0, 1.0)
	var top := clampf(available / full, 0.0, 1.0)
	var gift := _gift_due
	_gift_due = false
	if share == fraction and top == cap:
		return
	# A bigger hull moves the arc too, and is neither a gift nor a loss.
	if fraction < 0.0:
		_lost = share
	elif current < _hp:
		_lost = maxf(_lost, fraction)
		_lost_wait = LOST_S
		_gift_age = GIFT_S
	elif current > _hp and gift:
		_gift_from = minf(fraction, _gift_from) if _gift_age < GIFT_S else fraction
		_gift_age = -SPARK_S if _spark_from.is_finite() and not UiTokens.reduced_motion else 0.0
	elif current > _hp:
		_mend_wait = MEND_REST
	if _lost_wait <= 0.0:
		_lost = share
	_hp = current
	fraction = share
	cap = top
	_changed = true


# The next rise is a gift and not the slow mending. `from` is where on the screen it comes from,
# such as the piece just knocked off a Warden; without a place it lights up at once.
func gift(from := Vector2.INF) -> void:
	_gift_due = true
	_spark_from = from


# 1 as a gift arrives, 0 when it has settled or is still on the way.
func gift_glow() -> float:
	return clampf(1.0 - _gift_age / GIFT_S, 0.0, 1.0) if _gift_age >= 0.0 else 0.0


# Where the spark is between the broken piece, 0, and the arc, 1. Below zero there is none.
func spark() -> float:
	return 1.0 + _gift_age / SPARK_S if _gift_age < 0.0 else -1.0


# How far the end of the arc breathes out, 0 to 1. Below zero it does not mend by itself.
func breath() -> float:
	if _breath <= 0.0:
		return -1.0
	return 0.5 if UiTokens.reduced_motion else 0.5 - 0.5 * cos(TAU * _clock / BREATH_S)


# The part of the arc a blow just took, as its lower and upper end. Zero when there is none.
func lost() -> Vector2:
	return Vector2(minf(fraction, _lost - LOST_LEAST), _lost) if _lost > fraction + 0.0001 else Vector2.ZERO


# What the arc shows as full: a gift still on the way is not there yet.
func filled() -> float:
	return minf(fraction, _gift_from) if _gift_age < 0.0 else fraction


# Below zero: this run knows no armour.
func set_armour(share: float) -> void:
	if share == armour:
		return
	armour = share
	_had_armour = _had_armour or share > 0.0
	_changed = true


func clear() -> void:
	fraction = -1.0
	armour = -1.0
	cap = 1.0
	_lost_wait = 0.0
	_gift_due = false
	_gift_age = GIFT_S
	_mend_wait = 0.0
	_breath = 0.0
	_had_armour = false
	for part: Node2D in [_halo, _round, _flying]:
		part.visible = false


func low() -> bool:
	return fraction >= 0.0 and fraction <= LOW_HEALTH


# The plates still bolted on. The last one goes with the last of the armour.
func plates_on() -> int:
	return ceili(clampf(armour, 0.0, 1.0) * PLATES - 0.01)


# The places for plates, bare ones too. Who never had armour in this run sees none of them.
func beds() -> int:
	return PLATES if _had_armour and armour >= 0.0 else 0


func arc_color() -> Color:
	return Palette.BRICK if low() else Palette.LEDGER_CREAM


func follow(cam: Camera3D, ball: Vector3, radius: float) -> void:
	_halo.visible = low() and cam != null and not cam.is_position_behind(ball)
	if not _halo.visible:
		return
	var at := cam.unproject_position(ball)
	_ball_px = at.distance_to(cam.unproject_position(ball + cam.global_basis.x * radius))
	_halo.position = get_global_transform_with_canvas().affine_inverse() * at
	_halo.hold([snappedf(_ball_px, 0.5), snappedf(filled(), 0.002)])


func drawn_marks() -> bool:
	return visible and fraction >= 0.0


func _process(delta: float) -> void:
	if fraction < 0.0:
		return
	_clock += delta
	var tick := int(_clock * SLOW_HZ)
	var due := tick != _tick
	_tick = tick
	var brief := _lost > fraction or _gift_age < GIFT_S
	var slow := _mend_wait > 0.0 or _breath > 0.0
	if brief or slow:
		_lost_wait = maxf(0.0, _lost_wait - delta)
		if _lost_wait <= 0.0:
			_lost = move_toward(_lost, fraction, delta * LOST_SPEED)
		_lost = maxf(_lost, fraction)
		_gift_age = minf(GIFT_S, _gift_age + delta)
		_breath = move_toward(_breath, 1.0 if _mend_wait > 0.0 else 0.0, delta * BREATH_FADE)
		_mend_wait = maxf(0.0, _mend_wait - delta)
	if _changed or brief or slow or low():
		_show(due or brief or not slow)


func _show(arcs: bool) -> void:
	var thump := beat()
	_round.visible = true
	_round.position = size * 0.5
	_round.scale = Vector2.ONE * (1.0 + GROW * thump)
	_steam.visible = low()
	if low():
		_steam.hold([0 if UiTokens.reduced_motion else _tick])
	_body.hold([plates_on(), beds()])
	_middle.hold([low(), thump])
	_flying.visible = spark() >= 0.0
	_flying.hold([spark()])
	_changed = not arcs
	if arcs:
		_arcs.hold([fraction, filled(), cap, lost(), gift_glow(), breath(), _breath])


# 0 at rest, 1 at the height of a thump.
func beat() -> float:
	if not low() or UiTokens.reduced_motion:
		return 0.0
	var at := fmod(_clock, BEAT_S) / BEAT_S
	return maxf(_thump(at, 0.0), 0.7 * _thump(at, 0.26))


static func _thump(at: float, from: float) -> float:
	var t := (at - from) / 0.24
	return sin(PI * t) if t > 0.0 and t < 1.0 else 0.0


# Every puff of steam as (x, y, radius), from the middle of the gauge. Empty while all is well.
func steam() -> PackedVector3Array:
	var out := PackedVector3Array()
	if not low():
		return out
	var run := 0.0 if UiTokens.reduced_motion else _clock / PUFF_S
	for jet: Vector2 in JETS:
		var way := Vector2.from_angle(jet.x)
		for k in PUFFS:
			var t := fposmod(run + (k + 0.6) / PUFFS + jet.y, 1.0)
			var at := way * (STEAM_FROM + STEAM_REACH * t * jet.y) + way.orthogonal() * sin(k * 2.1) * 4.0 * t
			out.append(Vector3(at.x, at.y, lerpf(5.0, 13.0, t) * jet.y * (1.0 - smoothstep(0.7, 1.0, t))))
	return out


func _draw_body(on: CanvasItem) -> void:
	_draw_plates(on)
	on.draw_texture_rect(FACE, Rect2(-FACE_SIZE * 0.5, FACE_SIZE), false)
	on.draw_arc(Vector2.ZERO, ARC_R, 0.0, TAU, 96, Palette.CABLE, ARC_W, true)


func _draw_arcs(on: CanvasItem) -> void:
	if fraction > 0.0:
		_draw_part(on, 0.0, maxf(filled(), LEAST), arc_color(), ARC_W)
	_draw_lost(on)
	_draw_gift(on)
	_draw_breath(on)
	if cap < 1.0:
		_draw_held(on)


func _draw_part(on: CanvasItem, from: float, to: float, color: Color, width: float) -> void:
	on.draw_arc(Vector2.ZERO, ARC_R, TOP + TAU * from, TOP + TAU * minf(to, 1.0), 2 + ceili(94.0 * clampf(to - from, 0.0, 1.0)), color, width, true)


# Cut off from what is left, so that it reads without its colour. While the arc itself is brick red
# the lost piece is pale.
func _draw_lost(on: CanvasItem) -> void:
	var part := lost()
	if part.y <= 0.0:
		return
	_draw_part(on, maxf(0.0, part.x), part.y, Palette.CABLE, ARC_W + 1.0)
	_draw_part(on, maxf(0.0, part.x) + minf(CUT / TAU, (part.y - part.x) * 0.4), part.y, Color(Palette.LEDGER_CREAM, 0.5) if low() else Palette.BRICK, ARC_W)


func _draw_gift(on: CanvasItem) -> void:
	var glow := gift_glow()
	if glow <= 0.0 or fraction <= _gift_from:
		return
	var swell := 0.0 if UiTokens.reduced_motion else SWELL * glow
	_draw_part(on, _gift_from, fraction, UiTokens.INK, ARC_W + swell + 4.0 * glow)
	_draw_part(on, _gift_from, fraction, arc_color().lerp(Palette.LEDGER_CREAM, glow), ARC_W + swell)


func _draw_breath(on: CanvasItem) -> void:
	var out := breath()
	if out < 0.0:
		return
	var at := Vector2.from_angle(TOP + TAU * fraction) * ARC_R
	var r := lerpf(KNOB.x, KNOB.y, out) * _breath
	on.draw_circle(at, r + 2.5, UiTokens.INK, true, -1.0, true)
	on.draw_circle(at, r, Palette.LEDGER_CREAM, true, -1.0, true)


func _draw_spark(on: CanvasItem) -> void:
	var gone := spark()
	if gone < 0.0:
		return
	var from := get_global_transform_with_canvas().affine_inverse() * _spark_from
	var to := size * 0.5 + Vector2.from_angle(TOP + TAU * _gift_from) * ARC_R
	var bend := from.lerp(to, 0.5) + Vector2.UP * from.distance_to(to) * SPARK_BOW
	for pass_i in 2:
		for k in range(SPARK_TAIL, -1, -1):
			var t := pow(maxf(0.0, gone - k * 0.05), 1.5)
			var r := SPARK_R * (1.0 - k / float(SPARK_TAIL + 1))
			var at := from.lerp(bend, t).lerp(bend.lerp(to, t), t)
			on.draw_circle(at, r + (2.5 if pass_i == 0 else 0.0), UiTokens.INK if pass_i == 0 else Palette.LEDGER_CREAM, true, -1.0, true)


func _draw_heart(on: CanvasItem) -> void:
	if not low():
		_fill(on, _whole, Palette.LEDGER_CREAM)
		return
	var lean := SPLIT.x + SPLIT.y * beat()
	var foot := Vector2(0.0, HEART_W * 0.47)
	for i in _halves.size():
		var turn := Transform2D(0.0, foot) * Transform2D(-lean if i == 0 else lean, Vector2.ZERO) * Transform2D(0.0, -foot)
		_fill(on, turn * (_halves[i] as PackedVector2Array), Palette.BRICK, Palette.LEDGER_CREAM, 2.0)


# The same arc, laid round the ball while there is little left: nobody looks at a corner then.
func _draw_round_ball(on: CanvasItem) -> void:
	var r := maxf(_ball_px * RING_REACH, RING_MIN)
	on.draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(UiTokens.INK, 0.6), 11.0, true)
	on.draw_arc(Vector2.ZERO, r, TOP, TOP + TAU * maxf(filled(), LEAST), 32, arc_color(), 7.0, true)


# The part a held hull cannot reach: blanked off, with the pin that stops the arc.
func _draw_held(on: CanvasItem) -> void:
	var from := TOP + TAU * cap
	on.draw_arc(Vector2.ZERO, ARC_R, from, TOP + TAU, 48, UiTokens.INK, ARC_W + 1.0, true)
	var out := Vector2.from_angle(from)
	on.draw_line(out * (ARC_R - ARC_W * 0.5), out * (ARC_R + ARC_W * 0.5), Palette.LEDGER_CREAM, 4.0, true)


# All the dark edges first, so the puffs of one jet read as one cloud on any ground.
func _draw_steam(on: CanvasItem) -> void:
	var puffs := steam()
	for p in puffs:
		if p.z > 1.0:
			on.draw_circle(Vector2(p.x, p.y), p.z + 2.5, UiTokens.INK, true, -1.0, true)
	for p in puffs:
		if p.z > 1.0:
			on.draw_circle(Vector2(p.x, p.y), p.z, Palette.LEDGER_CREAM, true, -1.0, true)


func _draw_plates(on: CanvasItem) -> void:
	var step := TAU / PLATES
	var whole := plates_on()
	for i in beds():
		var a := TOP + step * (i + 0.5)
		var half := step * 0.5 - PLATE_GAP
		var there := i < whole
		_fill(on, _plate(a, half + 0.03, PLATE_IN - 2.0, PLATE_OUT + 2.0), UiTokens.INK if there else Color(UiTokens.STEEL_FILL, 0.5))
		if there:
			_fill(on, _plate(a, half, PLATE_IN, PLATE_OUT), Palette.STEEL)
			_fill(on, _plate(a, half - 0.02, PLATE_OUT - 6.0, PLATE_OUT - 1.0), Palette.STEEL.lightened(0.35))
		else:
			_line(on, _plate(a, half + 0.01, PLATE_IN, PLATE_OUT), UiTokens.STEEL_FILL, 4.0)
			_line(on, _plate(a, half - 0.02, PLATE_IN + 2.5, PLATE_OUT - 2.5), Color(Palette.STEEL, 0.6), 1.2)
		for side: float in [-1.0, 1.0]:
			var bolt := Vector2.from_angle(a + side * (half - 0.12)) * 79.0
			on.draw_circle(bolt, 4.0, UiTokens.STEEL_FILL, true, -1.0, true)
			if there:
				on.draw_circle(bolt, 2.2, Palette.LEDGER_CREAM, true, -1.0, true)


func _fill(on: CanvasItem, shape: PackedVector2Array, fill: Color, edge := Color.TRANSPARENT, w := 0.0) -> void:
	on.draw_colored_polygon(shape, fill)
	_line(on, shape, edge if w > 0.0 else fill, maxf(w, 1.2))


func _line(on: CanvasItem, shape: PackedVector2Array, color: Color, w: float) -> void:
	var ring := shape.duplicate()
	ring.append(shape[0])
	on.draw_polyline(ring, color, w, true)


static func _plate(a: float, half: float, inner: float, outer: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 9:
		out.append(Vector2.from_angle(a - half + half * i / 4.0) * outer)
	for i in 9:
		out.append(Vector2.from_angle(a + half - half * i / 4.0) * inner)
	return out


static func _heart() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 72:
		var t := TAU * i / 72.0
		var p := Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) - 2.5)
		out.append(p * HEART_W / 32.0 + Vector2.DOWN)
	return out


# The heart split by a jagged crack from its notch to its point: the left half, then the right.
static func _broken(heart: PackedVector2Array) -> Array:
	var unit := HEART_W / 32.0
	var crack := PackedVector2Array([Vector2(0, -20), Vector2(0, -8), Vector2(-4, -4), Vector2(3.4, 0.5), Vector2(-3, 5), Vector2(1.5, 9), Vector2(0, 20)])
	var out: Array = []
	for side: float in [-1.0, 1.0]:
		var half := PackedVector2Array([Vector2(40.0 * side, -20.0) * unit])
		for p in crack:
			half.append(p * unit + Vector2.DOWN)
		half.append(Vector2(40.0 * side, 20.0) * unit)
		out.append(Geometry2D.intersect_polygons(heart, half)[0])
	return out
