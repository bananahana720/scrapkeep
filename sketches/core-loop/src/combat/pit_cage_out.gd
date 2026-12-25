extends RefCounted

# The Pit's cage while it hangs outside as the first thing to strike: what a ram on it is worth, how it swings out of the
# ball's way, and when it is reeled in to its Warden. Pure arithmetic: no nodes, so it answers the same at any tick rate.

enum Stage { OUT, SPRUNG, HAULED, HOME }

# Any touch from STIRS on swings it and rings it. One ram at HARD springs its lid, the speed that is a ram everywhere in this
# fight, or two softer ones from WEAK on.
const STIRS := 1.0
const WEAK := 3.0
const HARD := 8.0
const NEEDS := 2
# One contact is one ram, however many steps it lasts, and so is a slow roll through its place while it swings back. The next
# one counts once the ball has been out of there. A ram at HARD never has to wait for that, but for so long after the last.
const AGAIN := 0.6
# A ball that heads for it wakes the fight from this far off. Nearer than the second distance any ball does.
const MEANT := 60.0
const NEAR := 20.0
const GOES := 5.0
const STRAIGHT := 0.9
# It always swings off faster than the ball comes, so the ball rolls on under it and is never held.
const AHEAD := 1.1
const LEAST_KICK := 17.0
const NUDGE := 5.0
const PULL := 26.0
const DAMP := 0.3
const MOST := 0.95
# It swings off this far to one side of the ball's way, in radians, the side it hangs on already. Straight ahead it would rise
# between the lens and its Warden for as long as he answers.
const SIDEWAYS := 0.7
# The rope catches it on its way back: past its place at rest, towards where the ball came from, only this share of its swing
# is left. A ball that waits there never has it swing onto it.
const BACK := 0.03
# The jerk that reels it in comes while it still swings on ahead of the ball, and it is quick at first: it has to be in the
# picture before a ball that rolls on.
const PAUSE := 0.4
const HAUL_SECONDS := 3.0
# A slam on a ramp does not wait for it: then all that is left of its way takes this long.
const SNAP_SECONDS := 0.25
# He hangs on the same rope: any ram jerks him up, holds him there and sets him swinging, the more of it to one side, for
# straight away from the ball nobody there would see it. It has rung out after two seconds. His lamp is knocked off the ball
# and whips back to it. Then it looks at the ramp: what comes next is there.
const LIFT := 3.0
const LIFTED := 0.15
const LET_DOWN := Vector2(1.2, 2.2)
const GLANCE := 0.6
const SEES_RAMP := 1.1
const SWAY := 5.0
const SWAY_TURNS := 5.0
const SWAY_WAY := Vector2(0.45, 0.9)
const RINGS := 2.0
const RUNG_OUT := 4.0
const JOLT := 1.6
const JOLT_TURNS := 9.0
const JOLT_DAMP := 4.0

const NONE := ""
const DULL := "dull"
const RUNG := "rung"

var stage := Stage.OUT
var hits := 0
# How far the rope leans, in radians along x and z.
var lean := Vector2.ZERO
var since_ram := INF

var _long: float
# The way it was last sent, and the free swing that `lean` is made of.
var sent := Vector2.RIGHT
var _free := Vector2.ZERO
var _went := false
var _rate := Vector2.ZERO
var _left := 0.0
var _share := 0.0
var _snaps := false
var _fresh := true
var _blow := Vector2.RIGHT


# `long`: metres from the wheel it hangs on down to its floor.
func _init(long: float) -> void:
	_long = long


static func worth(speed: float) -> int:
	return 0 if speed < WEAK else (NEEDS if speed >= HARD else 1)


# Whether a ball going like this makes for a cage `way` off.
static func heads_for(way: Vector3, velocity: Vector3) -> bool:
	var to := way.slide(Vector3.UP)
	var run := velocity.slide(Vector3.UP)
	return to.length() <= NEAR or (to.length() <= MEANT and run.length() >= GOES and run.normalized().dot(to.normalized()) >= STRAIGHT)


# Asked in every step. `inside`: the ball is where the cage hangs now. `clear`: it is neither there nor where the cage hangs at rest. `slam`: it is in a slam, which is worth a
# hard ram at any speed. `hand`: 1.0 or -1.0, the side of the ball's way it hangs on. Says what the ram that began in this step was.
func meet(inside: bool, clear: bool, velocity: Vector3, slam := false, hand := 1.0) -> String:
	_fresh = _fresh or clear
	if not inside or stage != Stage.OUT:
		return NONE
	var speed := maxf(velocity.length(), HARD if slam else 0.0)
	if speed < STIRS or not (_fresh or (speed >= HARD and since_ram >= AGAIN)):
		return NONE
	_fresh = false
	since_ram = 0.0
	_kick(velocity, maxf(speed * AHEAD, LEAST_KICK), SIDEWAYS * hand)
	hits += worth(speed)
	if hits < NEEDS:
		return DULL
	stage = Stage.SPRUNG
	_left = PAUSE
	return RUNG


# It stirs by itself, to be seen. `off`: away from the ball.
func nudge(off: Vector3) -> void:
	if stage == Stage.OUT and lean.length() < 0.05:
		_kick(off, NUDGE)


func step(delta: float) -> void:
	since_ram += delta
	_swing(delta)
	if stage == Stage.SPRUNG:
		_left -= delta
		if _left <= 0.0:
			stage = Stage.HAULED
	elif stage == Stage.HAULED:
		_share = minf(1.0, _share + delta / (SNAP_SECONDS if _snaps else HAUL_SECONDS))
		if _share >= 1.0:
			stage = Stage.HOME


# How much of its way in it has come, 0 to 1, fast at first and slow at its end.
func way_in() -> float:
	return 1.0 - pow(1.0 - _share, 3.0)


# He is about to drop: whatever is left of its way in goes at once.
func snap_home() -> void:
	if on_its_way():
		stage = Stage.HAULED
		_snaps = true


# From the ram that springs it until it hangs at its Warden.
func on_its_way() -> bool:
	return stage == Stage.SPRUNG or stage == Stage.HAULED


# How far the last ram has jerked its Warden up now.
func lift() -> float:
	return LIFT * smoothstep(0.0, LIFTED, since_ram) * (1.0 - smoothstep(LET_DOWN.x, LET_DOWN.y, since_ram))


# Whether his lamp looks at the ramp now, after its glance at the ball.
func sees_ramp() -> bool:
	return since_ram >= GLANCE and since_ram < GLANCE + SEES_RAMP


# How far he swings off his place now, in metres along x and z.
func sway() -> Vector2:
	return (_blow * SWAY_WAY.x + _blow.orthogonal() * SWAY_WAY.y) * SWAY * _ringing(SWAY_TURNS, RINGS)


# How far his lamp is knocked aside now, in radians.
func jolt() -> float:
	return JOLT * _ringing(JOLT_TURNS, JOLT_DAMP)


func _ringing(turns: float, damp: float) -> float:
	return exp(-damp * since_ram) * sin(turns * since_ram) if since_ram < RUNG_OUT else 0.0


func _kick(velocity: Vector3, speed: float, aside := 0.0) -> void:
	var way := Vector2(velocity.x, velocity.z)
	way = way.normalized() if way.length() > 0.5 else Vector2.RIGHT
	if since_ram == 0.0:
		_blow = way
	sent = way.rotated(aside)
	_rate = sent * speed / _long
	_free = lean
	_went = false


# The exact swing of a damped pendulum over `delta`, so every tick rate draws the same one.
func _swing(delta: float) -> void:
	var turns := sqrt(PULL / _long)
	var fade := exp(-DAMP * delta)
	var c := cos(turns * delta)
	var s := sin(turns * delta)
	var was := _free
	var push := (_rate + was * DAMP) / turns
	_free = (was * c + push * s) * fade
	_rate = (push * c - was * s) * turns * fade - _free * DAMP
	if _free.length() > MOST:
		_free = _free.normalized() * MOST
		_rate = _rate.slide(_free.normalized())
	var out := _free.dot(sent)
	_went = _went or out > 0.0
	lean = _free - sent * out * (1.0 - BACK) if _went and out < 0.0 else _free
