extends Node3D

# The looks and sounds of the Pit's counterweight rescue: the skip, cage and wheel models, the timber
# gallows, the ropes, the lamp, Kest, the knocking and the creak. It reads the machine and never moves it.

const Rescue := preload("res://src/world/counterweight_rescue.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const WORLD := 2
const SKIP_MODEL := "res://assets/models/world_two/pit_kest_skip.glb"
const CAGE_MODEL := "res://assets/models/world_two/pit_kest_cage.glb"
const WHEEL_MODEL := "res://assets/models/world_two/pit_kest_sheave.glb"
const DOOR_SECONDS := 0.35
const DOOR_SWING := 1.9
const STEP_OUT_SECONDS := 1.1
const SWING_DEG := 2.5
const SWING_PERIOD := 5.5
const KNOCK_EVERY := 3.4
const KNOCKS := [1.0, 1.28, 1.56]
const HEAR_M := 120.0
const SHAKE := 0.45
const PILOT_SCALE := 2.2
# The pilot model's middle stands this far over its own feet.
const PILOT_MIDDLE := 0.55
# Long enough that a player who turns back from the mine floor still sees it.
const CHEERS := 4
const LAMP_UP := 3.68
const HALO_RADIUS := 1.5
# Three, swept back deep enough to read as arrows from a bench, where the floor is seen almost edge on.
const CHEVRONS := [-0.8, 0.6, 2.0]
const CHEVRONS_GONE := 0.5
# The chute is a grate, so the camera behind it still sees the ball.
const BARS := 9
const BAR_WIDE := 0.5
const RAIL_DEEP := 0.35
# A flag over the gallows: what the eye finds from the far benches, by its shape and its flutter.
const MAST := 9.0
const FLAG_LONG := 5.0
const FLAG_TALL := 2.6
const FLUTTER := 0.35

var _ctx
var _rig: Rescue
var _door_open := 0.0
var _out := 0.0
var _clock := 0.0
var _knock := 0.0
var _knocked := 0

var _cage_view: Node3D
var _door: Node3D
var _halo: StandardMaterial3D
var _flag: Node3D
var _wheel: Node3D
var _ropes: Array[MeshInstance3D] = []
var _chevrons: MeshInstance3D
var _grate_view: MeshInstance3D
var _drawn_tip := -1.0
var _pilot: Node3D
var _animator: AnimationPlayer
var _cheers := 0
var _knocker: AudioStreamPlayer3D
var _creak: AudioStreamPlayer3D
var _paint := Look.new()


# Dresses every counterweight rescue the stage stands, once each.
static func dress(ctx) -> void:
	var world = ctx.root.get("world") if ctx.root != null else null
	var rescue = world.get("rescue") if world != null else null
	if rescue == null:
		return
	for cage in rescue.cages:
		if cage is Rescue and is_instance_valid(cage) and not cage.has_node("CounterweightDress"):
			var view = new()
			view.name = "CounterweightDress"
			cage.add_child(view)
			view.setup(ctx, cage)


func setup(ctx, rig: Rescue) -> void:
	_ctx = ctx
	_rig = rig
	_dress_skip()
	_dress_cage()
	_build_frame()
	_build_pilot()
	_build_sounds()
	if rig.spent:
		_door_open = 1.0
		_out = 1.0
	rig.struck.connect(_on_struck)
	rig.arrived.connect(_on_arrived)
	_pose()


# How far Kest is out, 0 to 1.
func stepped_out() -> float:
	return _out


func _surface(slot: String) -> Material:
	return CampSurfaces.resolve(WORLD, slot)


func _model(path: String) -> Node3D:
	var scene := (load(path) as PackedScene).instantiate() as Node3D
	CampSurfaces.apply_to_node(scene, WORLD, false)
	return scene


func _box(parent: Node3D, size: Vector3, at: Vector3, surface: Material, basis := Basis.IDENTITY) -> MeshInstance3D:
	var view := Look.view(Look.box(size), surface)
	view.transform = Transform3D(basis, at)
	parent.add_child(view)
	return view


func _strut(parent: Node3D, from: Vector3, to: Vector3, thick: float, surface: Material) -> void:
	var view := Look.view(Look.box(Vector3.ONE), surface)
	parent.add_child(view)
	_span(view, from, to, thick)


# A square beam `thick` across from one point to another.
static func _span(view: Node3D, from: Vector3, to: Vector3, thick: float) -> void:
	var along := to - from
	var up := along.normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	view.global_transform = Transform3D(Basis(side * thick, along, side.cross(up) * thick), (from + to) * 0.5)


func _dress_skip() -> void:
	var steel := _surface("steel")
	var bright := _paint.bright_iron()
	var frame := _rig.skip_body()
	var model := _model(SKIP_MODEL)
	var shell: Node3D = model.find_child("Base", true, false)
	shell.owner = null
	shell.get_parent().remove_child(shell)
	shell.position.y -= Rescue.FLOOR_THICK
	frame.add_child(shell)
	model.free()
	var gate := _rig.gate_body()
	_box(gate, Vector3(Rescue.GATE_WIDE, Rescue.GATE_TALL, 0.24), Vector3(0.0, Rescue.GATE_TALL * 0.5, 0.12), steel)
	_box(gate, Vector3(Rescue.GATE_WIDE, 0.24, 0.28), Vector3(0.0, Rescue.GATE_TALL - 0.12, 0.12), bright)
	_grate_view = Look.view(null, steel)
	_rig.floor_body().add_child(_grate_view)
	# The Warden's chevrons, pointing the way the chute throws.
	_chevrons = Look.view(null, bright)
	frame.add_child(_chevrons)
	_box_skin(_rig.sill_body(), Rescue.slab(_rig.sill_quad(), 0.5), steel)


func _box_skin(body: Node3D, faces: PackedVector3Array, surface: Material) -> void:
	body.add_child(Look.view(Look.skin(faces), surface))


func _dress_cage() -> void:
	_cage_view = _model(CAGE_MODEL)
	_rig.cage_body().add_child(_cage_view)
	_door = _cage_view.find_child("Door", true, false)
	# A glow and no light: a light freed with the stage's nodes is not safe in this renderer.
	_halo = StandardMaterial3D.new()
	_halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo.albedo_color = Color(Palette.AMBER, 0.22)
	var glow := SphereMesh.new()
	glow.radius = HALO_RADIUS
	glow.height = HALO_RADIUS * 2.0
	_cage_view.add_child(Look.view(glow, _halo, Vector3.UP * LAMP_UP))
	var lamp: MeshInstance3D = _cage_view.find_child("Lamp", true, false)
	if lamp != null:
		var bright := StandardMaterial3D.new()
		bright.albedo_color = Palette.AMBER
		bright.emission_enabled = true
		bright.emission = Palette.AMBER
		bright.emission_energy_multiplier = FlashGuard.emit(3.0)
		lamp.material_override = bright


# Timber astride the run-up: two posts and a head beam, a jib out over the edge that carries the axle, braces,
# stays, and a flag on a mast above.
func _build_frame() -> void:
	var beam := _surface("timber_beam")
	var post := _surface("timber_post")
	var steel := _surface("steel")
	var wheel_at := _rig.wheel_at()
	var out := _rig.forward()
	var tops: Array[Vector3] = []
	var feet := _rig.post_feet()
	for foot in feet:
		var top := Vector3(foot.x, wheel_at.y, foot.z)
		tops.append(top)
		_strut(self, foot, top, Rescue.POST_THICK, post)
		var anchor := foot - out * 7.0
		anchor.y = _ctx.terrain.height(anchor.x, anchor.z)
		_strut(self, anchor, top, 0.18, steel)
	_strut(self, tops[0], tops[1], 0.8, beam)
	# The head beam's point straight behind the wheel.
	var across := (tops[1] - tops[0]).normalized()
	var head := tops[0] + across * (wheel_at - tops[0]).dot(across)
	_strut(self, head, wheel_at - out * 0.9, 0.8, beam)
	for i in 2:
		_strut(self, feet[i].lerp(tops[i], 0.6), head.lerp(wheel_at, 0.55), 0.45, beam)
	_build_flag(head)
	_wheel = _model(WHEEL_MODEL)
	add_child(_wheel)
	for i in 6:
		var rope := Look.view(Look.drum(Look.ROPE_RADIUS * (1.0 if i < 4 else 0.6), 1.0, 6), _paint.rope())
		add_child(rope)
		_ropes.append(rope)


func _build_flag(head: Vector3) -> void:
	var tip := head + Vector3.UP * MAST
	_strut(self, head, tip, 0.35, _surface("timber_post"))
	_flag = Node3D.new()
	add_child(_flag)
	_flag.global_position = tip
	var along := _rig.side()
	var corner := func(share: float, up: float) -> Vector3:
		return along * FLAG_LONG * share + Vector3.UP * FLAG_TALL * ((up - 0.5) * (1.0 - share) - 0.5)
	# Yellow with one dark band across it.
	for part: Array in [[Palette.AMBER, 0.0, 0.95, 0.0], [Palette.CHARCOAL, 0.3, 0.52, 0.04]]:
		var paint := StandardMaterial3D.new()
		paint.albedo_color = part[0]
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		var quad := [corner.call(part[1], 0.0), corner.call(part[2], 0.0), corner.call(part[2], 1.0), corner.call(part[1], 1.0)]
		var faces := PackedVector3Array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])
		for hand: float in [-1.0, 1.0]:
			_flag.add_child(Look.view(Look.skin(faces), paint, _rig.forward() * part[3] * hand))


func _build_pilot() -> void:
	var class_id := _rig.pilot_id()
	if class_id == "":
		return
	_pilot = Node3D.new()
	_pilot.name = "RescuedPilot"
	add_child(_pilot)
	var presentation = _ctx.root.get_node_or_null("Presentation") if _ctx.root != null else null
	var shared = presentation.hero_assets if presentation != null and presentation.get("hero_assets") != null else null
	var assets = shared if shared != null else HeroAssets.new()
	_animator = assets.fit_pilot_into(_pilot, class_id, Palette.ANCIENT).get("animator")
	if shared == null:
		assets.free()
	if _animator != null:
		_animator.animation_finished.connect(func(clip: StringName) -> void:
			if clip == &"big_cheer":
				_cheers += 1)
	_play_pose("big_cheer" if _rig.spent else "slump")


func _build_sounds() -> void:
	var cab := Node3D.new()
	cab.position = Vector3.UP * 2.5
	_rig.cage_body().add_child(cab)
	_knocker = _voice("bench_clank", cab, -4.0)
	var hub := Node3D.new()
	add_child(hub)
	hub.global_position = _rig.wheel_at()
	_creak = _voice("guard_creak", hub, -8.0)


func _voice(id: String, host: Node3D, db: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = SfxBank.stream(id)
	voice.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	voice.volume_db = db
	voice.unit_size = 14.0
	voice.max_distance = HEAR_M
	host.add_child(voice)
	return voice


func _sound(voice: AudioStreamPlayer3D, pitch: float) -> void:
	if voice != null and voice.stream != null and voice.is_inside_tree():
		voice.pitch_scale = pitch
		voice.play()


func _on_struck(at: Vector3) -> void:
	_sound(_creak, 0.8)
	_dust(at)


func _on_arrived() -> void:
	_shake(SHAKE)
	_dust(_rig.skip_top())
	_dust(_rig.cage_base() + Vector3.UP * Rescue.CAGE_TOP)
	_sound(_knocker, 0.45)


func _shake(amount: float) -> void:
	var camera = _ctx.camera
	if camera != null and camera.global_position.distance_to(_rig.wheel_at()) < HEAR_M:
		camera.shake(amount)


func _dust(at: Vector3) -> void:
	if is_inside_tree():
		FxLibrary.burst(self, "slam_dust", at, 16)


func _physics_process(delta: float) -> void:
	if _rig == null:
		return
	_clock += delta
	if _rig.spent:
		_door_open = minf(1.0, _door_open + delta / DOOR_SECONDS)
		if _door_open >= 1.0:
			_out = minf(1.0, _out + delta / STEP_OUT_SECONDS)
	else:
		_knocking(delta)
	_pose()


func _knocking(delta: float) -> void:
	var was := _knock
	_knock += delta
	if _knock >= KNOCK_EVERY:
		_knock = 0.0
		_knocked = 0
		_sound(_creak, 0.6)
	elif _knocked < KNOCKS.size() and was < KNOCKS[_knocked] and _knock >= KNOCKS[_knocked]:
		_knocked += 1
		_sound(_knocker, 0.62)


func _swing() -> float:
	if _rig.spent or MotionPrefs.reduced_motion:
		return 0.0
	var still := clampf(1.0 - _rig.rise / maxf(1.0, _rig.travel * 0.3), 0.0, 1.0)
	return deg_to_rad(SWING_DEG) * sin(_clock * TAU / SWING_PERIOD) * still


func _pose() -> void:
	var wheel_at := _rig.wheel_at()
	var across := _rig.side()
	var out := _rig.forward()
	# The cage swings as it hangs: a picture only, the iron a ball meets holds still.
	var swing := Basis(Vector3.BACK, _swing())
	var pivot := Vector3.UP * (wheel_at.y - _rig.cage_base().y)
	_cage_view.transform = Transform3D(swing, pivot - swing * pivot)
	if _door != null:
		_door.rotation.y = -DOOR_SWING * smoothstep(0.0, 1.0, _door_open)
	var knocking := not _rig.spent and _knocked > 0 and fmod(_knock, 0.28) < 0.1
	_halo.albedo_color.a = FlashGuard.spike(0.22, 0.34 if knocking else 0.22)
	_wheel.global_transform = Transform3D(Basis(across, Vector3.UP, out) * Basis(Vector3.BACK, -_rig.rise / Rescue.WHEEL_RADIUS + _swing() * 3.0), wheel_at)
	_flag.rotation.y = 0.0 if MotionPrefs.reduced_motion else (sin(_clock * 2.3) + sin(_clock * 5.1) * 0.3) * FLUTTER
	_pose_ropes(wheel_at, across, out)
	_pose_floor()
	_pose_pilot()


func _pose_ropes(wheel_at: Vector3, across: Vector3, out: Vector3) -> void:
	var cage_side := wheel_at - across * Rescue.WHEEL_RADIUS
	var skip_side := wheel_at + across * Rescue.WHEEL_RADIUS
	var clevis := _rig.cage_body().global_transform * (_cage_view.transform * (Vector3.UP * Rescue.CAGE_TOP))
	var hung := Vector3(skip_side.x, _rig.skip_top().y + Rescue.RING_UP, skip_side.z)
	# Slack, the ring drops onto the wall by the cage, clear of the way out.
	var ring := hung.lerp(_rig.skip_top() - across * Rescue.SKIP_WALL + Vector3.UP * (Rescue.WALL_TOP + 0.2), _door_open)
	# Slack: once the cage is against its stop the ropes hang in bows.
	var bow_cage := cage_side.lerp(clevis, 0.5) + out * 0.8 * _door_open
	var bow_skip := skip_side.lerp(ring, 0.5) - across * 1.2 * _door_open
	Look.span(_ropes[0], clevis, bow_cage)
	Look.span(_ropes[1], bow_cage, cage_side)
	Look.span(_ropes[2], ring, bow_skip)
	Look.span(_ropes[3], bow_skip, skip_side)
	for k in 2:
		var eye := _rig.skip_top() + across * Rescue.SKIP_WALL * (k * 2.0 - 1.0) + Vector3.UP * (Rescue.WALL_TOP + 0.5)
		Look.span(_ropes[4 + k], eye, ring)
		_ropes[4 + k].visible = _door_open < 0.5


func _pose_floor() -> void:
	var corners := _rig.profile()
	if corners[-1].y == _drawn_tip:
		return
	_drawn_tip = corners[-1].y
	var grate := PackedVector3Array()
	for i in corners.size() - 1:
		grate.append_array(_grate(corners[i], corners[i + 1]))
	_grate_view.mesh = Look.skin(grate)
	var bands := PackedVector3Array()
	for along: float in CHEVRONS:
		bands.append_array(Look.stripe(Rescue.SKIP_WALL - 0.5, along, 0.6, -0.7, 8,
			func(at: float, off: float) -> Vector3: return Vector3(off, _rig.floor_height(at) + 0.04, at)))
	_chevrons.mesh = Look.skin(bands)
	# They point the way while the skip waits. Tipped, they would stand up across the camera that follows you out.
	_chevrons.visible = corners[-1].y < CHEVRONS_GONE


# One length of the grate: bars on the floor's own line and a rail down each side, each seen from one face.
static func _grate(front: Vector2, back: Vector2) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var half := Rescue.PLANK_WIDE * 0.5
	var step := (Rescue.PLANK_WIDE - BAR_WIDE) / (BARS - 1)
	for k in BARS:
		var x := -half + step * k
		_face(faces, [Vector3(x, front.y, front.x), Vector3(x + BAR_WIDE, front.y, front.x),
			Vector3(x + BAR_WIDE, back.y, back.x), Vector3(x, back.y, back.x)], Vector3.UP)
	for hand: float in [-1.0, 1.0]:
		var x := hand * half
		_face(faces, [Vector3(x, front.y, front.x), Vector3(x, back.y, back.x),
			Vector3(x, back.y - RAIL_DEEP, back.x), Vector3(x, front.y - RAIL_DEEP, front.x)], Vector3(hand, 0.0, 0.0))
	return faces


# A four-cornered face wound to be seen from `toward`.
static func _face(faces: PackedVector3Array, at: Array, toward: Vector3) -> void:
	if ((at[1] - at[0]) as Vector3).cross(at[2] - at[0]).dot(toward) > 0.0:
		at.reverse()
	faces.append_array([at[0], at[1], at[2], at[0], at[2], at[3]])


func _pose_pilot() -> void:
	if _pilot == null:
		return
	var seat := _rig.cage_body().global_transform * _cage_view.transform
	var inside := seat * Vector3(0.0, 0.3 + PILOT_MIDDLE * PILOT_SCALE, -0.5)
	# The model looks down its -Z: turned about, it looks out of the door.
	var facing := (seat.basis.orthonormalized() * Basis(Vector3.UP, PI)).scaled(Vector3.ONE * PILOT_SCALE)
	if _out <= 0.0:
		_pilot.global_transform = Transform3D(facing, inside)
		return
	var t := 1.0 if EnemyMotion.motion_scale <= 0.0 else _out
	_pilot.global_transform = Transform3D(facing, inside.lerp(landing(), t) + Vector3.UP * sin(t * PI) * 2.5)
	_play_pose(("idle_loop" if _cheers >= CHEERS else "big_cheer") if t >= 1.0 else "unlock")


# Where Kest comes down on the bench.
func landing() -> Vector3:
	var at := _rig.cage_base() - _rig.forward() * 13.0
	return Vector3(at.x, _rig.ledge().y + PILOT_MIDDLE * PILOT_SCALE, at.z)


func _play_pose(pose_name: String) -> void:
	if _animator == null or _animator.current_animation == pose_name or not _animator.has_animation(pose_name):
		return
	_animator.play(pose_name, 0.15)
