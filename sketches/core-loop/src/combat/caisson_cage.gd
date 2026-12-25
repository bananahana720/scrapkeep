extends Node3D

# The iron cage round the Lamp Warden, as round a miner's lamp. While it stands shut a blow on him does not count: the
# cage rings white and shakes, and where the ball met it a small pale grille stands for a moment, drawn over everything:
# from close by the cage itself is out of the picture. When he can be struck its six sides fall open like petals, below his crown.

const Paint := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")

const SIDES := 6
# From his middle: how far out the sides stand, where they are hinged and how high they reach.
const OUT := 4.5
const FOOT := -1.3
const TALL := 8.6
const HOOPS := [0.0, 0.34, 0.68, 1.0]
const BAR := 0.24
# Fallen open they hang a little under level.
const OPEN_DEG := 98.0
# Seconds it takes to fall open, and to close.
const OPENS_S := 0.22
const SHUTS_S := 0.5
const RINGS_S := 0.28
const RINGS := 2.0
const SHAKE_DEG := 4.0
# Automatic weapons do not make it flicker.
const RINGS_AGAIN_S := 0.6
const GONE_S := 0.4
# The small grille: how long it stands, how wide and tall, how thick its bars, and how much of a dark edge they have.
const NO_S := 0.55
const NO_WIDE := 3.0
const NO_TALL := 2.6
const NO_BAR := 0.34
const NO_EDGE := 0.16
# It stands this far over the contact, so the ball between it and the lens does not cover it.
const NO_OVER := 2.1
# With the lens at his cage it stays a sign and does not fill the picture: at most this share of its height.
const NO_SHARE := 0.22
# It jolts from side to side, as the shut cage does.
const NO_JOLT_M := 0.35
const NO_PRIORITY := 6
# What a blow on the shut cage sounds like, for whoever plays the answer.
const NO_SOUND := "cage_shut"
const IRON := Color(0.24, 0.23, 0.23)
const WHITE := Color("eef4f8")

var _warden: Node3D
var _petals: Array[Node3D] = []
var _iron: StandardMaterial3D
var _open := 0.0
# Seconds since it last rang. It stays a number: the shake is worked out from it.
var _rung := RINGS_AGAIN_S
var _gone := -1.0
# False leaves the small grille out, for the proof.
var shows_refusal := true
var _no: Node3D
var _no_at := Vector3.ZERO
var _no_age := NO_S


func build(warden: Node3D) -> void:
	name = "LampCage"
	_warden = warden
	warden.add_child(self)
	_iron = Paint.weathered_material(IRON, 0.6, 0.5).duplicate()
	_iron.emission_enabled = true
	_iron.emission = WHITE
	Palette.fade_scenery(_iron)
	var side := _side()
	for k in SIDES:
		var turn := Node3D.new()
		turn.rotation.y = TAU * k / SIDES
		add_child(turn)
		var petal := MeshInstance3D.new()
		petal.name = "CageSide%d" % (k + 1)
		petal.mesh = side
		petal.material_override = _iron
		petal.position = Vector3(0.0, FOOT, OUT)
		turn.add_child(petal)
		_petals.append(petal)
	if warden.fleet != null:
		warden.fleet.events().strike_deflected.connect(_on_deflected)
	warden.set_meta("shut_sound", NO_SOUND)
	_no = _grille()
	# Beside him and not on him: what is part of him is taken out of the picture near the lens.
	warden.get_parent().add_child(_no)
	_pose()


# 0 shut, 1 with its sides down.
func open_share() -> float:
	return _open


func ringing() -> bool:
	return _rung < RINGS_S


# Where the small grille stands now, or INF while there is none.
func refusal() -> Vector3:
	return _no.global_position if is_instance_valid(_no) and _no.visible else Vector3.INF


func refusal_paints() -> Array:
	return _no.get_children().map(func(view): return view.material_override)


func pose(delta: float, open: bool) -> void:
	_rung += delta
	_open = move_toward(_open, 1.0 if open else 0.0, delta / (OPENS_S if open else SHUTS_S))
	_pose()


# With the last blow it folds away, so that what is left of him lies free.
func fall_away() -> void:
	_gone = 0.0


# A fight begun anew has it round him again.
func stand() -> void:
	_gone = -1.0
	scale = Vector3.ONE
	visible = true


func _exit_tree() -> void:
	if is_instance_valid(_no):
		_no.queue_free()


func _process(delta: float) -> void:
	_show_refusal(delta)
	if _gone < 0.0:
		return
	_gone += delta
	scale = Vector3.ONE * maxf(0.01, 1.0 - _gone / GONE_S)
	visible = _gone < GONE_S


func _on_deflected(enemy: Node3D, _kind: String, _punch: float, _plating: float) -> void:
	if enemy == _warden and _rung >= RINGS_AGAIN_S and enemy.hit_is_futile(_warden.fleet.combat.pending_strike_result(enemy)):
		_rung = 0.0
		_no_at = ImpactLook.current(enemy).get("at", ImpactLook.contact_point(enemy, _warden.target.shown_position()))
		_no_age = 0.0
		_show_refusal(0.0)
		_pose()


func _pose() -> void:
	var ring := clampf(1.0 - _rung / RINGS_S, 0.0, 1.0)
	var shake := 0.0 if MotionPrefs.reduced_motion else SHAKE_DEG * ring * sin(_rung * 70.0)
	for petal in _petals:
		petal.rotation.x = deg_to_rad(OPEN_DEG * _open + shake)
	_iron.albedo_color = IRON.lerp(WHITE, ring)
	_iron.emission_energy_multiplier = FlashGuard.emit(RINGS * ring, 0.0)


# It faces the lens, stands at once, jolts and shrinks away. With less motion asked for it only stands and goes.
func _show_refusal(delta: float) -> void:
	if not is_instance_valid(_no):
		return
	_no_age += delta
	_no.visible = _no_age < NO_S and shows_refusal
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not _no.visible or camera == null:
		return
	var share := _no_age / NO_S
	var size := 1.0
	var jolt := 0.0
	if not MotionPrefs.reduced_motion:
		size = maxf(0.05, 1.0 - smoothstep(0.75, 1.0, share))
		jolt = NO_JOLT_M * (1.0 - share) * sin(share * TAU * 3.0)
	var facing := camera.global_basis.orthonormalized()
	var depth := maxf((_no_at + Vector3.UP * NO_OVER - camera.global_position).dot(-facing.z), 1.0)
	size *= minf(1.0, NO_SHARE * 2.0 * tan(deg_to_rad(camera.fov) * 0.5) * depth / NO_TALL)
	_no.global_transform = Transform3D(facing.scaled(Vector3.ONE * size), _no_at + Vector3.UP * NO_OVER + facing.x * jolt)


# Three bars and two hoops, pale on a dark edge.
static func _grille() -> Node3D:
	var holder := Node3D.new()
	holder.name = "ShutGrille"
	holder.visible = false
	for layer in 2:
		var edge := NO_EDGE if layer == 0 else 0.0
		var st := SurfaceTool.new()
		var box := BoxMesh.new()
		for x: float in [-0.5, 0.0, 0.5]:
			st.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(NO_BAR + edge * 2.0, NO_TALL + edge * 2.0, 0.05)), Vector3(x * (NO_WIDE - NO_BAR), 0.0, 0.0)))
		for y: float in [-0.3, 0.3]:
			st.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(NO_WIDE + 0.5 + edge * 2.0, NO_BAR + edge * 2.0, 0.05)), Vector3(0.0, y * NO_TALL, 0.0)))
		var view := MeshInstance3D.new()
		view.name = "Edge" if layer == 0 else "Bars"
		view.mesh = st.commit()
		var paint := Palette.unshaded(IRON.darkened(0.6) if layer == 0 else WHITE)
		paint.no_depth_test = true
		paint.render_priority = NO_PRIORITY + layer
		view.material_override = paint
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.set_meta("no_shadow", true)
		view.set_meta("no_ink", true)
		holder.add_child(view)
	return holder


# One side: a post in the middle and one on its edge, held by the hoops. The next side brings the other edge.
static func _side() -> Mesh:
	var wide := 2.0 * OUT * tan(PI / SIDES)
	var box := BoxMesh.new()
	var st := SurfaceTool.new()
	for x: float in [0.0, wide * 0.5]:
		st.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(BAR, TALL, BAR)), Vector3(x, TALL * 0.5, 0.0)))
	for share: float in HOOPS:
		st.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(wide, BAR * 1.4, BAR * 1.4)), Vector3(0.0, TALL * share, 0.0)))
	return st.commit()
