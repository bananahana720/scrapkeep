extends SceneTree

# Renders the ball in the title's cradle as cut-outs for src/ui/cradle_ball.gd, into assets/ui/title/ball.webp and
# ball.json: the shell in several turns, the pod without its pilot, the pilot looking several ways, the shadow in the
# cradle and what of the cradle lies before the ball. All of it is taken from the finished title view, with its light.
# Run it with a drawing Godot after tools/title_view_bake.gd or after a change to the first pilot's ball, then import.

const TitleView := preload("res://src/presentation/title_view.gd")
const PilotShell := preload("res://src/presentation/pilot_shell.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const DIR := "res://assets/ui/title/"
const SIZE := Vector2i(3440, 1440)
const FINER := 2
# As src/presentation/title_stage.gd seats it.
const SEAT_UP := 0.98
const HERO_TURN := 0.32
# How far the shell turns between two pictures, in radians, and how many there are to each side.
const TURN_STEP := 0.1
const TURNS := 5
# Which way the pilot looks: across and up, in radians, and what for.
const LOOKS := {"lens": Vector2(0.0, 0.0), "left": Vector2(0.62, 0.0), "right": Vector2(-0.62, 0.0), "string": Vector2(0.45, 0.34),
	"lamp": Vector2(-0.12, 0.42), "down": Vector2(0.0, -0.30), "gate": Vector2(-0.95, 0.08)}
const SHARES := {"spine_02": 0.2, "neck": 0.3, "head": 0.5}
const SHELL := Rect2i(-340, -340, 680, 680)
const POD := Rect2i(-420, -620, 840, 960)
const PILOT := Rect2i(-230, -270, 460, 560)
const CRADLE := Rect2i(-620, 40, 1000, 460)
const SHADOW := Rect2i(-900, 0, 1800, 480)
# The shadow runs out over so many points towards the edges of its box.
const SOFT := 90
# What the ball covers in the cradle: its own round, and beside that all that lies deeper than this before its middle.
const ROUND := 0.98
const BEFORE_M := 0.45
const WIDE := 3072
const GAP := 4
# What is in `light` and not in `without`, freed from the black it was blended with. For the shadow only how much
# darker it is, for the cradle all that is not `key`.
const CUT := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D light : filter_nearest;
uniform sampler2D without : filter_nearest;
uniform int way = 0;
void fragment() {
	vec4 a = texture(light, UV);
	vec4 b = texture(without, UV);
	vec3 bare = a.a > 0.0 ? a.rgb / a.a : vec3(0.0);
	if (way == 0) { COLOR = vec4(bare, a.a); }
	if (way == 1) { COLOR = vec4(bare, a.a * step(0.02, distance(a, b))); }
	if (way == 2) { COLOR = vec4(vec3(0.0), clamp(1.0 - dot(a.rgb, vec3(1.0)) / max(dot(b.rgb, vec3(1.0)), 0.004), 0.0, 1.0)); }
	if (way == 3) { COLOR = vec4(b.rgb, 1.0 - smoothstep(0.55, 0.75, a.r * a.b * (1.0 - a.g) * 1.6)); }
}
"""
enum { WHOLE, ADDED, DARKER, BEFORE }

var _dir := DIR
var _view: SubViewport
var _middle := Vector2.ZERO
var _cuts: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			_dir = word.trim_prefix("--out=").trim_suffix("/") + "/"
	if DisplayServer.get_name() == "headless":
		push_error("The title's ball needs a rendering device")
		quit(1)
		return
	await _bake()
	quit()


func _bake() -> void:
	_view = SubViewport.new()
	_view.size = SIZE * FINER
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var title := TitleView.new()
	_view.add_child(title)
	title.setup()
	var lens := Camera3D.new()
	lens.environment = title.environment
	title.add_child(lens)
	lens.transform = title.lens
	lens.fov = title.fov
	lens.far = 6000.0
	lens.current = true
	for live in title.find_children("*", "MeshInstance3D", true, false):
		live.visible = live.name == "Picture"
	var at: Vector3 = title.cradle().origin + Vector3.UP * SEAT_UP
	var rails: Vector3 = title.cradle().basis.z
	_middle = lens.unproject_position(at) / FINER
	var metre := (lens.unproject_position(at + rails) / FINER - _middle)
	var deep := (lens.unproject_position(at + title.cradle().basis.x) / FINER - _middle)
	var up := (lens.unproject_position(at + Vector3.UP * 0.5) / FINER - _middle) * 2.0

	var bare := await _shot()
	title.shade([at] as Array[Vector3])
	_add("shadow", await _cut(await _shot(), bare, DARKER), SHADOW, SOFT)
	title.shade([] as Array[Vector3])
	var wall := MeshInstance3D.new()
	wall.mesh = QuadMesh.new()
	wall.mesh.size = Vector2(200.0, 200.0)
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.disable_fog = true
	ink.albedo_color = Color(1.0, 0.0, 1.0)
	wall.material_override = ink
	title.add_child(wall)
	wall.basis = lens.basis
	wall.position = at + lens.basis.z * BEFORE_M
	var body := MeshInstance3D.new()
	body.mesh = SphereMesh.new()
	body.mesh.radius = ROUND
	body.mesh.height = ROUND * 2.0
	body.material_override = ink
	title.add_child(body)
	body.position = at
	_add("cradle", await _cut(await _shot(), bare, BEFORE), CRADLE)
	wall.free()
	body.free()

	title.get_node("Picture").hide()
	_view.transparent_bg = true
	title.environment.background_mode = Environment.BG_CLEAR_COLOR
	title.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	title.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	title.environment.glow_enabled = false
	title.environment.fog_enabled = false
	var ball := Node3D.new()
	title.add_child(ball)
	var pilot_id: String = HeroAssets.DEFAULT_CLASS
	var fitted := PilotShell.seat(ball, PilotShell.key_of(pilot_id), ClassDef.by_id(pilot_id).color)
	ball.position = at
	var way: Vector3 = title.lens.origin - at
	ball.rotation.y = atan2(-way.x, -way.z) + HERO_TURN
	var core: Node3D = fitted.core
	fitted.pod.hide()
	var axis := Vector3.UP.cross(rails).normalized()
	var still: Image
	for i in range(-TURNS, TURNS + 1):
		core.basis = ball.basis.inverse() * Basis(axis, i * TURN_STEP) * ball.basis
		var turned := await _shot()
		if i == 0:
			still = turned
		_add("shell%d" % (i + TURNS), await _cut(turned, turned, WHOLE), SHELL)
	core.basis = Basis.IDENTITY
	fitted.pod.show()
	fitted.pilot.hide()
	var empty := await _shot()
	_add("pod", await _cut(empty, still, ADDED), POD)
	fitted.pilot.show()
	var bones := fitted.pilot.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for look: String in LOOKS:
		_turn_head(bones, LOOKS[look])
		_add("look_" + look, await _cut(await _shot(), empty, ADDED), PILOT)
	_pack({"middle": [_middle.x, _middle.y], "along": [metre.x, metre.y], "deep": [deep.x, deep.y], "up": [up.x, up.y], "turn_step": TURN_STEP, "turns": TURNS})


func _turn_head(bones: Skeleton3D, look: Vector2) -> void:
	bones.reset_bone_poses()
	for bone: String in SHARES:
		var i := bones.find_bone(bone)
		if i < 0:
			continue
		var above := bones.get_bone_global_pose(bones.get_bone_parent(i)).basis.orthonormalized()
		var turn := Basis(Vector3.UP, look.x * SHARES[bone]) * Basis(Vector3.RIGHT, -look.y * SHARES[bone])
		bones.set_bone_pose_rotation(i, (above.inverse() * turn * above).get_rotation_quaternion() * bones.get_bone_pose_rotation(i))


func _shot() -> Image:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	return _view.get_texture().get_image()


func _cut(light: Image, without: Image, way: int) -> Image:
	var press := SubViewport.new()
	press.size = light.get_size()
	press.disable_3d = true
	press.transparent_bg = true
	press.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(press)
	var sheet := ColorRect.new()
	sheet.size = light.get_size()
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = CUT
	ink.set_shader_parameter("light", ImageTexture.create_from_image(light))
	ink.set_shader_parameter("without", ImageTexture.create_from_image(without))
	ink.set_shader_parameter("way", way)
	sheet.material = ink
	press.add_child(sheet)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var out := press.get_texture().get_image()
	press.free()
	out.convert(Image.FORMAT_RGBA8)
	return out


# `box` is measured from the ball's middle, in points of the finished picture.
func _add(label: String, image: Image, box: Rect2i, soft := 0) -> void:
	var from := Vector2i(_middle.round()) + box.position
	var part := image.get_region(Rect2i(from * FINER, box.size * FINER))
	part.fix_alpha_edges()
	part.shrink_x2()
	if soft > 0:
		_run_out(part, soft)
	var used := part.get_used_rect()
	if used.size.x == 0:
		push_error("nothing in the cut-out " + label)
		return
	_cuts.append({"name": label, "image": part.get_region(used), "at": Vector2(from + used.position) - _middle})
	print("TITLE ball ", label, " ", used.size)


func _run_out(part: Image, soft: int) -> void:
	var last := part.get_size() - Vector2i.ONE
	for y in part.get_height():
		for x in part.get_width():
			var edge := mini(mini(x, last.x - x), mini(y, last.y - y))
			if edge < soft:
				var ink := part.get_pixel(x, y)
				ink.a *= smoothstep(0.0, soft, edge)
				part.set_pixel(x, y, ink)


func _pack(facts: Dictionary) -> void:
	var order := _cuts.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.image.get_height() > b.image.get_height())
	var pen := Vector2i.ZERO
	var row := 0
	for cut: Dictionary in order:
		var wants: Vector2i = cut.image.get_size() + Vector2i(GAP, GAP)
		if pen.x + wants.x > WIDE:
			pen = Vector2i(0, pen.y + row)
			row = 0
		cut["from"] = pen
		pen.x += wants.x
		row = maxi(row, wants.y)
	var sheet := Image.create_empty(WIDE, ceili((pen.y + row) / 4.0) * 4, false, Image.FORMAT_RGBA8)
	var cuts := {}
	for cut: Dictionary in _cuts:
		var image: Image = cut.image
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), cut.from)
		cuts[cut.name] = [cut.from.x, cut.from.y, image.get_width(), image.get_height(), cut.at.x, cut.at.y]
	facts["cuts"] = cuts
	sheet.save_webp(_dir + "ball.webp", true, 0.95)
	var file := FileAccess.open(_dir + "ball.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(facts, "\t") + "\n")
	print("TITLE ball sheet ", sheet.get_size())
