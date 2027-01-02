extends RefCounted
# What a hit on the ball costs, in health. Shares are of the standard hull, so a
# tougher pilot and hull parts still buy more hits. The share of an ordinary hit
# rises by stage (`combat/landing_book.gd` STAGES).

# Harm that no thing in the world dealt: the ball's own heat, and what sits on it.
const ITS_OWN := ["heat_cook_off", "cut_governor"]
const STANDARD_HULL := 100.0
# A big marked hit, on every stage.
const BIG_HIT_SHARE := 0.2
# While armour lasts it takes this much of a hit, so health moves from the first.
const ARMOUR_SHARE := 0.5
# One strike, one hit: no two big hits land on the ball closer than this.
const BIG_HIT_GAP_S := 0.8
# A boss's blow takes about half of a bare ball's health, so two in a row would end a run over one mistake. After one
# has hit, no other blow of that boss lands for this long: time to get away, strike back or reach some scrap.
const BOSS_SPARES_S := 3.0
# While a Warden or boss is awake nothing mends by itself. Every piece knocked off it gives this much of full health
# back at once, and striking back wins part of the last blow back (`run_state.gd` strike_back).
const FIGHT_MEND_SHARE := 0.0
const PIECE_MEND_SHARE := 0.25
# A blow leaves this much of the health it took open for this long. The ball wins it back with a fast ram, a slam or a
# timed shot on the machine that dealt it, or on a heavy one. A new blow closes the old wound for good.
const WOUND_SHARE := 0.7
const WOUND_S := 8.0
# A blow that took less than this share of full health is a scratch, and leaves the open wound as it is.
const WOUND_LEAST := 0.03


static func ordinary(share: float) -> float:
	return STANDARD_HULL * share


# What a blow shows and sounds like, in three steps: nothing, a little, a lot.
enum Hurt { NONE, LITTLE, LOT }
# A lot starts at this share of what an ordinary hit costs at the stage.
const HURT_LOT_FROM := 0.45


# `hull` is the health that went, `ordinary_hit` what an ordinary hit costs now, `last` whether the blow took the
# last health. A blow that took no health is nothing, whatever armour paid.
static func hurt(hull: float, ordinary_hit: float, last: bool) -> Hurt:
	if hull <= 0.0:
		return Hurt.NONE
	return Hurt.LOT if last or hull >= HURT_LOT_FROM * ordinary_hit else Hurt.LITTLE  # gone-name-ok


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


# A force of the world on a ball moving at `velocity`, without the part that
# would slow it along the ground. A ball that hardly moves takes all of it.
static func never_brake(accel: Vector3, velocity: Vector3) -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 0.5:
		return accel
	var along := flat.normalized()
	var against := accel.dot(along)
	if against < 0.0:
		accel -= along * against
	return accel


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
