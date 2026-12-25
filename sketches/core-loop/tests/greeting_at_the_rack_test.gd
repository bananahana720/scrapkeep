extends SceneTree
# smoke: solo timeout=180s

const Game := preload("res://src/game.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Util := preload("res://tools/alpha_gate/probe_util.gd")
const T := preload("res://tests/support/t.gd")

# The first rack hangs just past the start, while the crew's greeting is still being read. Neither takes the other's
# place: a ball that rushes past the rack or stops at it leaves the greeting up, and a rammed gift is given all the same.

var _t := T.new("greeting_at_the_rack_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SimClock.ticks = true
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await process_frame
	_game.ctx.calm = true
	await _greeted()
	_judge_ground()
	for speed: float in [21.0, 0.0]:
		await _greeted()
		await _read_beside_the_rack(speed)
	await _greeted()
	await _gift_while_greeted()
	SimClock.reset_for_tests()
	quit(_t.verdict())


func _greeted() -> void:
	var shop = _game.workshop()
	shop.close_all()
	_game.flow.show_title()
	await process_frame
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await process_frame
	_game.world.activities.finish_build()
	# The cold open's words come before the greeting and are the one voice of a quiet start (first_words_test). This test
	# is not about either.
	_game.presentation.flourish.stop_all()
	_game.hud.first_words.begin({}, true)
	_game.ctx.screen_busy.only_speech = false
	var waited := 0.0
	while not shop.bubble.greeting() and waited < 15.0:
		_game.player.reset_to(_rack_at() + Vector3(0.0, 40.0, 0.0))
		_game.player.state.grounded = true
		await process_frame
		waited += root.get_process_delta_time()
	_t.check("the crew greets", shop.bubble.greeting(), "after %.1f s" % waited)


# Loose scrap beside a rack on the road stands in front of a piece, seen from the ball.
func _judge_ground() -> void:
	var at := _rack_at()
	var all: Array = _game.build.scrap.resting_places()
	var near := all.filter(func(spot: Vector3) -> bool: return Vector2(spot.x - at.x, spot.z - at.z).length() < _game.build.racks.CLEAR_M)
	_t.check("the park lays no scrap around the gift rack", all.size() > 50 and near.is_empty(), "%d pieces in the park, near: %s" % [all.size(), near])


func _rack_at() -> Vector3:
	var spot: Dictionary = _game.ctx.terrain.map_for(1).ring_spots.filter(func(row) -> bool: return row["kind"] == "gift")[0]
	return _game.ctx.terrain.drop_point(spot["at"].x, spot["at"].y, 1.05)


func _read_beside_the_rack(speed: float) -> void:
	var bubble = _game.workshop().bubble
	var hold: float = MossBubble.HOLD_BASE + MossBubble.HOLD_PER_WORD * String(bubble.text).split(" ", false).size()
	var read_for := 0.0
	var up := false
	while bubble.greeting() and read_for < hold * 2.0:
		_game.player.reset_to(_rack_at(), Vector3.BACK * speed)
		_game.player.state.grounded = true
		await process_frame
		read_for += root.get_process_delta_time()
		up = up or not _game.build.racks.racks.is_empty()
	_t.check("at %.0f m/s beside the rack the greeting is read to its end" % speed, up and read_for > hold - 0.5, "rack up %s, read %.2f of %.2f s" % [up, read_for, hold])


func _gift_while_greeted() -> void:
	var racks = _game.build.racks
	for i in 3 * Engine.physics_ticks_per_second:
		if not racks.racks.is_empty() and racks.racks[0].hooks[0].open and racks.racks[0].hooks[0].hoist <= 0.0:
			break
		_game.player.reset_to(_rack_at() + Vector3(0.0, 0.0, -30.0))
		await physics_frame
	var greeting: bool = _game.workshop().bubble.greeting()
	Util.ram_hook(_game, racks.racks[0].hooks[0])
	await physics_frame
	await physics_frame
	_t.check("the gift is given while the crew still talks", greeting and not _game.run.start_pick_pending(), "greeting %s, gift still to come %s" % [greeting, _game.run.start_pick_pending()])
