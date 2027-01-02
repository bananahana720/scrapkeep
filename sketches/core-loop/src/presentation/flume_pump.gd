extends Node3D

## The ball flew through the wheel.
signal clanged(at: Vector3)

const Pressure := preload("res://src/combat/flume_pressure.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Flood := preload("res://src/presentation/flume_flood.gd")
const Driver := preload("res://src/combat/warden_flume.gd")
const Booms := preload("res://src/combat/flume_booms.gd")
const ReliefValve := preload("res://src/combat/relief_valve.gd")
const Wreck := preload("res://src/combat/flume_wreck.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Palette := preload("res://src/core/palette.gd")
# The relief valve hangs beside the neck, on the right hand of whoever looks at the pump, clear of the wheel.
const VALVE_BESIDE := 8.5
const VALVE_UP := 8.0
const VALVE_GROWN := 1.4
const VALVE_PIPE := 0.4
const Tuning := preload("res://src/movement/tuning.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
# A part that stands between the camera and the ball lets it shine through. No part of the pump ever goes. The dither is
# on all the time and only its distances change, so nothing has to be compiled in the middle of the fight.
const GLASS := 0.66
# A horn that swings through the camera is dark inside, and as glass it would still darken half the picture. All of it
# thins out almost wholly while the lens is in it. So does any part this near before the lens: it fills the picture.
const THIN := 0.94
# Inside the housing the lens would see its posts and its floor plate. There all of the housing goes, nearer than 20 m.
const GONE := 1.02
const HOUSING_RATE := 20.0
# This near its middle the shell never turns to glass before what it covers has gone, or comes back after it.
const HOUSING_NEAR := 14.0
const HOUSING_LEFT := 16.0
const COVERS := 0.3
const CLEARED := 0.9
# The wheel holds the line, so it stays in the picture until the lens is as good as in it.
const NEAR_WHEEL := 1.0
const NEAR_WHEEL_LEFT := 1.5
# This near, a part beside the way to the ball goes too.
const TOUCHES := 1.0
const TOUCHES_LEFT := 1.5
# What is spared of the parts too far off to look at, for rounding.
const APART := 0.1
# The horn's own room. A ball that is in it, or gets there in this time, draws the lens in after it.
const COMES_IN := 0.15
const HORN_ROOM := AABB(Vector3(-2.3, -3.6, -3.6), Vector3(7.0, 8.7, 7.2))
# While a horn is as good as gone, thin lines still say where it hangs: rings along the bell, X how far in and Y how wide,
# and four ribs from one to the next.
const LINES: Array[Vector2] = [Vector2(-1.15, 3.0), Vector2(1.4, 2.1), Vector2(3.9, 1.25)]
const LINE := 0.06
const DITHER_SPAN := 1000.0
const GLASS_RATE := 5.0
# So long the ball must be in plain sight before the glass turns solid again, and the lens away from a part before that part
# is more than a shadow again.
const STAYS := 0.3
# And the way from the lens to the ball must pass this far beside a part, in the model's own size, before it comes back.
const CLEARS := 1.5
# The fallen shaft and its lamps go as soon as that way comes this near to them, in metres.
const SHAFT_NEAR := 1.0
# Around the ball's middle: this much of it must be free to see.
const PEEK := 0.75
# Heights on the models, before they are drawn SIZE times as large.
const SIZE := Driver.SIZE
const SEATED := 0.65
const PLUME := 3.5
const ARM_ABOVE_LIP := 5.85
const BOOM_HEIGHT := 8.7
# How far a cap swings up while it is wound, and how much further once it is open. A blow makes it rattle. Seen from the
# front, the gap below it is a third of the mouth after the first quarter of the way, and grows evenly from there. Behind
# the gap the mouth is black until the cap flies open.
const WOUND := deg_to_rad(75.0)
const GAPES := 0.6
const MOUTH := Vector3(-0.95, 0.0, 0.0)
const MOUTH_RADIUS := 2.65
const FLUNG := deg_to_rad(45.0)
const RATTLE := deg_to_rad(13.0)
const RATTLE_TIME := 0.7
const ARM_REACH := 5.4
# In the second round the horns swing up, and the booms slide out a little to hold them.
const STRETCH := 1.06
# The handle and its yoke, as a share of the model. The arm's end droops until the handle hangs at its height.
const HANDLE_SIZE := 0.62
# A ball that flies through the wheel clangs once, and not again so soon.
const CLANG_APART := 0.6
const HANG := 2.5
# A knock swings the wheel under its hinge toward the way that winds, like a struck bell.
const KICK := deg_to_rad(56.0)
const KICK_TIME := 0.62
const CREAKS := 2
# Out of the hook's reach in the last round the wheel swings this far on its chain, once in so many seconds. As the hook
# takes it, it hangs still.
const SWAY := deg_to_rad(9.0)
const SWAY_TIME := 3.0
const SETTLES := 3.0
# Worn cream paint says that the player can use it.
const CREAM := Color("e8e2d5")
# In the second round the wheel winds one way only. Arrowheads bolted round the foot show which, each on a dark plate.
# In metres, as the ball sees them: how far out, how high, how far they lean in with the shell, how many, one arm of the head, and how far the plate stands out.
const WAY_OUT := 8.12
const WAY_HIGH := 2.2
const WAY_LEANS := deg_to_rad(20.0)
const WAY_COUNT := 10
const WAY_ARM := Vector3(1.55, 0.44, 0.1)
const WAY_EDGE := 0.17
# They go round the foot with the wheel's way, so nobody takes them for a way to roll. In radians a second.
const WAY_RUNS := 0.5
# Steam over the hot water: a puff this often, this far beside the ball.
const PUFFS := 0.14
const PUFF_OUT := 4.5
# The iron of the pipe, as its corners carry it, and how far along it the torn edge begins.
const TORN := Color(0.03, 0.06, 0.06)
const TORN_FROM := 2.5
const DROOP := SEATED + ARM_ABOVE_LIP - HANG * HANDLE_SIZE - Driver.REST_HEIGHT / SIZE
# The lens has its last place only once the picture is posed. What is solid pulls it in before that.
const AFTER_LENS := 92
# The plate under the tower's foot and over its hollow, in the model's own size: how high, how wide.
const SOLES: Array[Vector2] = [Vector2(-0.05, 4.4), Vector2(0.62, 2.35)]
const SOLE := "5d6a68"
const RIBS := "8a7a63"
const RIB := 0.16
const RIB_COUNT := 8
# What the spent core flies apart into: plates round it, in two rows.
const STAVES := 12
const STAVE := Vector3(2.2, 2.4, 0.14)
const STAVE_SPREAD := 10.0
const STAVE_AHEAD := 1.1
const STAVE_LIFT := 6.0
# A plate in the air that comes this near the lens, or this near the way from the lens to the ball, leaves the picture.
const STAVE_NEAR := 4.5
const STAVE_BESIDE := 0.9
const BracedPlate := preload("res://src/presentation/braced_plate.gd")
const WaterBurst := preload("res://src/presentation/water_burst.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const GateView := preload("res://src/presentation/flume_gate_view.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const PUMP := "res://assets/models/world_one/flume_pump_"
const COLUMN := [preload(PUMP + "column.glb"), preload(PUMP + "column_lod60.glb")]
const BELL := [preload(PUMP + "bell.glb"), preload(PUMP + "bell_lod60.glb")]
const CORE := [preload(PUMP + "core.glb"), preload(PUMP + "core_lod60.glb")]
const ARM := [preload(PUMP + "arm.glb"), preload(PUMP + "arm_lod60.glb")]
const HANDLE := [preload(PUMP + "handle.glb"), preload(PUMP + "handle_lod60.glb")]
const WHISTLE := [preload(PUMP + "whistle.glb"), preload(PUMP + "whistle_lod60.glb")]
const OUTLET := [preload(PUMP + "outlet.glb"), preload(PUMP + "outlet_lod60.glb")]
const BOOM := [preload(PUMP + "boom.glb"), preload(PUMP + "boom_lod60.glb")]
const HORN := [preload(PUMP + "horn.glb"), preload(PUMP + "horn_lod60.glb")]
const SHEET := "res://assets/textures/plates/plates_"
const PLATES: Array[Texture2D] = [preload(SHEET + "albedo.png"), preload(SHEET + "normal.png"), preload(SHEET + "orm.png")]
const LAMP := [preload(PUMP + "lamp.glb"), preload(PUMP + "lamp_lod60.glb")]

var _iron := _paint("34444a")
var _grip := _paint("ffe375", 0.58)
var _hot := _paint("ffb02e", 0.85)
var _danger := _paint(Palette.HAZARD.to_html(false), 0.85)
var _steel: BaseMaterial3D
# The same steel with the sheet of riveted plates over it, for the parts that were laid out for it.
var _plates: BaseMaterial3D
var _plated_parts: Dictionary[MeshInstance3D, bool] = {}
var _rig := Node3D.new()
var _lid := Node3D.new()
var _frame := Node3D.new()
var _booms: Array[Node3D] = []
var _horns: Array[Node3D] = []
var _caps: Array[Node3D] = []
var _dark: Array[MeshInstance3D] = []
var _lines: Array[MeshInstance3D] = []
var _handle := Node3D.new()
var _arm := Node3D.new()
var _extension: Node3D
var _hanger: Node3D
var _column: Node3D
var _heat_ring: MeshInstance3D
var _lamps: Array[Node3D] = []
var _lenses: Array[MeshInstance3D] = []
# The lamps of the fallen tower turn to glass with its shaft: their paints, and the room they take up in the tower.
var _lamp_paints: Dictionary[Material, BaseMaterial3D] = {}
var _lamp_parts: Array[MeshInstance3D] = []
var _lamp_room := AABB()
var _lamp_glass := 0.0
var _shaft: MeshInstance3D
var _fallen: Node3D
var _staves: Array[BracedPlate.Shard] = []
var _near: Dictionary[MeshInstance3D, Mesh] = {}
var _far: Dictionary[MeshInstance3D, Mesh] = {}
var _distant := false
var _low_meshes: Dictionary[PackedScene, Dictionary] = {}
var _cap: MeshInstance3D
var _spent: Node3D
var _pipe: Node3D
var _steam: Node3D
var _throats: Array[MeshInstance3D] = []
var _rattle: Array[float] = [0.0, 0.0, 0.0]
var _ball: Node
var _shapes: Dictionary[MeshInstance3D, TriangleMesh] = {}
var _lift := 0.0
var _open := 0.0
var _last := 0.0
var _heat := 0.0
var _kick := KICK_TIME
var _mark: Node3D
var _gate: GateView
var _flood := Flood.new()
var _blast := WaterBurst.new()
var _ring: MeshInstance3D
var _away := 0.0
var _in_wheel := false
var _clang_rest := 0.0
var _creamed := false
var _veils: Dictionary[MeshInstance3D, Array] = {}
# What makes up the housing round the foot: true for its shell, false for what stands in it.
var _housing: Dictionary[MeshInstance3D, bool] = {}
# So long the lens has been out of the housing.
var _outside := STAYS
var _beside := false
var _coats: Dictionary[MeshInstance3D, Dictionary] = {}
var _glass: Dictionary[MeshInstance3D, float] = {}
var _horn_of: Dictionary[MeshInstance3D, int] = {}
var _clear_for: Dictionary[MeshInstance3D, float] = {}
var _far_for: Dictionary[MeshInstance3D, float] = {}
var _wants: Dictionary[MeshInstance3D, float] = {}
var _own: Dictionary[MeshInstance3D, bool] = {}
# The arrowheads round the foot, and the way they point.
var _way := MeshInstance3D.new()
var _way_turn := 0.0
var _boiling := false
var _puff_rest := 0.0
var _puffs := 0
var _note := 0
var _note_at := 0.0
var _creaked := 0
var _ended := false
var _quiet: AudioEffectAmplify


static func _paint(hex: String, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = 0.86
	mat.metallic_specular = 0.12
	mat.metallic = 0.27
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = FlashGuard.emit(glow)
	return mat


# The sheet is multiplied with the colours the parts were painted in, and its relief shades them. No shine: a glint on the
# bell would stand against the amber marks.
static func _plated(steel: BaseMaterial3D) -> BaseMaterial3D:
	var plates := steel.duplicate() as BaseMaterial3D
	plates.albedo_texture = PLATES[0]
	plates.normal_enabled = true
	plates.normal_texture = PLATES[1]
	plates.ao_enabled = true
	plates.ao_texture = PLATES[2]
	plates.ao_light_affect = 0.3
	plates.roughness = 1.0
	plates.roughness_texture = PLATES[2]
	plates.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	plates.metallic = 1.0
	plates.metallic_texture = PLATES[2]
	plates.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return plates


# Both exports have the same named pivots. Retain one hierarchy so a
# distance change cannot reset the lamps, the broken pipe or the flying lid.
func _mount(parent: Node3D, pair: Array, at := Vector3.ZERO, veiled := true) -> Node3D:
	var item := (pair[0] as PackedScene).instantiate() as Node3D
	var lod: PackedScene = pair[1]
	if not _low_meshes.has(lod):
		var distant := lod.instantiate()
		var named := {}
		for low: MeshInstance3D in distant.find_children("*", "MeshInstance3D", true, false):
			BossModel.colour_view(low)
			named[low.name] = low.mesh
		_low_meshes[lod] = named
		distant.free()
	parent.add_child(item)
	item.position = at
	for piece: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		BossModel.colour_view(piece)
		# The bell, arm and forty lamp hoods share the same bright steel.
		# Override both LODs without changing the cached artist material.
		var plate := piece.mesh.surface_get_material(0) as BaseMaterial3D
		if plate != null and plate.resource_name == "hot_steel":
			if _steel == null:
				_steel = plate.duplicate() as BaseMaterial3D
				_steel.roughness = 0.86
				_steel.metallic_specular = 0.12
				_steel.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				_plates = _plated(_steel)
			# tools/plate_uv.py gave the plated parts their place on the sheet, and the wheel and the lamps none.
			if (piece.mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV:
				_plated_parts[piece] = true
			piece.set_surface_override_material(0, _plates if piece in _plated_parts else _steel)
		_near[piece] = piece.mesh
		_far[piece] = _low_meshes[lod][piece.name]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if veiled:
			_veil(piece)
	return item


func _detail(distance: float) -> void:
	var far := distance > (57.0 if _distant else 63.0)
	if far == _distant:
		return
	_distant = far
	var meshes := _far if far else _near
	for piece in meshes:
		piece.mesh = meshes[piece]
		for i in _veils.get(piece, []).size():
			# Far parts never turn to glass, so they all share one paint. The arrows at the foot have UVs too, but wear no sheet.
			var distant: BaseMaterial3D = _plates if i == 0 and piece in _plated_parts else null
			piece.set_surface_override_material(i, distant if far else _veils[piece][i])


func _tower() -> void:
	_column = _mount(_rig, COLUMN)
	_heat_ring = _column.find_child("HeatRing", true, false)
	_wear(_heat_ring, _hot)
	_mount(_lid, BELL)
	# Dark and spent under the bell. It shows only once the bell has flown off: a camera close to the bell hides it, and a
	# player on the line has to see past the pump then, not another wall.
	_spent = _mount(_rig, CORE, Vector3.UP * 1.73)
	_wear(_spent.find_child("CoreGlass", true, false), _iron)
	_spent.hide()
	for i in Booms.COUNT:
		_booms.append(_mount(_frame, BOOM, Vector3.UP * BOOM_HEIGHT))
		_horns.append(_mount(_frame, HORN))
		var throat := _horns[i].find_child("Throat", true, false) as MeshInstance3D
		throat.material_override = _paint("1c1613")
		# Nobody holds the paints it wore before. Left on it, they would be gone before it is.
		for surface in throat.mesh.get_surface_count():
			throat.set_surface_override_material(surface, null)
		_veils[throat] = [throat.material_override]
		_glass.erase(throat)
		_set_glass(throat, 0.0)
		_throats.append(throat)
		_caps.append(_horns[i].find_child("Cap", true, false))
		_dark.append(_darkness(_horns[i]))
		_lines.append(_outline(_horns[i]))
		for part in _veils:
			if _horns[i].is_ancestor_of(part):
				_horn_of[part] = i
	var arm := _mount(_arm, ARM)
	_extension = arm.find_child("ArmExt", true, false)
	_hanger = arm.find_child("Hanger", true, false)
	_hanger.add_child(_handle)
	_handle.position.y = -HANG
	_ring = _mount(_handle, HANDLE).find_child("Handle", true, false)
	var whistle := _mount(_rig, WHISTLE, Vector3.UP * 20.0)
	_cap = whistle.find_child("WhistleCap", true, false)
	var outlet := _mount(_rig, OUTLET, Vector3.UP * 5.0)
	outlet.rotation.y = -PI * 0.5
	_pipe = outlet.find_child("OutletLong", true, false)
	# The bright metal of the torn edge would run half a metre up the pipe: its corners stand that far apart.
	_repaint(outlet.find_child("OutletShort", true, false), TORN, func(colour: Color, at: Vector3) -> bool:
		return at.z > TORN_FROM and colour.v > 0.3)
	for part in _veils:
		if [_column, _lid, _spent, outlet].any(func(of: Node3D) -> bool: return of.is_ancestor_of(part)):
			_housing[part] = not (_column.is_ancestor_of(part) or _spent.is_ancestor_of(part))
	for i in 4:
		var angle := i * PI / 2.0
		for n in 10:
			var lamp := _mount(_rig, LAMP, Vector3(0, 9.4 + n * 1.0, 1.25).rotated(Vector3.UP, angle), false)
			lamp.rotation.y = angle
			_lamps.append(lamp)
			_lenses.append(lamp.find_child("Lens", true, false))
	_way.name = "WayRound"
	_way.scale = Vector3.ONE / SIZE
	_way.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(_way)
	_steam = Anchor.make("pump_steam")
	_rig.add_child(_steam)


func _darkness(horn: Node3D) -> MeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = MOUTH_RADIUS
	disc.bottom_radius = MOUTH_RADIUS
	disc.height = 0.02
	disc.radial_segments = 32
	disc.rings = 0
	disc.material = _paint("1c1613")
	var dark := MeshInstance3D.new()
	dark.name = "Darkness"
	dark.mesh = disc
	dark.position = MOUTH
	dark.rotation.z = PI * 0.5
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horn.add_child(dark)
	_veil(dark)
	return dark


func _outline(horn: Node3D) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	for i in LINES.size():
		var ring := TorusMesh.new()
		ring.inner_radius = LINES[i].y - LINE
		ring.outer_radius = LINES[i].y + LINE
		ring.rings = 32
		ring.ring_segments = 6
		tool.append_from(ring, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.RIGHT * LINES[i].x))
		if i == 0:
			continue
		for n in 4:
			var turned := Basis(Vector3.RIGHT, (n + 0.5) * PI * 0.5)
			var from := turned * Vector3(LINES[i - 1].x, LINES[i - 1].y, 0.0)
			var to := turned * Vector3(LINES[i].x, LINES[i].y, 0.0)
			var rib := CylinderMesh.new()
			rib.top_radius = LINE
			rib.bottom_radius = LINE
			rib.height = from.distance_to(to)
			rib.radial_segments = 6
			rib.rings = 0
			tool.append_from(rib, 0, Transform3D(Basis(Quaternion(Vector3.UP, from.direction_to(to))), (from + to) * 0.5))
	var lines := MeshInstance3D.new()
	lines.name = "Outline"
	lines.mesh = tool.commit()
	lines.material_override = _iron
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lines.set_meta(NearLens.OWN_RULE, true)
	lines.hide()
	horn.add_child(lines)
	return lines


var valve := ReliefValve.new()
# The warning that sounds for the water to come.
var _whistle := {}
var _flood_call := {}


func _hang_valve() -> void:
	add_child(valve)
	valve.visible = false
	var pipe := CylinderMesh.new()
	pipe.top_radius = VALVE_PIPE
	pipe.bottom_radius = VALVE_PIPE
	var reach := VALVE_BESIDE / VALVE_GROWN
	pipe.height = reach - ReliefValve.SIZE
	pipe.material = _iron
	var stub := MeshInstance3D.new()
	stub.mesh = pipe
	valve.add_child(stub)
	stub.position = Vector3(0.0, (reach + ReliefValve.SIZE) * 0.5, -ReliefValve.SIZE * 0.55)


func _pose_valve(driver: Driver, ball: Vector3, dt: float) -> void:
	valve.visible = driver.swing.phase == 2
	valve.turn(dt, driver.valve_turns())
	var way := (ball - global_position).slide(Vector3.UP)
	var out := way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	var aside := Vector3.UP.cross(out)
	var turn := Basis(out.cross(aside), -aside, out).orthonormalized().scaled(Vector3.ONE * VALVE_GROWN)
	valve.global_transform = Transform3D(turn, global_position + Vector3.UP * VALVE_UP + aside * VALVE_BESIDE)


# What whistled does not come.
func _hush() -> void:
	if not _whistle.is_empty() and is_instance_valid(Anchor.WorldSound.audio):
		var audio: Object = Anchor.WorldSound.audio
		audio.call("end_attack_warning", _whistle, true)
	_whistle = {}


# Nothing more comes of what was called: a piece is lost, the pump has fallen or the player.
func _silence() -> void:
	_hush()
	if not _flood_call.is_empty() and is_instance_valid(Anchor.WorldSound.audio):
		var audio: Object = Anchor.WorldSound.audio
		audio.call("end_attack_warning", _flood_call, true)
	_flood_call = {}


# A shot has ended the marks: a white breath at the wheel, and the whistle stops.
func shut_valve() -> void:
	valve.shut()
	_hush()
	var _breath := FxLibrary.burst(self, "slam_dust", valve.at(), 24, Color.WHITE, Vector3.UP, true)


func build(w) -> void:
	name = "FlumePump"
	top_level = true
	global_position = w.mount_driver.pressure.origin
	_rig.name = "Machine"
	_rig.scale = Vector3.ONE * SIZE
	add_child(_rig)
	add_child(_flood)
	_flood.draw_line(w.terrain.height, _iron)
	# Water is no part of the machine, so it does not go with it when the lens is near.
	for sheet: MeshInstance3D in _blast.find_children("*", "MeshInstance3D", true, false):
		sheet.set_meta(NearLens.OWN_RULE, true)
	_blast.ground = w.terrain.height
	add_child(_blast)
	for node in [_lid, _frame, _arm]:
		_rig.add_child(node)
	_tower()
	_hang_valve()
	_low_meshes.clear()
	_ball = w.fleet.ctx.player
	pose(w, w.mount_driver)


# The Warden itself, without its pool, steam and water.
func figure() -> Array:
	return [_column, _lid, _frame, _arm]


func pose(w, driver) -> void:
	if _ended:
		return
	var swing = driver.swing
	var pressure = driver.pressure
	var camera := get_viewport().get_camera_3d()
	var dt: float = maxf(driver.clock - _last, 0.0)
	_last = driver.clock
	_lift = move_toward(_lift, 1.0 if w.staggered() else swing.lift, 2.6 * dt)
	_open = move_toward(_open, 1.0 if w.staggered() or (swing.phase == 3 and swing.ready()) else 0.0, 3.2 * dt)
	_lid.position.y = SEATED
	_pose_booms(driver.booms, dt)
	_frame.rotation.y = driver.jerk()
	var above: float = driver.grip_point().y - driver.pressure.origin.y - Driver.REST_HEIGHT
	var up: float = above / SIZE
	# The arm's end lifts first, then its root.
	_arm.position.y = SEATED + ARM_ABOVE_LIP + maxf(0.0, up - DROOP)
	var end := Vector2((Driver.REST_REACH + driver.arm_extension()) / SIZE, maxf(0.0, DROOP - up))
	_arm.rotation = Vector3(0.0, driver.arm_yaw + driver.jerk(), -end.angle())
	_extension.position.x = end.length() - ARM_REACH
	# Turn the yoke edge-on while there is no catch.
	var turned := PI * 0.5 * (1.0 - maxf(_open, smoothstep(0.0, 1.5, swing.answer_height())))
	_kick = minf(_kick + dt, KICK_TIME)
	_away = move_toward(_away, 1.0 if swing.phase == 3 and not w.harpoon_anchor else 0.0, SETTLES * dt)
	var sway := 0.0 if MotionPrefs.reduced_motion else SWAY * _away * sin(TAU * driver.clock / SWAY_TIME)
	_hanger.basis = (Basis(Vector3.BACK, end.angle()) * Basis(Vector3.RIGHT, sway - swing.turn * _swung()) * Basis(Vector3.UP, turned)).scaled(Vector3.ONE * HANDLE_SIZE)
	_heat = move_toward(_heat, swing.heat, 4.0 * dt)
	for i in _lamps.size():
		var n := i % 10
		var lit := n < _heat * 10
		_lenses[i].material_override = (_hot if n >= 5 else _grip) if lit else _iron
	_wear(_cap, _hot if swing.ready() else null)
	# The wheel goes dark while it is swung the way that winds nothing, while no hook can take it, and while a mouth stands
	# open: then the mouth is the place to go.
	var dead: bool = swing.jammed or _kick < KICK_TIME or not w.harpoon_anchor or w.staggered()
	if swing.phase == 3 and not _creamed:
		_cream_tyre()
	_wear(_ring, _danger if swing.parting() > 0.0 else (_hot if swing.ready() else (_iron if dead else null)))
	_show_way(swing.turn)
	_way.rotation.y = 0.0 if MotionPrefs.reduced_motion else fposmod(-swing.turn * WAY_RUNS * driver.clock, TAU / WAY_COUNT)
	_ring_in(driver)
	_clang(w, swing, dt)
	_part(driver)
	_pose_mark(w, pressure)
	_flood.pose(pressure, driver.clock)
	_boil(pressure, dt)
	if is_instance_valid(_ball):
		var ball: Vector3 = _ball.call("shown_position")
		_pose_valve(driver, ball, dt)
	if camera != null:
		_look_through(camera, dt)


# The water about to burn hisses, and steams round the ball.
func _boil(pressure: Pressure, dt: float) -> void:
	var hot := Flood.boils(pressure)
	if hot > 0.0 and not _boiling:
		_play("slag_sizzle", _ball.call(&"shown_position"), 0.8, 8.0)
	_boiling = hot > 0.0
	_puff_rest = maxf(0.0, _puff_rest - dt)
	if hot > 0.3 and _puff_rest <= 0.0:
		_puff_rest = PUFFS
		_puffs += 1
		var at: Vector3 = _ball.call(&"shown_position") + (Vector3.RIGHT * PUFF_OUT).rotated(Vector3.UP, _puffs * 2.4)
		at.y = global_position.y + Pressure.WATER_TOP
		if (at - global_position).slide(Vector3.UP).length() < Pressure.WALL:
			var _steam_up := FxLibrary.burst(self, "steam_puff", at, 5)


# In the last round the wheel is out of reach for long. Its tyre is cream from then on, under the dark iron it wears while
# no hook can take it. The straps and the hub keep their colour.
func _cream_tyre() -> void:
	_creamed = true
	_repaint(_ring, CREAM, func(colour: Color, _at: Vector3) -> bool: return colour.s > 0.5 and colour.v > 0.4)


# Gives the corners of a part that `picks` chooses another colour, near and far.
func _repaint(part: MeshInstance3D, to: Color, picks: Callable) -> void:
	for meshes: Dictionary in [_near, _far]:
		var whole := meshes[part] as ArrayMesh
		var painted := ArrayMesh.new()
		for i in whole.get_surface_count():
			var arrays := whole.surface_get_arrays(i)
			var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for n in colours.size():
				if picks.call(colours[n], corners[n]):
					colours[n] = to
			arrays[Mesh.ARRAY_COLOR] = colours
			painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			painted.surface_set_material(i, whole.surface_get_material(i))
		meshes[part] = painted
	part.mesh = (_far if _distant else _near)[part]


# Bolts the arrowheads on for the way that winds now, or takes them off.
func _show_way(turn: float) -> void:
	if turn == _way_turn:
		return
	_way_turn = turn
	_way.visible = turn != 0.0
	if turn == 0.0:
		return
	var mesh := ArrayMesh.new()
	for paint: BaseMaterial3D in [_iron, _paint(CREAM.to_html(false), 0.6)]:
		var arm := BoxMesh.new()
		arm.size = WAY_ARM + (Vector3(WAY_EDGE, WAY_EDGE, -0.04) * 2.0 if paint == _iron else Vector3.ZERO)
		var tool := SurfaceTool.new()
		for i in WAY_COUNT:
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / WAY_COUNT)
			var ahead := Vector3(-out.z, 0.0, out.x) * turn
			var up := (Vector3.UP * cos(WAY_LEANS) - out * sin(WAY_LEANS))
			var plate := Transform3D(Basis(ahead, up, ahead.cross(up)), out * WAY_OUT + Vector3.UP * WAY_HIGH)
			for side: float in [1.0, -1.0]:
				var half := (WAY_ARM.x - WAY_ARM.y) * 0.5 * sin(PI * 0.25)
				tool.append_from(arm, 0, plate * Transform3D(Basis(Vector3.BACK, -side * PI * 0.25), Vector3(-half, side * half, 0.0)))
		tool.set_material(paint)
		var _built := tool.commit(mesh)
	_way.mesh = mesh
	_near[_way] = mesh
	_far[_way] = mesh
	var _shaped := _shapes.erase(_way)
	var _glazed := _glass.erase(_way)
	_veil(_way)
	_housing[_way] = true


func _swung() -> float:
	var left := 1.0 - _kick / KICK_TIME
	return KICK * left * left * sin(TAU * 1.5 * _kick / KICK_TIME)


# The pump clinks while it is wound. Once the cap is open the clinks come faster, higher and louder until the horn is
# on the line, and fall again as it is passed.
func _ring_in(driver) -> void:
	var near: float = driver.booms.nearness() if driver.swing.ready() else 0.0
	var note := floori(driver.swing.lift * 6.0)
	if driver.clock >= _note_at and (note > _note or near > 0.0):
		_note_at = driver.clock + lerpf(0.16, 0.06, near)
		_play("ride_cable_clink", _horns[driver.booms.live].global_position, 0.72 + note * 0.05 + near * 0.9, 3.0 + near * 7.0)
	_note = note


# About to blow: the line creaks twice, as whatever is strained does near its end, and steam from the wheel. It is heard
# at the ball, since the wheel is out of the picture by then. Whoever lets go hears no second one.
func _part(driver) -> void:
	var creaks := ceili(driver.swing.parting() * CREAKS)
	if creaks > _creaked:
		_play("guard_creak", _ball.shown_position(), 1.0, 8.0)
		FxLibrary.burst(self, "steam_jet", driver.grip_point(), 6)
	_creaked = creaks


# The live horn's cap lifts as it is wound up, over steam from the floor, and is flung back once it is open. No steam then:
# the ball flies into the dark opening.
func _pose_booms(booms: Booms, dt: float) -> void:
	var open := _open > 0.5
	for i in Booms.COUNT:
		if not booms.standing[i]:
			continue
		var yaw: float = booms.horn_yaw(i)
		var up := atan(booms.lifted(i) / booms.reach())
		_booms[i].rotation = Vector3(0.0, yaw, up)
		_booms[i].scale.x = lerpf(lerpf(1.0, STRETCH, booms.tip), booms.reach() / Booms.REACH, booms.close) / cos(up)
		_horns[i].position = booms.horn_point(i) / SIZE
		_horns[i].rotation = Vector3(0.0, booms.mouth_yaw(i) + PI, -Booms.LEANS * booms.tip)
		_rattle[i] = maxf(0.0, _rattle[i] - dt / RATTLE_TIME)
		var shake := absf(sin(_rattle[i] * 22.0)) * _rattle[i] * RATTLE
		_caps[i].rotation.z = -(acos(1.0 - pow(_lift, GAPES) * (1.0 - cos(WOUND))) + _open * FLUNG if i == booms.live else 0.0) - shake
		_dark[i].visible = not (open and i == booms.live)
	var before: Vector3 = booms.facing(booms.live)
	var mouth: Vector3 = booms.mouth()
	_steam.visible = _lift > 0.05 and not open
	_steam.position = Vector3(mouth.x, 0.21, mouth.z) / SIZE + before * 2.0


# The shared red floor light. Its bars are full in the moment the water comes.
func _pose_mark(w, pressure) -> void:
	if pressure.warning <= 0.0:
		if _mark != null:
			if pressure.spray > 0.0:
				_mark.set_progress(1.0)
			_mark.queue_free()
			_mark = null
		return
	if _mark == null:
		_mark = Telegraph.ring(self, w.terrain, Threat.Type.INSTANT, pressure.strike, Pressure.RADIUS, Pressure.HEIGHT)
		_mark.struck_by = "warden"
	_mark.set_progress(1.0 - pressure.warning / Pressure.WARN)


func _look_through(camera: Camera3D, dt: float) -> void:
	_detail(camera.global_position.distance_to(global_position))
	if not is_instance_valid(_ball):
		return
	var lens := camera.global_position
	var ball: Vector3 = _ball.shown_position()
	var points: Array[Vector3] = [ball]
	for way in [camera.global_basis.x, -camera.global_basis.x, camera.global_basis.y]:
		points.append(ball + way * PEEK)
	var with_shadow: Array[Vector3] = points + ([ball + Vector3.DOWN * Tuning.RADIUS] as Array[Vector3])
	var wanted: Dictionary[MeshInstance3D, float] = {}
	var wholes: Array[float] = []
	var round_lens: Array[bool] = []
	for horn in _horns:
		round_lens.append(HORN_ROOM.has_point(horn.to_local(lens)))
		wholes.append(THIN if round_lens[-1] or _takes_ball(horn, ball) else 0.0)
	var before: Array[Vector3] = [-camera.global_basis.z]
	for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
		before.append((camera.global_basis * Vector3(corner.x, corner.y, -1.0)).normalized())
	var reach := TOUCHES_LEFT
	for point in with_shadow:
		reach = maxf(reach, lens.distance_to(point))
	for part in _veils:
		# Nothing between the lens and the ball, or right before the lens, is further off than this.
		if not (part.global_transform * part.get_aabb()).grow(reach + APART).has_point(lens):
			wanted[part] = 0.0
			continue
		var index: int = _horn_of.get(part, -1)
		wanted[part] = _wanted_glass(part, lens, points if index < 0 else with_shadow)
		if index < 0 and wanted[part] < THIN and _touches(part, lens, before):
			wanted[part] = THIN
		if index >= 0 and wanted[part] > 0.0:
			wholes[index] = THIN
	if _fallen != null and _shaft_hides(lens, points):
		wanted[_shaft] = THIN
	# Once the tower has fallen, no housing stands round the foot.
	_outside = 0.0 if _fallen == null and Driver.houses(lens - global_position) else _outside + dt
	var inside := _outside < STAYS
	var had := _beside
	_beside = _fallen == null and (lens - global_position).slide(Vector3.UP).length() < (HOUSING_LEFT if had else HOUSING_NEAR)
	var housing := GONE if inside else 0.0
	var goes: Dictionary[MeshInstance3D, float] = {}
	for part in _housing:
		if _beside and part.is_visible_in_tree() and wanted[part] > 0.0:
			housing = maxf(housing, THIN)
	for lamp in _lamps:
		lamp.visible = not inside
	for part in _veils:
		# A horn is a shell of many layers and rushes past. Before the ball or its shadow all of it goes at once, and only a
		# trace of it stays.
		var want: float = wholes[_horn_of[part]] if _horn_of.has(part) else wanted[part]
		# Once it has begun to thin it goes on, and comes back only when the ball has passed for good.
		if want < _wants.get(part, 0.0) and _still_by(part, lens, ball):
			want = _wants[part]
		# The housing goes and comes back as one, by the rule for its shell and for what that covers.
		var changes := _hand_over(part)
		if not _own[part]:
			want = 0.0
			_clear_for[part] = STAYS
			_far_for[part] = STAYS
		_wants[part] = want
		if _housing.has(part) and _own[part]:
			want = maxf(want, housing)
		if changes:
			# In one picture: never solid between the two, and never both.
			_set_glass(part, want)
		_clear_for[part] = 0.0 if want > 0.0 else _clear_for.get(part, STAYS) + dt
		_far_for[part] = 0.0 if want >= THIN else _far_for.get(part, STAYS) + dt
		if _far_for[part] < STAYS:
			want = maxf(want, THIN)
		elif _clear_for[part] < STAYS:
			want = GLASS
		if _beside and _housing.has(part):
			goes[part] = want
			continue
		_set_glass(part, move_toward(_glass[part], want, GLASS_RATE * dt))
	_open_housing(goes, dt)
	if _fallen != null:
		_thin_lamps(_glass[_shaft])
		_clear_staves(lens)
	for i in _lines.size():
		_lines[i].visible = _glass[_dark[i]] > GLASS and not round_lens[i]


# Whether the way from the lens to the ball still leads through a part or close by. A horn counts as a whole. The wheel is
# what the player looks at, so it comes back at once.
func _still_by(part: MeshInstance3D, lens: Vector3, ball: Vector3) -> bool:
	if _handle.is_ancestor_of(part) or _of_housing(part):
		return false
	var whole: Node3D = _horns[_horn_of[part]] if _horn_of.has(part) else part
	var room := HORN_ROOM if _horn_of.has(part) else part.get_aabb()
	var into := whole.global_transform.affine_inverse()
	return room.grow(CLEARS).intersects_segment(into * lens, into * ball) != null


# Whether this part has just gone from the hole that opens round the ball to a glass of its own, or back. That hole reaches
# only as far as the Warden's own body, not to what hangs out on the booms, and a Warden that has fallen has none. So only
# the housing gives its glass back, when the lens is far from it.
func _hand_over(part: MeshInstance3D) -> bool:
	var had: bool = _own.get(part, false)
	_own[part] = _beside or not _of_housing(part)
	# The wheel keeps both.
	if _own[part] != had and not _handle.is_ancestor_of(part):
		_leave(part, _own[part])
	return _own[part] != had


func _of_housing(part: MeshInstance3D) -> bool:
	return _fallen == null and _housing.has(part)


func _leave(part: MeshInstance3D, asked: bool) -> void:
	NearLens.leave_to_itself(part, asked)


func _takes_ball(horn: Node3D, ball: Vector3) -> bool:
	return HORN_ROOM.has_point(horn.to_local(ball)) or HORN_ROOM.has_point(horn.to_local(ball + _ball.planar_velocity() * COMES_IN))


func _open_housing(goes: Dictionary[MeshInstance3D, float], dt: float) -> void:
	var opens := goes.keys().any(func(part: MeshInstance3D) -> bool: return goes[part] > _glass[part])
	# What is covered goes first and comes back last.
	for shell: bool in [not opens, opens]:
		var least := 1.0
		var most := 0.0
		for part in goes:
			if part.is_visible_in_tree() and _housing[part] != shell:
				least = minf(least, _glass[part])
				most = maxf(most, _glass[part])
		for part in goes:
			if _housing[part] != shell:
				continue
			var waits: bool = least < CLEARED if shell and goes[part] > _glass[part] else not shell and goes[part] < _glass[part] and most > COVERS
			if not waits:
				_set_glass(part, move_toward(_glass[part], goes[part], HOUSING_RATE * dt))


# The parts of the housing round the foot: true for its shell, false for what it covers.
func housing() -> Dictionary[MeshInstance3D, bool]:
	return _housing


# How much of a part is see-through now.
func glass(part: MeshInstance3D) -> float:
	return _lamp_glass if part in _lamp_parts else _glass.get(part, 0.0)


# What turns to glass here is left alone by the rule for whole machines near the lens.
func _veil(piece: MeshInstance3D) -> void:
	piece.set_meta(NearLens.OWN_RULE, true)
	var paints := []
	for i in piece.mesh.get_surface_count():
		var paint := piece.get_active_material(i).duplicate() as BaseMaterial3D
		paints.append(paint)
		piece.set_surface_override_material(i, paint)
	_veils[piece] = paints
	_set_glass(piece, 0.0)


# The dither compares the distance from the lens with these two. So far apart, the whole part gets the same share.
func _set_glass(piece: MeshInstance3D, amount: float) -> void:
	if _glass.get(piece, -1.0) == amount:
		return
	_glass[piece] = amount
	for paint: BaseMaterial3D in _veils[piece] + _coats.get(piece, {}).values():
		_thin(paint, amount)


static func _thin(paint: BaseMaterial3D, amount: float) -> void:
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	paint.distance_fade_min_distance = -DITHER_SPAN * (1.0 - amount)
	paint.distance_fade_max_distance = DITHER_SPAN * amount


# One paint over all of a part, such as its glow. Each part wears a copy of its own, so it turns to glass with the part.
func _wear(piece: MeshInstance3D, paint: BaseMaterial3D) -> void:
	if paint == null:
		piece.material_override = null
		return
	var coats: Dictionary = _coats.get_or_add(piece, {})
	if not coats.has(paint):
		coats[paint] = paint.duplicate()
		_thin(coats[paint], _glass[piece])
	piece.material_override = coats[paint]


# How much of a part must turn to glass: almost all of it as soon as it hides the ball or a side of it. The wheel is what
# the player looks at: it stays half there, and for one side of the ball it does not go.
func _wanted_glass(part: MeshInstance3D, lens: Vector3, points: Array[Vector3]) -> float:
	if not part.is_visible_in_tree():
		return 0.0
	var into := part.global_transform.affine_inverse()
	var from := into * lens
	var bounds := part.get_aabb()
	var hidden := 0
	var nearest := INF
	for i in points.size():
		var to := into * points[i]
		if not bounds.intersects_segment(from, to):
			continue
		var hit := _shape(part).intersect_segment(from, to)
		if not hit.is_empty():
			hidden += 2 if i == 0 else 1
			nearest = minf(nearest, lens.distance_to(part.global_transform * (hit.position as Vector3)))
	if not _handle.is_ancestor_of(part):
		return THIN if hidden > 0 else 0.0
	if hidden < (1 if _glass[part] > 0.0 else 2):
		return 0.0
	return THIN if nearest < (NEAR_WHEEL_LEFT if _glass[part] > GLASS else NEAR_WHEEL) else GLASS


# Whether a part is right before the lens, also beside the way to the ball: there it would fill the picture.
func _touches(part: MeshInstance3D, lens: Vector3, before: Array[Vector3]) -> bool:
	if not part.is_visible_in_tree():
		return false
	var into := part.global_transform.affine_inverse()
	var from := into * lens
	var reach := TOUCHES_LEFT if _glass[part] > GLASS else TOUCHES
	for way in before:
		var to := into * (lens + way * reach)
		if part.get_aabb().intersects_segment(from, to) and not _shape(part).intersect_segment(from, to).is_empty():
			return true
	return false


func _shape(part: MeshInstance3D) -> TriangleMesh:
	if not _shapes.has(part):
		_shapes[part] = _far.get(part, part.mesh).generate_triangle_mesh()
	return _shapes[part]


func _play(sound_id: String, at: Vector3, pitch := 1.0, volume_db := 3.0) -> void:
	var sound = Anchor.WorldSound.audio
	if is_instance_valid(sound):
		sound.play_at("ride_sheet", at, volume_db, pitch, "SFX", sound_id)


func cue(event: String, driver) -> void:
	match event:
		"warn":
			if is_instance_valid(Anchor.WorldSound.audio):
				_whistle = Anchor.WorldSound.audio.attack_warning("sluice_valve_warning", driver.pressure.strike, Pressure.WARN, null, 0.7, -3.0, false, "warden")
		"burst": _blast.burst(driver.pressure.strike, Pressure.RADIUS)
		"vent":
			_play("boiler_burst", _cap.global_position)
			var pop := _cap.create_tween()
			pop.tween_property(_cap, "position:y", 2.25, 0.1)
			pop.tween_property(_cap, "position:y", 1.85, 0.24)
		"open":
			var mouth := _throats[driver.booms.live].global_position
			_play("warden_gate_clunk", mouth, 0.62, 13.0)
			_play("warden_gate_release", mouth)
			_play("boiler_burst", mouth, 1.3, 6.0)
			# Above the mouth, so the ball flies into the dark opening and not into steam.
			FxLibrary.burst(self, "steam_puff", mouth + Vector3.UP * PLUME, 5)
		"jam":
			_kick = 0.0
			_play("warden_gate_clunk", driver.grip_point(), 0.8, 9.0)
			# On the ball's side of the wheel, where it strikes its yoke to the left and to the right.
			var grip: Vector3 = driver.grip_point()
			var near: Vector3 = (_ball.shown_position() - grip).slide(Vector3.UP).normalized()
			for side: float in [-1.0, 1.0]:
				var hinge := grip + near * 1.2 + near.cross(Vector3.UP) * side * 1.5 + Vector3.UP
				FxLibrary.burst(self, "brass_spark", hinge, 16)
				FxLibrary.burst(self, "steam_puff", hinge, 5)
		"thud":
			_dull(driver, global_position + (_ball.shown_position() - global_position).limit_length(8.2))
		"nudge": _dull(driver, _ball.shown_position())
		"ram":
			var bent: Vector3 = _throats[driver.booms.live].global_position
			_rattle[driver.booms.live] = 1.0
			_play("warden_gate_clunk", bent, 1.0, 9.0)
			FxLibrary.burst(self, "brass_spark", bent + Vector3.UP * 1.5, 16)
			FxLibrary.burst(self, "steam_puff", bent, 8)
		"hush": _hush()
		"silence": _silence()
		"rise":
			_play("sluice_gush_roar", global_position + Vector3.UP, 0.8)
			# The whole floor burns when it is full, wherever the player looks: it is called like every other blow, deeper.
			if is_instance_valid(Anchor.WorldSound.audio):
				var audio: Object = Anchor.WorldSound.audio
				_flood_call = audio.call("attack_warning", "sluice_valve_warning", global_position + Vector3.UP, Pressure.RISE, null, 0.5, -3.0, false, "warden")
		"ride": _play("sluice_gush_roar", _steam.global_position)
		"chunk", "win": _play("destructible_timber", _lid.global_position)
		"offer": _play("warden_gate_clunk", _lid.global_position)


# The wheel is there to hook and has no body: a ball flies on through it and takes nothing from it. It is told so.
func _clang(w, swing, dt: float) -> void:
	_clang_rest = maxf(0.0, _clang_rest - dt)
	if not is_instance_valid(_ball):
		return
	var ball: Vector3 = _ball.shown_position()
	var bounds := _ring.get_aabb()
	var near := (_ring.global_transform.affine_inverse() * ball).clamp(bounds.position, bounds.end)
	var at := _ring.global_transform * near
	var before := _in_wheel
	_in_wheel = at.distance_to(ball) <= Tuning.RADIUS
	if before or not _in_wheel or _clang_rest > 0.0 or swing.hooked or swing.return_left > 0.0 or w.staggered():
		return
	_clang_rest = CLANG_APART
	_play("warden_gate_clunk", at, 0.5, 3.0)
	FxLibrary.burst(self, "brass_spark", at, 5, Palette.SLATE)
	clanged.emit(at)


# The answer to a blow that does nothing: grey dust, a low clang, and the nearest horn hardly stirs.
func _dull(driver, at: Vector3) -> void:
	_rattle[driver.booms.nearest(_ball.shown_position() - global_position)] = 0.2
	_play("destructible_timber", at, 0.55, 5.0)
	_play("warden_gate_clunk", at, 0.5, 3.0)
	FxLibrary.burst(self, "slam_dust", at, 16, Palette.SLATE)


func dress_gate(gate) -> void:
	_gate = GateView.new()
	_gate.dress(gate)


func tear_gate(gate) -> void:
	gate.reparent(self)
	if _gate != null:
		_gate.tear()


func gate_cue(event: String, at: Vector3) -> void:
	if event == "sill":
		_play("sluice_valve_warning", at, 1.25)
	elif event == "knock":
		_play("warden_gate_clunk", at, 0.7, 7.0)
		FxLibrary.burst(self, "slam_dust", at, 16, Palette.SLATE)
	else:
		_play("warden_gate_clunk", at)


# The horn the ball went into flies on the way the ball came, faster than the ball, so it stays ahead of it and above.
func _tear_off(index: int) -> void:
	var horn := _horns[index]
	var boom := _booms[index]
	var away := Vector3.RIGHT.rotated(Vector3.UP, horn.rotation.y)
	var fly := horn.create_tween()
	fly.tween_property(horn, "position", horn.position + away * 14.0 + Vector3.UP * 11.0, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fly.parallel().tween_property(horn, "rotation:z", -2.2, 0.4)
	fly.tween_property(horn, "position", horn.position + away * 25.0 - Vector3.UP * 2.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fly.parallel().tween_property(horn, "rotation:z", -5.0, 0.6)
	fly.tween_callback(horn.hide)
	var fall := boom.create_tween()
	fall.tween_property(boom, "position:y", -4.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(boom, "rotation:z", -0.5, 0.7)
	fall.tween_callback(boom.hide)


func break_span(phase: int, root: Node3D, live := 0, wreck: Wreck = null) -> void:
	_silence()
	_tear_off(live)
	if phase == 2:
		var snap := _pipe.create_tween()
		snap.tween_property(_pipe, "rotation:x", PI * 0.45, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		snap.tween_property(_pipe, "position:y", -8.0, 0.34)
		# It lies under the floor now. The falling tower would swing it back up.
		snap.tween_callback(_pipe.hide)
	if phase != 3:
		return
	_ended = true
	valve.hide()
	process_priority = AFTER_LENS
	_spent.show()
	# The wreck stands while the player rides out, and goes with the park whichever way they leave.
	var events = get_parent().fleet.events()
	events.stage_entered.connect(queue_free.unbind(2))
	events.stage_content_cleared.connect(queue_free.unbind(1))
	events.run_ended.connect(queue_free.unbind(1))
	events.flow_changed.connect(_on_flow_changed)
	reparent(root, true)
	# Leave the snap audible, then clear the mix until the gates move.
	# The river rig holds the music down through the first rush of water.
	_quiet = AudioEffectAmplify.new()
	AudioServer.add_bus_effect(0, _quiet)
	var pause := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	pause.tween_interval(0.25)
	pause.tween_property(_quiet, "volume_db", -70.0, 0.025)
	pause.tween_interval(0.5)
	pause.tween_property(_quiet, "volume_db", 0.0, 0.025)
	pause.tween_callback(_restore_mix)
	_heat_ring.hide()
	_handle.hide()
	_arm.hide()
	for lamp in _lenses:
		lamp.material_override = _iron
	_steam.hide()
	_flood.dry()
	_blast.clear()
	if _mark != null:
		_mark.hide()
	if wreck == null:
		return
	wreck.core_broke.connect(_burst_core)
	_topple(wreck)
	var blow := _lid.create_tween()
	var rests := _drawn(wreck.lid()).origin
	blow.tween_property(_lid, "position", rests * 0.3 + Vector3.UP * 22.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	blow.tween_property(_lid, "position", rests, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	blow.parallel().tween_property(_lid, "rotation", Vector3(0, 0, PI * 0.5), 0.65)
	blow.tween_callback(func() -> void:
		_play("destructible_timber", _lid.global_position, 0.6, 8.0)
		FxLibrary.burst(self, "slam_dust", _lid.global_position + Vector3.DOWN * 5.0, 16, Palette.SLATE))


# The tower tips over beside the ball, ever faster, and rocks once where it lies.
func _topple(wreck: Wreck) -> void:
	var foot := Node3D.new()
	foot.name = "Fallen"
	_rig.add_child(foot)
	foot.transform = _drawn(wreck.tower(0.0))
	for part in _rig.get_children():
		if part not in [foot, _lid, _frame, _arm, _spent, _steam]:
			part.reparent(foot)
	for at in SOLES:
		var sole := _sole(at.y)
		foot.add_child(sole)
		# The foot node stands at the rim, the tower's own middle lies this far behind it.
		sole.transform = Transform3D(Basis.IDENTITY, foot.transform.affine_inverse() * (Vector3.UP * at.x))
		_veil(sole)
	_fallen = foot
	_shaft = _column.find_child("Column", true, false)
	_veil_lamps()
	var tip := func(share: float) -> void: foot.transform = _drawn(wreck.tower(share))
	var fall := foot.create_tween()
	fall.tween_method(tip, 0.0, 1.0, wreck.fall_time)
	fall.tween_callback(_crash.bind(wreck.tower(1.0)))
	fall.tween_method(tip, 1.0, 0.97, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fall.tween_method(tip, 0.97, 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# Forty lamps in four rows would hide the ball one after the other, so all of them go with the shaft and share its paints.
func _veil_lamps() -> void:
	for lamp in _lamps:
		for part: MeshInstance3D in lamp.find_children("*", "MeshInstance3D", true, false):
			var room: AABB = _fallen.global_transform.affine_inverse() * part.global_transform * part.get_aabb()
			_lamp_room = room if _lamp_parts.is_empty() else _lamp_room.merge(room)
			_lamp_parts.append(part)
			if part.material_override != null:
				part.material_override = _lamp_paint(part.material_override)
				continue
			for i in part.mesh.get_surface_count():
				part.set_surface_override_material(i, _lamp_paint(part.get_active_material(i)))


func _lamp_paint(paint: Material) -> BaseMaterial3D:
	if not _lamp_paints.has(paint):
		_lamp_paints[paint] = paint.duplicate()
		_thin(_lamp_paints[paint], 0.0)
	return _lamp_paints[paint]


func _thin_lamps(amount: float) -> void:
	if amount == _lamp_glass:
		return
	_lamp_glass = amount
	for paint: BaseMaterial3D in _lamp_paints.values():
		_thin(paint, amount)


# Whether the way from the lens to the ball leads through the shaft with its lamps, or close by.
func _shaft_hides(lens: Vector3, points: Array[Vector3]) -> bool:
	var into := _fallen.global_transform.affine_inverse()
	var room := _lamp_room.grow(SHAFT_NEAR / SIZE)
	return points.any(func(at: Vector3) -> bool: return room.intersects_segment(into * lens, into * at) != null)


# No plate in the air fills the picture or hides the ball, wherever the player turns. One that has left does not come back:
# it would blink.
func _clear_staves(lens: Vector3) -> void:
	var ball: Vector3 = _ball.shown_position()
	for stave in _staves:
		if not is_instance_valid(stave) or not stave.visible or not stave.is_processing():
			continue
		var look := stave.get_child(0) as MeshInstance3D
		var into := look.global_transform.affine_inverse()
		var box := look.get_aabb()
		var from := into * lens
		var near := from.distance_to(from.clamp(box.position, box.end)) < STAVE_NEAR
		stave.visible = not near and box.grow(STAVE_BESIDE).intersects_segment(from, into * ball) == null


# A round iron plate with ribs and a hub.
func _sole(radius: float) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	var plate := CylinderMesh.new()
	plate.top_radius = radius
	plate.bottom_radius = radius
	plate.height = 0.06
	plate.radial_segments = 32
	plate.rings = 0
	tool.append_from(plate, 0, Transform3D.IDENTITY)
	var mesh := tool.commit()
	tool = SurfaceTool.new()
	var rib := BoxMesh.new()
	rib.size = Vector3(radius * 0.94, 0.16, RIB)
	for i in RIB_COUNT:
		tool.append_from(rib, 0, Transform3D(Basis(Vector3.UP, TAU * i / RIB_COUNT), Vector3.RIGHT.rotated(Vector3.UP, TAU * i / RIB_COUNT) * radius * 0.5))
	for share: float in [0.22, 0.62, 0.97]:
		var ring := TorusMesh.new()
		ring.inner_radius = radius * share - RIB
		ring.outer_radius = radius * share
		ring.rings = 32
		ring.ring_segments = 6
		tool.append_from(ring, 0, Transform3D.IDENTITY)
	tool.commit(mesh)
	mesh.surface_set_material(0, _paint(SOLE))
	mesh.surface_set_material(1, _paint(RIBS))
	var sole := MeshInstance3D.new()
	sole.name = "Sole"
	sole.mesh = mesh
	sole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sole


# A fast ball went through the core: its plates fly on with the ball and lie flat where they land.
func _burst_core() -> void:
	_spent.hide()
	var carried: Vector3 = _ball.planar_velocity()
	var way := carried.normalized()
	var plate := BoxMesh.new()
	plate.size = STAVE
	for i in STAVES * 2:
		var yaw := TAU * (i % STAVES) / STAVES
		var out := Vector3.BACK.rotated(Vector3.UP, yaw)
		var row := i / STAVES
		var stave := BracedPlate.Shard.new()
		stave.name = "Stave"
		stave.face = Vector3.BACK
		stave.low = true
		# All of them fly on ahead of the ball and aside, also those it met first: none falls between it and the lens, and the
		# lens runs into none.
		stave.speed = carried * STAVE_AHEAD + stave_way(out, way) * STAVE_SPREAD + Vector3.UP * (STAVE_LIFT + 3.0 * row)
		stave.spin = Vector3(2.0 + i % 3, i % 5 - 2.0, 1.0 + i % 4)
		var look := MeshInstance3D.new()
		look.mesh = plate
		look.material_override = _paint(RIBS if i % 3 == 0 else SOLE)
		stave.add_child(look)
		add_child(stave)
		_staves.append(stave)
		stave.transform = Transform3D(Basis(Vector3.UP, yaw), out * 4.3 + Vector3.UP * (1.3 + STAVE.y * row))
	_play("warden_gate_clunk", global_position + Vector3.UP * 2.0, 0.7, 8.0)
	FxLibrary.burst(self, "slam_dust", global_position + Vector3.UP, 16, Palette.SLATE)


# Where a plate that stands at `out` flies to: aside and on along `way`, never back. Broken from above while the ball does
# not roll, the core has no such way (zero), and its plates fly off to all sides.
static func stave_way(out: Vector3, way: Vector3) -> Vector3:
	return out + way * (absf(out.dot(way)) - out.dot(way))


# A place in metres round the pump's middle, for the models drawn SIZE times as large.
func _drawn(at: Transform3D) -> Transform3D:
	return Transform3D(at.basis, at.origin / SIZE)


func _crash(lies: Transform3D) -> void:
	_play("destructible_timber", global_position + lies * Vector3(0, 20, 0), 0.45, 10.0)
	_play("warden_gate_clunk", global_position + lies * Vector3(0, 28, 0), 0.4, 10.0)
	for i in 4:
		FxLibrary.burst(self, "slam_dust", global_position + lies * Vector3(0, 6.0 + i * 8.0, 0), 16, Palette.SANDSTONE)


func _on_flow_changed(state: String) -> void:
	if state == "title":
		queue_free()


func _exit_tree() -> void:
	_restore_mix()


func _restore_mix() -> void:
	if _quiet == null:
		return
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _quiet:
			AudioServer.remove_bus_effect(0, i)
			break
	_quiet = null


func _process(delta: float) -> void:
	if _ended and get_viewport().get_camera_3d() != null:
		_look_through(get_viewport().get_camera_3d(), delta)
