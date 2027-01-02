# PLANT --plant-at-the-foot -> [on a tall piece of the park the spot itself, not its foot]
# PLANT --plant-before-camera -> [the camera moves late in the frame: the key stands where that picture wants it]
extends SceneTree

const AimReticle := preload("res://src/ui/aim_reticle.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")


# From the middle of the mark to the key's edge: the ring's own reach and a little air.
const NEAR_PX := 70.0


# Nothing else is on the screen.
class Bare:
	extends KeyGlyphs

	func _machines(_cam: Camera3D, _ball: Vector3) -> Array[Rect2]:
		return []

	func _find_words() -> Array[Rect2]:
		return []


# The camera is moved to its place in the frame, then the picture is judged.
class Late:
	extends Node
	var does: Callable

	func _init(when: int, what: Callable) -> void:
		process_priority = when
		does = what

	func _process(_delta: float) -> void:
		does.call()


class Controls:
	signal prompt_shown(verb: String)
	var cam: Camera3D
	var ball := Vector3.ZERO

	func in_play() -> bool:
		return true

	func in_set_piece() -> bool:
		return false

	func uses(_verb: String) -> int:
		return 0

	func shown_position() -> Vector3:
		return ball


# Nothing red is on the screen.
class NoRed:
	func rect() -> Rect2:
		return Rect2()

	func rooms() -> Array[Rect2]:
		return []


class Display:
	var stop_warning = null
	var danger_mark := NoRed.new()
	var hurt_mark := NoRed.new()
	var stop_ring := NoRed.new()
	var gauges: Array[Rect2] = []

	func gauge_rects() -> Array[Rect2]:
		return gauges.duplicate()

	func boss_bar_up() -> bool:
		return false


class Play:
	var camera := Controls.new()
	var hud := Display.new()
	var flow := camera
	var player := camera
	var events: Object = camera


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("prompt_space_test")
	var game := Play.new()
	var viewport := SubViewport.new()
	root.add_child(viewport)
	var cam := Camera3D.new()
	game.camera.cam = cam
	viewport.add_child(cam)
	var prompts := KeyGlyphs.new()
	prompts.game = game
	prompts.profile = game.camera
	prompts.new_run()
	for resolution in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		viewport.size = resolution
		var area := viewport.get_visible_rect()
		var centre := area.get_center()
		var aim := Rect2(centre, Vector2.ZERO).grow(AimReticle.meter_radius() + AimReticle.METER_WIDTH)
		for depth in [3.8, 6.0, 12.0]:
			var ball := cam.project_position(centre + Vector2.DOWN * 32.0, depth)
			game.player.ball = ball
			var at := cam.unproject_position(ball)
			var radius := at.distance_to(cam.unproject_position(ball + Vector3.RIGHT))
			var hull := Rect2(at, Vector2.ZERO).grow(radius * 1.30)
			for anchor in [centre, at, Vector2(area.end.x - 4.0, at.y), Vector2(4.0, 4.0), area.end - Vector2(4, 4)]:
				var hook := cam.project_position(anchor, 8.0)
				# One plate at a time: on the thing, or beside the ball.
				for verb in ["harpoon", "interact"]:
					prompts.new_run()
					prompts.step(0.016, {"ready": {verb: true}, "line": "", "charging": false, "mounted": false, "airborne": false, "winching": false,
						"points": {"harpoon": hook, "interact": ball}})
					var rects := prompts.word_rects()
					var clear := rects.size() == 1 and not rects[0].intersects(hull) and not rects[0].intersects(aim) and area.encloses(rects[0])
					t.check("%s clears the hull and sight at %s, %.1f m, hook %s" % [verb, resolution, depth, anchor], clear, str(rects))
	_at_the_foot(t, prompts, game, viewport)
	_beside_its_mark(t, prompts, game, viewport, cam)
	await _after_the_camera(t, game, viewport, cam)
	prompts.free()
	viewport.free()
	quit(t.verdict())


# The ultimate's keys stand at the foot of the picture, in its middle, above a gauge there.
func _at_the_foot(t: T, prompts: KeyGlyphs, game: Play, viewport: SubViewport) -> void:
	viewport.size = Vector2i(1600, 900)
	game.hud.gauges = [Rect2(700.0, 840.0, 200.0, 60.0)]
	for phase: String in KeyGlyphs.ULTIMATE_EXITS:
		prompts.new_run()
		prompts.shown.clear()
		prompts.shown.append(KeyGlyphs.ULTIMATE_EXITS[phase])
		var rect: Rect2 = prompts.word_rects()[0]
		@warning_ignore("return_value_discarded")
		t.check("the %s key stands at the foot, clear of the gauge" % phase, absf(rect.get_center().x - 800.0) < 2.0 and rect.end.y > 780.0 and rect.end.y <= 840.0, str(rect))
	game.hud.gauges = []


# The hook's key belongs to its mark: it stands right beside it wherever neither the ball nor the
# aim is in the way, however these two lie to each other, and does not hop while the mark drifts.
func _beside_its_mark(t, prompts, game, viewport: SubViewport, cam: Camera3D) -> void:
	viewport.size = Vector2i(1600, 900)
	game.player.ball = cam.project_position(Vector2(405.0, 640.0), 9.0)
	var far := []
	for mark: Vector2 in [Vector2(557.0, 376.0), Vector2(700.0, 420.0), Vector2(640.0, 560.0), Vector2(300.0, 420.0), Vector2(1000.0, 470.0), Vector2(1590.0, 500.0)]:
		prompts.new_run()
		var gap := _gap(prompts, cam, mark)
		if gap > NEAR_PX:
			far.append([mark, gap])
	t.eq("the key stands beside the hook's mark", far, [])
	prompts.new_run()
	var hops := 0
	var was := 0.0
	for i in 240:
		var x := 640.0 + i + 6.0 * sin(i * 1.7)
		_gap(prompts, cam, Vector2(x, 450.0))
		var side := signf(prompts.word_rects()[0].get_center().x - x)
		hops += int(was != 0.0 and side != was)
		was = side
	t.check("it changes its side at most twice while the mark crosses the aim", hops <= 2, "%d times" % hops)
	var machine := Node3D.new()
	viewport.add_child(machine)
	machine.global_position = Vector3(2.0, 1.0, -20.0)
	var touched := Vector3(6.0, 2.0, -18.0)
	t.eq("on a machine it takes the ring's place, not the spot the aim touches", KeyGlyphs.hook_mark({"point": touched, "body": machine}), machine.global_position)
	t.eq("on an eye the eye's", KeyGlyphs.hook_mark({"point": touched, "socket": Vector3.ONE}), Vector3.ONE)
	t.eq("on a wall the spot itself", KeyGlyphs.hook_mark({"point": touched}), touched)
	if not T.plant_active("--plant-at-the-foot"):
		machine.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	@warning_ignore("unsafe_method_access")
	t.eq("on a tall piece of the park the spot itself, not its foot", KeyGlyphs.hook_mark({"point": touched, "body": machine}), touched)
	machine.free()


# From the mark to the nearest edge of the key.
func _gap(prompts, cam: Camera3D, mark: Vector2) -> float:
	prompts.step(0.016, {"ready": {"harpoon": true}, "line": "", "charging": false, "mounted": false, "airborne": false, "winching": false,
		"points": {"harpoon": cam.project_position(mark, 20.0)}})
	var rect: Rect2 = prompts.word_rects()[0]
	return mark.distance_to(mark.clamp(rect.position, rect.end))


# The camera backs off from a rock within the frame: the ball it saw before is drawn nowhere.
func _after_the_camera(t: T, game: Play, viewport: SubViewport, cam: Camera3D) -> void:
	viewport.size = Vector2i(1600, 900)
	# As the game's own: it is where it was put, in this same frame.
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var place := cam.global_transform
	game.player.ball = cam.project_position(Vector2(800.0, 536.0), 9.0)
	var hook := cam.project_position(Vector2(838.0, 450.0), 40.0)
	var told := {"ready": {"harpoon": true}, "line": "", "charging": false, "mounted": false, "airborne": false, "winching": false,
		"points": {"harpoon": hook}}
	var prompts := Bare.new()
	var fresh := Bare.new()
	fresh.game = game
	fresh.profile = game.camera
	var events: Node = GameEvents.new()
	game.events = events
	viewport.add_child(prompts)
	prompts.setup(game, game.camera)
	# This test tells it what to say.
	prompts.set_physics_process(false)
	if T.plant_active("--plant-before-camera"):
		prompts.process_priority = 0
	prompts.new_run()
	prompts.step(0.016, told)
	var frames: Array[int] = [0]
	var off := []
	var near := Late.new(-100, func() -> void: cam.global_transform = place.translated_local(Vector3.FORWARD * (4.0 + frames[0] % 3)))
	var back := Late.new(110, func() -> void: cam.global_transform = place.translated_local(Vector3.RIGHT * 0.2 * (frames[0] % 5)))
	var judge := Late.new(2000, func() -> void:
		frames[0] += 1
		fresh.new_run()
		fresh.step(0.016, told)
		if prompts.last_rects().is_empty() or prompts.last_rects() != fresh.word_rects():
			off.append([prompts.last_rects(), fresh.word_rects()]))
	for node: Node in [near, back, judge]:
		viewport.add_child(node)
	for i in 12:
		await process_frame
	var _late := t.check("the camera moves late in the frame: the key stands where that picture wants it", frames[0] >= 10 and off.is_empty(),
		"%d of %d off, first %s" % [off.size(), frames[0], off.slice(0, 1)])
	prompts.free()
	fresh.free()
	events.free()
