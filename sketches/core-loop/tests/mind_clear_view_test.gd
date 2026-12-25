extends SceneTree

const MindRoom := preload("res://src/boss/mind_room.gd")
const MindBelow := preload("res://src/boss/mind_below.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const MindClockHand := preload("res://src/boss/mind_clock_hand.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The Mind's room never covers the ball. A cabinet's cards, burst by a ball at three speeds from eight sides, stay out of
# the line from the camera to the ball for as long as they live, and end by themselves. All that stands or hangs in the
# room and the whole of the clock's hand thin out before they reach the lens. The weight the player is sent to is never
# the one behind the machine, from anywhere on the floor, and the mark on it does not flicker. The red line of a strike
# lies on the ramps too, so all its paint opens round the ball. `-- --plant-closed-line` takes that out again. It opens
# only over the ball itself: `-- --plant-fading-line` lets it go with the iron it lies on, `-- --plant-wide-hole` opens it as wide.
#
# Evidence limit: the camera is a point behind and above the ball, which rolls straight on. Nothing is drawn: of the red
# line only the shader's text is read, and one rule in it worked out.

const TICK := 1.0 / 90.0
const EYE_BACK := 9.0
const EYE_UP := 3.5
const COVER := 0.8
# The machine's body, seen from above.
const MACHINE_R := 2.6
const LAP := 360
# What lies flat on the floor cannot come between the camera and the ball.
const FLAT := 0.2

var _t := T.new("mind_clear_view_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	for speed in [8.0, 14.0, 24.0]:
		var covered := 0
		var burst := 0
		var left := 0
		for side in 8:
			var room := MindRoom.new()
			root.add_child(room)
			room.build()
			var before := room.get_child_count()
			var ahead := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / 8.0)
			var ball: Vector3 = room.cabinets_at()[0] - ahead * (MindRoom.CABINET_REACH - 0.1) + Vector3.UP * 0.6
			burst += room.burst_near(ball, ahead * speed)
			await process_frame
			var cards := room.get_children().slice(before - 1)
			for i in 270:
				ball += ahead * speed * TICK
				room.step(TICK, ball, null)
				var eye := ball - ahead * EYE_BACK + Vector3.UP * EYE_UP
				for card in cards:
					if is_instance_valid(card) and not card.is_queued_for_deletion():
						var near := Geometry3D.get_closest_point_to_segment(card.global_position, eye, ball)
						covered += int(near.distance_to(card.global_position) < COVER)
			left += cards.filter(func(card): return is_instance_valid(card) and not card.is_queued_for_deletion()).size()
			if side == 0:
				_t.check("the cards thin out near the lens (%d m/s)" % speed, cards.size() > 0 and cards.all(_thins_out))
			room.free()
		_t.eq("eight cabinets burst at %d m/s" % speed, burst, 8)
		_t.eq("no card between the camera and the ball at %d m/s" % speed, covered, 0)
		_t.eq("the cards are gone at %d m/s" % speed, left, 0)
	var room := MindRoom.new()
	root.add_child(room)
	room.build()
	var ramps := room.get_children().filter(func(node): return node.name.begins_with("Kicker"))
	_t.eq("four ramps", ramps.size(), MindRoom.KICKERS)
	_t.check("the ramps thin out before they hide the ball", ramps.all(func(ramp): return ramp.find_children("*", "MeshInstance3D", true, false).all(_thins_out)))
	room.hang_weights(true)
	var stands := room.find_children("*", "MeshInstance3D", true, false).filter(func(view): return view.mesh.get_aabb().size.y > FLAT)
	var stays := stands.filter(func(view): return view.material_override.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED).map(func(view): return room.get_path_to(view))
	_t.check("everything that stands or hangs in the room thins out near the lens", stands.size() > MindRoom.KICKERS + MindRoom.CABINETS and stays.is_empty(), "%d parts, not %s" % [stands.size(), stays])
	var below := MindBelow.new()
	root.add_child(below)
	below.build(null, room.cabinet_tops(), DeepBeat.new())
	var cabinet: BaseMaterial3D = room.find_child("TimeCards0", true, false).get_child(0).material_override
	var tins := []
	for view in below.find_children("*", "MeshInstance3D", true, false):
		for surface in view.mesh.get_surface_count():
			if view.get_active_material(surface) is BaseMaterial3D:
				tins.append(view.get_active_material(surface).distance_fade_max_distance)
	_t.check("the tins thin out together with the cabinets they stand on", not tins.is_empty() and tins.all(func(far): return far == cabinet.distance_fade_max_distance), str(tins))
	below.free()
	room.free()
	var hand := MindClockHand.new()
	var views := hand.find_children("*", "MeshInstance3D", true, false)
	_t.check("the clock's hand and its arrows thin out near the lens", views.size() >= 2 and views.all(_thins_out), "%d parts" % views.size())
	hand.free()
	_line()
	_weights()
	quit(_t.verdict())


func _line() -> void:
	var closed := []
	var keys := Threat.Painter.warm_keys().filter(func(key): return key[0] != "crowd")
	for key in keys:
		if not _opens_round_the_ball(Threat.Painter.mark_material(key[0], key[1], key[2], key[3]).shader.code):
			closed.append(key)
	_t.check("the red line on a ramp opens round the ball", keys.size() > 0 and closed.is_empty(), "%d looks, closed %s" % [keys.size(), closed])
	var fading := []
	for paint: String in ["telegraph_mark", "telegraph_batch"]:
		var code := (load("res://assets/shaders/%s.gdshaderinc" % paint) as ShaderInclude).code
		if T.plant_active("--plant-fading-line"):
			code = code.replace("chase_warning(", "chase_coverage(")
		if not "chase_warning(VERTEX, VIEW_MATRIX)" in code or "chase_coverage(" in code:
			fading.append(paint)
	_t.check("red paint does not open with the iron it lies on", fading.is_empty(), "opens %s" % [fading])
	_beside_the_ball()


# A place out of a fight in the pit: the lens over a ramp, the ball rolling past its lower edge. The shader's own rule
# is worked out for paint between the two, on the line of sight and beside it.
func _beside_the_ball() -> void:
	var view := Transform3D(Basis.IDENTITY, Vector3(-15.77, -94.61, 216.46)).looking_at(Vector3(-12.73, -98.44, 224.16)).affine_inverse()
	var ball := view * Vector3(-12.73, -98.44, 224.16)
	var hides := _shader_rule("chase_hides")
	var thin := []
	var shut := []
	for share: float in [0.3, 0.45, 0.6, 0.75, 0.85]:
		if hides.call(ball * share, ball, Tuning.RADIUS) < 0.99:
			shut.append(share)
		for turn in 8:
			var side := Vector3.RIGHT.rotated(Vector3.BACK, turn * TAU / 8.0)
			for off: float in [1.6, 2.5, 3.8]:
				if hides.call(ball * share + side * off * Tuning.RADIUS * share, ball, Tuning.RADIUS) > 0.01:
					thin.append([share, turn, off])
	_t.check("red paint beside the ball stays whole however near the lens", thin.is_empty(), "%d places thin, first %s" % [thin.size(), thin.slice(0, 1)])
	_t.check("red paint over the ball itself opens", shut.is_empty(), "shut at %s" % [shut])


# One function of the shader as the engine reads it, turned into script. It only holds sums, so the words are the same.
func _shader_rule(rule: String) -> Callable:
	var code := (load("res://assets/shaders/chase_clearance.gdshaderinc") as ShaderInclude).code.get_slice("float %s(" % rule, 1).get_slice("\n}", 0)
	if T.plant_active("--plant-wide-hole"):
		code = code.replace("1.18 * chase_size, 1.5 * chase_size", "3.8 / chase_share, 5.15 / chase_share")
	var words := RegEx.create_from_string("(vec3|float) (chase_\\w+)")
	var flat := RegEx.create_from_string("(chase_\\w+)\\.xy")
	code = flat.sub(code, "Vector2($1.x, $1.y)", true)
	var head := words.sub(code.get_slice(") {", 0), "$2", true)
	var body := words.sub(code.substr(code.find(") {") + 3), "var $2", true)
	body = body.replace(") {", "):").replace("\t}", "").replace("||", "or").replace(";", "")
	var script := GDScript.new()
	script.source_code = "static func length(v: Vector2) -> float:\n\treturn v.length()\n\nstatic func rule(%s):%s\n" % [head, body]
	script.reload()
	return Callable(script, "rule")


static func _opens_round_the_ball(code: String) -> bool:
	var include := "res://assets/shaders/telegraph_mark.gdshaderinc"
	if include in code:
		code = (load(include) as ShaderInclude).code
	if T.plant_active("--plant-closed-line"):
		code = code.replace(" * chase_warning(VERTEX, VIEW_MATRIX)", "")
	var drawn := code.substr(code.find("void fragment()"))
	return "lens_fade = smoothstep(lens.x, lens.y, length(VERTEX)) * chase_warning(VERTEX, VIEW_MATRIX)" in drawn and "ALPHA *= a * lens_fade" in drawn


func _weights() -> void:
	var room := MindRoom.new()
	root.add_child(room)
	room.build()
	_t.check("no weight to hook before they hang", room.weight_to_hook(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO) == null)
	room.hang_weights(true)
	for i in 180:
		room.step(TICK, Vector3.RIGHT * 30.0, null)
	for r: float in [12.0, 20.0, 30.0]:
		var behind := 0
		var alone := 0
		var turns := 0
		var last = null
		for k in LAP:
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / LAP)
			# The ball weaves a little on its way round, so a mark without hold would jump to and fro.
			out = out.rotated(Vector3.UP, deg_to_rad(2.0) * sin(k * 1.7))
			var ball := out * r + Vector3.UP
			var eye := out * (r + EYE_BACK) + Vector3.UP * (EYE_UP + 1.0)
			var at = room.weight_to_hook(ball, eye, Vector3.ZERO)
			behind += int(_behind_machine(eye, at.global_position))
			alone += int(_behind_machine(eye, room.weights[0].global_position))
			turns += int(last != null and at != last)
			last = at
		_t.eq("the weight to hook is never behind the machine, %d m out" % r, behind, 0)
		_t.check("planted: a single weight would be", alone > 0, "%d of %d places" % [alone, LAP])
		_t.check("and changes once on each side of a lap, %d m out" % r, turns <= 2, "%d changes" % turns)
	var held: Node3D = room.weights[0]
	for i in 90:
		room.step(TICK, Vector3.RIGHT * 30.0, held)
	_t.check("one weight pulled down draws the other up", held.down() and room.weight_to_hook(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO) == null)
	for i in int((MindRoom.WEIGHT_REST + 1.0) / TICK):
		room.step(TICK, Vector3.RIGHT * 30.0, null)
	_t.check("after a rest both hang again", room.weights.all(func(weight): return weight.hookable()))
	room.free()


static func _behind_machine(eye: Vector3, at: Vector3) -> bool:
	var near := Geometry3D.get_closest_points_between_segments(eye, at, Vector3.DOWN * 20.0, Vector3.UP * 20.0)
	return near[0].distance_to(near[1]) < MACHINE_R


static func _thins_out(view) -> bool:
	var look: BaseMaterial3D = view.material_override
	return look.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED and look.distance_fade_max_distance >= EYE_BACK
