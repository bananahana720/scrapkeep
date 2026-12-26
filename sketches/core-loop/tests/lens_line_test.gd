extends SceneTree
# smoke: solo timeout=180s fixed-fps=60
# A machine that is gone right before the lens leaves one line round all of it, red while it is about to strike, and none
# round its parts. Drawn, it is measured: nothing of the line lies inside the machine. It needs no park.
# PLANT --plant-every-part -> [the line goes round the machine, not round its parts] (drawn only: nothing marks where it stands)
# PLANT --plant-one-mark -> [a quiet machine before it hides nothing of its red line] (drawn only: all lines keep out of every machine)
# PLANT --plant-line-stays -> [whole again, it has no line]

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const KINDS := ["plated_brute", "chaser", "boom_tender", "ballast_heavy"]
const AT := Vector3(0.9, 1.6, 4.6)
const FAR := Vector3(0.9, 1.6, -20.0)
# A pixel with the machine this far to all sides of it is inside.
const INSIDE_PX := 14

var _t := T.new("lens_line_test")
var _world := Node3D.new()
var _ball := Ball.new()
var _view := Camera3D.new()


class Ball extends Node3D:
	var at := Vector3.UP

	func shown_position() -> Vector3:
		return at

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class Striker extends "res://src/combat/plated_brute.gd":
	var strikes := false

	func winding_up() -> bool:
		return strikes


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color(0.8, 0.8, 0.8)
	_world.add_child(air)
	_world.add_child(_ball)
	_world.add_child(_view)
	_view.fov = 75.0
	_view.look_at_from_position(Vector3(0.0, 3.2, 9.0), Vector3(0.0, 1.6, 0.0))
	_view.make_current()
	for kind: String in KINDS:
		await _goes_and_comes(kind)
	if AppShell.headless():
		print("headless: nothing is drawn, the line is not looked at")
	else:
		await _one_line()
		await _over_another()
	_world.queue_free()
	await process_frame
	quit(_t.verdict())


func _machine(kind: String):
	var body = Striker.new() if kind == "plated_brute" else BakeWarm.kit_of(kind).new()
	_world.add_child(body)
	body.setup(_ball, null, _world, func() -> bool: return false, 1.0, {"kind": kind})
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.global_position = AT
	body.rotation.y = 0.5
	body.force_update_transform()
	return body


func _hold(near: NearLens, body: Node3D) -> void:
	for i in 40:
		near.step([body], _view, _ball.at, 1.0 / 60.0)


func _goes_and_comes(kind: String) -> void:
	var body = _machine(kind)
	await process_frame
	var near := NearLens.new()
	_hold(near, body)
	var parts: Array = body.whole_body().filter(func(part) -> bool: return part.is_visible_in_tree() and not part.top_level)
	_t.check("%s: gone before the lens, there is a line round it" % kind, near.gone(body) and near.lined(body) > 0 and near.lined(body) <= parts.size(),
		"%d of %d parts" % [near.lined(body), parts.size()])
	if not T.plant_active("--plant-line-stays"):
		body.global_position = FAR
	body.force_update_transform()
	_hold(near, body)
	_t.eq("%s: whole again, it has no line" % kind, near.lined(body), 0)
	near.clear()
	body.free()


func _one_line() -> void:
	ModelKit.set_ball_silhouette(_ball.at, 1.05, true)
	var body: Striker = _machine("plated_brute")
	body.visible = false
	var without := await _shot()
	body.visible = true
	var whole := await _shot()
	var solid := {}
	for y in whole.get_height():
		for x in whole.get_width():
			if _apart(whole.get_pixel(x, y), without.get_pixel(x, y)) > 0.06:
				solid[Vector2i(x, y)] = true
	for strikes: bool in [false, true]:
		var said := "about to strike" if strikes else "quiet"
		var near := NearLens.new()
		var cover := Cover.new()
		body.strikes = strikes
		_hold(near, body)
		if T.plant_active("--plant-every-part"):
			var blind := Shader.new()
			blind.code = "shader_type spatial;\nrender_mode depth_draw_never;\nvoid fragment() { ALPHA = 0.0; }"
			for paint in near.line_paints:
				paint.shader = blind
		cover.present([body], _view.global_position, _ball.at, 1.05, [], near)
		var shot := await _shot()
		var line := 0
		var inside := 0
		var red := 0
		for y in shot.get_height():
			for x in shot.get_width():
				var here := shot.get_pixel(x, y)
				if _apart(here, without.get_pixel(x, y)) <= 0.15:
					continue
				line += 1
				red += int(here.r > here.b + 0.3)
				inside += int([Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN].all(func(way: Vector2i) -> bool: return solid.has(Vector2i(x, y) + way * INSIDE_PX)))
		_t.check("%s: there is a line" % said, line > 400, "%d pixels" % line)
		_t.check("%s: the line goes round the machine, not round its parts" % said, inside < line * 0.05, "%d of %d pixels inside" % [inside, line])
		_t.check("%s: red only before a strike" % said, red > line * 0.7 if strikes else red < line * 0.05, "%d of %d pixels" % [red, line])
		near.clear()
		cover.clear()
	body.free()


# Two machines that are gone lie over each other in the picture. The red line of the smaller one, all of it inside the
# other's outline, is there as if it stood alone; of two that are about to strike each keeps its own.
func _over_another() -> void:
	ModelKit.set_ball_silhouette(_ball.at, 1.05, true)
	var big: Striker = _machine("plated_brute")
	big.global_position = Vector3(0.6, 1.6, 3.2)
	big.force_update_transform()
	var small: Striker = _machine("plated_brute")
	small.scale = Vector3.ONE * 0.45
	small.strikes = true
	small.force_update_transform()
	var alone := await _red([small], [big])
	var quiet := await _red([small, big], [])
	big.strikes = true
	var other := await _red([big], [small])
	var both := await _red([small, big], [])
	_t.check("a small machine about to strike has a red line", alone.size() > 400, "%d pixels" % alone.size())
	for said: Array in [["a quiet machine before it hides nothing of its red line", quiet, alone],
			["of two that are about to strike the one keeps its red line", both, alone], ["and so does the other", both, other]]:
		var kept := (said[2] as Dictionary).keys().filter(func(at: Vector2i) -> bool: return said[1].has(at)).size()
		_t.check(said[0], kept > said[2].size() * 0.97, "%d of %d pixels" % [kept, said[2].size()])
	big.free()
	small.free()


# Where red is drawn when these are gone before the lens and those are not there at all.
func _red(there: Array, away: Array) -> Dictionary:
	for body in there:
		body.visible = true
	for body in away:
		body.visible = false
	var near := NearLens.new()
	var cover := Cover.new()
	for i in 40:
		near.step(there, _view, _ball.at, 1.0 / 60.0)
	_t.check("%d at once are gone" % there.size(), there.all(func(body) -> bool: return near.gone(body) or near.lined(body) > 0))
	if T.plant_active("--plant-one-mark"):
		for paint in near.line_paints:
			paint.render_priority = NearLens.LINE_PRIORITY
			paint.next_pass.render_priority = NearLens.LINE_PRIORITY + 1
			paint.next_pass.next_pass = null
	cover.present(there, _view.global_position, _ball.at, 1.05, [], near)
	var shot := await _shot()
	var red := {}
	for y in shot.get_height():
		for x in shot.get_width():
			var here := shot.get_pixel(x, y)
			if here.r > here.b + 0.3:
				red[Vector2i(x, y)] = true
	near.clear()
	cover.clear()
	return red


func _apart(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))


func _shot() -> Image:
	for i in 3:
		await process_frame
	return root.get_texture().get_image()
