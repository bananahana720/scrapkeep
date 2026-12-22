extends RefCounted
# What a hit on the ball costs, in health. Shares are of the standard hull, so a
# tougher pilot and hull parts still buy more hits. The share of an ordinary hit
# rises by stage (`combat/landing_book.gd` STAGES).

const STANDARD_HULL := 100.0
# A big marked hit, on every stage.
const BIG_HIT_SHARE := 0.2
# While armour lasts it takes this much of a hit, so health moves from the first.
const ARMOUR_SHARE := 0.5


static func ordinary(share: float) -> float:
	return STANDARD_HULL * share


# `scale` is for a harder run or a glancing touch.
static func marked(scale := 1.0) -> float:
	return STANDARD_HULL * BIG_HIT_SHARE * scale
