extends RefCounted

const ALPHA_SHARE := 0.35
const INFO_SHARE := 0.55
const SPIKE_SHARE := 0.3
const WHITE_SHARE := 0.3
const MIN_PERIOD := 1.0 / 3.0
const REST_EMISSION_MAX := 1.0

# The middle step: flashes are dimmed half as far, and nothing strobes.
const SOFT := 0.5

static var on := false
static var soft := false


static func reset_for_tests() -> void:
	on = false
	soft = false


static func _share(least: float) -> float:
	return lerpf(least, 1.0, SOFT) if soft else least


static func alpha(value: float) -> float:
	return value * _share(ALPHA_SHARE) if on else value


static func info(value: float) -> float:
	return value * _share(INFO_SHARE) if on else value


static func spike(rest: float, peak: float) -> float:
	return lerpf(rest, peak, _share(SPIKE_SHARE)) if on else peak


static func emit(energy: float, rest := REST_EMISSION_MAX) -> float:
	return spike(minf(energy, rest), energy)


static func set_emission(mat: BaseMaterial3D, rest: float, peak: float) -> float:
	var applied := spike(rest, peak)
	if mat != null and not is_equal_approx(mat.emission_energy_multiplier, applied):
		mat.emission_energy_multiplier = applied
	return applied


static func whiten(amount: float) -> float:
	return amount * _share(WHITE_SHARE) if on else amount


static func blink(lit: bool) -> bool:
	return true if on else lit


static func period(seconds: float) -> float:
	return maxf(seconds, MIN_PERIOD) if on else seconds


static func rate(hz: float) -> float:
	return minf(hz, 1.0 / MIN_PERIOD) if on else hz
