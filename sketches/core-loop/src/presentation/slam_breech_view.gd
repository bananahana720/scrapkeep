extends Node3D

# What the slam breech looks, sounds and feels like. Two leaves stand on the arms of the gun over the ball: shut they
# are one block, open they hang apart like a V. Between them a copper hammer is drawn back by the charge and strikes.
# The ear alone can tell the state: three clicks up and a low clunk is full, a rattle is open, a deep chunk with a note
# is loaded. The note climbs with every slammed shot in a row.

const SlamBreech := preload("res://src/combat/slam_breech.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Sounds := preload("res://src/presentation/slam_breech_sounds.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")

const VOICES := 8
const ROOM_S := 0.3
const NOTE_MIDI := 74
const NOTCHES := [0.25, 0.5, 0.75]
const TEETH := 4

const LEAF := Vector3(0.31, 0.5, 0.36)
const HINGE := Vector3(0.33, 1.38, 0.0)
const OPEN_DEG := 66.0
const FALL_S := 0.1
const FALL_AFTER_S := 0.1
const SLAM_S := 0.035
const RATTLE_DEG := 4.0
const RATTLE_HZ := 11.0
const HAMMER := Vector3(0.24, 0.24, 0.3)
const HAMMER_AT := Vector3(0.0, 1.62, 0.34)
const DRAW_M := 0.3
const STRIKE_M := 0.22
const STRIKE_S := 0.2
const POP := 0.3
const POP_S := 0.18
const REDUCED := 0.35

const PLATES := 12
const PLATE_S := 8.0
const PLATE_SIZE := Vector3(0.34, 0.06, 0.24)
const GRAVITY := 24.0
const SHOT_KICK := 0.35

var _ctx
var _combat
var _breech: SlamBreech
var _juice
var _audio
var _voices: Array[AudioStreamPlayer] = []
var _voice := 0
var _rig: Node3D
var _leaves: Array[Node3D] = []
var _hammer: Node3D
var _coat: StandardMaterial3D
var _notch := 0
var _tooth := 0
var _was_full := false
var _since_shot := 9.0
var _since_slam := 9.0
var _strength := 0.0
var _swing := 0.0
var _clock := 0.0
var _seek := 0.0
var _plates: MultiMesh
var _plate_next := 0
var _plate_rows: Array[Dictionary] = []


func setup(ctx, combat, juice, audio) -> void:
	_ctx = ctx
	_combat = combat
	_breech = combat.breech
	_juice = juice
	_audio = audio
	Sounds.warm()
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		# Past the limiter that holds all effects at one level under the music, or the gun drowns. _say keeps to the
		# player's own setting for the effects.
		voice.bus = &"Master"
		add_child(voice)
		_voices.append(voice)
	_build_plates()
	_breech.opened.connect(_on_opened)
	_breech.slammed_shut.connect(_on_slammed)
	_breech.cranked_shut.connect(func(): _say("shut"))
	_breech.unloaded.connect(func(): _say("unload"))
	_breech.clacked.connect(func():
		_say("clack")
		_feel("breech_clack"))
	_ctx.events.shot_fired.connect(_on_shot)


func _exit_tree() -> void:
	if is_instance_valid(_rig):
		_rig.queue_free()


func leaf_deg() -> float:
	return _swing * OPEN_DEG


func _on_shot(weapon: String, _from: Vector3, _to: Vector3) -> void:
	if weapon != Weapons.ARC_CASTER or _combat.weapon_driver.state_snapshot()["last_shot_kind"] != WeaponDriver.SHOT_SPARK:
		return
	_since_shot = 0.0
	_strength = 0.3
	_say("tap")
	_feel("breech_tap")


func _on_opened(charge: float, slammed: bool, _row: int) -> void:
	_since_shot = 0.0
	_strength = 1.0 if slammed else lerpf(0.5, 0.85, charge)
	_notch = 0
	_tooth = 0
	_was_full = false
	_audio.give_room(_breech.tuning.music_back, ROOM_S)
	_say("slammed_shot" if slammed else "shot", 0.0 if slammed else lerpf(-7.0, 0.0, charge))
	_feel("breech_shot", 1.0 if slammed else charge)
	if slammed and not MotionPrefs.reduced_motion:
		_ctx.camera.kick(-_ctx.aim_forward(), SHOT_KICK)
	if charge >= 1.0:
		_eject()


func _on_slammed(row: int) -> void:
	_since_slam = 0.0
	_audio.give_room(_breech.tuning.music_back, ROOM_S)
	_say("slam")
	_say("note", -4.0, Harmony.ladder_ratio(NOTE_MIDI, mini(row, 7)))
	_feel("breech_slammed")


func _say(id: String, db := 0.0, pitch := 1.0) -> void:
	var voice := _voices[_voice]
	_voice = (_voice + 1) % VOICES
	voice.stream = Sounds.stream(id)
	voice.volume_db = _breech.tuning.loud_db + db + AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX"))
	voice.pitch_scale = pitch
	voice.play()


func _feel(fact: String, share := 1.0) -> void:
	if _juice != null:
		_juice.rumble(fact, share)


func _process(delta: float) -> void:
	if _ctx == null:
		return
	_clock += delta
	_since_shot += delta
	_since_slam += delta
	_hear_charge()
	_hear_crank()
	_step_plates(delta)
	if not _mounted(delta):
		return
	_rig.visible = _combat.weapon_driver.breech != SlamBreech.OFF
	if _rig.visible:
		_pose(delta)


func _hear_charge() -> void:
	var charge: float = _combat.weapon_driver.charge_fraction()
	if charge <= 0.0 or _breech.state != SlamBreech.SHUT:
		_notch = 0
		_was_full = false
		return
	while _notch < NOTCHES.size() and charge >= NOTCHES[_notch]:
		_say("notch", 0.0, [1.0, 1.28, 1.61][_notch])
		_notch += 1
	if charge >= 1.0 and not _was_full:
		_was_full = true
		_say("full", 1.0)
		_feel("breech_full")


func _hear_crank() -> void:
	if _breech.state != SlamBreech.OPEN:
		_tooth = 0
		return
	var tooth := int(_breech.shut_share() * TEETH)
	if tooth > _tooth and tooth < TEETH:
		_say("tooth", 0.0, 1.0 + 0.12 * tooth)
	_tooth = tooth


func _pose(delta: float) -> void:
	var move := REDUCED if MotionPrefs.reduced_motion else 1.0
	var open := _breech.state == SlamBreech.OPEN
	if open:
		# It falls, bounces once, and the crank brings it up tooth by tooth.
		var fall := clampf((_since_shot - FALL_AFTER_S) / FALL_S, 0.0, 1.0)
		var bounce := 0.22 * sin(PI * clampf((_since_shot - FALL_AFTER_S - FALL_S) / 0.12, 0.0, 1.0)) * move
		var up := floorf(_breech.shut_share() * TEETH) / TEETH
		var hang := fall * fall - bounce - up * 0.55
		_swing = hang if fall < 1.0 else move_toward(_swing, hang, delta * 9.0)
	else:
		_swing = move_toward(_swing, 0.0, delta / SLAM_S if _since_slam < 0.5 else delta * 8.0)
	var rattle := sin(_clock * TAU * RATTLE_HZ) * RATTLE_DEG * move if open else 0.0
	var pop := 1.0 + POP * move * (1.0 - clampf(_since_slam / POP_S, 0.0, 1.0))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_leaves[i].rotation.z = -side * deg_to_rad(_swing * OPEN_DEG + (rattle * (2.0 if _breech.jammed() else 1.0) if _swing > 0.2 else 0.0))
		_leaves[i].scale = Vector3(pop, 1.0, pop)
	var drawn: float = _combat.weapon_driver.charge_fraction() if _breech.state == SlamBreech.SHUT else 0.0
	drawn = floorf(drawn * 4.0) / 4.0 if drawn < 1.0 else 0.92
	var strike := 0.0
	if _since_shot < STRIKE_S:
		var t := _since_shot / STRIKE_S
		strike = _strength * (1.0 - t) * cos(t * PI * 1.6)
	_hammer.position = HAMMER_AT + Vector3(0.0, 0.0, (drawn * DRAW_M - strike * STRIKE_M) * move)
	var tone: Color = Palette.LEDGER_CREAM
	if _breech.state == SlamBreech.LOADED:
		tone = Palette.ARC
	elif not open:
		tone = Palette.COPPER
	_coat.albedo_color = tone


func _mounted(delta: float) -> bool:
	if is_instance_valid(_rig) and _rig.is_inside_tree():
		return true
	_seek -= delta
	if _seek > 0.0:
		return false
	_seek = 0.25
	var arm: Node3D = _ctx.player.pod_mount().find_child("Emitter_L", true, false)
	if arm == null:
		return false
	_build(arm.get_parent())
	return true


func _build(ring: Node3D) -> void:
	if is_instance_valid(_rig):
		_rig.queue_free()
	_rig = Node3D.new()
	_rig.name = "SlamBreech"
	_leaves.clear()
	_coat = Palette.solid(Palette.COPPER)
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(HINGE.x * side, HINGE.y, HINGE.z)
		hinge.add_child(_box(LEAF, _coat, Vector3(-side * LEAF.x * 0.5, LEAF.y * 0.5, 0.0)))
		# A dark band round each leaf keeps the two apart when they are shut, and shows the shape against a pale sky.
		hinge.add_child(_box(LEAF * Vector3(1.06, 0.26, 1.1), Palette.solid(Palette.CHARCOAL), Vector3(-side * LEAF.x * 0.5, LEAF.y * 0.3, 0.0)))
		hinge.add_child(_box(Vector3(0.14, 0.14, 0.46), Palette.solid(Palette.CHARCOAL), Vector3.ZERO))
		_rig.add_child(hinge)
		_leaves.append(hinge)
	_hammer = _box(HAMMER, Palette.solid(Palette.BRASS), HAMMER_AT)
	_rig.add_child(_hammer)
	ring.add_child(_rig)


static func _box(size: Vector3, coat: Material, at: Vector3) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = _box_mesh(size)
	out.material_override = coat
	out.position = at
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


static func _box_mesh(size: Vector3) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftedGear.add_beveled_box(surface, Transform3D.IDENTITY, size, minf(size.y, size.x) * 0.16, Color.WHITE, Color.WHITE)
	surface.generate_normals()
	return surface.commit()


# --- The spent plates: they fly off to the side with the ball's own speed, land, and lie there a while.

func _build_plates() -> void:
	_plates = MultiMesh.new()
	_plates.transform_format = MultiMesh.TRANSFORM_3D
	_plates.mesh = _box_mesh(PLATE_SIZE)
	_plates.instance_count = PLATES
	for i in PLATES:
		_plate_rows.append({"left": 0.0})
		_plates.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	var view := MultiMeshInstance3D.new()
	view.multimesh = _plates
	view.material_override = Palette.solid(Palette.COPPER)
	view.top_level = true
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func _eject() -> void:
	if MotionPrefs.reduced_motion:
		return
	var turn: Basis = _rig.global_basis.orthonormalized() if is_instance_valid(_rig) and _rig.is_inside_tree() else Basis.IDENTITY
	var at: Vector3 = _ctx.player.shown_position() + turn * Vector3(0.4, 1.7, 0.2)
	_plate_rows[_plate_next] = {"left": PLATE_S, "at": at, "going": _ctx.player.planar_velocity() * 0.8 + turn * Vector3(4.5, 5.0, 1.0),
		"turn": turn, "spin": turn * Vector3(0.4, 0.3, -1.0).normalized(), "rate": 16.0, "hits": 0}
	_plate_next = (_plate_next + 1) % PLATES


func _step_plates(delta: float) -> void:
	for i in PLATES:
		var row := _plate_rows[i]
		if float(row["left"]) <= 0.0:
			continue
		row["left"] = float(row["left"]) - delta
		if int(row["hits"]) < 3:
			row["going"] += Vector3.DOWN * GRAVITY * delta
			row["at"] += row["going"] * delta
			row["turn"] = Basis(row["spin"], float(row["rate"]) * delta) * (row["turn"] as Basis)
			var floor_y: float = _ctx.terrain.height(row["at"].x, row["at"].z) + PLATE_SIZE.y * 0.5
			if row["at"].y <= floor_y:
				_land_plate(row, floor_y)
		var small := clampf(float(row["left"]) / 0.4, 0.0, 1.0)
		_plates.set_instance_transform(i, Transform3D((row["turn"] as Basis).orthonormalized().scaled(Vector3.ONE * small), row["at"]))


func _land_plate(row: Dictionary, floor_y: float) -> void:
	row["at"].y = floor_y
	row["hits"] = int(row["hits"]) + 1
	if int(row["hits"]) == 1:
		_say("plate", -9.0)
	var going: Vector3 = row["going"]
	row["going"] = Vector3(going.x * 0.45, absf(going.y) * 0.35, going.z * 0.45)
	row["rate"] = float(row["rate"]) * 0.6
	if int(row["hits"]) >= 3:
		row["turn"] = Basis(Vector3.UP, (row["turn"] as Basis).get_euler().y)
