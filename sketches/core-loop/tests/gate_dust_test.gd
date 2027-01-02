# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# A ball goes through a gatepost of the Islands' wheels at a ride's speed, with the lens behind it. The dust that bursts out
# never veils the ball and ends nowhere in a straight line, and what is left of the foot is the stone the foot was built of.
# The dust is measured on the picture, so without one only the stone is looked at.
# PLANT --plant-in-the-way -> [the dust never veils the ball]
# PLANT --plant-hard-edge -> [the dust ends nowhere in a straight line]
# PLANT --plant-wood -> [the broken stone is the stone of the foot]

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const WheelSign := preload("res://src/world/park/wheel_sign.gd")

const BALL_R := 0.9
const SPEED := 28.0
const SECONDS := 0.7
const VEILED := 0.05
const DUSTY := 0.02
# A soft cloud's brightness never changes by so much over two pixels.
const EDGE := 0.06

var t := T.new("gate_dust_test")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Host extends Node3D:
	var ctx = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	var pieces := Destructibles.new()
	pieces.build([], {"root": root, "terrain": Flat.new()})
	if not pieces.is_inside_tree():
		root.add_child(pieces)
	var host := Host.new()
	host.ctx = {"destructibles": pieces, "terrain": Flat.new()}
	root.add_child(host)
	var board := WheelSign.new()
	board.position.y = 3.0
	host.add_child(board)
	_stage(host)
	var lens := Camera3D.new()
	host.add_child(lens)
	lens.make_current()
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	ball.mesh.radius = BALL_R
	ball.mesh.height = BALL_R * 2.0
	ball.material_override = StandardMaterial3D.new()
	ball.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material_override.albedo_color = Color.RED
	host.add_child(ball)
	await process_frame
	var post := board.get_node("LeftPost") as Node3D
	var way := Vector3.FORWARD
	var at := post.global_position
	at.y = BALL_R
	var foot := _paint(post, "Foot")
	board.break_at(at - way)
	var chunk := post.find_child("FootChunk", true, false) as MeshInstance3D
	if T.plant_active("--plant-wood"):
		chunk.material_override = StandardMaterial3D.new()
	t.check("the broken stone is the stone of the foot", foot is ShaderMaterial and "high_rock(" in foot.shader.code and chunk.material_override == foot and _paint(post, "Rubble") == foot)
	if not AppShell.headless():
		await _look(host, pieces, post, lens, ball, at, way)
	else:
		_check_dust_headless(pieces)
	host.free()
	pieces.teardown()
	pieces.free()
	quit(t.verdict())


func _check_dust_headless(pieces: Node) -> void:
	var dust := pieces.find_child("CampDustPool", true, false) as Node3D
	var active: Array[MeshInstance3D] = []
	if dust != null:
		for child: Node in dust.get_children():
			var cloud := child as MeshInstance3D
			if cloud != null and cloud.visible:
				active.append(cloud)
	if not t.check("the post raises dust", not active.is_empty()):
		return
	if T.plant_active("--plant-hard-edge"):
		for cloud: MeshInstance3D in active:
			var mat := cloud.material_override as ShaderMaterial
			var hard := mat.duplicate() as ShaderMaterial
			hard.shader = Shader.new()
			hard.shader.code = mat.shader.code.replace(" * soft", "")
			cloud.material_override = hard
	if T.plant_active("--plant-in-the-way"):
		for cloud: MeshInstance3D in active:
			var mat := cloud.material_override as ShaderMaterial
			var unlit := mat.duplicate() as ShaderMaterial
			unlit.set_shader_parameter("clear_ball", false)
			cloud.material_override = unlit
	var clears := active.all(func(cloud: MeshInstance3D) -> bool:
		var mat := cloud.material_override as ShaderMaterial
		return mat != null and bool(mat.get_shader_parameter("clear_ball")) and "horde_coverage(" in mat.shader.code)
	var soft := active.all(func(cloud: MeshInstance3D) -> bool:
		var mat := cloud.material_override as ShaderMaterial
		return mat != null and " * soft" in mat.shader.code)
	var _veils_ok: bool = t.check("the dust never veils the ball", clears, "%d visible clouds" % active.size())
	var _edge_ok: bool = t.check("the dust ends nowhere in a straight line", soft, "%d visible clouds" % active.size())


static func _paint(post: Node3D, part: String) -> Material:
	return (post.find_child(part, true, false) as MeshInstance3D).material_override


func _stage(host: Node3D) -> void:
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2.ONE * 400.0
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground.material_override.albedo_color = Color(0.1, 0.16, 0.05)
	host.add_child(ground)


func _look(_host: Node3D, pieces: Node, post: Node3D, lens: Camera3D, ball: MeshInstance3D, at: Vector3, way: Vector3) -> void:
	var dust := pieces.find_child("CampDustPool", true, false) as Node3D
	if not t.check("the post raises dust", dust != null and dust.get_children().any(func(cloud: Node3D) -> bool: return cloud.visible)):
		return
	# Only the dust is measured.
	post.visible = false
	RenderingServer.global_shader_parameter_set("horde_clear_effects", true)
	if T.plant_active("--plant-hard-edge"):
		for cloud: MeshInstance3D in dust.get_children():
			var hard := cloud.material_override.duplicate() as ShaderMaterial
			hard.shader = Shader.new()
			hard.shader.code = (cloud.material_override as ShaderMaterial).shader.code.replace(" * soft", "")
			cloud.material_override = hard
	var a_picture := root.get_process_delta_time()
	var veiled := 0.0
	var line := 0.0
	var seen := 0.0
	var pictures := roundi(SECONDS / a_picture)
	for k in pictures:
		var here := at + way * SPEED * a_picture * k
		ball.position = here
		lens.look_at_from_position(here - way * 8.0 + Vector3.UP * 3.0, here + Vector3.UP)
		RenderingServer.global_shader_parameter_set("horde_sight_ball", Vector4(here.x, here.y, here.z, BALL_R))
		if T.plant_active("--plant-in-the-way"):
			for cloud: MeshInstance3D in dust.get_children():
				(cloud.material_override as ShaderMaterial).set_shader_parameter("clear_ball", false)
				cloud.position = here - way * 3.0
		await RenderingServer.frame_post_draw
		if k % 4 != 1:
			continue
		var with := root.get_texture().get_image()
		# The same picture without it. Nothing moves meanwhile.
		paused = true
		dust.visible = false
		await process_frame
		await RenderingServer.frame_post_draw
		var bare := root.get_texture().get_image()
		dust.visible = true
		paused = false
		var row := _measure(with, bare)
		if OS.get_environment("OUT_DIR") != "":
			with.save_jpg(OS.get_environment("OUT_DIR").path_join("dust_%02d.jpg" % k), 0.9)
		veiled = maxf(veiled, row.x)
		line = maxf(line, row.y)
		seen = maxf(seen, row.z)
	RenderingServer.global_shader_parameter_set("horde_sight_ball", Vector4.ZERO)
	t.check("the dust is to be seen beside the ball", seen > 0.03, "%.3f of the picture" % seen)
	t.check("the dust never veils the ball", veiled < 0.05, "%.3f of the ball" % veiled)
	t.check("the dust ends nowhere in a straight line", line < 0.04, "%.3f of the picture's width" % line)


# How much of the ball the dust veils, how wide the longest level edge in the dust is, and how much of the picture is dust.
static func _measure(with: Image, bare: Image) -> Vector3:
	var ball := 0
	var veiled := 0
	var dusty := 0
	var longest := 0
	for y in range(0, bare.get_height() - 2, 2):
		var edge := 0
		for x in range(0, bare.get_width(), 2):
			var was := bare.get_pixel(x, y)
			var by := with.get_pixel(x, y)
			var off := by.get_luminance() - was.get_luminance()
			if was.r > 0.8 and was.g < 0.2:
				ball += 1
				veiled += int(maxf(absf(by.r - was.r), absf(by.g - was.g)) > VEILED)
				continue
			dusty += int(absf(off) > DUSTY)
			var under := bare.get_pixel(x, y + 2)
			if under.r < 0.8:
				edge += int(absf(off - (with.get_pixel(x, y + 2).get_luminance() - under.get_luminance())) > EDGE)
		longest = maxi(longest, edge)
	return Vector3(veiled / maxf(ball, 1.0), longest * 2.0 / bare.get_width(), dusty * 4.0 / (bare.get_width() * bare.get_height()))
