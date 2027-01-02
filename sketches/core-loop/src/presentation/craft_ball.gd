extends Node3D

# The round shell with a hand-built pilot in it. The game's rolling shell stays and wears a new coat; seat, frame,
# ring, arms, gun and hook are hand-built, stay level, and take the place of everything the shell's level part draws,
# while its nodes stay where the game looks for them.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const Surface := preload("res://src/presentation/character_surface.gd")
const CarriedThing := preload("res://src/presentation/carried_thing.gd")
const CarrierBank := preload("res://src/presentation/carrier_bank.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const ShadowBody := preload("res://src/presentation/shadow_body.gd")
const Mood := preload("res://src/presentation/craft_mood.gd")
const Wind := preload("res://src/presentation/craft_wind.gd")
const Crests := preload("res://src/presentation/pilot_crests.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const ShellRelief := preload("res://src/presentation/shell_relief.gd")
const RollGlass := preload("res://src/presentation/roll_glass.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const TurnRig := preload("res://src/presentation/turn_rig.gd")
const METAL := preload("res://assets/shaders/character_metal.gdshader")
const DETAIL := preload("res://assets/textures/characters/craft_metal_d.webp")
const DETAIL_NORMAL := preload("res://assets/textures/characters/craft_metal_n.webp")

const LOOK := "forged"
const NODE_NAME := "CraftBall"
const KITS := {
	"pylon_engineer": "sable",
	"runner_gunner": "rivet",
	"remembered_cannon": "cannon",
	"tarn": "tarn",
	"tally": "tally",
	"demolitions_caster": "kest",
	"line_splicer": "patch",
}
# Values for character_eye.gdshader, by the same short name. What a row leaves out stays as the shader has it.
const EYES := {
	"sable": {"iris_pale": Color(1.0, 0.64, 0.14), "iris_deep": Color(0.50, 0.21, 0.04), "pupil_size": Vector2(0.35, 0.41), "iris_size": 0.76, "gaze": Vector2(0.0, 0.07)},
	"rivet": {"iris_pale": Color(0.98, 0.62, 0.16), "iris_deep": Color(0.42, 0.19, 0.05), "pupil_size": Vector2(0.27, 0.30), "iris_size": 0.60, "gaze": Vector2(0.0, -0.02)},
	"cannon": {"iris_pale": Color(0.74, 1.0, 0.90), "iris_deep": Color(0.03, 0.34, 0.33), "eye_white": Color(0.05, 0.09, 0.10), "iris_size": 0.70, "pupil_size": Vector2(0.27, 0.27), "painted": 1.0, "glint": Vector3(-0.15, 0.20, 0.13)},
	"tarn": {"iris_pale": Color(1.0, 0.74, 0.20), "iris_deep": Color(0.48, 0.24, 0.04), "pupil_size": Vector2(0.27, 0.28), "iris_size": 0.66, "gaze": Vector2(0.0, 0.0)},
	"tally": {"iris_pale": Color(0.17, 0.10, 0.06), "iris_deep": Color(0.03, 0.02, 0.015), "pupil_size": Vector2(0.44, 0.46), "iris_size": 0.92, "gaze": Vector2(0.0, 0.0)},
	"kest": {"iris_pale": Color(0.30, 0.15, 0.06), "iris_deep": Color(0.09, 0.035, 0.015), "pupil_size": Vector2(0.40, 0.42), "iris_size": 0.86, "gaze": Vector2(0.0, 0.0)},
	"patch": {"iris_pale": Color(0.16, 0.08, 0.06), "iris_deep": Color(0.05, 0.025, 0.02), "pupil_size": Vector2(0.42, 0.44), "iris_size": 0.90, "gaze": Vector2(0.0, 0.0)},
}
# The far wall behind every pilot, in the colours of actor_ball_cutaway.gdshader: dark, cool and quiet, so that the pilot's
# outline is the strongest thing in the ball. No rolling paint crosses it at any speed; the rim keeps all its colours.
const WALL := {"lining": Color(0.095, 0.180, 0.200), "lining_frame": Color(0.170, 0.290, 0.310), "wall_mark": Color(0.205, 0.335, 0.350)}
# What a pilot wants otherwise, by the same short name.
const WALLS := {
	"cannon": {"lining": Color(0.055, 0.095, 0.17), "lining_frame": Color(0.17, 0.27, 0.36), "wall_mark": Color(0.20, 0.31, 0.44)},
	"patch": {"lining": Color(0.170, 0.275, 0.290), "lining_frame": Color(0.245, 0.375, 0.390), "wall_mark": Color(0.280, 0.420, 0.430)},
}
# The pale stripe in the rolling paint, by the same short name. Without a row it keeps the colour of the ground, as Sable's does.
# Never signal red or orange, nor the amber of the goal lamp.
const STRIPES := {
	"cannon": Color("79c47c"),
	"rivet": Color("b3a2e6"),
	"tarn": Color("8fced8"),
}
# On the choice card the wall stands still and large behind the pilot: how far its marks step back into it there.
const CARD_HUSH := {"cannon": 1.0 / 3.0}
# The plating is made of flat sides that reach this far at their nearest. Cut there, its outline is a circle.
const ROUND_AT := 0.939
const BALL := "res://assets/models/ball_%s.glb"
const PILOT := "res://assets/models/pilot_%s_craft.glb"
const FIGURE_ART := ["fur_c", "fur_f", "gear_c", "gear_n", "gear_m"]
const ART := "res://assets/textures/characters/%s_%s.webp"
const ARM_RATE := 14.0
const ARM_FOLDED := deg_to_rad(155.0)
const LAMP := Vector3(1.0, 0.84, 0.62) * 1.7
const LAMP_AT := Vector3(0.0, 0.80, 0.02)
const FRONT_LAMP := Vector3(1.0, 0.88, 0.70) * 1.5
const FRONT_LAMP_AT := Vector3(0.0, 0.745, -0.30)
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
const GUN_MARKS: Array[String] = ["Emitter_", "LaserMuzzle_"]
# The right arm's tip on the gun's ring.
const GUN_TIP := Vector3(0.19, 1.09, 0.0)
const PART_SIZE := 0.62
const BARE := Color(0.42, 0.38, 0.33)
const FITTED := "craft_fitted"
const RARITY_PLATE := "Foot_"
const RING_Y := -0.165
# Speeds between which the crisp rolling coat fades in over the same paint on the plating.
const COAT_SHOWS := Vector2(0.3, 2.5)

# Where the hook is while it is off the arm, which then points at it.
var held_at := Vector3.INF
# Knows the enemies; the pilot's head turns to the nearest one.
var lookout: Object = null
# What the pilot's hands hold on to.
var grips := Node3D.new()

static var _there: Dictionary[String, bool] = {}

var _rolling: Node3D
var _stem := ""
var _wall := {}
var _stripe := Color.TRANSPARENT
var _outside: Array[ShaderMaterial] = []
# quirk: unused: held until the views are gone, for the engine reads a view's own materials once more while it takes the view down.
var _seat_metal: ShaderMaterial
var _pilot: Array[ShaderMaterial] = []
var _forged := {}
var _sweep := 0.0
var _pod: Node3D
var _hook: Node3D
var _arm: Node3D
var _claw: Node3D
var _gun: Node3D
# Carries the seat and its levers.
var _level := Node3D.new()
var _parts: Node3D


static func reset_for_tests() -> void:
	_there.clear()


static func worn(look: String, pilot: String) -> bool:
	if look != LOOK or not KITS.has(pilot):
		return false
	# Asked for every picture, and to look for a file is slow.
	if not _there.has(pilot):
		_there[pilot] = ResourceLoader.exists(BALL % KITS[pilot])
	return _there[pilot]


static func model_of(pilot: String) -> String:
	return PILOT % KITS[pilot]


static func art_paths(pilot: String) -> Array[String]:
	var out: Array[String] = []
	for kind: String in FIGURE_ART:
		out.append(ART % [KITS[pilot], kind])
	return out


# What a run with this pilot loads: figure and ball held ready while a park loads.
static func warm_paths(pilot: String) -> Array[String]:
	return [model_of(pilot), BALL % KITS[pilot]]


# For parts outside the ball that would repeat what it already carries, such as the bolted-on line launcher.
static func worn_in(ctx) -> bool:
	var tuning = ctx.get("tuning") if ctx != null else null
	var player = ctx.get("player") if ctx != null else null
	var class_def = player.get("class_def") if player != null else null
	return tuning != null and class_def != null and worn(tuning.option(Tuning.BALL_LOOK_KEY), String(class_def.id))


# BallLooks has dressed the rolling shell; it stays as it is. The seat, the arms and the hook in the pod give way to ours.
static func take_over(shell: Dictionary) -> Node3D:
	var pod: Node3D = shell.pod
	for view in pod.find_children("*", "MeshInstance3D", true, false):
		if not _kept(view, pod):
			_retire(view)
	_retire(pod)
	for view in shell.core.find_children("*", "MeshInstance3D", true, false) + [shell.core]:
		view.set_meta("no_ink", true)  # the line would keep the plating's corners round the circle
	var ball: Node3D = pod.get_node_or_null(NODE_NAME)
	if ball != null:
		ball.paint_shell()
		return ball
	ball = new()
	ball.name = NODE_NAME
	pod.add_child(ball)
	ball.build(KITS[shell.pilot], shell.core)
	_move_mouths(pod)
	return ball


# Flashes, casings and bolts start at these marks: from the old guns they go to the tips of the gun that is drawn.
static func _move_mouths(pod: Node3D) -> void:
	var ring := pod.get_node_or_null("WeaponRing") as Node3D
	if ring == null:
		return
	for pair: String in GUN_MARKS:
		for side: String in ["L", "R"]:
			var mark := ring.get_node_or_null(pair + side) as Node3D
			if mark != null:
				mark.position = GUN_TIP * Vector3(-1.0 if side == "L" else 1.0, 1.0, 1.0)


static func seat_pilot(pilot: String) -> Node3D:
	var stem: String = KITS[pilot]
	var model := (load(PILOT % stem) as PackedScene).instantiate() as Node3D
	var art := {}
	for kind in FIGURE_ART:
		art[kind] = load(ART % [stem, kind])
	model.set_meta(Crests.HAND_BUILT_META, true)
	var worn_by := Surface.dress(model, art, {"fur": lamps(), "gear": lamps(), "eye": lamps().merged(EYES.get(stem, {}))}, true)
	Mood.seat(model, worn_by.get("glow"))
	Wind.seat(model, stem, worn_by.get("fur"))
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


static func wall_of(stem: String) -> Dictionary:
	return WALL.merged(WALLS.get(stem, {}), true)


# The plating's own share of the look: the wall behind the pilot, the stripe and the round outline.
func paint_shell() -> void:
	var core := _rolling
	for view: MeshInstance3D in core.find_children("*", "MeshInstance3D", true, false) + ([core] if core is MeshInstance3D else []):
		if view.name == ShellRelief.NODE:
			continue  # stands outside the round outline and wears its own colours
		for i in view.get_surface_override_material_count():
			var mat := view.get_active_material(i) as ShaderMaterial
			if mat != null and mat.shader == BallLooks.CUTAWAY_SHADER_RES:
				mat.set_shader_parameter("marked", 1.0)
				mat.set_shader_parameter("stripe", _stripe)
				mat.set_shader_parameter("round_at", ROUND_AT)
				for colour in _wall:
					mat.set_shader_parameter(colour, _wall[colour])


# For the choice card only.
func hush_wall() -> void:
	_wall = wall_of(_stem)
	_wall.wall_mark = _wall.wall_mark.lerp(_wall.lining, CARD_HUSH.get(_stem, 0.0))
	paint_shell()


static func _kept(view: Node, pod: Node) -> bool:
	if view.get_parent().has_meta(CarrierBank.BODILESS):
		return true  # the hull lamps and the tool of the moment
	if view.has_meta(BallLooks.KEEP_META) or view.get_parent().has_meta(BallLooks.KEEP_META):
		return true
	for path in [NODE_NAME, BallLooks.PILOT_NODE, CarriedThing.NODE, TurnRig.NODE]:
		var root := pod.get_node_or_null(path)
		if root != null and root != view and root.is_ancestor_of(view):
			return true
	return false


static func _retire(root: Node) -> void:
	if root is GeometryInstance3D and root.layers != 0:
		root.set_meta("no_ink", true)
		PictureLayers.put(root, 0)
		root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func build(stem: String, core: Node3D) -> void:
	_stem = stem
	_rolling = core
	_wall = wall_of(stem)
	_stripe = STRIPES.get(stem, Color.TRANSPARENT)
	paint_shell()
	_pod = get_parent() as Node3D
	var model := (load(BALL % stem) as PackedScene).instantiate() as Node3D
	add_child(model)
	grips.name = "Grips"
	grips.transform = GRIPS
	_level.name = "Level"
	add_child(_level)
	_level.add_child(grips)
	set_notify_transform(true)
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		view.set_meta("no_ink", true)
		var mat := metal(view.name in [&"Seat", &"Frame"])
		for i in view.get_surface_override_material_count():
			view.set_surface_override_material(i, mat)
		mat.set_shader_parameter("by_side", view.name == &"Frame")
		if view.name == &"Seat":
			_seat_metal = mat
		else:
			_outside.append(mat)
		ShadowBody.stand_in(view, view.mesh)
	_hook = model.find_child("Hook", true, false) as Node3D
	_arm = model.find_child("HookArm", true, false) as Node3D
	_claw = model.find_child("HookClaw", true, false) as Node3D
	_gun = model.find_child("Gun", true, false) as Node3D
	for part: String in ["Seat", "lunch", "Tin2"]:
		model.find_child(part, true, false).reparent(_level, false)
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


# Time can stand still while the ball is set down elsewhere. No _process runs then, and the shader would draw the pilot
# at the old place.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_follow_ball()


func _process(delta: float) -> void:
	_sweep -= delta
	if _sweep <= 0.0:
		_sweep = SWEEP_S
		_quiet_latecomers()
		_find_pilot()
	# What stands outside the shell leans away from a steep slope. The seat and its levers stay level with the pilot.
	basis = _pod.get_meta("bank_local", Basis.IDENTITY)
	_level.basis = basis.inverse()
	_follow_ball()
	_run_carriages(delta)
	if is_instance_valid(_parts):
		_parts.hold_level(global_basis, _gun.basis.get_euler().y if _gun != null else NAN, _pod.get_meta("bank_normal", Vector3.UP))


# For a still, where no frame runs: everything a frame sets, once.
func settle() -> void:
	_sweep = 0.0
	_process(0.0)


# What the ground must not meet: the gun as it stands on the ring that aims, and the rest that leans with it.
func bank_hull() -> Dictionary:
	var gun := PackedVector3Array()
	var rest := PackedVector3Array()
	for view: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if view == _gun:
			gun = CarrierBank.hull(Transform3D(Basis.IDENTITY, view.position) * view.mesh.get_faces())
		elif view.name in [&"Frame", &"Ring"]:
			rest.append_array(view.transform * view.mesh.get_faces())
	return {"ring": gun, "brackets": CarrierBank.hull(rest)}


func _follow_ball() -> void:
	var middle := global_position
	var size := global_basis.x.length()
	for mat in _outside:
		mat.set_shader_parameter("middle", middle)
		mat.set_shader_parameter("sight", SHELL_RADIUS * size)
	for mat in _pilot:
		mat.set_shader_parameter("middle", middle)
		mat.set_shader_parameter("reach", PILOT_REACH * size)


func _find_pilot() -> void:
	_pilot.clear()
	var seated := _pod.get_node_or_null(BallLooks.PILOT_NODE)
	if seated == null:
		return
	for mood: Mood in seated.find_children(Mood.NODE_NAME, "SkeletonModifier3D", true, false):
		mood.lookout = lookout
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
func _carry(child: Node) -> void:
	for node in [child] + child.get_children():
		if node.has_method("stand_on_ring"):
			if node != _parts:
				_parts = node
				_parts.stood_on_ring.connect(_draw_whole)
				_parts.stand_on_ring(RING_R, RING_Y)
			return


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
	var mount := _rolling.get_parent() if is_instance_valid(_rolling) else null
	if mount != null:
		paint_shell()
		for child in mount.get_children():
			if child is RollGlass:
				child.coat.set_shader_parameter("far_paint", 0.0)
				child.coat.set_shader_parameter("marked", 1.0)
				child.coat.set_shader_parameter("stripe", _stripe)
				child.shows_between = COAT_SHOWS
			# On the choice card the seat hangs on the same node as the rolling shell.
			if child != _rolling and child != _pod and not child.is_ancestor_of(_pod):
				_carry(child)
	if is_instance_valid(_parts):
		BallLooks.cut_clean(_parts.get_parent())
	for view in _pod.find_children("*", "MeshInstance3D", true, false):
		if view.layers != 0 and not _kept(view, _pod):
			_retire(view)
