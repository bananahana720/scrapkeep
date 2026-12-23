extends "res://src/world/hung_prizes.gd"
# A prize over the neck of each bottle kiln. Every shot of steam up the neck breaks one of the rings that hold it, and
# the last one gives it to whoever flew up there. Each prize won makes a draught of the same works pull harder for good.
#
# `row` (great_rows.gd): "bottles" the ids, "rarities" what a prize is drawn from, "draught" the id of the one that gains,
# "stronger" by how much of its own pull with every prize, "hearths" the fires along it, from its foot. With each prize they
# flare up one after another, and burn higher from then on.
# A shot that falls just short of the neck is drawn up to where the prize hangs, or hung, so nobody who came through the fire
# falls back in for a metre. It takes off no more than a fifth of the ball's weight, and never moves it sideways.

const HeatWorks := preload("res://src/world/heat_works.gd")

const OVER_NECK_M := 6.0
# How fast a drawn ball still rises when it is up there.
const ARRIVES := 5.0
const DRAWS_MOST := 5.0
const FLARE_EVERY_S := 0.28
const FLARE_S := 1.2
# How high the fires stay once every prize is won. A firing still goes above it.
const RESTS_AT := 0.7
const TOUCH_M := Tuning.RADIUS + 3.0

# Each prize also has its "bottle", the row of the works.
var works: HeatWorks
var _row := {}
var _pay := Callable()
# Seconds since the last prize.
var _since := INF


# `had` says of an id whether this run was given it before, `pay` gives it.
func hang(ball_ref, heat_works: HeatWorks, row: Dictionary, had: Callable, pay: Callable) -> void:
	ball = ball_ref
	works = heat_works
	_row = row
	_pay = pay
	for r in works.rows:
		if r.kind == "bottle" and r.id in row.bottles:
			prizes.append({"id": r.id, "at": r.frame * Vector3(0.0, r.size.y * 0.5 + OVER_NECK_M, 0.0), "rings": int(r.row.shots), "left": int(r.row.shots),
				"won": had.call(r.id), "bottle": r})
	_strengthen()
	_flare()


func ready_for(_prize: Dictionary) -> bool:
	return works.glow.hot()


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta := 0.0) -> void:
	if is_finite(_since):
		_since += delta
		_flare()
	for p in prizes:
		_draw_up(p)
		if p.won:
			continue
		var bottle: Dictionary = p.bottle
		var left := maxi(0, int(bottle.row.shots) - int(bottle.shots))
		_hold(p, left)
		if left == 0 and (bottle.open or ball.ball_position().distance_to(p.at) < TOUCH_M):
			p.won = true
			_since = 0.0
			_strengthen()
			_flare()
			_pay.call(p.id, p.at)
			won.emit(p)


func _draw_up(p: Dictionary) -> void:
	var rise: float = ball.state.velocity.y
	var short: float = p.at.y - ball.ball_position().y
	if not p.bottle.has("going") or rise <= 0.0 or short <= 0.1:
		return
	var lacks: float = ball.tuning.f("gravity") - (rise * rise - ARRIVES * ARRIVES) / (2.0 * short)
	if lacks > 0.0:
		ball.add_external_accel(Vector3.UP * minf(lacks, DRAWS_MOST))


func _many() -> int:
	return prizes.filter(func(p: Dictionary) -> bool: return p.won).size()


func _strengthen() -> void:
	works.strengthen(_row.draught, 1.0 + _many() * float(_row.stronger))


func _flare() -> void:
	var share := float(_many()) / maxi(1, prizes.size())
	for i in _row.hearths.size():
		var t: float = (_since - i * FLARE_EVERY_S) / FLARE_S
		var before := maxf(0.0, share - 1.0 / prizes.size()) * RESTS_AT
		works.lift(_row.hearths[i], before if t < 0.0 else lerpf(1.0, share * RESTS_AT, clampf(t, 0.0, 1.0)))
