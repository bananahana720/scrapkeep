extends RefCounted

# The second lunch: one tin in every run. Holding the key for HOLD_S eats it and fills
# health; armour, the ball and the camera are left alone. It knows no key: whoever owns
# the input tells it each tick whether the key is down.
#
# Once a run, when health first falls below HINT_BELOW with the tin still there, it asks to be
# eaten for ASKS_S. The sign on screen stands for that long, and in that time a short press
# eats it too (`eat`): players press a key they are shown, they do not hold it.

const RunFacts := preload("res://src/core/run_facts.gd")

const KEY := "second_lunch"
const FACT := "lunch_eaten"
const HOLD_S := 0.6
const HINT_BELOW := 1.0 / 3.0
const ASKS_S := 10.0

enum Tin {CLOSED, EATING, GONE}

# Weak: the context holds this module.
var _ctx_ref: WeakRef
var _ctx:
	get:
		return _ctx_ref.get_ref() if _ctx_ref != null else null
var _held_s := 0.0
var _asks_left := 0.0
var _sign_can_show := true
# A key already down when an attempt starts was pressed for something else.
var _stale := false


func setup(ctx) -> void:
	_ctx_ref = weakref(ctx)
	ctx.events.run_ended.connect(_on_run_ended)


static func eaten(run) -> bool:
	return bool(_saved(run).get("eaten", false))


# Whether holding the key would eat it now.
func lunch_ready() -> bool:
	var run = _ctx.run if _ctx != null else null
	return run != null and run.alive() and run.hp < run.max_hp and not eaten(run)


# Whether the sign for it is up, and so a short press eats it.
func asks() -> bool:
	return _asks_left > 0.0 and _sign_can_show and lunch_ready()


func tin() -> Tin:
	if _ctx != null and _ctx.run != null and eaten(_ctx.run):
		return Tin.GONE
	return Tin.EATING if _held_s > 0.0 else Tin.CLOSED


# How far the hold has come, 0 to 1.
func progress() -> float:
	return clampf(_held_s / HOLD_S, 0.0, 1.0)


# A new attempt: nothing asked for in the old one still stands.
func begin() -> void:
	reset()
	_asks_left = 0.0


func reset() -> void:
	_held_s = 0.0
	_stale = true


# `sign_can_show` is false while no key signs are drawn: then it neither asks nor counts.
func step(delta: float, down: bool, sign_can_show := true) -> void:
	_sign_can_show = sign_can_show
	if sign_can_show and lunch_ready():
		_asks_left = maxf(0.0, _asks_left - delta)
	_want()
	if not down:
		_held_s = 0.0
		_stale = false
		return
	if _stale or not lunch_ready():
		_held_s = 0.0
		return
	_held_s += delta
	if _held_s >= HOLD_S - 0.0001:
		eat()


func eat() -> void:
	if not lunch_ready():
		return
	var run = _ctx.run
	_held_s = 0.0
	_asks_left = 0.0
	run.heal(run.max_hp)
	_keep(run, "eaten")
	RunFacts.note(run, FACT)
	_ctx.events.lunch_eaten.emit()


func _want() -> void:
	var run = _ctx.run
	if _saved(run).get("wanted", false) or not lunch_ready() or run.hp >= run.max_hp * HINT_BELOW:
		return
	_keep(run, "wanted")
	_asks_left = ASKS_S


func _on_run_ended(_won: bool) -> void:
	if not eaten(_ctx.run):
		RunFacts.note(_ctx.run, FACT, false)


static func _saved(run) -> Dictionary:
	var got: Variant = run.extra.get(KEY)
	return got if got is Dictionary else {}


static func _keep(run, what: String) -> void:
	var saved := _saved(run).duplicate()
	saved[what] = true
	run.extra[KEY] = saved
