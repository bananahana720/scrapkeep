extends SceneTree

# The lift on trial beside the hit edge (HitEdge.try_look): a hit lifts the body for a moment, held fire
# does not lift it again, reduced flashing leaves the plain edge, and nothing lifts until it is turned on.

const T := preload("res://tests/support/t.gd")
const HitEdge := preload("res://src/combat/hit_edge.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const SHARE := 0.3

var t := T.new("hit_edge_look_test")
var _game
var _foe: Node3D


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	var at: Vector3 = _game.player.shown_position() + Vector3(8.0, 2.0, 0.0)
	_foe = _game.combat.spawn_enemy("chaser", at)
	_foe.live = func(): return false
	await _wait(0.5)

	_foe.flash()
	t.check("nothing lifts until a picture run turns it on", HitEdge.light_on(_foe).a > 0.0 and HitEdge.lift_on(_foe) == 0.0)
	await _wait(0.6)

	HitEdge.try_look(3.0, SHARE)
	_foe.flash()
	var first := HitEdge.lift_on(_foe)
	t.check("a hit lifts the body, at most by its share", first > 0.0 and first <= SHARE, "%.2f" % first)
	await _wait(0.1)
	t.check("the lift is gone after a moment while the edge still shows",
		HitEdge.lift_on(_foe) == 0.0 and HitEdge.worn_by(_foe) > 0, "%.2f" % HitEdge.lift_on(_foe))
	var relit := 0.0
	for i in 4:
		_foe.flash()
		relit = maxf(relit, HitEdge.lift_on(_foe))
		await _wait(0.1)
	t.check("held fire does not lift it again", relit == 0.0, "%.2f" % relit)
	await _wait(0.6)
	_foe.flash()
	t.check("after a quiet spell a hit lifts it again", HitEdge.lift_on(_foe) > 0.0)
	await _wait(0.6)

	FlashGuard.on = true
	_foe.flash()
	t.check("reduced flashing keeps the edge alone", HitEdge.light_on(_foe).a > 0.0 and HitEdge.lift_on(_foe) == 0.0)
	FlashGuard.on = false
	HitEdge.try_look(0.0, 0.0)
	quit(t.verdict())
