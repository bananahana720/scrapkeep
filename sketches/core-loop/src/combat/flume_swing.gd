extends RefCounted

# The pawl keeps the lift between pulls. Only the last tooth can open the lid.
const TURN := PI / 2.0
const MIN_ACROSS := 8.0
const SLACK := 0.4
const FUSE := 1.2
const BANK := 15.0
const TROUGH := 23.0
const RIM := 37.0
const RAM_RADIUS := 5.0
const HELP := 20.0

enum Beat { NONE, OPEN, EARLY, VENT, RAM, HELPING }

var phase := 1
var lift := 0.0
var taut := false
var hooked := false
var heat := 0.0
var help_left := 0.0
var _wait := 0.0
var _offered := false
var _previous := Vector2.ZERO
var _caught := false
var _banked := false
var _burn := 0.0
var _extra := 0.0


func fuse_seconds() -> float:
	return FUSE - 0.14 * (phase - 1)


func open_seconds() -> float:
	return minf(8.0, 3.0 * (1.0 + _extra / TURN))


func minimum_radius() -> float:
	return [0.0, BANK, TROUGH][phase - 1]


func advance() -> void:
	phase += 1
	lift = 0.0
	_banked = false
	_wait = 0.0
	_offered = false
	_clear_line()


func _clear_line() -> void:
	hooked = false
	taut = false
	_caught = false
	_burn = 0.0
	_extra = 0.0
	heat = 0.0


func ready() -> bool:
	return hooked and lift >= 1.0


func step(dt: float, offset: Vector2, motion: Vector2, attached: bool, gap: float, released: bool) -> Beat:
	help_left = maxf(0.0, help_left - dt)
	var radius := offset.length()
	if not attached:
		if hooked:
			var opened := ready() and released
			var banked_arc := _extra
			_clear_line()
			if opened:
				_extra = banked_arc
				return Beat.OPEN
			lift = minf(lift, 0.8)
			return Beat.EARLY
		if radius >= TROUGH and radius <= RIM and motion.dot(offset) < 0.0:
			_banked = true
		if radius < RAM_RADIUS and _banked:
			_banked = false
			if motion.length() >= 12.0 and motion.dot(offset.normalized()) < -6.0:
				lift = minf(1.0, lift + 0.34)
				return Beat.OPEN if lift >= 1.0 else Beat.RAM
		if not _offered:
			_wait += dt
			if _wait >= HELP:
				_offered = true
				help_left = 2.0
				return Beat.HELPING
		return Beat.NONE

	_offered = true
	_banked = false
	if not hooked:
		_extra = 0.0
		hooked = true
		_previous = offset
	if radius >= minimum_radius() and radius <= RIM:
		_caught = true
	# Once caught, follow the tightening spiral all the way in.
	var across := absf(motion.cross(offset.normalized()))
	taut = _caught and gap <= SLACK and across >= MIN_ACROSS and radius > 3.0
	var paid := 0.0
	if taut:
		paid = minf(absf(_previous.angle_to(offset)), across * dt / radius * 1.5)
		paid = minf(paid, dt * PI)
	if ready():
		_burn += dt
		if _burn + 0.000001 >= fuse_seconds():
			lift = 0.65
			_clear_line()
			return Beat.VENT
		_extra += paid
	elif taut:
		var arc := lift * TURN + paid
		lift = 1.0 if arc >= TURN - 0.00001 else arc / TURN
		_extra = maxf(0.0, arc - TURN)
	_previous = offset
	heat = lift * 0.55 + 0.45 * _burn / fuse_seconds()
	return Beat.NONE
