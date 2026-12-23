extends RefCounted
# What a hit on the ball costs, in health. Shares are of the standard hull, so a
# tougher pilot and hull parts still buy more hits. The share of an ordinary hit
# rises by stage (`combat/landing_book.gd` STAGES).

const STANDARD_HULL := 100.0
# A big marked hit, on every stage.
const BIG_HIT_SHARE := 0.2
# While armour lasts it takes this much of a hit, so health moves from the first.
const ARMOUR_SHARE := 0.5
# One strike, one hit: no two big hits land on the ball closer than this.
const BIG_HIT_GAP_S := 0.8
# While a Warden or boss is awake health mends at this share of the usual rate,
# and every piece knocked off it gives this much of full health back at once.
const FIGHT_MEND_SHARE := 0.5
const PIECE_MEND_SHARE := 0.15


static func ordinary(share: float) -> float:
	return STANDARD_HULL * share


# How large a blow shows on the screen: a full hit or more at full size, a quarter of one at these shares of the
# width (x) and the time (y), and never smaller.
const SHOWN_LEAST_SHARE := 0.25
const SHOWN_LEAST := Vector2(0.55, 0.6)


# What a blow really cost the ball: health alone where the event says so, else armour and health together. The
# event's `amount` is the blow before armour.
static func blow_cost(blow: Dictionary) -> float:
	return float(blow.get("hull", blow.get("lost", blow.get("amount", 0.0))))


# The share of a full mark's width (x) and time (y) for a blow, against `full`, what a full ordinary hit would cost
# now in the same measure. A marked hit, or one with nothing to compare with, shows in full.
static func shown_size(blow: Dictionary, full: float) -> Vector2:
	if full <= 0.0 or blow.get("marked", false):
		return Vector2.ONE
	return SHOWN_LEAST.lerp(Vector2.ONE, clampf(inverse_lerp(SHOWN_LEAST_SHARE, 1.0, blow_cost(blow) / full), 0.0, 1.0))


# `scale` is for a harder run or a glancing touch.
static func marked(scale := 1.0) -> float:
	return STANDARD_HULL * BIG_HIT_SHARE * scale

# A big hit never takes the ball's speed: above this it pushes no way against
# the motion, only a little sideways and a little up. Below it the ball is thrown
# out of the mark as the attack says. The two meet over a short band.
const KEEP_SPEED := 6.0
const KEEP_BAND := 1.5
const KEEP_SIDE := 0.3
const KEEP_LIFT := 4.0


# What a big hit's push may do to a ball moving at `velocity`.
static func shove(velocity: Vector3, push: Vector3) -> Vector3:
	var motion := Vector3(velocity.x, 0.0, velocity.z)
	var speed := motion.length()
	if speed <= KEEP_SPEED - KEEP_BAND:
		return push
	var heading := motion / speed
	var flat := Vector3(push.x, 0.0, push.z)
	var along := flat.dot(heading)
	var kept := heading * maxf(along, 0.0) + (flat - heading * along).limit_length(KEEP_SIDE * speed)
	kept.y = minf(push.y, KEEP_LIFT)
	return push.lerp(kept, clampf((speed - KEEP_SPEED + KEEP_BAND) / KEEP_BAND, 0.0, 1.0))
