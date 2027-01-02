extends RefCounted

# When the crowd comes and when it leaves the player alone: it builds, a horde is called and announced, the fight plays
# out, then nobody new comes for a while. How badly the ball was hurt decides when the rest begins and how long it is.
# Nothing here asks how well the player does, so doing well brings no bigger horde and takes none away.
enum Phase { BUILD, SIGN, HORDE, FADE, REST }

const BUILD_S := Vector2(16.0, 28.0)
# The first horde of a park comes sooner, or a ball that rolls straight for the Warden would never meet one.
const FIRST_S := Vector2(9.0, 13.0)
# In a park whose shots call the horde the clock waits this many times as long, so that the call is the player's: longer
# before the first one, whose wait is short.
const SHOTS_FIRST := 2.5
const SHOTS_WAIT := 1.5
const SIGN_S := 3.0
const HORDE_MOST_S := 14.0
# A ball that has left the horde behind for this long gets its rest at once, not after an empty fight.
const LEFT_BEHIND_S := 4.0
# The rest begins once the horde is beaten or left behind. One machine that hides must not hold up the next horde for ever.
const FADE_MOST_S := 30.0
const REST_S := Vector2(12.0, 20.0)
const REST_MOST_M := 320.0
# Groups of full machines. The many of a horde are its light ones (horde_crowd.gd), these are the danger among them.
const HORDE_GROUPS := Vector2i(3, 4)
# One that the player called is never the smallest.
const ASKED_GROUPS := 3
const PEAK := 0.7
const CALM := 0.3
const DECAY_PER_S := 0.06
const HURT_WEIGHT := 2.0
# Asked to wait with a horde the park has no room for, it asks again after this long.
const WAIT_S := 3.0

var phase := Phase.BUILD
var heat := 0.0
var owed := 0
var called := 0
var hordes := 0
# The horde that comes next, or is on, was called and not brought by the clock.
var asked := false
# The ball was hurt so badly in this horde that nobody new comes and its leaders stop throwing.
var spent := false
# The next horde was called and found no room. Until it comes the clock sends nobody else.
var _waits := false
var _left := 0.0
var _shots_call := false
# So long the fight has been over: nobody of a pack near or on the way, as the director counts it, and no blow to the ball.
# A rest counts from there.
var clear_s := 0.0
# So many times as long the clock waits for the shots now.
var _stretch := 1.0
# Lies a shot of the park near enough to go for it? The park table says so every step.
var shot_in_reach := true
var _alone := 0.0
var _quiet := false
var _shut := false
var _rolled := 0.0
var _rest_s := 0.0
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_rng.seed = seed_value
	_enter(Phase.BUILD)


## Could a horde be called now? A rest can be cut short too, by a ball that is not badly hurt: nobody has to wait it out.
func is_open() -> bool:
	return not asked and not _shut and (phase == Phase.BUILD and heat < PEAK or phase == Phase.REST and heat <= CALM)


## The park plays as a table: told once, as its shots stand.
func shots_call() -> void:
	if not _shots_call and phase == Phase.BUILD:
		_stretch = _shots_wait()
		_left *= _stretch
	_shots_call = true


func _shots_wait() -> float:
	return SHOTS_WAIT if hordes > 0 else SHOTS_FIRST


## Brings the next horde forward: its sign goes up with the next step. False while it can not come.
func bring_forward() -> bool:
	if not is_open():
		return false
	if phase == Phase.REST:
		_enter(Phase.BUILD)
	asked = true
	_left = 0.0
	return true


# `share` is the part of full health a blow took.
func hurt(share: float) -> void:
	clear_s = 0.0
	heat = minf(1.0, heat + maxf(0.0, share) * HURT_WEIGHT)


# `held`: a Warden or a beacon has its own rule for the crowd, so the rhythm stands still. Only a sign that is up runs
# out: its machines are on their way. `engaged`: a machine near the ball strikes. `near`: one of the crowd is close or on
# its way, whether it strikes or still drives up.
func advance(delta: float, engaged: bool, rolled_m: float, held := false, near := false) -> void:
	var quiet := _quiet
	_quiet = false
	_shut = held or quiet
	if not engaged:
		heat = maxf(0.0, heat - DECAY_PER_S * delta)
	if held and phase != Phase.SIGN:
		return
	spent = spent or (phase in [Phase.HORDE, Phase.FADE] and heat >= PEAK)
	_left -= delta
	_alone = 0.0 if engaged or near else _alone + delta
	match phase:
		Phase.BUILD:
			# No shot can be reached to call it with: then the clock waits no longer than in a park without any.
			if not shot_in_reach and not asked:
				_left -= delta * (_stretch - 1.0)
			# One that was called comes, however hard the ball was hit since.
			if heat >= PEAK and not asked:
				_enter(Phase.FADE)
			elif _left <= 0.0 and not quiet:
				_enter(Phase.SIGN)
		Phase.SIGN:
			if _left <= 0.0:
				_enter(Phase.HORDE)
		Phase.HORDE:
			if _left <= 0.0 or heat >= PEAK or _alone >= LEFT_BEHIND_S:
				_enter(Phase.FADE)
		Phase.FADE:
			if _left <= 0.0 or ((heat <= CALM or quiet) and not engaged and not near):
				_enter(Phase.REST)
		Phase.REST:
			_rolled += rolled_m
			_rest_s += delta
			if _left <= 0.0 or _rolled >= REST_MOST_M:
				_enter(Phase.BUILD)


## The ball is in one of the park's quiet places: a fight that is over rests there. The clock of the next horde runs on,
## or a park with many quiet places would never see one, but no horde is called before the ball has left. Told every step.
func rest_here() -> void:
	_quiet = true


## How many of the clock's groups come now: all of them while it builds, none later. What a horde and the rest hold back
## is put aside for the next horde, up to the shortest rest, so a longer rest does not end in a bigger one. So is what
## falls due while the ball is in a `quiet` place.
func let_through(groups: int, quiet := false) -> int:
	if phase == Phase.BUILD and not quiet and not _waits:
		return groups
	if phase != Phase.FADE and _rest_s < REST_S.x:
		_put_aside(groups)
	return 0


func _put_aside(groups: int) -> void:
	owed = mini(HORDE_GROUPS.y, owed + groups)


## How much of the sign's time is over, from 0 to 1, and 0 without a sign.
func sign_share() -> float:
	return clampf(1.0 - _left / SIGN_S, 0.0, 1.0) if phase == Phase.SIGN else 0.0


## How many groups the horde is called with, asked once as its sign goes up.
func take_call() -> int:
	var groups := called
	called = 0
	return groups


## Of a called horde this many groups found no room. They wait for the next one; without a single group there is no sign,
## and the horde is called again a little later.
func left_over(groups: int, none_stood: bool) -> void:
	_put_aside(groups)
	if none_stood:
		hordes -= 1
		phase = Phase.BUILD
		_left = WAIT_S
		_stretch = 1.0
		_waits = true


## A horde is due and the park is too full for its first group.
func waits_for_room() -> bool:
	return _waits and phase == Phase.BUILD


func _enter(next: Phase) -> void:
	phase = next
	match next:
		Phase.BUILD:
			var wait := BUILD_S if hordes > 0 else FIRST_S
			_stretch = _shots_wait() if _shots_call else 1.0
			_left = _rng.randf_range(wait.x, wait.y) * _stretch
			_rest_s = 0.0
			asked = false
			_waits = false
		Phase.SIGN:
			_left = SIGN_S
			spent = false
			called = maxi(ASKED_GROUPS if asked else HORDE_GROUPS.x, owed)
			owed = 0
			hordes += 1
		Phase.HORDE:
			_left = HORDE_MOST_S
			_alone = 0.0
		Phase.FADE:
			_left = FADE_MOST_S
		Phase.REST:
			asked = false
			_left = lerpf(REST_S.x, REST_S.y, clampf(heat / CALM, 0.0, 1.0)) if heat < CALM else REST_S.y
			_left -= clear_s
			_rolled = 0.0
			_rest_s = 0.0
