extends SceneTree
# guards: src/ui/moss_bubble.gd _free_seat
# smoke: timeout=120s

const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const KeyRoom := preload("res://src/ui/key_room.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const CameraTuning := preload("res://src/movement/camera_tuning.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Spoken words in a fight never lie over the ball or over the machine it is about to hit.
#   F1  with no machine about, the line is on the picture and off the ball.
#   F2  an ordinary machine (1.2 m) ahead of the ball is never under the drawn words, nor is the ball.
#   F3  a tall one (3 m) ahead is never under them either.
#   F4  a tall one up at the left, where the line would stand, sends it to the other side.
# Each with the camera near (the ball at rest) and far, on two picture sizes. The machine is a stand-in.

const T := preload("res://tests/support/t.gd")
const LINE := "That one has a soft side, so take a good long run up."
const PICTURES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1280, 720)]
const METRES: Array[float] = [4.0, 7.0, 12.0]
const DEGREES: Array[float] = [-35.0, -15.0, 0.0, 15.0, 35.0]

var _t := T.new("talk_off_the_fight_test")
var _game: Game
var _bubble: Control


class Machine extends Node3D:
	var radius := 0.6
	var half_height := 0.6


func _initialize() -> void:
	_run.call_deferred()


# The line taken up afresh, and the box its words are drawn in.
func _say() -> Rect2:
	@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")
	_bubble._clear_line()
	_bubble._present("moss", LINE, 1.0)
	return _words()
	@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")


func _words() -> Rect2:
	@warning_ignore_start("unsafe_property_access", "unsafe_call_argument")
	return Rect2(_bubble.position, Vector2(_bubble.size.x, _bubble._body.y)) if _bubble.visible else Rect2()
	@warning_ignore_restore("unsafe_property_access", "unsafe_call_argument")


func _run() -> void:
	@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_bubble = _game.get_node("Workshop").bubble
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The ball drops in and the camera comes to rest behind it.
	for i in 90:
		await physics_frame
	ClearScreen.now(_game)
	ClearScreen.hold_ball(_game)
	await process_frame
	var ball: Vector3 = _game.player.shown_position()
	var chase := root.get_camera_3d()
	var offset := chase.global_position - ball
	var ahead := (-chase.global_basis.z * Vector3(1, 0, 1)).normalized()
	var lens := Camera3D.new()
	lens.fov = chase.fov
	root.add_child(lens)
	for node in get_nodes_in_group("enemy"):
		node.remove_from_group("enemy")
	var machine := Machine.new()
	root.add_child(machine)
	var tuning: CameraTuning = CameraTuning.live()
	for picture: Vector2i in PICTURES:
		root.size = picture
		root.content_scale_size = picture
		await process_frame
		for arm: float in [tuning.rest_arm, tuning.fast_arm]:
			lens.global_transform = Transform3D(chase.global_basis, ball + offset.normalized() * arm)
			lens.make_current()
			_case(machine, lens, ball, ahead, "%d by %d, arm %.1f m" % [picture.x, picture.y, arm])
	await _narrower()
	machine.free()
	lens.free()
	_game.free()
	quit(_t.verdict())


func _case(machine: Machine, lens: Camera3D, ball: Vector3, ahead: Vector3, where: String) -> void:
	var screen := root.get_visible_rect()
	var ball_box := ScreenRegions.ball_box(lens, ball)
	machine.remove_from_group("enemy")
	var home := _say()
	_t.check("F1 %s: the line is on the picture and off the ball" % where, home.has_area() and screen.encloses(home)
			and ball_box.has_area() and not home.intersects(ball_box), "words %s, ball %s" % [home, ball_box])
	machine.add_to_group("enemy")
	for tall: bool in [false, true]:
		machine.radius = 1.0 if tall else 0.6
		machine.half_height = 1.5 if tall else 0.6
		var under: Array[String] = []
		var seen := 0
		for metres: float in METRES:
			for degrees: float in DEGREES:
				var way := ahead.rotated(Vector3.UP, deg_to_rad(-degrees))
				machine.global_position = ball + way * metres + Vector3.UP * (machine.half_height - Tuning.RADIUS)
				var box := KeyRoom.box_of(lens, machine)
				var words := _say()
				var at := "%.0f m %.0f deg" % [metres, degrees]
				seen += int(box.intersects(screen))
				if not words.has_area() or words.intersects(box) or words.intersects(ball_box):
					under.append("%s: words %s, machine %s" % [at, words, box])
		_t.check("%s %s: %s machine is never under the words" % ["F3" if tall else "F2", where, "a tall" if tall else "an ordinary"],
				seen >= 12 and under.is_empty(), "%d on the picture, %d under: %s" % [seen, under.size(), "; ".join(under.slice(0, 3))])
	# On level ground no machine reaches as high as the line. One up on a ledge at the left does.
	machine.global_position = lens.project_position(home.get_center(), lens.global_position.distance_to(ball) + 7.0)
	var high := KeyRoom.box_of(lens, machine)
	var moved := _say()
	_t.check("F4 %s: a tall machine at the left sends the line to the other side" % where, high.intersects(home)
			and home.get_center().x < screen.get_center().x and moved.get_center().x > screen.get_center().x
			and screen.encloses(moved) and not moved.intersects(high) and not moved.intersects(ball_box),
			"machine %s, words before %s, after %s" % [high, home, moved])


# The machine of the last F4 still stands high at the left; bigger text then narrows the picture.
func _narrower() -> void:
	var factor := root.content_scale_factor
	var before := _say()
	var wide := root.get_visible_rect()
	root.content_scale_factor = factor * 1.3
	for i in 2:
		await process_frame
	var screen := root.get_visible_rect()
	var after := _words()
	_t.check("F5 a picture that narrows under a line on the right keeps its words on it", before.get_center().x > wide.get_center().x
			and screen.size.x < wide.size.x and _bubble.visible and screen.encloses(after) and after.get_center().x > screen.get_center().x,
			"picture %s to %s, words %s to %s" % [wide, screen, before, after])
	root.content_scale_factor = factor
