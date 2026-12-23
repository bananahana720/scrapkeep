extends Node3D

# The round shell with a hand-built pilot in it. The game's rolling shell stays and wears a new coat; seat, frame,
# ring, arms, gun and hook are hand-built, stay level, and take the place of everything the shell's level part draws,
# while its nodes stay where the game looks for them.

const Surface := preload("res://src/presentation/character_surface.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const METAL := preload("res://assets/shaders/character_metal.gdshader")
const SHELL := preload("res://assets/shaders/character_shell.gdshader")
const DETAIL := preload("res://assets/textures/characters/craft_metal_d.webp")
const DETAIL_NORMAL := preload("res://assets/textures/characters/craft_metal_n.webp")

const LOOK := "forged"
const NODE_NAME := "CraftBall"
const KITS := {
	"pylon_engineer": "sable",
}
# Values for character_eye.gdshader, by the same short name. What a row leaves out stays as the shader has it.
const EYES := {
	"sable": {"iris_pale": Color(1.0, 0.64, 0.14), "iris_deep": Color(0.50, 0.21, 0.04), "pupil_size": Vector2(0.29, 0.34)},
}
const BALL := "res://assets/models/ball_%s.glb"
const PILOT := "res://assets/models/pilot_%s_craft.glb"
const ART := "res://assets/textures/characters/%s_%s.webp"
const ARM_RATE := 14.0
const ARM_FOLDED := deg_to_rad(155.0)
const LAMP := Vector3(1.0, 0.84, 0.62) * 1.7
const LAMP_AT := Vector3(0.0, 0.80, 0.02)
const FRONT_LAMP := Vector3(1.0, 0.88, 0.70) * 1.5
const FRONT_LAMP_AT := Vector3(0.0, 0.745, -0.30)
const LINING_LAMP := Vector3(1.0, 0.92, 0.78) * 2.6
const SHELL_RADIUS := 0.965
# The pilot model is drawn smaller than it sits. Ears and tail stay inside the shell, with a closed ring of shell round them.
const SEAT_SCALE := 1.04
const SEAT_DROP := -0.058
# Nothing of the pilot comes farther from the middle of the ball than this, in any pose or lean.
const PILOT_REACH := 0.935
# Turns the grips of the old yoke into the places of the two levers.
const GRIPS := Transform3D(Vector3(1.1700, 0.0, 0.0), Vector3.UP, Vector3.BACK, Vector3(0.0, -0.2870, -0.4160))
const SWEEP_S := 0.5
const RING_R := 1.05
const PART_SIZE := 0.62
const BARE := Color(0.42, 0.38, 0.33)
const FITTED := "craft_fitted"
const RARITY_PLATE := "Foot_"
const RING_Y := -0.165

# Set while the line holds something; the arm then points at it.
var held_at := Vector3.INF
# What the pilot's hands hold on to.
var grips := Node3D.new()

var _rolling: Node3D
var _outside: Array[ShaderMaterial] = []
var _pilot: Array[ShaderMaterial] = []
var _shell: Array[ShaderMaterial] = []
var _forged := {}
var _sweep := 0.0
var _pod: Node3D
var _hook: Node3D
var _arm: Node3D
var _claw: Node3D
var _gun: Node3D
var _glow: MeshInstance3D
var _parts: Node3D


static func worn(look: String, pilot: String) -> bool:
	return look == LOOK and KITS.has(pilot) and ResourceLoader.exists(BALL % KITS[pilot])


# For parts outside the ball that would repeat what it already carries, such as the bolted-on line launcher.
static func worn_in(ctx) -> bool:
	var tuning = ctx.get("tuning") if ctx != null else null
	var player = ctx.get("player") if ctx != null else null
	var class_def = player.get("class_def") if player != null else null
	return tuning != null and class_def != null and worn(tuning.option(Tuning.BALL_LOOK_KEY), String(class_def.id))


# Dressed by BallLooks first: that finds each surface's paint, enamel and bands, and the new coat reads them there.
static func take_over(shell: Dictionary) -> Node3D:
	var pod: Node3D = shell.pod
	_coat(shell.core)
	for view in pod.find_children("*", "MeshInstance3D", true, false):
		if not _kept(view, pod):
			_retire(view)
	_retire(pod)
	var ball: Node3D = pod.get_node_or_null(NODE_NAME)
	if ball != null:
		return ball
	ball = new()
	ball.name = NODE_NAME
	pod.add_child(ball)
	ball.build(KITS[shell.pilot], shell.core)
	return ball


static func seat_pilot(pilot: String) -> Node3D:
	var stem: String = KITS[pilot]
	var model := (load(PILOT % stem) as PackedScene).instantiate() as Node3D
	var art := {}
	for kind in ["fur_c", "fur_f", "gear_c", "gear_n", "gear_m"]:
		art[kind] = load(ART % [stem, kind])
	Surface.dress(model, art, {"fur": lamps(), "gear": lamps(), "eye": lamps().merged(EYES.get(stem, {}))})
	seat_in_shell(model)
	for view in model.find_children("*", "MeshInstance3D", true, false):
		view.set_meta("no_ink", true)
	for player: AnimationPlayer in model.find_children("*", "AnimationPlayer", true, false):
		for clip in player.get_animation_list():
			if clip.ends_with("_loop"):
				player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	return model


# On the parts inside, because antics and cards move the pilot's own node.
static func seat_in_shell(model: Node3D) -> void:
	var grown := Transform3D(Basis.from_scale(Vector3.ONE * SEAT_SCALE), Vector3(0.0, SEAT_DROP, 0.0))
	for part in model.get_children():
		if part is Node3D:
			part.transform = grown * part.transform


# Both cabin bulbs as the pilot's surfaces need them, in the space of the model before it is grown.
static func lamps() -> Dictionary:
	var drop := Vector3(0.0, SEAT_DROP, 0.0)
	return {"lamp": LAMP, "lamp_at": (LAMP_AT - drop) / SEAT_SCALE, "front": FRONT_LAMP, "front_at": (FRONT_LAMP_AT - drop) / SEAT_SCALE}


static func _kept(view: Node, pod: Node) -> bool:
	for path in [NODE_NAME, BallLooks.PILOT_NODE]:
		var root := pod.get_node_or_null(path)
		if root != null and root != view and root.is_ancestor_of(view):
			return true
	return false


static func _retire(root: Node) -> void:
	if root is GeometryInstance3D and root.layers != 0:
		root.set_meta("no_ink", true)
		root.layers = 0
		root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# The rolling shell keeps its shape, its paint and the opening that follows the eye; ink and printed dots go.
static func _coat(core: Node3D) -> void:
	var views := core.find_children("*", "MeshInstance3D", true, false)
	views.append(core)
	for view in views:
		var shape := view as MeshInstance3D
		if shape == null or shape.mesh == null:
			continue
		shape.set_meta("no_ink", true)
		for i in shape.mesh.get_surface_count():
			var mat := shape.get_active_material(i) as ShaderMaterial
			if mat == null or mat.shader != BallLooks.CUTAWAY_SHADER_RES:
				continue
			mat.shader = SHELL
			mat.next_pass = null
			mat.set_shader_parameter("detail", DETAIL)
			mat.set_shader_parameter("detail_normal", DETAIL_NORMAL)
			mat.set_shader_parameter("lamp_height", LAMP_AT.y)
			mat.set_shader_parameter("lamp", LINING_LAMP)


func build(stem: String, core: Node3D) -> void:
	_rolling = core
	_pod = get_parent() as Node3D
	var model := (load(BALL % stem) as PackedScene).instantiate() as Node3D
	add_child(model)
	grips.name = "Grips"
	grips.transform = GRIPS
	add_child(grips)
	for view in model.find_children("*", "MeshInstance3D", true, false):
		view.set_meta("no_ink", true)
		var mat := metal(view.name in [&"Seat", &"Frame"])
		view.material_override = mat
		mat.set_shader_parameter("by_side", view.name == &"Frame")
		if view.name != &"Seat":
			_outside.append(mat)
	_hook = model.find_child("Hook", true, false) as Node3D
	_arm = model.find_child("HookArm", true, false) as Node3D
	_claw = model.find_child("HookClaw", true, false) as Node3D
	_gun = model.find_child("Gun", true, false) as Node3D
	for part in [_arm, _claw, model.find_child("HookDrum", true, false)]:
		if part != null:
			part.position -= _hook.position
			part.reparent(_hook, false)
	if _arm != null:
		_arm.rotation.x = ARM_FOLDED


static func metal(lamplit: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = METAL
	mat.set_shader_parameter("detail", DETAIL)
	mat.set_shader_parameter("detail_normal", DETAIL_NORMAL)
	mat.set_shader_parameter("lamp_at", LAMP_AT)
	mat.set_shader_parameter("lamp", LAMP if lamplit else Vector3.ZERO)
	return mat


func _process(delta: float) -> void:
	_sweep -= delta
	if _sweep <= 0.0:
		_sweep = SWEEP_S
		_quiet_latecomers()
		_find_pilot()
		_find_shell()
	basis = _pod.get_meta("bank_local", Basis.IDENTITY)
	if is_instance_valid(_parts):
		_parts.global_transform = global_transform
	_follow_ball()
	_show_loads()
	_show_heat()
	_run_carriages(delta)


func _exit_tree() -> void:
	if is_instance_valid(_glow):
		_glow.layers = 1


func _follow_ball() -> void:
	var middle := global_position
	var size := global_basis.x.length()
	for mat in _outside:
		mat.set_shader_parameter("middle", middle)
		mat.set_shader_parameter("sight", SHELL_RADIUS * size)
	for mat in _pilot:
		mat.set_shader_parameter("middle", middle)
		mat.set_shader_parameter("reach", PILOT_REACH * size)


# The game's own rolling layer knows landings and boosts. It is not drawn here; the shell and its lamps show both.
func _show_loads() -> void:
	var layer := _rolling.get_parent().get_node_or_null("RollGlass") as GeometryInstance3D if is_instance_valid(_rolling) else null
	var landing := Vector4(0.0, 1.0, 0.0, 0.0)
	var boost := 0.0
	if layer != null and layer.visible:
		var airflow = layer.get_instance_shader_parameter("airflow")
		var up = layer.get_instance_shader_parameter("pressure_axis")
		var fittings = layer.get_instance_shader_parameter("fittings")
		if airflow is Vector4 and up is Vector3:
			landing = Vector4(up.x, up.y, up.z, airflow.z)
		if fittings is Vector4:
			boost = fittings.z
	for mat in _shell:
		mat.set_shader_parameter("landing", landing)
		mat.set_shader_parameter("boost", boost)


# The game draws heat as a glowing ball round the shell. Here the steel round the opening glows instead, in the same colour,
# so the paint that shows the rolling stays in sight. Only the ball that is rolled carries it, not the one on a card.
func _show_heat() -> void:
	if not is_instance_valid(_glow):
		var rolled := is_instance_valid(_rolling) and _rolling.get_parent().has_node("RollGlass")
		_glow = get_tree().get_first_node_in_group("ball_heat") as MeshInstance3D if rolled else null
		if _glow == null:
			return
	_glow.layers = 0
	var coat := _glow.material_override as ShaderMaterial
	var heat := 0.0
	var colour := Color.BLACK
	if _glow.visible and coat != null:
		heat = float(coat.get_shader_parameter("heat"))
		colour = coat.get_shader_parameter("rim")
		# Hot steel is amber to white here. Red belongs to what warns the player.
		colour.g = maxf(colour.g, colour.r * 0.70)
	for mat in _shell:
		mat.set_shader_parameter("heat", heat)
		mat.set_shader_parameter("heat_colour", colour)


func _find_shell() -> void:
	_shell.clear()
	if not is_instance_valid(_rolling):
		return
	var views := _rolling.find_children("*", "MeshInstance3D", true, false)
	views.append(_rolling)
	for view in views:
		var shape := view as MeshInstance3D
		if shape == null or shape.mesh == null:
			continue
		for i in shape.mesh.get_surface_count():
			var mat := shape.get_active_material(i) as ShaderMaterial
			if mat != null and mat.shader == SHELL and not _shell.has(mat):
				_shell.append(mat)


func _find_pilot() -> void:
	_pilot.clear()
	var seated := _pod.get_node_or_null(BallLooks.PILOT_NODE)
	if seated == null:
		return
	for view: MeshInstance3D in seated.find_children("*", "MeshInstance3D", true, false):
		for i in view.get_surface_override_material_count():
			var mat := view.get_surface_override_material(i) as ShaderMaterial
			if mat != null and mat.shader in Surface.SHADERS:
				_pilot.append(mat)


# The game already turns one carrier toward the line and one toward the aim; ours run round the ring with them.
func _run_carriages(delta: float) -> void:
	var line := _pod.get_node_or_null("Fairlead") as Node3D
	var ring := _pod.get_node_or_null("WeaponRing") as Node3D
	if _gun != null and ring != null:
		_gun.basis = basis.inverse() * ring.basis.orthonormalized()
	if _hook == null or _arm == null:
		return
	if line != null:
		_hook.basis = basis.inverse() * line.basis.orthonormalized()
	var want := ARM_FOLDED
	if held_at.is_finite():
		var to := _hook.global_transform.affine_inverse() * held_at - _arm.position
		want = clampf(atan2(to.y, -to.z), -1.2, 1.35)
	_arm.rotation.x = lerp_angle(_arm.rotation.x, want, 1.0 - exp(-ARM_RATE * delta))
	_claw.rotation = _arm.rotation
	_claw.visible = not held_at.is_finite()


# The parts somebody picked up on the way stay in sight: they stand on the ring.
func _carry(child: Node) -> Array[Node3D]:
	for node in [child] + child.get_children():
		if node.has_method("stand_on_ring"):
			if node != _parts:
				_parts = node
				_parts.stood_on_ring.connect(_draw_whole)
				_parts.stand_on_ring(RING_R, RING_Y)
			return _parts.pieces()
	return []


# The rolling shell cuts away whatever faces the camera, so that the pilot shows. A part on the ring hides nobody.
func _draw_whole(piece: Node3D) -> void:
	for child in piece.get_children():
		if child.name.begins_with(RARITY_PLATE):
			piece.remove_child(child)
			child.queue_free()
		elif child is Node3D and not child.has_meta(FITTED):
			child.set_meta(FITTED, true)
			child.transform = Transform3D(Basis.from_scale(Vector3.ONE * PART_SIZE), Vector3.ZERO) * child.transform
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		view.set_meta(BallLooks.RIDER_META, true)
		view.set_meta("no_ink", true)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var whole := view.material_override
		view.material_override = null
		for i in view.get_surface_override_material_count():
			view.set_surface_override_material(i, forged(InkOutline.strip(BallLooks.unwindowed(whole if whole != null else view.get_active_material(i)))))


# The same part in worn metal like the ball it hangs on: its own colour, dulled, and no glow without a lamp.
func forged(was: Material) -> Material:
	var base := was as BaseMaterial3D
	if base == null or base.has_meta(FITTED):
		return was
	if not _forged.has(base):
		var mat := base.duplicate() as BaseMaterial3D
		mat.set_meta(FITTED, true)
		mat.next_pass = null
		mat.emission_enabled = false
		mat.albedo_color = base.albedo_color.lerp(BARE, 0.35).darkened(0.15)
		mat.metallic = 0.6
		mat.roughness = 1.0
		mat.roughness_texture = DETAIL
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		mat.normal_enabled = true
		mat.normal_texture = DETAIL_NORMAL
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE * 1.6
		_forged[base] = mat
	return _forged[base]


# The game bolts more of the old look on after the ball is dressed.
func _quiet_latecomers() -> void:
	if is_instance_valid(_rolling):
		_coat(_rolling)
	var mount := _rolling.get_parent() if is_instance_valid(_rolling) else null
	if mount != null:
		for child in mount.get_children():
			# On the choice card the seat hangs on the same node as the rolling shell.
			if child != _rolling and child != _pod and not child.is_ancestor_of(_pod):
				_retire(child)
				var kept: Array[Node3D] = _carry(child)
				for view in child.find_children("*", "GeometryInstance3D", true, false):
					if not kept.any(func(piece): return piece.is_ancestor_of(view)):
						_retire(view)
	for view in _pod.find_children("*", "MeshInstance3D", true, false):
		if view.layers != 0 and not _kept(view, _pod):
			_retire(view)
