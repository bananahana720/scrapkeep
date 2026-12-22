extends Node3D

# The hand-built ball: two rims and a keel roller turn with the roll about the pilot's own left-right axle;
# the glass dome, the hull with its cowl doors and the weapon ring stay level. It sits under the pod of the
# old shell and takes the place of everything that shell draws, while the shell's nodes stay where the game
# looks for them.

const Surface := preload("res://src/presentation/character_surface.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const METAL := preload("res://assets/shaders/character_metal.gdshader")
const GLASS := preload("res://assets/shaders/character_glass.gdshader")
const FAR_GLASS := preload("res://assets/shaders/character_glass_far.gdshader")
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
const DOORS := 10
const DOOR_RATE := 9.0
const ARM_RATE := 14.0
const ARM_FOLDED := deg_to_rad(155.0)
const KEEL_RATIO := 3.8
const LAMP := Vector3(1.0, 0.80, 0.55) * 1.5
const LAMP_AT := Vector3(0.0, 0.865, 0.02)
const SWEEP_S := 0.5

# How far all cowl doors stand open together: 0 shut for a roll, 1 wide.
var open := 0.0
# Set while the line holds something; the arm then points at it.
var held_at := Vector3.INF

var _rolling: Node3D
var _turning: Array[Node3D] = []
var _hull: ShaderMaterial
var _keel: Node3D
var _doors := PackedFloat32Array()
var _wanted := PackedFloat32Array()
var _door_at: Array[Vector3] = []
var _sweep := 0.0
var _pod: Node3D
var _hook: Node3D
var _arm: Node3D
var _claw: Node3D
var _gun: Node3D
var _last := Basis.IDENTITY


static func worn(look: String, pilot: String) -> bool:
	return look == LOOK and KITS.has(pilot) and ResourceLoader.exists(BALL % KITS[pilot])


# For parts outside the ball that would repeat what it already carries, such as the bolted-on line launcher.
static func worn_in(ctx) -> bool:
	var tuning = ctx.get("tuning") if ctx != null else null
	var player = ctx.get("player") if ctx != null else null
	var class_def = player.get("class_def") if player != null else null
	return tuning != null and class_def != null and worn(tuning.option(Tuning.BALL_LOOK_KEY), String(class_def.id))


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
	Surface.dress(model, art, {"fur": {"lamp": LAMP, "lamp_at": LAMP_AT}, "gear": {"lamp": LAMP, "lamp_at": LAMP_AT}})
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
		view.set_meta("no_ink", true)
		if view.name == &"Glass":
			view.material_override = glass()
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var mat := metal(view.name in [&"Level", &"Hull"])
		view.material_override = mat
		if view.name == &"Rims":
			_turning.append(view)
		elif view.name == &"Hull":
			_hull = mat
	_keel = model.find_child("Keel", true, false) as Node3D
	_door_at = hang_doors(_hull, model)
	_doors.resize(DOORS)
	_wanted.resize(DOORS)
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
	if _rolling != null and _rolling.is_inside_tree():
		_last = _rolling.global_basis.orthonormalized()


static func metal(lamplit: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = METAL
	mat.set_shader_parameter("detail", DETAIL)
	mat.set_shader_parameter("detail_normal", DETAIL_NORMAL)
	mat.set_shader_parameter("lamp_at", LAMP_AT)
	mat.set_shader_parameter("lamp", LAMP if lamplit else Vector3.ZERO)
	return mat


# The far side draws first, so the pilot stands between it and the near side.
static func glass() -> ShaderMaterial:
	var far := ShaderMaterial.new()
	far.shader = FAR_GLASS
	far.render_priority = -1
	far.set_shader_parameter("detail", DETAIL)
	far.set_shader_parameter("lamp_at", LAMP_AT)
	far.set_shader_parameter("lamp", LAMP)
	var near := ShaderMaterial.new()
	near.shader = GLASS
	near.set_shader_parameter("detail", DETAIL)
	far.next_pass = near
	return far


# Reads the hinges the model carries. Each axis is turned so that a positive swing lifts the door outward.
static func hang_doors(mat: ShaderMaterial, model: Node3D) -> Array[Vector3]:
	var pins := PackedVector3Array()
	var axes := PackedVector3Array()
	var at: Array[Vector3] = []
	for n in DOORS:
		var hinge := model.find_child("Door%d" % n, true, false) as Node3D
		var pin := hinge.position if hinge != null else Vector3.ZERO
		var axis := hinge.basis.x.normalized() if hinge != null else Vector3.RIGHT
		if axis.cross(Vector3.DOWN).dot(Vector3(pin.x, 0.0, pin.z)) < 0.0:
			axis = -axis
		pins.append(pin)
		axes.append(axis)
		at.append(pin)
	mat.set_shader_parameter("door_pin", pins)
	mat.set_shader_parameter("door_axis", axes)
	return at


# Opens the cowl on the side a tool comes out of; toward is in the ball's own space.
func lift_door(toward: Vector3, amount: float) -> void:
	var best := 0
	for n in _door_at.size():
		if _door_at[n].normalized().dot(toward) > _door_at[best].normalized().dot(toward):
			best = n
	_wanted[best] = maxf(_wanted[best], amount)


func _process(delta: float) -> void:
	_sweep -= delta
	if _sweep <= 0.0:
		_sweep = SWEEP_S
		_quiet_latecomers()
	basis = _pod.get_meta("bank_local", Basis.IDENTITY)
	_turn()
	_run_carriages(delta)
	_swing_doors(delta)


func _swing_doors(delta: float) -> void:
	var moved := false
	for n in DOORS:
		var next := lerpf(_doors[n], maxf(open, _wanted[n]), 1.0 - exp(-DOOR_RATE * delta))
		moved = moved or absf(next - _doors[n]) > 0.0002
		_doors[n] = next
		_wanted[n] = 0.0
	if moved:
		_hull.set_shader_parameter("door", _doors)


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
	if _keel != null:
		_keel.rotate_x(along * KEEL_RATIO)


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


# The game bolts more of the old look on after the ball is dressed.
func _quiet_latecomers() -> void:
	if is_instance_valid(_rolling):
		for child in _rolling.get_children():
			if child is Node3D and child.name != &"HeroCore":
				child.visible = false
	for view in _pod.find_children("*", "MeshInstance3D", true, false):
		if view.layers != 0 and not _kept(view, _pod):
			_retire(view)
