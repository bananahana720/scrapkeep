extends SceneTree
# guards: src/presentation/camp_morning.gd _look

# The start of a day in Camp (camp_morning.gd):
#   - it says no while Camp does not stand, so that the run starts without it;
#   - the long one is over soon enough to leave the launch its second and a half before twelve, the short one in
#     two seconds, on a slow and a fast screen alike;
#   - the cup shakes on both blows of the deep beat, the card gets one hole more, two tins lie in the ball;
#   - Camp never burns more than its six lamps for it;
#   - any key or button ends it, a held one and one pressed for the menu do not;
#   - while the title's picture stands it gets ready behind it, and the dark between the two is short;
#   - while the park is not there the ball waits by the fire, also after a key, and the run begins once it is;
#   - meanwhile Camp lives: one thing after another, none twice in a row, and all of it hangs as before afterwards;
#   - on a computer's first start, when the park is covered while shaders compile, the scene is seen all the same;
#   - afterwards everything it moved is back, and the player's lens sees again.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FirstDraws := preload("res://src/presentation/first_draws.gd")

const LAUNCH_S := 1.5
# How long the picture may be more dark than not between the title and the first shot.
const DARK_LIMIT_S := 0.4

var _t := T.new("camp_morning_test")
var _game
var _hub
var _day
var _calls := 0


# The title's own picture, over the world.
class Title extends Node:
	var active := true

	func set_camp_walk(on: bool) -> void:
		active = not on


# A game whose first park is there when the test says so.
class LoadingGame extends "res://src/game.gd":
	var comes := false
	var taken := 0

	func first_park() -> Dictionary:
		return {"state": &"coming", "share": 0.5} if comes else super()

	func _take_live() -> bool:
		return true

	func _take_off(_index: int) -> void:
		taken += 1

	func age_morning_wait(ms: int) -> void:
		_pending_since_ms -= ms
		_step_morning()


@warning_ignore_start("unsafe_method_access", "return_value_discarded", "untyped_declaration", "unsafe_property_access", "unsafe_call_argument")
func _initialize() -> void:
	_run.call_deferred()


func _begin(day: int, short := false) -> bool:
	_calls = 0
	var on: bool = _day.play(day, _game.flow.classes[0], func(): _calls += 1, short)
	_day.set_process(false)
	return on


# Steps the scene and the beat by hand until it is over, and says how long that took.
func _through(hz: float, look := Callable()) -> float:
	var s := 0.0
	while _calls == 0 and s < 20.0:
		_day.step(1.0 / hz)
		_game.ctx.deep_beat.step(1.0 / hz)
		s += 1.0 / hz
		if look.is_valid():
			look.call()
	return s


func _holes() -> int:
	return _hub.yard.card.material_override.get_shader_parameter("holes")


func _lamps_lit() -> int:
	return _hub.root.find_children("*", "Light3D", true, false).filter(func(l): return l.is_visible_in_tree() and not l is DirectionalLight3D).size()


func _press(event: InputEvent) -> void:
	root.push_input(event)


func _key(echo := false) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_F
	key.physical_keycode = KEY_F
	key.pressed = true
	key.echo = echo
	return key


# The compiles of a first start keep the park's picture off. The scene comes before the park. A quick player starts before
# the title's stage stands.
func _first_start(quick: bool) -> void:
	var was := root.disable_3d
	var stage = _game.presentation.title_stage
	var who := "a quick player's first start" if quick else "a first start"
	_game.first_draws = Node.new()
	_game.flow.press_start()
	_game.cover_park(true)
	_t.check("%s: the park is covered" % who, root.disable_3d)
	if quick:
		_game.presentation.title_stage = null
	_begin(1)
	var dark := [0]
	_through(60.0, func(): dark[0] += int(_day.seen() and root.disable_3d))
	_t.check("%s shows the scene" % who, dark[0] == 0, "%d steps without a picture" % dark[0])
	_game.cover_park(true)
	_t.check("%s: a title that is built only now does not cover it" % who, not root.disable_3d)
	_day.leave()
	_t.check("%s: the park is covered again behind it" % who, root.disable_3d)
	_game.presentation.title_stage = stage
	_game.first_draws.free()
	_game.first_draws = null
	_game.cover_park(false)
	_t.check("%s: until the compiles are done" % who, not root.disable_3d)
	_game.cover_park(was)


# What happens in Camp in the next `seconds` while the ball waits. The lens is watched once its rise is over.
func _watch(seconds: float, step_s: float) -> Dictionary:
	var out := {"acts": [], "boom": 0.0, "load": 0.0, "door": 0.0, "lean": 0.0, "way": 0.0, "fastest": 0.0}
	var boom: Node3D = _hub.yard.boom()
	var lens: Camera3D = _hub.root.get_node("MorningLens")
	var ball: Node3D = _hub.root.get_node("MorningBall")
	var was := Vector3.INF
	var last := ""
	for i in int(seconds / step_s):
		_day.step(step_s)
		var act: String = _day.stirs()
		if act != "" and act != last:
			out.acts.append(act)
		last = act
		out.boom = maxf(out.boom, absf(boom.rotation.y))
		out.load = maxf(out.load, absf((boom.get_node("Load") as Node3D).rotation.z))
		out.door = maxf(out.door, _hub.stove.ajar())
		out.lean = maxf(out.lean, ball.global_basis.y.angle_to(Vector3.UP))
		if i * step_s > 12.0:
			if was.is_finite():
				out.way += was.distance_to(lens.position)
				out.fastest = maxf(out.fastest, was.distance_to(lens.position) / step_s)
			was = lens.position
	return out


func _once_each(acts: Array) -> bool:
	return acts.all(func(act): return acts.count(act) == 1)


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or not _game.gameplay_ready():
		await process_frame
	await process_frame
	_hub = _game.camp_hub
	_day = _game.camp_morning
	_t.check("without Camp there is no scene, and nobody waits for one", not _begin(1) and not _day.playing())
	_hub.ensure_built()
	await process_frame

	var yard = _hub.yard
	var before := [yard.cup.transform, yard.tins[0].transform, yard.tins[1].transform]
	var lamp: Light3D = _hub.lamps.of("moss")
	var lamp_was := [lamp.position, lamp.light_energy, lamp.light_color, lamp.shadow_enabled]
	var lamps := [0]
	for hz: float in [60.0, 90.0, 120.0]:
		var most := [0.0]
		var holes := []
		_t.check("it plays (%d Hz)" % hz, _begin(7) and _day.playing())
		_t.check("and not twice at once (%d Hz)" % hz, not _day.play(8, _game.flow.classes[0], Callable()))
		var s := _through(hz, func():
			most[0] = maxf(most[0], yard.cup.transform.basis.get_rotation_quaternion().angle_to(before[0].basis.get_rotation_quaternion()))
			lamps[0] = maxi(lamps[0], _lamps_lit())
			if holes.is_empty() or holes[-1] != _holes():
				holes.append(_holes()))
		_t.check("the whole start stays under twelve seconds (%d Hz)" % hz, s + LAUNCH_S < 12.0 and s > 6.0, "%.2f s" % s)
		_t.check("the cup shook (%d Hz)" % hz, most[0] > 0.01, "%.4f rad" % most[0])
		_t.check("the card has six holes and then seven (%d Hz)" % hz, holes.slice(-2) == [6, 7], str(holes))
		_t.check("whoever begins the run is asked once (%d Hz)" % hz, _calls == 1)
		_t.check("the lent lamp burns as the last shot wants it (%d Hz)" % hz, is_equal_approx(lamp.light_energy, _day.SHOTS["ball"].energy), "%.2f" % lamp.light_energy)
		_day.leave()
		await process_frame
	_t.check("never more than six lamps burn", lamps[0] <= 6 and lamps[0] > 0, "%d" % lamps[0])

	for hz: float in [60.0, 120.0]:
		_begin(20, true)
		var s := _through(hz)
		_t.check("the short one rolls in two seconds (%d Hz)" % hz, s <= 2.0, "%.2f s" % s)
		var ball: Node3D = _hub.root.get_node("MorningBall")
		var tins := ball.find_children("*lunch_tin*", "Node3D", true, false).filter(func(n): return n is MeshInstance3D and n.is_visible_in_tree())
		_t.check("with both tins in the ball (%d Hz)" % hz, tins.size() == 2, "%d" % tins.size())
		_t.check("and twenty holes in the card (%d Hz)" % hz, _holes() == 20, "%d" % _holes())
		_day.leave()
		await process_frame
	_begin(21, true)
	_through(60.0)
	_t.check("a full card makes room for a new one", _holes() == 1, "%d" % _holes())
	_day.leave()
	await process_frame

	_begin(3)
	_press(_key())
	_t.check("the key that chose the pilot does not end it", _calls == 0)
	for i in 90:
		_day.step(1.0 / 60.0)
	_press(_key(true))
	_t.check("a held key does not end it", _calls == 0)
	_press(_key())
	_t.check("a key ends it at once", _calls == 1 and _day.playing())
	_press(_key())
	_t.check("and only once", _calls == 1)
	_t.check("its picture stays until somebody covers it", not _game.camera.cam.current)
	_day.leave()
	await process_frame
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_B
	pad.pressed = true
	_begin(3)
	for i in 40:
		_day.step(1.0 / 60.0)
	_press(pad)
	_t.check("a button does too", _calls == 1)
	_day.leave()
	await process_frame

	var had = _game.presentation.title_stage
	for hz: float in [20.0, 60.0, 144.0]:
		var title := Title.new()
		_game.presentation.title_stage = title
		_begin(3)
		var black: ColorRect = _day.get_node("CampMorningDark").get_child(0)
		var lit := 0
		var gone_in_light := false
		var dark_s := 0.0
		while not _day.stands() and lit < 2000:
			var stood := title.active
			_day.step(1.0 / hz)
			lit += int(title.active and black.modulate.a == 0.0)
			gone_in_light = gone_in_light or stood and not title.active and black.modulate.a < 0.8
			dark_s += 1.0 / hz if black.modulate.a > 0.5 else 0.0
		_t.check("Camp gets ready behind the title's living picture (%.0f Hz)" % hz, lit > 6 and lit < 40, "%d frames" % lit)
		_t.check("which goes under the dark (%.0f Hz)" % hz, not title.active and not gone_in_light and _day.covers())
		_t.check("and it is dark for a moment only (%.0f Hz)" % hz, dark_s <= DARK_LIMIT_S, "%.2f s" % dark_s)
		_day.leave()
		_t.check("then the title may come back (%.0f Hz)" % hz, title.active)
		_game.presentation.title_stage = had
		await process_frame
		_game.presentation.title_stage = title
		_begin(3)
		for i in 3:
			_day.step(1.0 / hz)
		_t.check("whoever ends it while it still gets ready never lost the title (%.0f Hz)" % hz, _day.up() and not _day.covers() and title.active)
		_day.leave()
		_game.presentation.title_stage = had
		title.free()
		await process_frame

	var step_s := 1.0 / Engine.physics_ticks_per_second
	for pressed: bool in [false, true]:
		var way := "after a key" if pressed else "at the end"
		var ready := [false]
		_calls = 0
		_day.play(3, _game.flow.classes[0], func(): _calls += 1, false, func() -> bool: return not ready[0])
		_day.set_process(false)
		while not _day.stands():
			_day.step(step_s)
		if pressed:
			_day.skip()
		var life := _watch(45.0, step_s)
		var ball: Node3D = _hub.root.get_node("MorningBall")
		var stood := ball.global_position
		_t.check("while the park is not there the ball waits in Camp (%s)" % way, _calls == 0 and _day.shot() == "ball" and _day.playing())
		_t.check("with the line that says why (%s)" % way, _day.get_node("CampMorningDark/WaitLine").visible)
		for i in 30:
			_day.step(step_s)
		_t.check("and does not move (%s)" % way, stood.is_equal_approx(ball.global_position))
		_t.check("meanwhile each thing in Camp stirs once before any does again (%s)" % way, life.acts.size() >= 4
				and _once_each(life.acts.slice(0, 4)) and not range(1, life.acts.size()).any(func(k): return life.acts[k] == life.acts[k - 1]), str(life.acts))
		_t.check("the crane turns over its heap and its load swings (%s)" % way, life.boom > 0.15 and life.boom < 0.6 and life.load > 0.01 and life.load < 0.3,
				"%.2f and %.3f rad" % [life.boom, life.load])
		_t.check("the stove's door swings, and the ball leans under its pilot (%s)" % way, life.door > _hub.stove.HANGS + 0.2 and life.lean > 0.01 and life.lean < 0.06,
				"%.2f and %.3f rad" % [life.door, life.lean])
		_t.check("the lens goes round slowly (%s)" % way, life.way > 1.5 and life.fastest < 0.8, "%.1f m, at most %.2f m/s" % [life.way, life.fastest])
		ready[0] = true
		var s := 0.0
		while _calls == 0 and s < 5.0:
			_day.step(step_s)
			s += step_s
		_t.check("then the run begins (%s)" % way, _calls == 1 and s < (0.1 if pressed else 1.4), "%.2f s" % s)
		_t.check("%s (%s)" % ["at once" if pressed else "with the ball rolling off", way], pressed or ball.global_position.distance_to(stood) > 1.0)
		_day.leave()
		await process_frame

	var boom: Node3D = _hub.yard.boom()
	_t.check("the crane hangs as it did, and no lamp is dim", boom.basis.is_equal_approx(Basis.IDENTITY) and boom.get_node("Load").basis.is_equal_approx(Basis.IDENTITY)
			and _hub.lamps.dip == 0.0)
	MotionPrefs.reduced_motion = true
	_calls = 0
	_day.play(3, _game.flow.classes[0], func(): _calls += 1, false, func() -> bool: return true)
	_day.set_process(false)
	while not _day.stands():
		_day.step(step_s)
	_day.skip()
	for i in int(3.0 / step_s):
		_day.step(step_s)
	var still := _watch(30.0, step_s)
	_t.check("with reduced motion the ball waits in a picture that stands still", _day.playing() and still.acts.is_empty() and still.way < 0.01 and still.boom == 0.0, str(still))
	_day.leave()
	MotionPrefs.reduced_motion = false
	await process_frame

	var there := [false]
	_calls = 0
	_day.play(3, _game.flow.classes[0], func(): _calls += 1, false, func() -> bool: return not there[0])
	_day.set_process(false)
	while not _day.stands():
		_day.step(step_s)
	there[0] = true
	_day.step(step_s)
	_t.check("a park that is there before the scene is over is not kept waiting", _calls == 1)
	_day.leave()
	await process_frame

	await _an_early_key()
	await _first_start_waits_for_park()

	Wishes.bring_home(_game.ctx.profile, "pylon_engineer")
	var stands = _hub.root.get_node("Wishes")
	stands.settle()
	var post: Node3D = stands.post_of("pylon_engineer")
	_begin(3)
	for i in 40:
		_day.step(1.0 / 60.0)
	_t.check("no wish's post stands in the picture", post != null and not post.visible)
	_day.leave()
	await process_frame
	_t.check("it stands in Camp again afterwards", post.visible)

	_t.check("cup and tins are back", [yard.cup.transform, yard.tins[0].transform, yard.tins[1].transform] == before
		and yard.tins[0].visible and yard.tins[1].visible)
	_t.check("the lamp hangs over the counter again", [lamp.position, lamp.light_energy, lamp.light_color, lamp.shadow_enabled] == lamp_was)
	_t.check("Camp is dark, the ball gone and the menu back", not _hub.root.visible and not _hub.root.has_node("MorningBall") and _game.screens.visible)
	_t.check("the player's lens sees", _game.camera.cam.current)
	_t.check("no beat falls outside a stage any more", not _game.ctx.deep_beat.in_scene and not _game.ctx.deep_beat.falling())
	_first_start(false)
	_first_start(true)
	await process_frame
	_hub.enter_walk()
	_t.check("in a walk it does not play", not _begin(4))
	_hub.leave_walk()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


# A key at any step before the first picture: Camp comes all the same, and the ball waits in it.
func _an_early_key() -> void:
	for titled: bool in [true, false]:
		var stage = _game.presentation.title_stage
		if not titled:
			_game.presentation.title_stage = null
		var lost: Array[int] = []
		var at := 0
		var before := true
		while before and at < 200:
			_day.play(3, _game.flow.classes[0], func(): _calls += 1, false, func() -> bool: return true)
			_day.set_process(false)
			for i in at:
				_day.step(0.05)
			before = not _day.seen()
			_day.skip()
			for i in 60:
				_day.step(0.05)
			if not _day.covers() or _day.shot() != "ball" or not _day.stands():
				lost.append(at)
			_day.leave()
			at += 1
		_t.check("a key before the first picture still leads to the ball by the stove (%s)" % ("over the title" if titled else "in the dark"),
				lost.is_empty() and at > 5, "%d steps tried, lost at %s" % [at, lost])
		_game.presentation.title_stage = stage
	await process_frame


# On a first start, Game waits for the park rather than Camp's patience timeout, and when Camp is ready it holds the ball by the fire until the park arrives.
func _first_start_waits_for_park() -> void:
	var loading := LoadingGame.new()
	loading.test_mode = true
	loading.table = "park"
	root.add_child(loading)
	while loading.flow == null or not loading.gameplay_ready():
		await process_frame
	await process_frame
	loading.first_draws = FirstDraws.new()
	loading.add_child(loading.first_draws)
	loading.comes = true
	loading.flow.press_start()
	await process_frame
	loading.pick_pilot(0)
	loading.age_morning_wait(20000)
	_t.check("first start: while the park loads and Camp is not built yet, Play waits on the roster", loading.play_pending()
		and not loading.morning_playing() and loading.taken == 0)
	loading.comes = false
	loading.age_morning_wait(0)
	_t.check("first start: once the park is there and Camp waited too long, the run begins without Camp", not loading.play_pending()
		and not loading.morning_playing() and loading.taken == 1)

	loading.taken = 0
	loading.camp_hub.ensure_built()
	await process_frame
	loading.comes = true
	loading.pick_pilot(0)
	_t.check("first start: Camp is shown when built before the park is there", loading.morning_playing() and loading.taken == 0)
	var frames := 0
	while not loading.camp_morning.stands() and frames < 240:
		await process_frame
		frames += 1
	loading.camp_morning.skip()
	for i in 10:
		await process_frame
	_t.check("first start: a key ends the telling, and the ball waits by the fire", loading.camp_morning.shot() == "ball"
		and loading.morning_playing() and loading.taken == 0)
	loading.comes = false
	frames = 0
	while loading.taken == 0 and frames < 120:
		await process_frame
		frames += 1
	_t.check("first start: the park is there and the run begins", loading.taken == 1)
	loading.camp_morning.leave()

	# Nobody presses a key, and the driver finds new work as soon as the ball rolls.
	loading.taken = 0
	loading.comes = true
	await process_frame
	loading.pick_pilot(0)
	frames = 0
	while not loading.camp_morning.stirs() and frames < 1500:
		await process_frame
		frames += 1
	loading.comes = false
	for i in 20:
		await process_frame
	loading.comes = true
	frames = 0
	while loading.taken == 0 and frames < 240:
		await process_frame
		frames += 1
	_t.check("first start: a park that was there once lets the run begin", loading.taken == 1, "%d frames" % frames)
	loading.camp_morning.leave()
	loading.first_draws.finish()
	loading.first_draws = null
	loading.queue_free()
	await process_frame
