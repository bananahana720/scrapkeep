# smoke: solo fixed-fps=60 timeout=180s
extends SceneTree
# guards: src/world/rogue_director.gd standing
# guards: src/world/world.gd _watch_stands _spawn_miniboss _stand_key _start_events

# The stamp mill that stands in the fourth park from the start. Red means that the player meets it twice, never, or
# together with the rival:
# - only a site that says how near the ball wakes it is such a stand;
# - it comes once, when the ball is near, and not while the rival fights here;
# - beaten, it does not stand there again in this run; not beaten, it does.

const Game := preload("res://src/game.gd")
const World := preload("res://src/world/world.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Foe := preload("res://src/combat/enemy.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const T := preload("res://tests/support/t.gd")
const STAGE := 4
const PARK := "park_sinkhole"
const SITE := "sinkhole_mb_late"
const KIND := "five_stamp"
const SPARE_M := 2.0
const BUILT_TICKS := 600

var _t := T.new("five_stamp_stand_test")
var _game: Game
var _world: World
var _flow: Flow


func _initialize() -> void:
	if _t.refused:
		return
	_run.call_deferred()


func _check(what: String, good: bool, more := "") -> void:
	var _said: bool = _t.check(what, good, more)


func _eq(what: String, got: Variant, want: Variant) -> void:
	var _said: bool = _t.eq(what, got, want)


func _run() -> void:
	var doc := {"miniboss_sites": [{"id": "asleep", "at": [0, 0]}, {"id": "stands", "at": [9, 9], "wakes_m": 20}], "rogue_places": [{"id": "rival", "at": [0, 0], "wakes_m": 20}]}
	_eq("only a site that says when it wakes is a stand", _ids(RogueDirector.standing(doc)), ["stands"])
	_eq("a park without sites has none", _ids(RogueDirector.standing({})), [])
	_eq("the fourth park has one", _ids(RogueDirector.standing(RogueDirector.read_sites(PARK))), [SITE])
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_flow = _game.flow
	_flow.press_start()
	_flow.choose_class(0)
	_flow.enter_stage(STAGE, Vector3.ZERO, false)
	_world = _game.world
	var ticks := 0
	while _world.miniboss_stands.is_empty() and ticks < BUILT_TICKS:
		await physics_frame
		ticks += 1
	_eq("it waits in its park", _ids(_world.miniboss_stands), [SITE])
	if not _world.miniboss_stands.is_empty():
		await _meets()
	_game.free()
	quit(_t.verdict())


func _ids(sites: Array[Dictionary]) -> Array:
	return sites.map(func(site: Dictionary) -> String: return site.id)


func _mills() -> Array[Foe]:
	var out: Array[Foe] = []
	for node in get_nodes_in_group("enemy"):
		var foe := node as Foe
		if foe != null and foe.kind == KIND and not foe.is_dead() and not foe.is_queued_for_deletion():
			out.append(foe)
	return out


# The ball is here now. All in one tick, so that nothing else in the park has a say.
func _ball_at(at: Vector3) -> int:
	var _seen: Variant = _world.call(&"_watch_stands", at)
	return _mills().size()


# As at the start of the park, also after Continue.
func _park_starts() -> void:
	var _begun: Variant = _world.call(&"_start_events", _flow.stage_def(), STAGE)


func _meets() -> void:
	var site := _world.miniboss_stands[0]
	var place: Array = site.at
	var wakes: float = site.wakes_m
	var x: float = place[0]
	var z: float = place[1]
	var near := Vector3(x + wakes - SPARE_M, 0.0, z)
	var far := Vector3(x + wakes + SPARE_M, 0.0, z)
	_eq("nobody comes in a calm park", _ball_at(near), 0)
	_game.ctx.calm = false
	_eq("nobody comes while the ball is far", _ball_at(far), 0)
	var rival := Foe.new()
	_world.rogue = rival
	_eq("nobody comes while the rival fights here", _ball_at(near), 0)
	_world.rogue = null
	rival.free()
	_eq("it comes when the ball is near", _ball_at(near), 1)
	_eq("it comes once", _ball_at(near), 1)
	var mill := _mills()[0]
	_check("it stands on its site", Vector2(mill.global_position.x - x, mill.global_position.z - z).length() < 1.0, str(mill.global_position))
	# Left unbeaten, it stands there again.
	mill.free()
	_park_starts()
	_eq("left unbeaten it waits again", _ids(_world.miniboss_stands), [SITE])
	# This time the ball really lies there, and the park runs.
	var ground: Terrain = _game.ctx.terrain
	var ball: PlayerBall = _game.player
	var lies := ground.drop_point(near.x, near.z, 1.05)
	for i in 30:
		ball.reset_to(lies)
		await physics_frame
		if not _mills().is_empty():
			break
	_eq("and comes again to a ball that lies near", _mills().size(), 1)
	if _mills().is_empty():
		return
	mill = _mills()[0]
	var _dealt: Variant = mill.take_damage(mill.max_hp * 10.0)
	_park_starts()
	_eq("beaten it does not stand there again", [_ids(_world.miniboss_stands), _ball_at(near)], [[], 0])
