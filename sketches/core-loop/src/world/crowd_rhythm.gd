extends RefCounted

# When the crowd comes and when it leaves the player alone: it builds, a horde is called and announced, the fight plays
# out, then nobody new comes for a while. How hard the last seconds were decides when the rest begins and how long it
# is. A player who does well never gets more for it: the horde is what the clock had put aside, no more.
enum Phase { BUILD, SIGN, HORDE, FADE, REST }

const BUILD_S := Vector2(16.0, 28.0)
const SIGN_S := 3.0
const HORDE_MOST_S := 14.0
const FADE_MOST_S := 12.0
const REST_S := Vector2(12.0, 20.0)
const REST_MOST_M := 320.0
const HORDE_GROUPS := Vector2i(4, 10)
const PEAK := 0.7
const CALM := 0.3
const DECAY_PER_S := 0.06
const HURT_WEIGHT := 2.0
const KILL_WEIGHT := 0.07
const KILL_REACH_M := 40.0

var phase := Phase.BUILD
var heat := 0.0
var owed := 0
var called := 0
var hordes := 0
var _left := 0.0
var _turn := false
var _rolled := 0.0
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_rng.seed = seed_value
	_enter(Phase.BUILD)


# `share` is the part of full health a blow took.
func hurt(share: float) -> void:
	heat = minf(1.0, heat + maxf(0.0, share) * HURT_WEIGHT)


func broke_one(away_m: float) -> void:
	heat = minf(1.0, heat + KILL_WEIGHT * clampf(1.0 - away_m / KILL_REACH_M, 0.0, 1.0))


# `held`: a Warden or a beacon has its own rule for the crowd, so the rhythm stands still.
func advance(delta: float, engaged: bool, rolled_m: float, held := false) -> void:
	if not engaged:
		heat = maxf(0.0, heat - DECAY_PER_S * delta)
	if held:
		return
	_left -= delta
	match phase:
		Phase.BUILD:
			if _left <= 0.0 or heat >= PEAK:
				_enter(Phase.FADE if heat >= PEAK else Phase.SIGN)
		Phase.SIGN:
			if _left <= 0.0:
				_enter(Phase.HORDE)
		Phase.HORDE:
			if _left <= 0.0 or heat >= PEAK:
				_enter(Phase.FADE)
		Phase.FADE:
			if _left <= 0.0 or (heat <= CALM and not engaged):
				_enter(Phase.REST)
		Phase.REST:
			_rolled += rolled_m
			if _left <= 0.0 or _rolled >= REST_MOST_M:
				_enter(Phase.BUILD)


## The ball is in one of the park's quiet places: the rest is there. A horde that has been announced still comes.
func rest_here() -> void:
	if phase == Phase.BUILD or phase == Phase.FADE:
		_enter(Phase.REST)


## How many of the clock's groups come now. The rest is put aside for the horde: every second one while it builds, all of
## them later.
func let_through(groups: int) -> int:
	if phase != Phase.BUILD:
		put_aside(groups)
		return 0
	var come := 0
	for _i in groups:
		_turn = not _turn
		come += int(_turn)
	put_aside(groups - come)
	return come


func put_aside(groups: int) -> void:
	owed = mini(HORDE_GROUPS.y, owed + groups)


## How many groups the horde is called with, asked once as its sign goes up.
func take_call() -> int:
	var groups := called
	called = 0
	return groups


func _enter(next: Phase) -> void:
	phase = next
	match next:
		Phase.BUILD:
			_left = _rng.randf_range(BUILD_S.x, BUILD_S.y)
		Phase.SIGN:
			_left = SIGN_S
			called = maxi(HORDE_GROUPS.x, owed)
			owed = 0
			hordes += 1
		Phase.HORDE:
			_left = HORDE_MOST_S
		Phase.FADE:
			_left = FADE_MOST_S
		Phase.REST:
			_left = lerpf(REST_S.x, REST_S.y, clampf(heat / CALM, 0.0, 1.0)) if heat < CALM else REST_S.y
			_rolled = 0.0
