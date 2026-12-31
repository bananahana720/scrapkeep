# smoke: timeout=900s
# PLANT --plant-no-ahead -> [whoever stays to the last word gets the card there at 60 Hz], [whoever stays to the last word gets the card there at 90 Hz], [whoever stays to the last word gets the card there at 120 Hz], [whoever stays: then the next world begins, and nothing is owed, at 60 Hz], [whoever stays: then the next world begins, and nothing is owed, at 90 Hz], [whoever stays: then the next world begins, and nothing is owed, at 120 Hz], [whoever rolls out gets the card at once at 60 Hz], [whoever rolls out gets the card at once at 90 Hz], [whoever rolls out gets the card at once at 120 Hz], [whoever rolls out: then the next world begins, and nothing is owed, at 60 Hz], [whoever rolls out: then the next world begins, and nothing is owed, at 90 Hz], [whoever rolls out: then the next world begins, and nothing is owed, at 120 Hz]
# PLANT --plant-late-card -> [whoever rolls out gets the card at once at 60 Hz], [whoever rolls out gets the card at once at 90 Hz], [whoever rolls out gets the card at once at 120 Hz], [it was the trophy that kept it away, no hard turn, at 60 Hz], [it was the trophy that kept it away, no hard turn, at 90 Hz], [it was the trophy that kept it away, no hard turn, at 120 Hz]
# PLANT --plant-over-trophy -> [no card lies over the trophy at 60 Hz], [no card lies over the trophy at 90 Hz], [no card lies over the trophy at 120 Hz]
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const ChoiceWait := preload("res://src/core/choice_wait.gd")

# The choice between the win over the Waking and the next world, at three clock rates. The ball rolls on in the hall
# after the win. Whoever stays gets the card when the scene is over, whoever rolls out gets it at once, both without the
# page of a won world and with their speed kept. Whoever rolls out while the trophy is up gets no card over it: the turn
# stays owed.
# --plant-no-ahead never asks before the ride, --plant-late-card lets two seconds pass first, --plant-over-trophy forgets
# that the trophy is up.
#
# Evidence limit: the ball is placed in the way out, the bolt is seated by the test. No human play.

const SABLE := "pylon_engineer"
const LONGEST_S := 30.0
const AT_ONCE_S := 0.25
const LATE_S := 2.0
const TROPHY := "drill_crown"

var t := T.new("waking_choice_test")
var game
var boss
var shop
var _late := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _stays(hz)
		await _rolls_out(hz)
		await _leaves_the_trophy(hz)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


# A game of its own: a trophy that has been shown is not shown again.
func _win(hz: int) -> void:
	if is_instance_valid(game):
		game.free()
		await process_frame
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.presentation.ceremony.now_ms = func(): return Engine.get_physics_frames() * 1000 / hz
	game.bot_driven = true
	shop = game.get_node("Workshop")
	game.flow.press_start()
	game.flow.choose_class(range(game.flow.classes.size()).filter(func(i): return game.flow.classes[i].id == SABLE).front())
	# What was owed before is chosen: only this win's turn is open.
	var tree = game.player.tree
	tree.open_turns(2)
	while tree.pending():
		tree.pick(tree.offered(tree.class_id, tree.next_depth())[0]["id"])
	shop.armed = true
	if T.plant_active("--plant-no-ahead"):
		game.flow.before_ride = Callable()
	if T.plant_active("--plant-late-card"):
		_late = 0.0
		var ask: Callable = game.flow.before_ride
		game.flow.before_ride = func() -> bool:
			_late += 1.0 / hz
			return true if _late < LATE_S else ask.call()
	Harness.enter_world(game, 2)
	if T.plant_active("--plant-over-trophy"):
		game.flow.victory_waits = Callable()
	game.presentation.ceremony.crest_armed = true
	boss = Harness.module(game, 2)
	boss.jump_to_phase(4)
	for i in hz / 2:
		await physics_frame
	boss.seat_bolt()


# It stands before it rolls out: a rolling ball that is set on another course would count as steered hard.
func _out() -> void:
	var way: Vector3 = ((boss.way_out_at() - boss.arena_center()) * Vector3(1, 0, 1)).normalized()
	game.player.reset_to(boss.arena_center() + way * 18.0 + Vector3.UP * 1.2, Vector3.ZERO)
	for i in ceili((ChoiceWait.HARD_AFTER_S + 0.1) * Engine.physics_ticks_per_second):
		await physics_frame
	game.player.reset_to(boss.arena_center() + way * 29.4 + Vector3.UP * 1.2, way * 24.0)


func _won() -> bool:
	return game.flow.state_name() in ["boss", "victory"]


# Seconds until `done`, or LONGEST_S.
func _until(done: Callable) -> float:
	var ticks := 0
	while ticks < LONGEST_S * Engine.physics_ticks_per_second and not done.call():
		await physics_frame
		ticks += 1
	return float(ticks) / Engine.physics_ticks_per_second


func _choose(what: String, hz: int) -> void:
	var speed: float = game.player.state.velocity.length()
	var stage: int = game.run.stage
	if shop.pick.is_open():
		shop.choose(0)
	await physics_frame
	await physics_frame
	t.check("%s: the ball leaves the card as fast as it met it at %d Hz" % [what, hz], absf(game.player.state.velocity.length() - speed) < 1.5,
		"%.1f, then %.1f" % [speed, game.player.state.velocity.length()])
	await _until(func(): return not shop.pick.visible)
	var after: float = await _until(func(): return not _won())
	t.check("%s: then the next world begins, and nothing is owed, at %d Hz" % [what, hz], after < 1.0 and game.run.stage == stage + 1 and not game.player.tree.turn_pending(),
		"%.2f s, park %d, owed %s" % [after, game.run.stage, game.player.tree.turn_pending()])


func _stays(hz: int) -> void:
	await _win(hz)
	var page := [false]
	var took: float = await _until(func():
		page[0] = page[0] or game.screens.visible and game.flow.state_name() == "victory"
		return shop.pick.is_open() or not _won())
	t.check("whoever stays to the last word gets the card there at %d Hz" % hz, shop.pick.is_open() and _won() and shop.pick.depth < 0 and took > 9.0,
		"open %s after %.1f s, %s" % [shop.pick.is_open(), took, game.flow.state_name()])
	t.check("without the page of a won world at %d Hz" % hz, not page[0])
	await _choose("whoever stays", hz)


func _rolls_out(hz: int) -> void:
	await _win(hz)
	await _until(func(): return game.presentation.ceremony.active())
	await _until(func(): return boss.way_out_at().is_finite() and not game.flow.win_still_telling() and not game.presentation.ceremony.active())
	await _out()
	var left := [-1]
	var ticks := [0]
	await _until(func():
		ticks[0] += 1
		if left[0] < 0 and game.flow.win_left():
			left[0] = ticks[0]
		return shop.pick.is_open() or not _won())
	var took := float(ticks[0] - left[0]) / hz if left[0] >= 0 else 0.0
	t.check("whoever rolls out gets the card at once at %d Hz" % hz, shop.pick.is_open() and _won() and shop.pick.depth < 0 and took <= AT_ONCE_S,
		"open %s, %.2f s after the hall let go, %s" % [shop.pick.is_open(), took, game.flow.state_name()])
	await _choose("whoever rolls out", hz)


func _leaves_the_trophy(hz: int) -> void:
	await _win(hz)
	await _until(func(): return game.presentation.ceremony.active() and boss.way_out_at().is_finite())
	await _out()
	var over := [false]
	var shown := [false]
	var hard := [false]
	var up: bool = game.presentation.ceremony.active()
	game.presentation.ceremony.closed.connect(func(part: String): shown[0] = shown[0] or part == TROPHY)
	await _until(func():
		over[0] = over[0] or shop.pick.is_open()
		hard[0] = hard[0] or _won() and game.flow.choice_wait.steered_hard()
		return over[0] or shown[0] and not _won())
	t.check("no card lies over the trophy at %d Hz" % hz, not over[0] and shown[0], "card %s, trophy to its end %s" % [over[0], shown[0]])
	t.check("it was the trophy that kept it away, no hard turn, at %d Hz" % hz, up and not hard[0], "trophy up %s, hard turn %s" % [up, hard[0]])
	t.check("the turn stays owed in the next world at %d Hz" % hz, over[0] or not _won() and game.player.tree.turn_pending(),
		"%s, owed %s" % [game.flow.state_name(), game.player.tree.turn_pending()])
	if shop.pick.is_open():
		shop.choose(0)
