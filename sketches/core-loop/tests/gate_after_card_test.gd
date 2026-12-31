# smoke: fixed-fps=60 timeout=120s (a row on flat ground at three clocks; waits are counted in physics ticks)
extends SceneTree

# A card that opens after a won fight stops the game in front of the reward gates, and the ball rolls on when it closes.
# A gate takes that ball only once its player steers again; until then it rolls through without a part, and no gate lights
# up for it. One touch of the stick or a dash is enough, before the line or on the way back, and without a card nothing
# changes. Behind an open gate a press onward or sideways gives nothing: it may mean another gate. A ball that went through a gate that was still shut keeps its claim over the card and gets it when it steers on.
# The same with the real ability card in a real park: gate_after_card_park_test.gd.
# Planted: --plant-hand-stays, the stick counts as pressed all the time.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const APART := 16.0
const SPEED := 14.0
const BEFORE_M := 14.0
const BEHIND_M := 14.0
const CARD_S := 0.5
const NONE := Vector3.ZERO
const ON := Vector3.FORWARD

var _t := T.new("gate_after_card_test")
var _holder: Node3D
var _stick := NONE
var _plant := OS.get_cmdline_user_args().has("--plant-hand-stays")
var _lit := false


class Slots:
	var gate_slots: Array = [-APART, 0.0, APART].map(func(x: float) -> Dictionary: return {"at": Vector2(x, 0.0), "facing": ON})


class Ground:
	var slots = Slots.new()

	func map():
		return slots

	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, _lift: float) -> Vector3:
		return Vector3(x, 0.0, z)


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	MotionPrefs.reduced_motion = true
	_holder = Node3D.new()
	root.add_child(_holder)
	var eye := Camera3D.new()
	_holder.add_child(eye)
	eye.make_current()
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		await _case("%dHz: no card, nothing held: the gate takes the ball" % rate, {}, 1)
		await _case("%dHz: steered to the card, nothing held after it: the ball rolls through" % rate, {"held": ON, "card": true}, 0)
		_t.check("%dHz: no gate lights up for that ball" % rate, not _lit)
		await _case("%dHz: the stick pressed all the way over the card: the gate takes the ball" % rate, {"held": ON, "card": true, "after": ON}, 1)
		await _case("%dHz: one touch after the card, then nothing held: the gate takes the ball" % rate, {"held": ON, "card": true, "touch": ON}, 1)
		await _case("%dHz: a dash after the card: the gate takes the ball" % rate, {"card": true, "dash": true}, 1)
		await _case("%dHz: rolled through after the card, then steered back: the gate takes the ball" % rate, {"card": true, "back": true}, 1)
		await _case("%dHz: rolled through after the card, then pressed sideways: no part" % rate, {"card": true, "behind": Vector3.RIGHT}, 0)
		await _case("%dHz: rolled through after the card, then pressed on: no part" % rate, {"card": true, "behind": ON}, 0)
		await _case("%dHz: through a shut gate, card, nothing held: no part" % rate, {"early": true, "card_behind": true}, 0)
		await _case("%dHz: through a shut gate, card, steered on: the part" % rate, {"early": true, "card_behind": true, "after": ON}, 1)
	Engine.physics_ticks_per_second = RATES[0]
	_holder.queue_free()
	quit(_t.verdict())


# Rolls a ball along the middle gate's line and counts the parts.
func _case(what: String, how: Dictionary, want: int) -> void:
	var hz := float(Engine.physics_ticks_per_second)
	var gates := RewardGates.new()
	_holder.add_child(gates)
	gates.setup(Ground.new())
	gates.steers = func() -> Vector3: return ON if _plant else _stick
	var got := [0]
	gates.chosen.connect(func(_id: String) -> void: got[0] += 1)
	gates.open(["impact_driver", "rivet_plating", "pylon_capacitor"], Vector3(0.0, 1.0, BEFORE_M), ON)
	_lit = false
	_stick = how.get("held", NONE)
	var at := Vector3(0.0, 1.0, BEFORE_M)
	if not how.has("early"):
		for i in ceili(RewardGates.READY_S * hz) + 2:
			await physics_frame
			gates.step(at, ON)
	var speed := SPEED
	var card: bool = how.has("card")
	var card_behind: bool = how.has("card_behind")
	var away := false
	for i in roundi(4.0 * hz):
		if not gates.is_open():
			break
		if card and at.z < BEFORE_M - 2.0 or card_behind and at.z < -4.0:
			card = false
			card_behind = false
			_stick = NONE
			await _card(hz)
			_stick = how.get("touch", how.get("after", NONE))
			speed *= 2.5 if how.has("dash") else 1.0
			away = true
		await physics_frame
		at += ON * speed / hz
		if how.has("back") and at.z < -BEHIND_M:
			speed = -SPEED
			_stick = -ON
		if how.has("behind") and at.z < -BEHIND_M * 0.5:
			_stick = how["behind"]
		gates.step(at, ON)
		_lit = _lit or (away and gates.is_open() and gates.lit() >= 0)
		if how.has("touch"):
			_stick = NONE if away else _stick
	_t.check(what, got[0] == want, "%d of %d parts" % [got[0], want])
	gates.close()
	gates.queue_free()
	_stick = NONE


# The game stands still for a card, as every card does it.
func _card(hz: float) -> void:
	paused = true
	for i in roundi(CARD_S * hz):
		await physics_frame
	paused = false
