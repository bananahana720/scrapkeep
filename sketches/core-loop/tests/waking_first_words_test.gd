extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const Director := preload("res://src/core/line_director.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const T := preload("res://tests/support/t.gd")

# The Waking's first words are heard at the start of its fight: after the ball stands on the floor, soon after, and over
# no warning mark. Three fresh starts with nothing pressed, and one where the ball is thrown at the machine at once.
#
# A later phase's words start with the change, over blows, air and warnings, and end whatever was being said. With no quiet instant at all the first words
# speak anyway. A line still waiting when its phase ends, or when the fight is over, is never said.
#
# Evidence limit: the arena is entered as a launch enters it, out of a stage already played. The attacking ball is put on
# its way, not steered. Headless.

const WORLD := 2
const WORDS := "waking.boss_beat.10"
const SOON_S := 12.0
const WAIT_S := 30.0
const HELD_S := 6.0
const PRESSED_S := 8.0
const TURN_S := 1.0
# Long enough for any line to have left the screen.
const QUIET_S := 10.0
# Long enough to stand on the screen well past the first words' latest moment.
const LONG_WORDS := "I have a great many things to say about the state of this floor, the weather, the pay and the soup."

var _t := T.new("waking_first_words_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	for start in 3:
		await _start("start %d, nothing pressed" % (start + 1), false)
	await _start("an attack at once", true)
	await _never_quiet()
	await _next_phase()
	await _turn()
	await _fight_over()
	quit(_t.verdict())


func _start(label: String, attacks: bool) -> void:
	var game = await _at_the_arena()
	var heard: Array = []
	var tick := [0]
	game.ctx.lines.director.picked.connect(func(id: String, moment: String):
		if id.begins_with(WORDS):
			heard.append({"id": id, "moment": moment, "tick": tick[0], "warned": WhyCallout.threat_live(self)}))
	game.flow.enter_boss(Vector3.ZERO)
	var mod = Harness.module(game, WORLD)
	var stood := -1
	while tick[0] < int(WAIT_S * Engine.physics_ticks_per_second) and heard.is_empty():
		await physics_frame
		tick[0] += 1
		if stood < 0 and game.player.state.grounded:
			stood = tick[0]
		if attacks and stood >= 0 and (tick[0] - stood) % (2 * Engine.physics_ticks_per_second) == 0:
			var at: Vector3 = game.player.ball_position()
			var way: Vector3 = (mod.warden.global_position - at) * Vector3(1, 0, 1)
			game.player.reset_to(at, way.normalized() * 30.0)
	var after := float(heard[0].tick - stood) / Engine.physics_ticks_per_second if not heard.is_empty() and stood >= 0 else -1.0
	_t.check("%s: the first words come within %d s of the ball standing" % [label, int(SOON_S)], after >= 0.0 and after <= SOON_S,
		"%.1f s after it stood: %s" % [after, heard])
	_t.check("%s: they are not said over a warning" % label, not heard.is_empty() and not heard[0].warned, str(heard))
	game.free()
	await physics_frame


# A new game standing in the arena's stage, the quiet of arriving behind it.
func _at_the_arena() -> Node:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.victory_lap = false
	Harness.boot(game)
	game.flow.enter_stage(game.ctx.stages.last_of(WORLD), Vector3.ZERO, false)
	await _wait(game, Director.PLACE_QUIET + 1.0)
	game.run.set_max_hp(100000.0)
	return game


# The ball left standing is kept whole: once it dies the fight is over and nothing more is heard.
func _wait(game, seconds: float) -> void:
	for tick in int(seconds * Engine.physics_ticks_per_second):
		game.run.hp = game.run.max_hp
		await physics_frame


# What each line said for a phase, or for a blow in it, asks of the fight, from here on.
func _needs_of_said(game) -> Array:
	var said: Array = []
	game.ctx.lines.director.picked.connect(func(id: String, moment: String):
		if moment in ["boss_beat", "boss_cue"]:
			for row in LineRows.ROWS:
				if row.id == id:
					said.append(" ".join(row.get("needs", []))))
	return said


func _next_phase() -> void:
	var game = await _at_the_arena()
	var director = game.ctx.lines.director
	var said := _needs_of_said(game)
	game.flow.enter_boss(Vector3.ZERO)
	var mod = Harness.module(game, WORLD)
	# The screen is the arrival's until its card is up: the turn comes while that is being said.
	var drawer = _drawer_of(game)
	for tick in int(WAIT_S * Engine.physics_ticks_per_second):
		if drawer.showing():
			break
		game.run.hp = game.run.max_hp
		await physics_frame
	_t.check("the first phase's words are waiting behind another line",
		director.is_waiting("boss_beat") and drawer.showing())
	mod.jump_to_phase(2)
	await _wait(game, WAIT_S)
	_t.check("after the second phase began only its own words come",
		not said.is_empty() and said.all(func(needs): return "phase=2" in needs), str(said))
	game.ctx.events.moment_seen.emit("boss_cue", {"who": "waking", "what": "hit_big"})
	_t.check("a reaction is waiting", director.is_waiting("boss_cue"))
	mod.jump_to_phase(3)
	_t.check("it does not cross into the next phase", not director.is_waiting("boss_cue"))
	game.free()
	await physics_frame


func _drawer_of(game) -> Node:
	return game.find_children("*", "", true, false).filter(func(node): return node.get_script() == MossBubble)[0]


# Seconds until a boss's line starts, or -1, the ball hit twice a second all the while so that no
# quiet instant comes. Counted from the first tick on which `from` is true; `each` hears the seconds since.
func _under_blows(game, from: Callable, longest: float, each := Callable()) -> float:
	var picked := [false]
	var heard := func(_id: String, moment: String):
		if moment == "boss_beat":
			picked[0] = true
	game.ctx.lines.director.picked.connect(heard)
	var rate := Engine.physics_ticks_per_second
	var began := -1
	var after := -1.0
	for tick in int(longest * rate):
		game.run.hp = game.run.max_hp
		if tick % (rate / 2) == 0:
			game.ctx.events.player_hit.emit(1.0, "test")
		await physics_frame
		if began < 0 and from.call():
			began = tick
		if began >= 0 and each.is_valid():
			each.call(float(tick - began) / rate)
		if picked[0]:
			after = float(tick - began) / rate if began >= 0 else -1.0
			break
	game.ctx.lines.director.picked.disconnect(heard)
	return after


func _never_quiet() -> void:
	var game = await _at_the_arena()
	game.flow.enter_boss(Vector3.ZERO)
	var drawer = _drawer_of(game)
	var talking := [false]
	var talk := func(since: float):
		if since >= PRESSED_S - 1.0 and not talking[0]:
			talking[0] = true
			drawer.say_line("moss", LONG_WORDS, true)
	var after := await _under_blows(game, func(): return game.player.state.grounded, WAIT_S, talk)
	_t.check("with no quiet instant and somebody talking the first words still come, %d s after the ball stood" % int(PRESSED_S),
		talking[0] and after >= PRESSED_S - 0.5 and after <= PRESSED_S + 0.5, "%.1f s" % after)
	game.free()
	await physics_frame


func _turn() -> void:
	var game = await _at_the_arena()
	game.flow.enter_boss(Vector3.ZERO)
	var mod = Harness.module(game, WORLD)
	await _wait(game, WAIT_S)
	var said := _needs_of_said(game)
	mod.jump_to_phase(2)
	var after := await _under_blows(game, func(): return true, WAIT_S)
	_t.check("the second phase's words start with the change, under blows", after >= 0.0 and after <= TURN_S,
		"%.1f s: %s" % [after, said])
	said.clear()
	mod.jump_to_phase(3)
	after = await _under_blows(game, func(): return true, WAIT_S)
	_t.check("a turn that comes while the last one is still speaking takes the voice", after >= 0.0 and after <= TURN_S
		and not said.is_empty() and "phase=3" in said[0], "%.1f s: %s" % [after, said])
	await _wait(game, QUIET_S)
	said.clear()
	_drawer_of(game).say_line("moss", LONG_WORDS, true)
	mod.jump_to_phase(4)
	after = await _under_blows(game, func(): return true, WAIT_S)
	_t.check("a turn that comes the instant another line starts takes the voice", after >= 0.0 and after <= TURN_S
		and not said.is_empty() and "phase=4" in said[0], "%.1f s: %s" % [after, said])
	said.clear()
	game.ctx.events.moment_seen.emit("boss_cue", {"who": "waking", "what": "hit_big"})
	await _wait(game, 3.0)
	_t.check("a reaction takes none of the phase's lines", said.is_empty(), str(said))
	game.free()
	await physics_frame


func _fight_over() -> void:
	var game = await _at_the_arena()
	var director = game.ctx.lines.director
	game.flow.enter_boss(Vector3.ZERO)
	var mod = Harness.module(game, WORLD)
	await _wait(game, WAIT_S)
	var said := _needs_of_said(game)
	game.ctx.lines.hush(HELD_S)
	mod.jump_to_phase(4)
	await _wait(game, 1.0)
	_t.check("the last phase's words are waiting", director.is_waiting("boss_beat"))
	mod.seat_bolt()
	await physics_frame
	await physics_frame
	_t.check("nothing of the fight waits once it is over",
		not director.is_waiting("boss_beat") and not director.is_waiting("boss_cue"))
	await _wait(game, WAIT_S)
	_t.check("and nothing of it is said", said.is_empty(), str(said))
	game.free()
	await physics_frame
