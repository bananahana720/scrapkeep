extends SceneTree

# On the hand-built ball the parts a player picked up stay in sight: they stand on the level ring
# while the shell under them rolls.

const Accretion := preload("res://src/build/accretion.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const Parts := preload("res://src/build/parts.gd")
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
	mount.free()
	quit(checks.verdict())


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
