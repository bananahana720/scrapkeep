extends SceneTree
# smoke: solo timeout=180s fixed-fps=60
# A machine that is gone right before the lens leaves one line round all of it, red while it is about to strike, and none
# round its parts. Drawn, it is measured: nothing of the line lies inside the machine. It needs no park.
# Two more faults show only in a drawn run, so nothing runs them by itself: --plant-every-part turns "the line goes round the
# machine, not round its parts" red, --plant-one-mark "a quiet machine before it hides nothing of its red line".
# PLANT --plant-line-stays -> [plated_brute: whole again, it has no line], [chaser: whole again, it has no line], [boom_tender: whole again, it has no line], [ballast_heavy: whole again, it has no line]
# PLANT --plant-loops -> [plated_brute: no line across the picture when the machine is bigger than it], [chaser: no line across the picture when the machine is bigger than it], [boom_tender: no line across the picture when the machine is bigger than it], [ballast_heavy: no line across the picture when the machine is bigger than it]: a line is drawn however near the machine is
# PLANT --plant-beside -> [plated_brute: cut in half by the side of the picture it has no line], [chaser: cut in half by the side of the picture it has no line], [boom_tender: cut in half by the side of the picture it has no line], [ballast_heavy: cut in half by the side of the picture it has no line]: a line is drawn however little of it is in the picture
# PLANT --plant-blink -> [plated_brute: half out of the picture and swaying, the line does not blink, there before], [plated_brute: half out of the picture and swaying, the line does not blink, not there before]: it goes and comes back at the same share of the machine in the picture

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const KINDS := ["plated_brute", "chaser", "boom_tender", "ballast_heavy"]
const AT := Vector3(0.9, 1.6, 4.6)
# So big that from there they would fill the picture, and then they have no line: they stand this much further back.
const BACK := {"plated_brute": 0.4, "ballast_heavy": 2.4, "boom_tender": 2.4}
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
	# As in the game: where it is put is where it draws from, in the same frame.
	_view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_view.fov = 75.0
	_view.look_at_from_position(Vector3(0.0, 3.2, 9.0), Vector3(0.0, 1.6, 0.0))
	_view.make_current()
	for kind: String in KINDS:
		await _goes_and_comes(kind)
		await _fills_the_picture(kind)
	await _red_where_there_is_a_line()
	if AppShell.headless():
		print("headless: nothing is drawn, the line is not looked at")
	else:
		await _one_line()
		await _against_the_lens()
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
	body.global_position.z -= BACK.get(kind, 0.0)
	body.force_update_transform()
	await process_frame
	var near := NearLens.new()
	if BACK.has(kind):
		near.near_at = Vector2(9.0, 10.0)
	_hold(near, body)
	var parts: Array = body.whole_body().filter(func(part) -> bool: return part.is_visible_in_tree() and not part.top_level)
	_t.check("%s: gone before the lens, there is a line round it" % kind, near.gone(body) and near.lined(body) > 0 and near.lined(body) <= parts.size() and near.line_drawn(body) > 0.95,
		"%d of %d parts, %.2f of the line" % [near.lined(body), parts.size(), near.line_drawn(body)])
	if not T.plant_active("--plant-line-stays"):
		body.global_position = FAR
	body.force_update_transform()
	_hold(near, body)
	_t.eq("%s: whole again, it has no line" % kind, near.lined(body), 0)
	near.clear()
	body.free()


# The lens comes nearer until it is inside. A machine that no longer fits in the picture has no line, also none
# in red: it would run across all of it in loops. One that is seen as a whole has all of its line.
func _fills_the_picture(kind: String) -> void:
	var body = _machine(kind)
	await process_frame
	var box := _box(body)
	var across := 0.0
	var whole := 1.0
	var across_deg := rad_to_deg(2.0 * atan(tan(deg_to_rad(_view.fov) * 0.5) * 16.0 / 9.0))
	var steps := Vector2i.ZERO
	var last := 0.0
	var jump := 0.0
	var near := _near()
	near.near_at = Vector2(50.0, 51.0)
	for i in 121:
		var from := box.get_center() + Vector3(0.12, 0.05, 1.0) * (6.0 - i * 0.05) * box.size.length() / 3.0
		_view.look_at_from_position(from, from + Vector3(-0.02, -0.04, -1.0))
		for frame in 8:
			near.step([body], _view, _ball.at, 1.0 / 60.0)
			if i >= 30:
				jump = maxf(jump, absf(near.line_drawn(body) - last))
			last = near.line_drawn(body)
		if i < 30:
			continue
		var wide := _angle(box, from)
		var drawn := near.line_drawn(body)
		if wide > across_deg:
			across = maxf(across, drawn)
			steps.x += 1
		elif wide < _view.fov * 0.9:
			whole = minf(whole, drawn)
			steps.y += 1
	_t.check("%s: no line across the picture when the machine is bigger than it" % kind, steps.x > 5 and across < 0.08, "%.2f of it in %d places" % [across, steps.x])
	_t.check("%s: seen as a whole it has all of its line" % kind, steps.y > 5 and whole > 0.95, "%.2f of it in %d places" % [whole, steps.y])
	_t.check("%s: the line pales, it does not blink" % kind, jump < 0.2, "%.2f in one picture" % jump)
	if body is Striker:
		body.strikes = true
		_hold(near, body)
		_t.check("%s: about to strike, it has no line across the picture either" % kind, near.kept(body) == Vector2(0.0, 1.0) and near.line_drawn(body) < 0.08, "%.2f of it" % near.line_drawn(body))
		_view.look_at_from_position(box.get_center() + Vector3(0.12, 0.05, 1.0) * 2.2 * box.size.length() / 2.0, box.get_center())
		_hold(near, body)
		_t.near("%s: about to strike and seen as a whole, it has all of its red line" % kind, near.line_drawn(body), 1.0, 0.01)
	# Far enough away to be seen as a whole, but the player looks past it.
	var back := box.get_center() + Vector3(0.0, 0.0, 1.0) * 2.2 * box.size.length() / 2.0
	var beside := 0.0
	for side: float in [-1.0, 1.0]:
		_view.look_at_from_position(back, box.get_center())
		_view.rotate_y(side * deg_to_rad(across_deg * 0.5))
		_hold(near, body)
		beside = maxf(beside, near.line_drawn(body))
	_t.check("%s: cut in half by the side of the picture it has no line" % kind, beside < 0.08, "%.2f of it" % beside)
	# It sways a little just where two thirds of it are in the picture.
	_view.look_at_from_position(back, box.get_center())
	var straight := _view.rotation.y
	var turn := 0.0
	while turn < across_deg and NearLens.share_in_view(box, _view) > 0.66:
		turn += 0.25
		_view.rotation.y = straight + deg_to_rad(turn)
	for held: bool in [true, false]:
		_view.rotation.y = straight + (0.0 if held else deg_to_rad(across_deg))
		_hold(near, body)
		var least := 1.0
		var most := 0.0
		for i in 60:
			_view.rotation.y = straight + deg_to_rad(turn + 2.0 * sin(i * 0.4))
			near.step([body], _view, _ball.at, 1.0 / 60.0)
			least = minf(least, near.line_drawn(body))
			most = maxf(most, near.line_drawn(body))
		_t.check("%s: half out of the picture and swaying, the line does not blink, %s" % [kind, "there before" if held else "not there before"],
			most - least < 0.01, "%.2f to %.2f of it" % [least, most])
	near.clear()
	body.free()
	_view.look_at_from_position(Vector3(0.0, 3.2, 9.0), Vector3(0.0, 1.6, 0.0))


# There are two red lines. Two that stand beside the picture strike first and have none, so the third gets its red.
func _red_where_there_is_a_line() -> void:
	var near := _near()
	near.near_at = Vector2(50.0, 51.0)
	var all: Array[Striker] = []
	for at: Vector3 in [Vector3(-40.0, 1.6, 9.0), Vector3(40.0, 1.6, 9.0), Vector3(0.9, 1.6, 0.0)]:
		var body: Striker = _machine("plated_brute")
		body.global_position = at
		body.force_update_transform()
		all.append(body)
	await process_frame
	for body in all:
		body.strikes = true
		for i in 20:
			near.step(all, _view, _ball.at, 1.0 / 60.0)
	_t.check("two beside the picture strike first: the third, in the picture, has the red line", near.line_drawn(all[2]) > 0.95 and near.kept(all[2]).y > 0.95,
		"%.2f of a line, %.2f red" % [near.line_drawn(all[2]), near.kept(all[2]).y])
	near.clear()
	for body in all:
		body.free()


func _near() -> NearLens:
	var near := NearLens.new()
	if T.plant_active("--plant-loops"):
		near.line_fits = Vector2(-2.0, -1.0)
	if T.plant_active("--plant-beside") or T.plant_active("--plant-loops"):
		near.line_in_view = Vector2(-2.0, -1.0)
	if T.plant_active("--plant-blink"):
		near.line_in_view = Vector2(0.65, 0.65)
	return near


static func _box(body: Node3D) -> AABB:
	var box := AABB()
	for part: GeometryInstance3D in body.whole_body():
		if part.is_visible_in_tree() and not part.top_level:
			var own: AABB = part.global_transform * part.get_aabb()
			box = own if not box.has_surface() else box.merge(own)
	return box


# The widest angle between two corners of it, in degrees. All round, when the eye is inside.
static func _angle(box: AABB, eye: Vector3) -> float:
	if box.has_point(eye):
		return 360.0
	var widest := 0.0
	for i in 8:
		for k in i:
			widest = maxf(widest, rad_to_deg((box.get_endpoint(i) - eye).angle_to(box.get_endpoint(k) - eye)))
	return widest


# Drawn, with the lens at the machine's own skin.
func _against_the_lens() -> void:
	var body: Striker = _machine("plated_brute")
	var box := _box(body)
	for back: float in [0.3, 0.7]:
		var from := box.get_center() + Vector3(0.0, 0.0, box.size.z * 0.5 + back)
		_view.look_at_from_position(from, _ball.at)
		body.visible = false
		var without := await _shot()
		body.visible = true
		var near := _near()
		_hold(near, body)
		var shot := await _shot()
		var line := 0
		for y in shot.get_height():
			for x in shot.get_width():
				line += int(_apart(shot.get_pixel(x, y), without.get_pixel(x, y)) > 0.15)
		_t.check("%.1f m from its skin: no line across the picture is drawn" % back, line == 0, "%d pixels" % line)
		near.clear()
	body.free()
	_view.look_at_from_position(Vector3(0.0, 3.2, 9.0), Vector3(0.0, 1.6, 0.0))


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
