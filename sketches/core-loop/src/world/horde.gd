extends RefCounted

# The horde as the rest of the game sees it: one at a time, called by the clock or by the player's shots, told before it
# comes, over when it is beaten or left behind. The rhythm decides when, this tells everybody and counts.

## Its siren starts. `asked`: somebody called it with `call_horde`, the clock did not bring it.
signal horde_called(at: Vector3, asked: bool)
## Its first machines land.
signal horde_begun(asked: bool)
## Beaten or left behind: the rest begins. `mown` machines fell, by whatever hand.
signal horde_ended(asked: bool, mown: int, left_behind: bool)

## So many small ones fell in one step, `at` is the middle of them.
signal horde_mown(count: int, at: Vector3)

const Director := preload("res://src/world/director.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")

var _crowd: Director = null
# The rhythm whose horde was told and has not begun yet. A new park has a new one.
var _told: Rhythm = null
# The rhythm whose horde is on.
var _on: Rhythm = null
var _asked := false
var _at := Vector3.INF
var _mown := 0
var _sent := 0


## Its machines are down and the rest has not begun.
func is_on() -> bool:
	return _on != null


## Would a call bring a horde now? Not while one is coming or on, nor in the rest of a ball that is badly hurt, nor at a beacon, a Warden or a gate.
func horde_open() -> bool:
	return _crowd != null and _crowd.rhythm != null and _crowd.rhythm.is_open()


## Brings the next horde forward. It keeps its sign and its limits, and comes from the side of `at`.
func call_horde(at: Vector3) -> bool:
	return horde_open() and _crowd.call_horde(Vector2(at.x, at.z))


## Where a told horde lands and how much of its sign is over. Empty when none is on its way.
func coming() -> Dictionary:
	return {"at": _at, "share": _told.sign_share()} if _told != null else {}


## Small ones fell together in one step.
func mow(machines: int, at: Vector3) -> void:
	count_fallen(machines)
	horde_mown.emit(machines, at)


func count_fallen(machines: int) -> void:
	if _on != null:
		_mown += machines


func count_sent(machines: int) -> void:
	if _on != null:
		_sent += machines


## Told every step after the director, `drawn` is the view of the park's events. `place` puts a spot on the ground.
func step(crowd: Director, ball: Vector2, place: Callable, bus: GameEvents, drawn: Object, calm: bool) -> void:
	_crowd = crowd
	if crowd.rhythm == null or calm:
		forget(drawn)
		return
	if _on != null and _on != crowd.rhythm:
		_on = null
	var at := crowd.take_horde(ball)
	if at.is_finite():
		_told = crowd.rhythm
		_asked = crowd.rhythm.asked
		_sent = crowd.arrivals.size()
		_at = place.call(at.x, at.y, 2.0)
		bus.event_announced.emit("horde", Rhythm.SIGN_S, _at)
		if drawn != null:
			drawn.call(&"show_horde", true, _at)
		horde_called.emit(_at, _asked)
	elif _told != null and (_told != crowd.rhythm or crowd.rhythm.phase != Rhythm.Phase.SIGN):
		var begins := _told == crowd.rhythm
		_take_down(drawn)
		if begins:
			_on = crowd.rhythm
			_mown = 0
			bus.event_started.emit("horde")
			horde_begun.emit(_asked)
	if _on != null and _on.phase in [Rhythm.Phase.REST, Rhythm.Phase.BUILD]:
		_on = null
		horde_ended.emit(_asked, _mown, _mown * 2 < _sent)


## The park is over: no sign stays and no horde ends any more.
func forget(drawn: Object) -> void:
	_on = null
	_take_down(drawn)


func _take_down(drawn: Object) -> void:
	if _told == null:
		return
	_told = null
	if drawn != null:
		drawn.call(&"show_horde", false)
