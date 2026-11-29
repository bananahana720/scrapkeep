extends RefCounted

const SWAP_PARK := 400.0
const CRATER_FLOOR := 3.0
const CRATER_RIM := 16.0
const CRATER_OUT := 22.0
const CRATER_HEIGHT := 5.5
const RUBBLE_RADIUS := 7.0
const RUBBLE_HEIGHT := 11.0


static func parked(home: Vector3, park: bool) -> Vector3:
	return home + Vector3.DOWN * SWAP_PARK if park else home


static func rubble_profile(r: float) -> float:
	return RUBBLE_HEIGHT * (1.0 - pow(clampf(r / RUBBLE_RADIUS, 0.0, 1.0), 2.0))


static func crater_profile(r: float) -> float:
	if r <= CRATER_FLOOR:
		return 0.0
	if r <= CRATER_RIM:
		return CRATER_HEIGHT * pow((r - CRATER_FLOOR) / (CRATER_RIM - CRATER_FLOOR), 2.0)
	return CRATER_HEIGHT * (1.0 - smoothstep(CRATER_RIM, CRATER_OUT, r))
