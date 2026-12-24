extends SceneTree
# The ball wears a part that flies to it (build/part_flight.gd) from the landing on, and it always comes to wear it:
# - The flight lands within a third of a ball of the piece, standing still and rolling, and the piece shows only then.
# - Paused, dead, in the next park, in a fight or with a second part gained on the way: the ball wears every part it holds.
# - A second one of the same part hides only itself, never the one already worn. A new run starts with none held back.
# - A half of a hunted pair waits for its landing in the same way. A part gained without a flight is worn at once.
# Break it to see it red: --plant-lost gives a flight that forgets the piece when it does not land.

const Game := preload("res://src/game.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Intent := preload("res://src/movement/intent.gd")
const PartFlight := preload("res://src/build/part_flight.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const ONE := "spare_frame"
const NEAR := Tuning.RADIUS * 2.0 / 3.0


class Lost extends PartFlight:
	func put_on() -> void:
		if landed:
			super()


var _t := T.new("part_worn_test")
var _game
var _src := Intent.Scripted.new()
var _lost := false


func _initialize() -> void:
	_lost = "--plant-lost" in OS.get_cmdline_user_args()
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(10)
	for speed in [0.0, 13.0, 25.0]:
		await _lands(speed)

	await _open("paused", func(): _game.toggle_pause())
	_all_worn("paused: worn while the game stands")
	_game.toggle_pause()
	await _over("after the pause")

	_game.run.parts.clear()
	await _open("a second part", func(): _game.run.add_part("boost_coil", "drop"))
	await _over("with another part gained on the way")

	_game.run.parts.clear()
	_game.run.add_part(ONE, "drop")
	await _frames(3)
	_all_worn("without a flight it is worn at once")
	_fly(ONE)
	await _frames(3)
	_t.eq("of two alike only the flying one is missing", [_game.build.accretion.piece_count(), _hidden()], [2, 1])
	_fly(ONE)
	await _frames(3)
	_t.eq("two alike on the way, the worn one stays", [_game.build.accretion.piece_count(), _hidden()], [3, 2])
	await _over("after both have landed")

	_game.run.parts.clear()
	await _open("a fight", func(): _game.flow.begin_fight())
	await _over("when a fight starts")

	var pair: String = Hunts.pair_of(Hunts.parts()[0])
	_game.run.parts.clear()
	_game.build.recompute()
	_fly(Hunts.halves(pair)[0])
	await _frames(3)
	_t.eq("a half of a pair waits for its landing", _game.build.pair_seat.halves_shown(), 0)
	await _frames(30)
	_t.eq("then it sits in its seat", _game.build.pair_seat.halves_shown(), 1)

	_game.run.parts.clear()
	await _open("the next park", func(): _game.flow.enter_stage(2, Vector3.ZERO, false))
	await _over("in the next park")

	_game.run.parts.clear()
	await _open("death", func(): _game.run.damage(99999.0, "test"))
	await _over("after death")

	_fly(ONE)
	_game.flow.new_run()
	await _frames(3)
	_game.flow.choose_class(0)
	_game.run.add_part(ONE, "drop")
	await _over("in a new run")
	_game.free()
	quit(_t.verdict())


func _lands(speed: float) -> void:
	_game.run.parts.clear()
	_game.build.recompute()
	var way := Vector3.FORWARD
	_game.player.reset_to(_game.player.ball_position(), way * speed)
	_src.hold = {"move": Vector2(0.0, 1.0)} if speed > 0.0 else {}
	await _frames(6)
	var flight := _fly(ONE)
	var early := false
	var last := Vector3.ZERO
	while not flight.landed:
		early = early or _hidden() == 0 and _game.build.accretion.piece_count() > 0
		last = flight.piece_at()
		await process_frame
	var gap: float = last.distance_to(_game.build.accretion.piece_of(ONE).global_position)
	_t.check("at %.0f m/s it lands where the ball wears it" % speed, gap < NEAR, "%.2f m apart one frame before" % gap)
	_t.check("at %.0f m/s the ball wears it from the landing on" % speed, not early and _hidden() == 0, "early %s, %d hidden" % [early, _hidden()])
	_src.hold = {}


# A part is on its way when `what` happens.
func _open(name_: String, what: Callable) -> void:
	_fly(ONE)
	await _frames(3)
	_t.eq("%s: the flying part is not worn yet" % name_, _hidden(), 1)
	what.call()
	await _frames(2)


func _fly(part_id: String) -> PartFlight:
	var site: Node3D = _game.world.activities.sites[0]
	var flight := Lost.new() if _lost else PartFlight.new()
	flight.fly(site, part_id, _game.player.shown_position() + Vector3(-4.0, 0.5, 2.0), _game.ctx)
	_game.events.part_on_its_way_s = PartFlight.FLY_S
	_game.run.add_part(part_id, "activity_cache")
	_game.events.part_on_its_way_s = 0.0
	return flight


func _over(when: String) -> void:
	await _frames(40)
	_all_worn(when)


func _all_worn(when: String) -> void:
	var pieces: int = _game.build.accretion.piece_count()
	var held: int = _game.run.parts.size()
	_t.check(when, _hidden() == 0 and pieces == held, "%d parts held, %d pieces, %d not to be seen" % [held, pieces, _hidden()])


func _hidden() -> int:
	return _game.build.accretion.pieces().filter(func(piece) -> bool: return not piece.visible).size()


func _frames(count: int) -> void:
	for i in count:
		await process_frame
