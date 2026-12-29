extends SceneTree

# The start of a day in Camp (camp_morning.gd):
#   - it says no while Camp does not stand, so that the run starts without it;
#   - the long one is over soon enough to leave the launch its second and a half before twelve, the short one in
#     two seconds, on a slow and a fast screen alike;
#   - the cup shakes on both blows of the deep beat, the card gets one hole more, two tins lie in the ball;
#   - Camp never burns more than its six lamps for it;
#   - any key or button ends it, a held one and one pressed for the menu do not;
#   - while the title's picture stands it gets ready behind it, and the dark between the two is short;
#   - on a computer's first start, when the park is covered while shaders compile, the scene is seen all the same;
#   - afterwards everything it moved is back, and the player's lens sees again.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")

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
