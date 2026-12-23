extends Node3D

# The hand-built ball: two rims and their petals turn with the roll about the pilot's own left-right axle,
# the seat, the lantern yoke and the weapon ring stay level. It sits under the pod of the old shell and takes
# the place of everything that shell draws, while the shell's nodes stay where the game looks for them.

const Surface := preload("res://src/presentation/character_surface.gd")
const METAL := preload("res://assets/shaders/character_metal.gdshader")
const GLASS := preload("res://assets/shaders/character_glass.gdshader")
const DETAIL := preload("res://assets/textures/characters/craft_metal_d.webp")
const DETAIL_NORMAL := preload("res://assets/textures/characters/craft_metal_n.webp")

const LOOK := "forged"
const NODE_NAME := "CraftBall"
const KITS := {
	"pylon_engineer": "sable",
}
const BALL := "res://assets/models/ball_%s.glb"
const PILOT := "res://assets/models/pilot_%s_craft.glb"
const ART := "res://assets/textures/characters/%s_%s.webp"
const PETAL_RATE := 9.0
const ARM_RATE := 14.0
const ARM_FOLDED := deg_to_rad(155.0)

# How far the petals stand open: 0 shut for a roll, 1 wide.
var open := 0.0
# Set while the line holds something; the arm then points at it.
var held_at := Vector3.INF

var _rolling: Node3D
var _turning: Array[Node3D] = []
var _metal: Array[ShaderMaterial] = []
var _pod: Node3D
var _hook: Node3D
var _arm: Node3D
var _claw: Node3D
var _gun: Node3D
var _last := Basis.IDENTITY
var _shown_open := -1.0


static func worn(look: String, pilot: String) -> bool:
	return look == LOOK and KITS.has(pilot) and ResourceLoader.exists(BALL % KITS[pilot])


# Hides what the old shell draws and builds this ball in its place.
static func take_over(shell: Dictionary) -> Node3D:
	var pod: Node3D = shell.pod
	_retire(shell.core)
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
	Surface.dress(model, art)
	for view in model.find_children("*", "MeshInstance3D", true, false):
		view.set_meta("no_ink", true)
	return model


static func _kept(view: Node, pod: Node) -> bool:
	for path in [NODE_NAME, "AnimatedPilot"]:
		var root := pod.get_node_or_null(path)
		if root != null and root != view and root.is_ancestor_of(view):
			return true
	return false


static func _retire(root: Node) -> void:
	var views: Array[Node] = []
	if root.name == &"HeroCore":
		views = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		views.append(root)
	for view in views:
		view.set_meta("no_ink", true)
		view.layers = 0
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func build(stem: String, core: Node3D) -> void:
	_rolling = core.get_parent() as Node3D
	_pod = get_parent() as Node3D
	var model := (load(BALL % stem) as PackedScene).instantiate() as Node3D
	add_child(model)
	for view in model.find_children("*", "MeshInstance3D", true, false):
		var mat := ShaderMaterial.new()
		var clear: bool = view.name == &"Glass"
		mat.shader = GLASS if clear else METAL
		mat.set_shader_parameter("detail", DETAIL)
		if not clear:
			mat.set_shader_parameter("detail_normal", DETAIL_NORMAL)
			_metal.append(mat)
		view.material_override = mat
		view.set_meta("no_ink", true)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if clear else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if String(view.name).begins_with("Rims") or clear:
			_turning.append(view)
	_hook = model.find_child("Hook", true, false) as Node3D
	_arm = model.find_child("HookArm", true, false) as Node3D
	_claw = model.find_child("HookClaw", true, false) as Node3D
	_gun = model.find_child("Gun", true, false) as Node3D
	for part in [_arm, _claw]:
		if part != null:
			part.reparent(_hook, false)
	if _arm != null:
		_arm.rotation.x = ARM_FOLDED
	if _rolling != null and _rolling.is_inside_tree():
		_last = _rolling.global_basis.orthonormalized()


func _process(delta: float) -> void:
	_quiet_old_layers()
	basis = _pod.get_meta("bank_local", Basis.IDENTITY)
	_turn()
	_run_carriages(delta)
	_shown_open = lerpf(_shown_open, open, 1.0 - exp(-PETAL_RATE * delta)) if _shown_open >= 0.0 else open
	for mat in _metal:
		mat.set_shader_parameter("open", Vector2.ONE * _shown_open)


# Only the share of the roll that runs about the axle shows, so a rim never sweeps in front of the pilot.
func _turn() -> void:
	if not is_instance_valid(_rolling) or not _rolling.is_inside_tree():
		return
	var now := _rolling.global_basis.orthonormalized()
	var step := (now * _last.inverse()).get_rotation_quaternion()
	_last = now
	var angle := step.get_angle()
	if angle < 0.00001:
		return
	var along := step.get_axis().dot(global_basis.x.normalized()) * angle
	for part in _turning:
		part.rotate_x(along)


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


func _quiet_old_layers() -> void:
	if not is_instance_valid(_rolling):
		return
	for child in _rolling.get_children():
		if child is Node3D and child.name != &"HeroCore" and child.visible:
			child.visible = false
