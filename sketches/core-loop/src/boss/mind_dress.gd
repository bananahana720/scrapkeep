extends Node3D

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const Warden := preload("res://src/combat/warden.gd")
const AttackRupture := preload("res://src/boss/attack_rupture.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MindDial := preload("res://src/boss/mind_dial.gd")
const MindPlateOff := preload("res://src/boss/mind_plate_off.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const BASE := "res://assets/models/bosses/boss_mind_base.glb"
const KIT := "res://assets/models/bosses/boss_mind_kit.glb"
static var base_path := BASE
static var kit_path := KIT
static var _mesh_cache := {}

const PHASE_VANE_DEG := [6.0, 24.0, 46.0, 72.0]
const PHASE_IRIS_DEG := [8.0, 26.0, 46.0, 54.0]
const STAGGER_IRIS_DEG := 68.0
const PHASE_SPIN := [0.18, 0.52, 1.18, 1.55]
const PHASE_CADENCE := [1.0, 1.25, 1.5, 1.65]


static func reset_for_tests() -> void:
	base_path = BASE
	kit_path = KIT
	_mesh_cache.clear()
	_claims.clear()
const BASE_PARTS := ["CombatSeat", "CrownFrame", "Mantle0", "Mantle5"]
const KIT_PARTS := ["CombatSeat", "LensRoot", "Shutter0", "PulseLip", "FamilyRecoil", "EmitterL", "BracePlate", "RushCollar"]
const FAMILY_CLIPS := {"lane": "lane_warn", "plate": "plate_warn"}
const PHASE_CLIPS := {2: "phase_break", 3: "phase_break_2", 4: "phase_break_3"}
const CLOCK_OUT_CLIPS := {2: "clock_out_04", 3: "clock_out_03", 4: "clock_out_02"}
const DEFEAT_CLIP := "glove_down"
const SHUTTERS := ["Shutter0", "Shutter1", "Shutter2", "Shutter3", "Shutter4", "Shutter5"]
const LENS_SETTLE := 8.0
const WARN_SPEED_MIN := 0.5
const WARN_SPEED_MAX := 2.0
const HIRED_NODE := "HiredStamp"
# The two gold hands, turns a second: a clock that has lost its time.
const RACE_RATE := 7.0
const RACE_SLOW := 0.083
# A blow that counts throws the whole machine back and it swings out: metres, radians, seconds, swings a second.
const JERK_BACK := 1.1
const JERK_LEAN := 0.13
const JERK_SECONDS := 0.7
const JERK_SWINGS := 2.6
# Where a broken plate leaves the machine, beside its middle and over the ball, and how fast, in metres a second.
const PLATE_FROM_UP := 5.0
const PLATE_FROM_SIDE := 2.5
const PLATE_ACROSS := 7.0
const PLATE_NEARER := 1.0
const REST_SINK := 0.7
const REST_LEAN := 0.09
const REST_DIAL_SINK := 0.6
const REST_DIAL_RATE := 5.0
const TAKEOVER_NODE := "TakeoverPanel"
const CARD_LAYER := 40
const SEE_PAST := 34.0
const CARD_FADE_S := 0.45
const STAMP_TILT_DEG := -8.0
const STAMP_LAND_SCALE := 1.35
const STAMP_LAND_S := 0.1

var module
var base: Node3D
var kit: Node3D
var _base_anim: AnimationPlayer
var _kit_anim: AnimationPlayer
var _lens_anim: AnimationPlayer
var _pulse_anim: AnimationPlayer
var _lens_arm: MeshInstance3D
var _lens: Node3D
var _recoil: Node3D
var _open := false
var _charging := false
var _phase := 1
var _attack_seen := 0
var _current := {}
var _attack_motion := AttackRupture.Motion.new()
var _dial: MindDial
var _parts: Array = []
var _defeated := false
var _lens_placed := false
var _hired: CanvasLayer
var _life := 1.0
var _race := 0.0
var _stood := Vector3.ZERO
var _axle := Vector3.ZERO
var _hired_left := 0.0
var _clock := 0.0
var _hands: Array[Node3D] = []
var _pulse_ring: MeshInstance3D
var _gears: Array[Node3D] = []
var _wheel_angle := 0.0
var _break_age := 1.0
var _jerk_way := Vector3.ZERO
var _jerk_age := INF
var _crown_halo: Node3D
var _crown_vanes: Array[Node3D] = []
var _crown_conduit_mat: StandardMaterial3D
var _iris_blades: Array[Node3D] = []
var _iris_core_mat: StandardMaterial3D
var _vane_deg := 6.0
var _iris_deg := 8.0
var _cadence_scale := 1.0


static var _claims := {}


static func prepare() -> void:
	# Godot's headless dummy rasterizer mesh RIDs are not thread-safe; keep loads on the main thread.
	if AppShell.headless():
		return
	for path in [base_path, kit_path]:
		if ResourceLoader.exists(path):
			BackgroundLoads.claim(_claims, path)


static func settle() -> void:
	BackgroundLoads.drop_claims(_claims)


static func attach(owner_module) -> Variant:
	preload("res://src/presentation/quiet_gun.gd").attach(owner_module)
	var _read := [_take(base_path), _take(kit_path)]
	var base_scene := BossModel.load_scene(base_path)
	var kit_scene := BossModel.load_scene(kit_path)
	if base_scene == null or kit_scene == null or not _has_parts(base_scene, BASE_PARTS) or not _has_parts(kit_scene, KIT_PARTS):
		if base_scene != null:
			base_scene.free()
		if kit_scene != null:
			kit_scene.free()
		return null
	var dress = new()
	dress.name = "MindDress"
	dress.module = owner_module
	dress.process_physics_priority = owner_module.warden.process_physics_priority + 1
	owner_module.add_child(dress)
	dress.global_position = owner_module.pad.global_position + Vector3.UP * owner_module.PAD_THICK * 0.5
	dress.setup(base_scene, kit_scene)
	return dress


static func _take(path: String) -> Resource:
	return BackgroundLoads.take_claimed(_claims, path)


static func _has_parts(scene: Node, parts: Array) -> bool:
	for part in parts:
		if scene.find_child(part, true, false) == null:
			return false
	return true


func setup(base_scene: Node3D, kit_scene: Node3D) -> void:
	base = base_scene
	kit = kit_scene
	base.name = "MindBase"
	kit.name = "MindKit"
	add_child(base)
	module.warden.add_child(kit)
	kit.position = Vector3.DOWN * Warden.HALF_HEIGHT
	BossModel.thin_near_camera(base)
	BossModel.thin_near_camera(kit)
	_base_anim = BossModel.player_of(base)
	_kit_anim = BossModel.player_of(kit)
	BossModel.own_clips(_base_anim)
	BossModel.own_clips(_kit_anim)
	BossModel.loop_clip(_kit_anim, "attention")
	_lens = kit.find_child("LensRoot", true, false)
	_recoil = kit.find_child("FamilyRecoil", true, false)
	BossModel.strip_tracks(_kit_anim, "LensRoot")
	_lens_anim = BossModel.split_player(_kit_anim, ["stagger_open"], SHUTTERS)
	_pulse_anim = BossModel.split_player(_kit_anim, ["pulse_warn", "pulse"], ["PulseLip"])
	BossModel.hide_warden_body(module.warden)
	BossModel.play(_kit_anim, "attention")
	_attach_takeover_panel()
	_build_phase_assemblies()
	var yoke := MeshInstance3D.new()
	yoke.name = "ClockYoke"
	yoke.mesh = _cached_mesh("mind_clock_yoke", func(st: SurfaceTool):
		_append_ring(st, Vector3.UP * 0.9, 1.58, 2.28, 0.75, 18)
		_append_ring(st, Vector3.UP * 1.4, 1.4, 2.52, 0.36, 18)
		for side in [-1.0, 1.0]:
			_append_box(st, Vector3(side * 2.0, 1.4, -1.28), Vector3(0.5, 0.34, 1.5))
			_append_box(st, Vector3(side * 1.7, 2.95, -0.75), Vector3(0.44, 3.2, 0.46))
		_append_ring(st, Vector3.UP * 4.35, 0.7, 2.4, 0.36, 18))
	var brass := Palette.solid(Palette.BRASS, 0.24)
	Palette.fade_scenery(brass)
	yoke.material_override = brass
	kit.find_child("CombatSeat", true, false).add_child(yoke)
	_lens_arm = MeshInstance3D.new()
	_lens_arm.name = "LensArm"
	_lens_arm.mesh = _cached_mesh("mind_lens_arm", func(st: SurfaceTool):
		_append_box(st, Vector3.ZERO, Vector3(0.46, 0.45, 1.0))
		_append_box(st, Vector3(0.0, 0.0, -0.38), Vector3(0.72, 0.7, 0.18)))
	_lens_arm.material_override = yoke.material_override
	kit.add_child(_lens_arm)
	_dial = MindDial.new()
	add_child(_dial)
	_dial.scale = Vector3(1.36, 1.36, 1.0)
	_dial.position.y = module.warden.family_point_at().y - global_position.y
	_build_clock_charge()
	_parts = base.find_children("*", "MeshInstance3D", true, false) + kit.find_children("*", "MeshInstance3D", true, false)


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if eye != null and is_instance_valid(base) and eye.global_position.distance_to(base.global_position) < SEE_PAST:
		BossModel.clear_around(_parts, eye.global_position)
	else:
		BossModel.give_back(_parts)


func _physics_process(delta: float) -> void:
	if module == null or not is_instance_valid(module):
		queue_free()
		return
	_step_cards(delta)
	var warden = module.warden
	_attack_motion.sample(warden, module.attacks, true)
	if is_instance_valid(warden):
		BossModel.hide_warden_body(warden)
		_step_jerk(delta)
		_step_lens(warden, delta)
		var open: bool = warden.staggered()
		# The three sockets orbit the mast. The clock turns on its own fixed axle.
		var axle: Vector3 = warden.global_position
		axle += _jerk_way * JERK_BACK * jerked()
		axle.y = _lens.global_position.y
		if module.phase == PHASE_SPIN.size() and not MotionPrefs.reduced_motion:
			_race += RACE_RATE * delta
		_dial.pose(delta, axle, module.ctx.player.shown_position(), _attack_motion, open, module.phase, _race, module.listens())
		if open != _open:
			_open = open
			BossModel.play(_lens_anim, "stagger_open", not open)
		var charging: bool = warden.is_charging()
		if charging != _charging:
			_charging = charging
			BossModel.play(_pulse_anim, "pulse_warn" if charging else "pulse")
	var phase: int = module.phase
	if phase != _phase:
		if phase > _phase and PHASE_CLIPS.has(phase):
			_break_age = 0.0
			if not BossModel.play(_base_anim, CLOCK_OUT_CLIPS[phase]):
				BossModel.play(_base_anim, PHASE_CLIPS[phase])
		_phase = phase
	_step_phase_visuals(delta)
	_step_attack()
	if module.state == module.DEFEATED and not _defeated:
		_defeated = true
		if not BossModel.play(_base_anim, DEFEAT_CLIP):
			BossModel.play(_base_anim, "final_quiet")
		BossModel.play(_kit_anim, "final_quiet")
		if not module.ctx.flow.victory_plan.is_valid():
			show_hired()


# One of its plates flies off, seen from where the player stands: beside the ball and past it, `side` 1 to the right.
func throw_plate(broken: int, ball: Vector3, looking: Vector3, side: float) -> Node3D:
	var plate := base.find_child("Mantle%d" % (broken - 1), true, false) as MeshInstance3D
	if plate == null:
		return null
	var across := looking.cross(Vector3.UP).normalized() * side
	var off := MindPlateOff.new()
	# It belongs to the room, whose floor it asks for, and goes with it.
	module.room.add_child(off)
	var from: Vector3 = module.warden.global_position
	from.y = ball.y + PLATE_FROM_UP
	off.throw(plate, from + across * PLATE_FROM_SIDE, across * PLATE_ACROSS - looking * PLATE_NEARER)
	return off


# Thrown back the way the ball was going.
func jerk(away: Vector3) -> void:
	_jerk_way = Vector3(away.x, 0.0, away.z).normalized()
	_jerk_age = 0.0


# How far it is thrown back right now, 1 at the blow.
func jerked() -> float:
	if _jerk_age >= JERK_SECONDS:
		return 0.0
	var fades := pow(1.0 - _jerk_age / JERK_SECONDS, 2.0)
	return fades if MotionPrefs.reduced_motion else fades * cos(_jerk_age * JERK_SWINGS * TAU)


func _step_jerk(delta: float) -> void:
	if _jerk_age >= JERK_SECONDS:
		return
	_jerk_age += delta
	var way: Vector3 = module.warden.global_basis.inverse() * _jerk_way
	var out := jerked()
	kit.position = Vector3.DOWN * Warden.HALF_HEIGHT + way * JERK_BACK * out
	kit.basis = Basis(Vector3.UP.cross(way).normalized(), JERK_LEAN * out) if way.length() > 0.1 else Basis.IDENTITY


# The machine stops where it stands: its shell stays on the floor when the Warden is gone.
func lay_down() -> void:
	_jerk_age = INF
	kit.transform = Transform3D(Basis.IDENTITY, Vector3.DOWN * Warden.HALF_HEIGHT)
	kit.reparent(module.pad, true)
	_stood = kit.position
	_axle = _dial.global_position


# `red` is how much of its light is left, `turning` how fast its hands still go round.
func show_rest(delta: float, red: float, turning: float, down: float) -> void:
	_life = red
	_race += RACE_RATE * turning * delta
	var gone := 1.0 - red
	kit.position = _stood + Vector3.DOWN * REST_SINK * gone
	kit.rotation.z = REST_LEAN * gone
	_axle = _axle.move_toward(Vector3(_axle.x, _lens.global_position.y - REST_DIAL_SINK * gone, _axle.z), REST_DIAL_RATE * delta)
	_dial.rest(_axle, red, _race, down)


func _step_lens(warden, delta: float) -> void:
	var seat: Vector3 = warden.family_point_at()
	if _lens_placed:
		_lens.global_position = _lens.global_position.lerp(seat, 1.0 - exp(-LENS_SETTLE * delta))
	else:
		_lens.global_position = seat
		_lens_placed = true
	var pivot := kit.to_global(Vector3(0.0, 6.0, 0.0))
	var span := _lens.global_position - pivot
	_lens_arm.global_transform = Transform3D(Basis.looking_at(span, Vector3.RIGHT).scaled_local(Vector3(1.0, 1.0, span.length())), pivot + span * 0.5)
	var to: Vector3 = module.ctx.player.ball_position() - _lens.global_position
	if to.length() > 0.5:
		_lens.global_basis = Basis.looking_at(to.normalized(), Vector3.UP if absf(to.normalized().y) < 0.95 else Vector3.FORWARD)


func _step_attack() -> void:
	if module.attack_count != _attack_seen and not module.attacks.is_empty():
		_attack_seen = module.attack_count
		_current = {"attack": module.attacks.back(), "struck": false}
		var family: String = String(_current["attack"]["family"])
		_aim(_current["attack"])
		var warn_clip: String = FAMILY_CLIPS.get(family, "lane_warn")
		BossModel.play(_kit_anim, warn_clip, false, -1.0, _warn_speed(warn_clip, _current["attack"]))
		return
	if _current.is_empty():
		return
	var live := false
	var done := true
	for h in _current["attack"]["hazards"]:
		if is_instance_valid(h):
			live = live or h.is_live()
			done = done and h.is_done()
	if live and not _current["struck"]:
		_current["struck"] = true
		BossModel.play(_kit_anim, "family_strike")
	elif done:
		BossModel.play(_kit_anim, "recovery")
		_current = {}


func _warn_speed(clip: String, attack: Dictionary) -> float:
	var hazards: Array = attack["hazards"]
	if hazards.is_empty() or not is_instance_valid(hazards[0]) or not _kit_anim.has_animation(clip):
		return 1.0
	var warn: float = hazards[0].warn_seconds
	if warn <= 0.0:
		return 1.0
	return clampf(_kit_anim.get_animation(clip).length / warn, WARN_SPEED_MIN, WARN_SPEED_MAX)


func _aim(attack: Dictionary) -> void:
	for h in attack["hazards"]:
		if not is_instance_valid(h):
			continue
		var dir := Vector3.ZERO
		if h.shape == h.Shape.LANE:
			dir = h.heading
		elif h.shape == h.Shape.SECTOR:
			var angle: float = (h.a_from + h.a_to) * 0.5
			dir = Vector3(cos(angle), 0.0, sin(angle))
		if dir.length() > 0.1:
			_recoil.global_basis = Basis.looking_at(dir.normalized(), Vector3.UP)
		return


func _attach_takeover_panel() -> void:
	if base == null:
		return
	var crown := base.find_child("CrownFrame", true, false) as Node3D
	if crown == null or crown.get_node_or_null(TAKEOVER_NODE) != null:
		return
	crown.add_child(build_takeover_panel())


static func build_takeover_panel() -> Node3D:
	var craft := preload("res://src/presentation/world23_chunk_craft.gd")
	var holder := Node3D.new()
	holder.name = TAKEOVER_NODE
	holder.position = Vector3(0.0, 0.0, 1.78)
	var bezel := MeshInstance3D.new()
	bezel.name = "Bezel"
	bezel.mesh = craft.get_takeover_bezel_mesh()
	bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(bezel)
	var plate := MeshInstance3D.new()
	plate.name = "Plate"
	plate.mesh = craft.get_takeover_plate_mesh()
	plate.position = Vector3(0.0, 0.0, 0.06)
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Palette.KINDNESS
	plate_mat.roughness = 0.88
	plate_mat.metallic = 0.0
	plate_mat.emission_enabled = false
	Palette.surface_grain(plate_mat)
	plate.material_override = plate_mat
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(plate)
	return holder


func _build_phase_assemblies() -> void:
	var vane_mat := Palette.solid(Palette.CHARCOAL.lightened(0.10))
	vane_mat.roughness = 0.48
	vane_mat.metallic = 0.52
	_crown_conduit_mat = Palette.solid(Palette.BRASS, 0.85, false)
	var crown := base.find_child("CrownFrame", true, false) as Node3D if base != null else null
	if crown != null:
		_crown_halo = Node3D.new()
		_crown_halo.name = "MindPhaseCrown"
		crown.add_child(_crown_halo)
		var ring_mesh := _cached_mesh("mind_halo_ring", func(st: SurfaceTool):
			_append_ring(st, Vector3.ZERO, 5.25, 5.65, 0.38, 36))
		var ring := MeshInstance3D.new()
		ring.name = "HaloConduitRing"
		ring.mesh = ring_mesh
		ring.position.y = 3.2
		_build_escapement()
		ring.material_override = _crown_conduit_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_crown_halo.add_child(ring)
		var vane_mesh := _cached_mesh("mind_halo_vane", func(st: SurfaceTool):
			PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.52, 6.8, 0.68), 0.1)
			PropMeshes.bevel_box(st, Vector3(0, 2.6, 0), Vector3(1.15, 2.4, 1.42), 0.18)
			for y in [1.65, 3.55]:
				PropMeshes.bevel_box(st, Vector3(0, y, 0), Vector3(1.32, 0.24, 1.58), 0.06))
		_crown_vanes.clear()
		for i in 6:
			var angle := TAU * float(i) / 6.0
			var pivot := Node3D.new()
			pivot.name = "HaloVanePivot%d" % i
			pivot.rotation.y = -angle
			pivot.position = Vector3(cos(angle) * 5.4, 0.0, sin(angle) * 5.4)
			_crown_halo.add_child(pivot)
			var vane := MeshInstance3D.new()
			vane.name = "HaloVane%d" % i
			vane.mesh = vane_mesh
			vane.material_override = vane_mat
			vane.position = Vector3(0.0, 3.1, 0.0)
			vane.rotation.z = -deg_to_rad(PHASE_VANE_DEG[0])
			vane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(vane)
			_crown_vanes.append(vane)
	if _lens != null:
		var shroud := Node3D.new()
		shroud.name = "MindLensShroud"
		_lens.add_child(shroud)
		_iris_core_mat = Palette.solid(Palette.ANCIENT, 1.0, false)
		var iris_ring := MeshInstance3D.new()
		iris_ring.name = "LensIrisCollar"
		iris_ring.mesh = _cached_mesh("mind_iris_collar", func(st: SurfaceTool):
			_append_ring(st, Vector3.ZERO, 0.85, 1.18, 0.22, 16))
		iris_ring.rotation.x = PI * 0.5
		iris_ring.material_override = _iris_core_mat
		iris_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shroud.add_child(iris_ring)
		var blade_mesh := _cached_mesh("mind_iris_blade", func(st: SurfaceTool):
			_append_box(st, Vector3.ZERO, Vector3(0.18, 0.92, 0.48)))
		_iris_blades.clear()
		for i in 4:
			var angle := TAU * float(i) / 4.0
			var pivot := Node3D.new()
			pivot.name = "IrisBladePivot%d" % i
			pivot.rotation.z = angle
			pivot.position = Vector3(cos(angle) * 1.05, sin(angle) * 1.05, -0.22)
			shroud.add_child(pivot)
			var blade := MeshInstance3D.new()
			blade.name = "IrisBlade%d" % i
			blade.mesh = blade_mesh
			blade.material_override = vane_mat
			blade.position = Vector3(0.12, 0.0, 0.0)
			blade.rotation.y = deg_to_rad(PHASE_IRIS_DEG[0])
			blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(blade)
			_iris_blades.append(blade)


func _build_clock_charge() -> void:
	var enamel := Palette.solid(Color("ffce77"), FlashGuard.spike(1.0, 2.2), false)
	var needle := _cached_mesh("mind_minute_hand", func(st: SurfaceTool):
		_append_box(st, Vector3(0, 1.96, 0), Vector3(0.13, 2.9, 0.12))
		_append_box(st, Vector3(0, 3.15, 0), Vector3(0.4, 0.54, 0.16)))
	for i in 2:
		var hand := MeshInstance3D.new()
		hand.mesh = needle
		hand.material_override = enamel
		hand.position.z = 4.21
		hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dial.add_child(hand)
		_hands.append(hand)
	_pulse_ring = MeshInstance3D.new()
	_pulse_ring.mesh = _cached_mesh("mind_pulse_collar", func(st: SurfaceTool):
		_append_ring(st, Vector3.ZERO, 1.91, 2.09, 0.1, 48))
	_pulse_ring.material_override = enamel
	_pulse_ring.rotation.x = PI * 0.5
	_pulse_ring.position.z = 4.21
	_pulse_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dial.add_child(_pulse_ring)


func _build_escapement() -> void:
	var brass := Palette.solid(Palette.BRASS)
	var wheel := _cached_mesh("mind_escape_wheel", func(st: SurfaceTool):
		for i in 24:
			var turn := Transform3D(Basis(Vector3.UP, i * TAU / 24.0), Vector3.ZERO)
			PropMeshes.bevel_box(st, Vector3(5.68, 0, 0), Vector3(0.8, 0.58, 0.65), 0.08, 0.5, turn)
			if i % 4 == 0:
				PropMeshes.bevel_box(st, Vector3(2.45, 0, 0), Vector3(4.92, 0.4, 0.5), 0.06, 0.5, turn)
		_append_ring(st, Vector3.ZERO, 4.76, 5.48, 0.65, 48))
	for i in 2:
		var gear := MeshInstance3D.new()
		gear.name = "EscapeWheel%d" % i
		gear.mesh = wheel
		gear.material_override = brass
		gear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_crown_halo.add_child(gear)
		_gears.append(gear)


func _step_phase_visuals(delta: float) -> void:
	var idx := clampi(_phase, 1, PHASE_VANE_DEG.size()) - 1
	var calm := MotionPrefs.reduced_motion
	_cadence_scale = 0.40 if _open else (1.0 if calm else float(PHASE_CADENCE[idx]))
	if _kit_anim != null and _kit_anim.assigned_animation == "attention":
		_kit_anim.speed_scale = _cadence_scale
	if _defeated:
		_cadence_scale *= _life
	if not calm:
		_clock += delta * _cadence_scale
	var wave := 0.0 if calm else sin(_clock * TAU * 1.35)
	var amp := 0.14
	_vane_deg = float(PHASE_VANE_DEG[idx]) * (0.55 if _open else 1.0)
	_iris_deg = STAGGER_IRIS_DEG if _open else float(PHASE_IRIS_DEG[idx])
	var focus := _attack_motion.wind * _attack_motion.wind
	var recoil := 0.0 if calm else _attack_motion.recoil
	var radial := _attack_motion.family == "rush"
	var winding := _attack_motion.wind > 0.0 and not _attack_motion.family.is_empty()
	if _pulse_ring != null:
		_pulse_ring.visible = winding and radial
		_pulse_ring.scale = Vector3.ONE * (1.1 if calm else 1.8 - 0.8 * focus)
	for i in _hands.size():
		_hands[i].visible = (winding and not radial) or _phase == PHASE_SPIN.size()
		_hands[i].rotation.z = (1.0 if i == 0 else -1.0) * (0.38 if calm else 1.45 - 1.39 * focus) if winding else -_race * (1.0 if i == 0 else RACE_SLOW)
	var wind_angle := 18.0 if radial else -18.0
	var vane_rad := deg_to_rad(_vane_deg + wind_angle * focus - 12.0 * recoil + 2.5 * wave)
	_break_age = minf(1.0, _break_age + delta)
	if not calm:
		_wheel_angle += delta * (2.15 * _life if _phase == 4 else _cadence_scale * 0.43)
	for i in _gears.size():
		var t := clampf((_break_age - 0.16 * i) / 0.58, 0.0, 1.0)
		var kick := 0.0 if calm else sin(PI * t) * (1.0 - t) * 2.0
		var gear := _gears[i]
		var radius := 1.22 if i == 0 else 0.92
		if _phase == 4:
			radius *= 1.46
		gear.scale = Vector3(radius, 1.0, radius)
		gear.rotation.y = (1.0 if i == 0 else -1.0) * (_wheel_angle + kick * 0.65)
		gear.position.y = 1.6 + 2.25 * i + kick * (2.8 if i == 1 else -1.45)
	var spread := 0.0 if calm else focus * (1.65 if radial else -1.35)
	for vane in _crown_vanes:
		if is_instance_valid(vane):
			vane.rotation.z = -vane_rad
			vane.position.x = 0.0 if _phase == 4 else spread
			vane.scale.y = 1.38 if _phase == 4 else 1.0
	if _crown_halo != null and is_instance_valid(_crown_halo) and not calm:
		var spin := 0.08 if _open else float(PHASE_SPIN[idx])
		_crown_halo.rotation.y -= spin * _life * delta
		_crown_halo.position.y = -0.35 - 0.3 * recoil if _open else 0.25 * float(idx) + 1.25 * focus - 0.65 * recoil
	var iris_rad := deg_to_rad(_iris_deg - 14.0 * focus + 25.0 * recoil + 3.0 * wave)
	for blade in _iris_blades:
		if is_instance_valid(blade):
			blade.rotation.y = iris_rad
	if _crown_conduit_mat != null:
		var col := Palette.ANCIENT if _open else Color("82d9ff").lerp(Palette.BRASS, 0.16 * idx + 0.5 * focus)
		var e := FlashGuard.spike(2.0, 2.8) if _open else (0.85 if idx == 0 else (2.0 if idx == 1 else FlashGuard.spike(2.0, 2.9)))
		_crown_conduit_mat.albedo_color = col
		_crown_conduit_mat.emission = col
		_crown_conduit_mat.emission_energy_multiplier = FlashGuard.spike(e, e * (1.0 + amp * wave)) * _life
	if _iris_core_mat != null:
		var icol := Palette.ANCIENT if _open else Palette.ANCIENT.lerp(Palette.BRASS, 0.30 * float(idx))
		var ie := FlashGuard.spike(2.0, 3.2) if _open else (1.0 + 0.75 * float(idx) if idx < 2 else FlashGuard.spike(1.5, 1.0 + 0.75 * float(idx)))
		_iris_core_mat.albedo_color = icol
		_iris_core_mat.emission = icol
		ie = FlashGuard.spike(ie, ie * (1.0 + 0.85 * focus + 1.2 * recoil))
		_iris_core_mat.emission_energy_multiplier = FlashGuard.spike(ie, ie * (1.0 + amp * wave)) * _life


func phase_visual_state() -> Dictionary:
	return {
		"phase": _phase,
		"staggered": _open,
		"vane_deg": _vane_deg,
		"iris_deg": _iris_deg,
		"cadence_scale": _cadence_scale,
		"conduit_energy": _crown_conduit_mat.emission_energy_multiplier if _crown_conduit_mat != null else 0.0,
		"iris_energy": _iris_core_mat.emission_energy_multiplier if _iris_core_mat != null else 0.0,
		"vane_count": _crown_vanes.size(),
		"iris_count": _iris_blades.size(),
	}


static func _cached_mesh(key: String, builder: Callable) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	_q(st, center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z))
	_q(st, center + Vector3(h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, h.y, -h.z), center + Vector3(h.x, h.y, -h.z))
	_q(st, center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(h.x, h.y, h.z))
	_q(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(-h.x, -h.y, h.z), center + Vector3(-h.x, h.y, h.z), center + Vector3(-h.x, h.y, -h.z))
	_q(st, center + Vector3(-h.x, h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z))
	_q(st, center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(-h.x, -h.y, h.z))


static func _append_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs: int) -> void:
	var hh := height * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var ti0 := center + Vector3(c0 * r_in, hh, s0 * r_in)
		var to0 := center + Vector3(c0 * r_out, hh, s0 * r_out)
		var ti1 := center + Vector3(c1 * r_in, hh, s1 * r_in)
		var to1 := center + Vector3(c1 * r_out, hh, s1 * r_out)
		var bi0 := center + Vector3(c0 * r_in, -hh, s0 * r_in)
		var bo0 := center + Vector3(c0 * r_out, -hh, s0 * r_out)
		var bi1 := center + Vector3(c1 * r_in, -hh, s1 * r_in)
		var bo1 := center + Vector3(c1 * r_out, -hh, s1 * r_out)
		_q(st, ti0, to0, to1, ti1)
		_q(st, bo0, bi0, bi1, bo1)
		_q(st, to0, bo0, bo1, to1)
		_q(st, bi0, ti0, ti1, bi1)


static func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_uv(Vector2(v.x, v.y))
		st.add_vertex(v)


func show_hired() -> void:
	dismiss_hired()
	var card := LoreRows.HIRED_CEREMONY
	_hired = _card_layer(HIRED_NODE)
	var root: Control = _hired.get_child(0)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var stamp := _label(String(card["stamp"]), UiFonts.face(UiTokens.Hand.KEEPER), 132, Palette.RUST)
	stamp.name = "Stamp"
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp.add_theme_color_override("font_outline_color", Palette.LEDGER_CREAM)
	stamp.add_theme_constant_override("outline_size", 6)
	box.add_child(stamp)
	var memo := _label(String(card["memo"]), UiFonts.face(UiTokens.Hand.OLD_WORKS), 18, Palette.LEDGER_CREAM)
	memo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	memo.add_theme_color_override("font_outline_color", Palette.CHARCOAL)
	memo.add_theme_constant_override("outline_size", 5)
	box.add_child(memo)
	stamp.rotation_degrees = STAMP_TILT_DEG
	stamp.scale = Vector2.ONE * STAMP_LAND_SCALE
	stamp.resized.connect(func(): stamp.pivot_offset = stamp.size * 0.5)
	var land := stamp.create_tween()
	land.tween_property(stamp, "scale", Vector2.ONE, STAMP_LAND_S)
	_hired_left = float(card["duration_s"])


func dismiss_hired() -> void:
	_hired_left = 0.0
	if is_instance_valid(_hired):
		_hired.queue_free()
	_hired = null


# The kit may stay behind on the arena's floor.
func _exit_tree() -> void:
	dismiss_hired()
	BossModel.give_back(_parts)


func _input(event: InputEvent) -> void:
	if _hired_left <= 0.0:
		return
	var accept := InputMap.has_action("ui_accept") and event.is_action_pressed("ui_accept")
	var cancel := InputMap.has_action("ui_cancel") and event.is_action_pressed("ui_cancel")
	var jump := InputMap.has_action("cl_jump") and event.is_action_pressed("cl_jump")
	if accept or cancel or jump:
		dismiss_hired()


func _step_cards(delta: float) -> void:
	if _hired_left > 0.0:
		_hired_left -= delta
		if _hired_left <= 0.0:
			dismiss_hired()
		else:
			_fade(_hired, _hired_left)


static func _fade(layer: CanvasLayer, left: float) -> void:
	if is_instance_valid(layer) and left < CARD_FADE_S:
		(layer.get_child(0) as Control).modulate.a = clampf(left / CARD_FADE_S, 0.0, 1.0)


func _card_layer(node_name: String) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = node_name
	layer.layer = CARD_LAYER
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	return layer


static func _label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


# The pad is flat. Keep the hot metal inside the committed marks and let it
# cool during the half-second the fight retains each spent hazard.
class FloorContact extends MeshInstance3D:
	var hazard: Hazard
	var heat := Palette.solid(Color("ffce77"), 1.0, false)

	func _physics_process(_delta: float) -> void:
		sync()

	func sync() -> void:
		visible = hazard.is_live() or hazard.is_done()
		if not visible:
			return
		var spent := hazard.is_done()
		var cooling := clampf((hazard.age - hazard.warn_seconds - hazard.live_seconds) / 0.5, 0.0, 1.0)
		var ember := Color("b4542c").lerp(Color("392e30"), cooling)
		heat.albedo_color = ember if spent else Color("ffce77")
		heat.emission = heat.albedo_color
		heat.emission_energy_multiplier = FlashGuard.emit(1.3 * (1.0 - cooling)) if spent else FlashGuard.spike(1.0, 3.8)
		if hazard.shape == Hazard.Shape.SECTOR:
			rotation.y = -hazard.sweep_angle()
			global_position = hazard.centre + basis.x.normalized() * hazard.r_in + Vector3.UP * 0.15
		elif hazard.shape == Hazard.Shape.LANE:
			scale.x = hazard.half_width * (0.38 if spent else 1.0)


static func attach_contact(h: Hazard) -> FloorContact:
	var mark := FloorContact.new()
	mark.name = "ClockContact"
	mark.hazard = h
	mark.material_override = mark.heat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(mark)
	mark.global_position = h.centre + Vector3.UP * 0.15
	match h.shape:
		Hazard.Shape.LANE:
			mark.mesh = _cached_mesh("mind_hot_rails", func(st: SurfaceTool):
				for side in [-0.38, 0.38]:
					_append_box(st, Vector3(side, 0, 0), Vector3(0.16, 0.055, 1.0)))
			mark.global_position += h.heading * (h.length - h.back) * 0.5
			mark.basis = Basis.looking_at(h.heading).scaled_local(Vector3(h.half_width, 1, h.length + h.back))
		Hazard.Shape.ANNULUS:
			mark.mesh = _cached_mesh("mind_hot_band", func(st: SurfaceTool):
				_append_ring(st, Vector3.ZERO, 0.984, 1.016, 0.055, 96))
			var radius := (h.r_in + h.r_out) * 0.5
			mark.scale = Vector3(radius, 1, radius)
		Hazard.Shape.SECTOR:
			mark.mesh = _cached_mesh("mind_hot_hand", func(st: SurfaceTool):
				_append_box(st, Vector3(0.5, 0, 0), Vector3(1, 0.055, 0.66)))
			mark.scale.x = h.r_out - h.r_in
	mark.sync()
	return mark
