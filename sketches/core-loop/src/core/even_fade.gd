extends RefCounted

# How a thing thins so that the eye sees even steps. The sky is many times brighter than hemp or iron: a twentieth of it
# that shines through already looks like half. So the light comes through slowly at first.
const CURVE := 3.0


# How much is seen of a thing that has gone this far on its way, from 0 to 1, down to `least`.
static func seen(gone: float, least := 0.0) -> float:
	return lerpf(1.0, least, pow(gone, CURVE))


# How far a thing is on its way to nothing when so much of it is seen.
static func gone(seen_share: float) -> float:
	return pow(clampf(1.0 - seen_share, 0.0, 1.0), 1.0 / CURVE)
