extends SceneTree

# On the hand-built ball the parts a player picked up stay in sight: they stand on the level ring
# while the shell under them rolls. The heat the game draws as a glowing ball round the player goes to the
# steel of the opening, never red, and the glowing ball is not drawn over the paint.

const Accretion := preload("res://src/build/accretion.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const Parts := preload("res://src/build/parts.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

const HELD := 9
const SETTLE_S := 1.2

var checks := T.new("craft_ball_parts_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mount := Node3D.new()
	root.add_child(mount)
	var shell := Node3D.new()
	mount.add_child(shell)
	var core := MeshInstance3D.new()
	core.name = "HeroCore"
	mount.add_child(core)
	var pod := Node3D.new()
	pod.name = "HeroPod"
	mount.add_child(pod)
	var held := Accretion.new()
	shell.add_child(held)
	held.setup()
	CraftBall.take_over({"core": core, "pod": pod, "pilot": "pylon_engineer"})
	held.show_build(3.0, Parts.ids().slice(0, HELD), [])
	await _roll(shell, core)
	_look(held, "picked up before the roll")
	held.show_build(3.0, Parts.ids().slice(0, HELD + 1), [])
	await _roll(shell, core)
	_look(held, "one more picked up on the way")
	checks.check("the last part counts too", held.piece_count() == HELD + 1, str(held.piece_count()))
	await _heat(mount, core)
	mount.free()
	quit(checks.verdict())


func _heat(mount: Node3D, core: MeshInstance3D) -> void:
	var coat := ShaderMaterial.new()
	coat.shader = CraftBall.SHELL
	core.mesh = BoxMesh.new()
	core.material_override = coat
	var glow := MeshInstance3D.new()
	var light := ShaderMaterial.new()
	light.shader = Shader.new()
	light.shader.code = "shader_type spatial;\nuniform float heat;\nuniform vec4 rim : source_color;\nvoid fragment() { ALBEDO = rim.rgb * heat; }"
	light.set_shader_parameter("heat", 0.6)
	light.set_shader_parameter("rim", Palette.HAZARD)
	glow.material_override = light
	glow.add_to_group("ball_heat")
	root.add_child(glow)
	await _wait(SETTLE_S)
	checks.check("a ball nobody rolls takes no heat", glow.layers == 1 and coat.get_shader_parameter("heat") == null, str(coat.get_shader_parameter("heat")))
	var rolled := Node3D.new()
	rolled.name = "RollGlass"
	mount.add_child(rolled)
	await _wait(SETTLE_S)
	var colour = coat.get_shader_parameter("heat_colour")
	checks.check("the steel takes the heat", is_equal_approx(float(coat.get_shader_parameter("heat")), 0.6), str(coat.get_shader_parameter("heat")))
	checks.check("hot steel is not the red of a warning", colour is Color and colour.g >= colour.r * 0.69, str(colour))
	checks.check("no glowing ball lies over the paint", glow.layers == 0, str(glow.layers))
	glow.visible = false
	await _wait(0.1)
	checks.check("the steel cools with it", is_zero_approx(float(coat.get_shader_parameter("heat"))), str(coat.get_shader_parameter("heat")))
	core.get_parent().get_node("HeroPod").free()
	checks.check("another ball gets its glow back", glow.layers == 1, str(glow.layers))
	glow.free()


func _wait(seconds: float) -> void:
	while seconds > 0.0:
		await process_frame
		seconds -= root.get_process_delta_time()


func _roll(shell: Node3D, core: Node3D) -> void:
	var left := SETTLE_S
	while left > 0.0:
		await process_frame
		var step := root.get_process_delta_time()
		left -= step
		shell.rotate_x(step * 9.0)
		core.rotate_x(step * 9.0)
		BallLooks.ride(CraftBall.LOOK, shell)
	await process_frame


# The old shell cuts away whatever faces the camera, so that the pilot shows. A part on the ring hides nobody.
func _has_window(view: MeshInstance3D) -> bool:
	if view == null or view.mesh == null:
		return false
	for i in view.mesh.get_surface_count():
		var mat := view.get_active_material(i) as ShaderMaterial
		if mat != null and mat.get_shader_parameter("window") != null:
			return true
	return false


func _look(held: Node3D, when: String) -> void:
	var hidden := 0
	var cut := 0
	var astray := 0.0
	var places: Array[Vector3] = []
	for piece: Node3D in held.pieces():
		for view: VisualInstance3D in piece.find_children("*", "VisualInstance3D", true, false):
			hidden += int(view.layers == 0 or not view.is_visible_in_tree())
			cut += int(_has_window(view as MeshInstance3D))
		var at := piece.global_position
		astray = maxf(astray, maxf(absf(at.y - CraftBall.RING_Y), absf(Vector2(at.x, at.z).length() - CraftBall.RING_R)))
		places.append(at)
	checks.check("%s: all parts are drawn" % when, not places.is_empty() and hidden == 0, "%d parts, %d views hidden" % [places.size(), hidden])
	checks.check("%s: no part is cut open toward the camera" % when, cut == 0, "%d views carry the old shell's window" % cut)
	checks.check("%s: they stand on the level ring" % when, astray < 0.01, "%.3f m off" % astray)
	var nearest := INF
	for i in places.size():
		for j in i:
			nearest = minf(nearest, places[i].distance_to(places[j]))
	checks.check("%s: each has a place of its own" % when, nearest > 0.2, "%.3f m apart" % nearest)
