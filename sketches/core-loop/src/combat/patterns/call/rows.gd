extends RefCounted

# The rows that stand or are about to. One loop of plain sums, no body and no node for a row. What is drawn is what hurts:
# the picture (plates.gdshader) moves each plate by the same numbers that are asked here.

const Danger := preload("res://src/combat/patterns/danger.gd")
const Phrase := preload("res://src/combat/patterns/call/phrase.gd")

const BALL_R := 0.9
const THICK_M := 0.2
# A row that the ball has passed by this much goes down. Nothing comes from behind.
const PAST_M := 3.0
# Less than this ahead is a question of touch and not of sight.
const SOON_S := 0.2
const SINK_S := 0.35
# So long after its moment it goes down. Who braked or hit a wall is not run over by it later.
const LATE_S := 1.2

var bars: Array[Phrase.Bar] = []
var clock := 0.0
var _next_id := 1


func add(bar: Phrase.Bar) -> void:
	bar.id = _next_id
	_next_id += 1
	bar.ends_s = bar.raise_s + Phrase.OWN_LASTS_S if bar.mine else bar.meet_s + LATE_S
	bars.append(bar)


func live(bar: Phrase.Bar) -> bool:
	return clock >= bar.raise_s and clock < bar.ends_s


# Lets go of what is over. Returns it, so that the picture can give its plates back.
func drop_over() -> Array[Phrase.Bar]:
	var over: Array[Phrase.Bar] = []
	var left: Array[Phrase.Bar] = []
	for bar in bars:
		if clock > bar.ends_s + SINK_S:
			over.append(bar)
		else:
			left.append(bar)
	if not over.is_empty():
		bars = left
	return over


# Whether the ball has gone by: behind a row or a gate, or inside a ring. It must not meet the far side of one as well.
func is_past(bar: Phrase.Bar, ball: Vector2) -> bool:
	var ran := Phrase.ROW_MPS * (clock - bar.raise_s)
	if bar.kind == "ring":
		return bar.at.distance_to(ball) < Phrase.RING_FROM_M + ran - PAST_M
	if bar.kind == "gate":
		return (bar.at - ball).dot(bar.way) < -PAST_M - Phrase.GATE_HALF_M * absf(sin(bar.turn * (clock - bar.meet_s)))
	return (bar.at - bar.way * ran - ball).dot(bar.way) < -PAST_M


# The first piece of `bar` that a round thing of `radius` at `at` touches now, or -1. `up` is its foot above the ground.
func touches(bar: Phrase.Bar, at: Vector2, foot: float, radius: float) -> int:
	if bar.kind == "row":
		# Far before or behind the row: no need to look at its plates.
		if absf((at - bar.at - (bar.moves[0] if not bar.moves.is_empty() else Vector2.ZERO) * (clock - bar.raise_s)).dot(bar.way)) > radius + THICK_M:
			return -1
	var t := clock - bar.raise_s
	for i in bar.off.size():
		if bar.gone[i] != 0:
			continue
		var from := at - bar.centre(i, clock)
		var line := bar.tangent(i, clock)
		var beside := maxf(0.0, absf(from.dot(line)) - bar.half_at(i, clock))
		var before := maxf(0.0, absf(from.cross(line)) - THICK_M)
		if beside * beside + before * before < radius * radius and foot < bar.ground[i] + bar.climbs[i] * t + bar.tall[i]:
			return i
	return -1


# Everything that can hurt within `within_s`, for the robot player and the measures: the two ends of each unbroken stretch.
func dangers(within_s: float) -> Array[Danger]:
	var out: Array[Danger] = []
	for bar in bars:
		if bar.mine or bar.raise_s > clock + within_s or clock >= bar.ends_s:
			continue
		var run := -1
		for i in bar.off.size():
			if bar.gone[i] != 0:
				continue
			if run < 0:
				run = i
			var next := i + 1
			# A ring bends and a gate turns, so there each plate is a stretch of its own.
			if bar.kind == "row" and next < bar.off.size() and bar.gone[next] == 0 and bar.off[i].distance_to(bar.off[next]) < bar.half[i] * 2.0 + 0.1:
				continue
			out.append(_turning(bar, i) if bar.turn != 0.0 and within_s > SOON_S and clock < bar.meet_s else _stretch(bar, run, i))
			run = -1
	return out


# Who looks ahead at a gate judges where its plates will stand when the ball is there, and not the line they move on now.
func _turning(bar: Phrase.Bar, i: int) -> Danger:
	var one := _stretch(bar, i, i)
	var line := bar.tangent(i, bar.meet_s) * bar.half_at(i, bar.meet_s)
	var now := bar.centre(i, clock)
	var moves := (bar.centre(i, bar.meet_s) - now) / (bar.meet_s - clock)
	one.a = Vector3(now.x - line.x, one.a.y, now.y - line.y)
	one.b = Vector3(now.x + line.x, one.b.y, now.y + line.y)
	one.velocity = Vector3(moves.x, 0.0, moves.y)
	return one


func _stretch(bar: Phrase.Bar, from: int, to: int) -> Danger:
	var a := bar.centre(from, clock)
	var b := bar.centre(to, clock)
	var line := bar.tangent(from, clock)
	if (b - a).dot(line) < 0.0:
		line = -line
	a -= line * bar.half_at(from, clock)
	b += line * bar.half_at(to, clock)
	var t := maxf(0.0, clock - bar.raise_s)
	var moves := bar.velocity((from + to) >> 1, clock)
	# It waits until its row is called, and whoever reads it reckons from now on. So it is told as far back as it will be late.
	a -= moves * maxf(0.0, bar.raise_s - clock)
	b -= moves * maxf(0.0, bar.raise_s - clock)
	var one := Danger.make(bar.id * 64 + from, Vector3(a.x, bar.ground[from] + bar.climbs[from] * t, a.y), Vector3(b.x, bar.ground[to] + bar.climbs[to] * t, b.y),
		THICK_M, Vector3(moves.x, 0.0, moves.y))
	one.height = bar.tall[from] if from == to else Phrase.PLATE_HIGH_M
	one.live_from = maxf(0.0, bar.raise_s - clock)
	one.live_until = bar.ends_s - clock
	one.owner = instance_from_id(bar.owner_id) as Node3D if is_instance_id_valid(bar.owner_id) else null
	return one
