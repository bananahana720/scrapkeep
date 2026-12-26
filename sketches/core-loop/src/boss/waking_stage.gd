extends RefCounted

# Where the Waking plays its last scene. It picks one place on free ground when the last bolt is hit:
# there where the player will see it best while the ball rolls on. Nothing here turns the view or
# touches the ball. Everything is measured from the middle of the hall.

# The deck is level to here, then the bank begins to climb.
const DECK := 32.0
# From its middle to the end of its jaws, and the room it keeps round itself.
const BODY := 8.3
const CLEAR := 2.0
const FREE := DECK - BODY - CLEAR
# Its hammer comes down this far in front of its middle.
const HAMMER := 7.2
const NEAREST := 10.0
const NEAR := 12.0
const FAR := 20.0
const EDGE := 0.92
const UNSEEN := -0.05
const IN_THE_WAY := -3.0
const THIRD := 0.34
const STEP := 0.4
const RINGS := [0.0, 0.5, 0.78, 1.0]
const SPOKES := 20
const FACE_UP := 6.0
const HAMMER_UP := 2.2
# The way of the middle of a ball in the rim: a wide bend, then a tight one, until it falls off the lip.
# They follow from the cut of the rim, one ball further in.
const Rim := preload("res://src/boss/waking_rim.gd")
const WIDE := Rim.BANK_BEND - 1.0
const TIGHT := Rim.BANK_CURL - 1.0
const WIDE_WAY := WIDE * Rim.BANK_TURN
const WHOLE_WAY := WIDE_WAY + TIGHT * (Rim.BANK_LIP - Rim.BANK_TURN)
# Fitted to a ball rolling here with nobody at the controls: how hard the bank pulls it back, how it slows on
# the deck, and what the landing leaves of its way when it falls off the lip.
const PULL := 21.0
const DRAG := 0.06
const LANDS := 0.9
# What the bank takes in a second, and more in its tight bend for each metre a second, once the rim gives nothing back.
const BANK_TAKES := 0.15
const BEND_TAKES := 0.08
const TICK := 0.02


# How a ball left alone rolls on: straight over the deck, slower and slower, up the bank and back, and
# round under the lip if it is fast.
static func roll_on(ball: Vector3, travel: Vector3, seconds: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var at := Vector2(ball.x, ball.z)
	var way := Vector2(travel.x, travel.z)
	var every := roundi(STEP / TICK)
	# In the bank: how far along its cut, how fast there, and the angle and turn round the hall.
	var banked := false
	var along := 0.0
	var climb := 0.0
	var angle := 0.0
	var turn := 0.0
	# The rim gives back on one pass, and again only to a ball that has been well inside.
	var fresh := true
	var free_s := 0.0
	for i in roundi(seconds / TICK) + 1:
		if i % every == 0:
			out.append(at)
		if not banked:
			way *= 1.0 - DRAG * TICK
			at += way * TICK
			var far := at.length()
			fresh = fresh or far < Rim.BANK_IN - Rim.CLEAR
			if far <= Rim.BANK_IN or way.dot(at) < 0.0 and far < Rim.BANK_IN + 0.3:
				continue
			var steep := asin(minf((far - Rim.BANK_IN) / WIDE, sin(Rim.BANK_TURN)))
			banked = true
			free_s = Rim.PASS_S if fresh else 0.0
			fresh = false
			along = steep * WIDE
			climb = way.dot(at) / far / cos(steep)
			angle = at.angle()
			turn = at.cross(way) / far / far
			continue
		var here := _bank(along)
		climb += (here.x * turn * turn * cos(here.y) - PULL * sin(here.y)) * TICK
		free_s -= TICK
		var kept := 1.0
		if free_s <= 0.0:
			kept -= (BANK_TAKES + (BEND_TAKES * absf(climb) if along > WIDE_WAY else 0.0)) * TICK
		climb *= kept
		along += climb * TICK
		var next := _bank(clampf(along, 0.0, WHOLE_WAY))
		turn *= kept * here.x * here.x / next.x / next.x
		angle += turn * TICK
		at = Vector2.from_angle(angle) * next.x
		if along > 0.0 and along < WHOLE_WAY:
			continue
		banked = false
		way = (Vector2.from_angle(angle) * climb * cos(next.y) + Vector2.from_angle(angle + PI * 0.5) * turn * next.x) * (LANDS if along > 0.0 else 1.0)
		at = Vector2.from_angle(angle) * (Rim.BANK_IN - 0.01)
	return out


# How far out the ball is that far along the cut of the rim, and how steep it is there.
static func _bank(along: float) -> Vector2:
	if along <= WIDE_WAY:
		return Vector2(Rim.BANK_IN + WIDE * sin(along / WIDE), along / WIDE)
	var steep := Rim.BANK_TURN + (along - WIDE_WAY) / TIGHT
	return Vector2(Rim.BANK_IN + (WIDE - TIGHT) * sin(Rim.BANK_TURN) + TIGHT * sin(steep), steep)


# Where a point stands in the picture: -1..1 across and up, INF behind the eye.
static func seen_at(eye: Transform3D, half: Vector2, point: Vector3) -> Vector2:
	var local := eye.affine_inverse() * point
	if local.z > -1.0:
		return Vector2.INF
	return Vector2(local.x / half.x, local.y / half.y) / -local.z


static func in_picture(eye: Transform3D, half: Vector2, point: Vector3) -> bool:
	var at := seen_at(eye, half, point)
	return at.is_finite() and absf(at.x) < EDGE and absf(at.y) < EDGE


# Half the width and height of the picture, one metre before the eye.
static func half_of(eye: Camera3D) -> Vector2:
	var up := tan(deg_to_rad(eye.fov) * 0.5)
	var size := eye.get_viewport().get_visible_rect().size
	return Vector2(up * size.x / maxf(size.y, 1.0), up)


# The best free place for a scene that may begin `soonest` seconds from now and lasts a few more.
# `eye` is the view as it is, measured from the middle of the hall like the ball.
static func place(ball: Vector3, travel: Vector3, eye: Transform3D, half: Vector2, soonest: float, latest: float) -> Vector3:
	var path := roll_on(ball, travel, latest)
	var back := eye.origin - ball * Vector3(1, 0, 1)
	back.y = eye.origin.y - maxf(0.0, ball.y - 1.0)
	var best := Vector3.ZERO
	var most := -INF
	for ring: float in RINGS:
		for i in (SPOKES if ring > 0.0 else 1):
			var a := TAU * i / SPOKES
			var at := Vector2(sin(a), cos(a)) * FREE * ring
			var worth := 0.0
			for k in range(ceili(soonest / STEP), path.size()):
				worth += _worth(at, path[k], back, eye.basis, half) * (1.0 - 0.06 * k)
			if worth > most:
				most = worth
				best = Vector3(at.x, 0.0, at.y)
	return best


# How well machine and hammer are seen from one point of the way. Below 0 when either is not:
# the less, the further the player would have to turn.
static func _worth(at: Vector2, ball: Vector2, back: Vector3, turn: Basis, half: Vector2) -> float:
	var gap := ball.distance_to(at)
	# A ball never rolls into it, and the eye behind the ball not through it.
	if gap < NEAREST:
		return IN_THE_WAY
	var eye := Transform3D(turn, Vector3(ball.x, 0.0, ball.y) + back)
	var hammer := at + (ball - at) / gap * HAMMER
	var low := seen_at(eye, half, Vector3(hammer.x, HAMMER_UP, hammer.y))
	var face := seen_at(eye, half, Vector3(at.x, FACE_UP, at.y))
	if not (low.is_finite() and face.is_finite()):
		return UNSEEN * (-turn.z).angle_to(Vector3(at.x, FACE_UP, at.y) - eye.origin)
	var off := maxf(maxf(absf(low.x), absf(low.y)), maxf(absf(face.x), absf(face.y)))
	if off > EDGE:
		return UNSEEN * (-turn.z).angle_to(Vector3(at.x, FACE_UP, at.y) - eye.origin)
	return 1.0 + float(absf(face.x) < THIRD) + 0.5 * float(gap > NEAR and gap < FAR)
