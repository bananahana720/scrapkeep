extends RefCounted

# The pawl keeps the lift between pulls. Only the last tooth can open the cap, and only once its horn stands in place.
const TURN := PI / 2.0
# In the first round the cap needs three times the way, so the player sees the cap follow the turn.
const FIRST_TURN := PI * 1.5
const MIN_ACROSS := 8.0
const SLACK := 0.4
const FUSE := 1.2
# The blow tells itself this long ahead, and no round burns down faster.
const LAST_STRAND := 0.7
const TROUGH := 23.0
const RIM := 40.0
# The fifth blow opens a cap and tears the horn off. The line opens it in one swing.
const RAM := 0.2
# What rams have lifted slips back when none follows this soon: one ram's worth in this many seconds. The line that bites
# holds it, and so does a quick next ram.
const RAM_HOLDS := 6.0
const RAM_SLIPS := 8.0
const WAITS := 0.99
# From here on the ring looks full, the sign asks for the release, and whoever lets go now has the cap open.
const NEARLY := 0.95
const HELP := 20.0
const REVERSE := 2.8
const CREST := 3.1
# Without a wave the wheel is down again this long after it went up in the last round.
const LONGEST_UP := 5.6
# In the second round the wheel climbs this far, in this time, once the line turns the pump the right way.
const CLIMB := 8.0
const CLIMB_TIME := 1.0

enum Beat { NONE, OPEN, EARLY, VENT, RAM, HELPING }

var phase := 1
var turn := 0.0
var return_left := 0.0
var _wait_for_ride := false
# How long the wheel still waits at the top for a wave.
var _patience := 0.0
var _last_spin := 0.0
var lift := 0.0
var _beaten := 0.0
var _since_ram := 0.0
# Where the pawl stood when this line went on.
var _held_from := 0.0
var taut := false
# The ball pulls on a tight line, but the way round the pump does not turn.
var jammed := false
var hooked := false
var heat := 0.0
# 0 with the wheel down, 1 with the wheel all the way up.
var rise := 0.0
var help_left := 0.0
var _wait := 0.0
var _offered := false
var _previous := Vector2.ZERO
var _caught := false
var _burn := 0.0
var _extra := 0.0


func fuse_seconds() -> float:
	return FUSE - 0.30 * float(phase == 2)


func _slip(dt: float) -> void:
	_since_ram += dt
	if _since_ram > RAM_HOLDS and _beaten > 0.0:
		var back := minf(_beaten, RAM / RAM_SLIPS * dt)
		_beaten -= back
		lift = maxf(0.0, lift - back)


# How far round the pump opens a cap.
func needed() -> float:
	return FIRST_TURN if phase == 1 else TURN


func open_seconds() -> float:
	return minf(8.0, 3.0 * (1.0 + _extra / TURN))


func answer_height() -> float:
	if phase == 1:
		return 0.0
	var duration := REVERSE if phase == 2 else CREST
	return 9.0 * sin(PI * return_left / duration)


func advance() -> void:
	phase += 1
	turn = -_last_spin if phase == 2 else 0.0
	return_left = REVERSE
	if phase == 3:
		_throw_up()
	help_left = 0.0
	lift = 0.0
	_beaten = 0.0
	_wait = 0.0
	_extra = 0.0
	_offered = false
	_clear_line()


func _throw_up() -> void:
	return_left = CREST
	_wait_for_ride = true
	_patience = LONGEST_UP - CREST


func _clear_line() -> void:
	hooked = false
	taut = false
	jammed = false
	_caught = false
	_burn = 0.0
	heat = 0.0


# How far the wheel hangs above its place at rest.
func height() -> float:
	return answer_height() + CLIMB * smoothstep(0.0, 1.0, rise)


# Winding warms the line, the open cap burns it. From 0.85 on one strand is left.
func _heat() -> float:
	var left := fuse_seconds() - _burn
	if not ready() or left > LAST_STRAND:
		return lift * 0.55 + 0.30 * _burn / maxf(0.001, fuse_seconds() - LAST_STRAND)
	return 1.0 - 0.15 * maxf(0.0, left) / LAST_STRAND


func ready() -> bool:
	return hooked and lift >= 1.0


# Whether letting go now opens the cap.
func counts() -> bool:
	return hooked and lift >= NEARLY


# How far the pull on this line has come, whatever the pawl kept from the ones before it.
func pull_share() -> float:
	return clampf((lift - _held_from) / (1.0 - _held_from), 0.0, 1.0) if hooked and _held_from < 1.0 else 0.0


# How far the last strand has torn: 0 until the warning begins, 1 when the line parts and the pump blows.
func parting() -> float:
	return clampf(1.0 - (fuse_seconds() - _burn) / LAST_STRAND, 0.0, 1.0) if ready() else 0.0


# In the first two rounds: nobody has caught the wheel yet, and it has not come down to help either.
func unproven() -> bool:
	return phase < 3 and not _offered


# A wave brings the wheel down at once. Whoever misses it gets the wheel back at LONGEST_UP.
func catch_crest() -> void:
	_wait_for_ride = false


# The wheel is up and comes down without the ball doing anything for it.
func comes_down() -> bool:
	return return_left > 0.0 and not _wait_for_ride


# Whether going round this way winds the pump. `spin` is offset x motion.
func winds(spin: float) -> bool:
	return turn == 0.0 or signf(spin) == turn


# `placed` says the horn stands ahead of the ball, `rammed` that the ball has just run into a closed cap.
func step(dt: float, offset: Vector2, motion: Vector2, attached: bool, gap: float, released: bool, placed := true,
		rammed := false) -> Beat:
	if _wait_for_ride and return_left <= CREST * 0.5:
		_patience -= dt
		_wait_for_ride = _patience > 0.0
	return_left = maxf(CREST * 0.5 if _wait_for_ride else 0.0, return_left - dt)
	help_left = maxf(0.0, help_left - dt)
	var climbs := phase == 2 and attached and not jammed and (taut or rise > 0.0)
	rise = move_toward(rise, 1.0 if climbs else 0.0, dt / CLIMB_TIME)
	var radius := offset.length()
	if not attached:
		if hooked:
			var opened := released and counts()
			_clear_line()
			if opened:
				lift = 1.0
				return Beat.OPEN
			lift = minf(lift, 0.8)
			return Beat.EARLY
		if rammed:
			lift = minf(1.0, lift + RAM)
			_beaten += RAM
			_since_ram = 0.0
			if lift < 1.0:
				return Beat.RAM
			_beaten = 0.0
			return Beat.OPEN
		_slip(dt)
		if not _offered:
			_wait += dt
			if _wait >= HELP:
				_offered = true
				help_left = 2.0
				return Beat.HELPING
		return Beat.NONE

	_offered = true
	if not hooked:
		_extra = 0.0
		_beaten = 0.0
		_held_from = lift
		hooked = true
		_previous = offset
	if radius <= RIM:
		_caught = true
	# Once caught, follow the tightening spiral all the way in.
	var spin := offset.normalized().cross(motion)
	var across := absf(spin)
	var pulls := _caught and gap <= SLACK and across >= MIN_ACROSS and radius > 3.0 and return_left <= 0.0
	taut = pulls and winds(spin)
	jammed = pulls and not taut
	var paid := 0.0
	if taut:
		_last_spin = signf(spin)
		paid = minf(absf(_previous.angle_to(offset)), across * dt / radius * 1.5)
		paid = minf(paid, dt * PI)
	if ready():
		_burn += dt
		if _burn + 0.000001 >= fuse_seconds():
			lift = 0.65
			if phase == 3:
				# The blow takes the handle back up. Keep the pawl
				# where it caught for the next try.
				_throw_up()
			_clear_line()
			return Beat.VENT
		_extra += paid
	elif taut:
		var arc := lift * needed() + paid
		lift = 1.0 if arc >= needed() - 0.00001 else arc / needed()
		if not placed:
			lift = minf(lift, WAITS)
		_extra = maxf(0.0, arc - needed())
	_previous = offset
	heat = _heat()
	return Beat.NONE
