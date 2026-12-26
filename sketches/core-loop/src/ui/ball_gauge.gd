extends Control

# How the ball is doing, as numbers over time: what is left, what a blow just took, what a gift just
# gave, and the plates still bolted on. The dash draws them. The one thing drawn here is the spark
# that flies from a broken piece to the dash's gauge.

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const EXTENT := 182.0
const LOW_HEALTH := 0.25
const PLATES := 6
const LOST_S := 0.5
const LOST_SPEED := 1.6
# A scratch takes less than one can see, so the lost piece is never drawn shorter than this.
const LOST_LEAST := 0.035
const GIFT_S := 0.4
# From a piece knocked off a Warden to here.
const SPARK_S := 0.35
const SPARK_R := 8.0
const SPARK_TAIL := 6
const SPARK_BOW := 0.22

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
# Where on the screen the spark is going: the middle of the gauge that is drawn.
var goal := Vector2.ZERO
var _had_armour := false
var _flying := Node2D.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(EXTENT, EXTENT)
	size = custom_minimum_size
	_flying.name = "Spark"
	_flying.visible = false
	_flying.draw.connect(_draw_spark)
	add_child(_flying)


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
	if _lost_wait <= 0.0:
		_lost = share
	_hp = current
	fraction = share
	cap = top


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


# The share for a park whose Warden has a weight that breaks two pieces: every plate is on only from that weight on, so
# a bare place says how much is missing.
static func toward(weight: float, bar: float) -> float:
	var plates := floorf(clampf(weight / bar, 0.0, 1.0) * PLATES + 0.001)
	return maxf(plates / PLATES, 0.01)


func clear() -> void:
	fraction = -1.0
	armour = -1.0
	cap = 1.0
	_lost_wait = 0.0
	_gift_due = false
	_gift_age = GIFT_S
	_had_armour = false
	_flying.visible = false


func low() -> bool:
	return fraction >= 0.0 and fraction <= LOW_HEALTH


# The plates still bolted on. The last one goes with the last of the armour.
func plates_on() -> int:
	return ceili(clampf(armour, 0.0, 1.0) * PLATES - 0.01)


# The places for plates, bare ones too. Who never had armour in this run sees none of them.
func beds() -> int:
	return PLATES if _had_armour and armour >= 0.0 else 0


func drawn_marks() -> bool:
	return visible and fraction >= 0.0


func _process(delta: float) -> void:
	if fraction < 0.0 or _lost <= fraction and _gift_age >= GIFT_S:
		return
	_lost_wait = maxf(0.0, _lost_wait - delta)
	if _lost_wait <= 0.0:
		_lost = move_toward(_lost, fraction, delta * LOST_SPEED)
	_lost = maxf(_lost, fraction)
	_gift_age = minf(GIFT_S, _gift_age + delta)
	_flying.visible = spark() >= 0.0
	if _flying.visible:
		_flying.queue_redraw()


func _draw_spark() -> void:
	var gone := spark()
	if gone < 0.0:
		return
	var here := get_global_transform_with_canvas().affine_inverse()
	var from := here * _spark_from
	var to := here * goal
	var bend := from.lerp(to, 0.5) + Vector2.UP * from.distance_to(to) * SPARK_BOW
	for pass_i in 2:
		for k in range(SPARK_TAIL, -1, -1):
			var t := pow(maxf(0.0, gone - k * 0.05), 1.5)
			var r := SPARK_R * (1.0 - k / float(SPARK_TAIL + 1))
			var at := from.lerp(bend, t).lerp(bend.lerp(to, t), t)
			_flying.draw_circle(at, r + (2.5 if pass_i == 0 else 0.0), UiTokens.INK if pass_i == 0 else Palette.LEDGER_CREAM, true, -1.0, true)
