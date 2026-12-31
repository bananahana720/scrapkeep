extends "res://src/combat/creature_counter.gd"
# A ladle car. It rolls up, its lip begins to glow, its winch tips the pot over, and melted slag runs out before it and
# lies there burning: the way you wanted to come back on is gone. The slag cools from its edges, so the middle is the
# last to go. Its pot is up at the back while it tips: a ram there throws the pot back over, and it boils itself.

const SlagTongue := preload("res://src/combat/slag_tongue.gd")

const HP := 84.0
const WARN := 1.2
const LENGTH := 11.0
const WIDTH := 3.0
const LIP_AHEAD := 1.35
const LEAD := 0.6
const LEAD_MOST := 6.0
const FIRST_BURN := 12.0
const BURN := 8.0
const SHOVE := 5.0
const PACK_BURN := 16.0
# It has poured out when the slag has stopped running.
const POURS_S := 0.8
const BACK := 0.35
const BOIL := 38.0
const BOIL_STUN := 3.0
const REFILL_S := 1.6

# The melt lies level in the pot, whatever way the pot hangs: so high over its pins when full and when empty.
const FULL := 0.27
const EMPTY := -0.62
const BOWL := 0.84
# From the pins to the end of the spout while the pot hangs level.
const LIP := Vector3(0.0, 0.50, -1.38)

var pours := 0
var boiled := 0
var slag: Node3D
var _melt: MeshInstance3D
var _stream: MeshInstance3D
var _melt_look := ShaderMaterial.new()
var _stream_look := ShaderMaterial.new()
var _heading := Vector3.FORWARD
var _start := Vector3.ZERO
var _fill := 1.0
var _pot := -1
# The lip as the pot itself knows it.
var _lip := Vector3.ZERO


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 6
	weight = 2.6
	walk_speed = 4.0
	keep_near = 6.5
	keep_far = 10.0
	attack_range = 12.0
	warn_seconds = WARN
	live_seconds = POURS_S
	rest_seconds = 3.4
	recovery_seconds = 1.7
	interruptible = false


func _build_tool() -> void:
	_crew.free()
	_crew = null
	machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
	_pot = machine.skeleton.find_bone("Pot")
	var hung: Transform3D = machine.skeleton.get_bone_global_rest(_pot)
	_lip = hung.affine_inverse() * (hung.origin + LIP)
	slag = SlagTongue.new()
	slag.burned.connect(_on_burned)
	slag.scorched.connect(_on_scorched)
	add_child(slag)
	_melt = _glows(_disc(), _melt_look)
	_stream = _glows(_ribbon(), _stream_look)
	_stream.visible = false


func _glows(mesh: Mesh, look: ShaderMaterial) -> MeshInstance3D:
	look.shader = SlagTongue.SHADER
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = look
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.top_level = true
	add_child(made)
	return made


static func _disc() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 20:
		for at: Vector2 in [Vector2.ZERO, Vector2.from_angle(TAU * i / 20.0), Vector2.from_angle(TAU * (i + 1) / 20.0)]:
			tool.set_normal(Vector3.UP)
			tool.set_uv(at * 0.86)
			tool.add_vertex(Vector3(at.x, 0.0, at.y))
	return tool.commit()


# A sheet one metre wide and high. It hangs from the lip.
static func _ribbon() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		for corner: Vector2 in [Vector2(-1, i), Vector2(1, i), Vector2(-1, i + 1), Vector2(1, i), Vector2(1, i + 1), Vector2(-1, i + 1)]:
			var down := corner.y / 6.0
			tool.set_normal(Vector3.BACK)
			tool.set_uv(Vector2(corner.x, down * 1.4))
			tool.add_vertex(Vector3(corner.x * 0.5, -down, 0.32 * sqrt(down)))
	return tool.commit()


func _commit(_to_ball: Vector3) -> Node3D:
	var aim: Vector3 = _ball() + (target.planar_velocity() * LEAD).limit_length(LEAD_MOST) - global_position
	aim.y = 0.0
	_heading = aim.normalized() if aim.length() > 0.5 else global_basis.orthonormalized().z
	_facing(_heading)
	_start = global_position + _heading * grown(LIP_AHEAD)
	return _seat_strike(Telegraph.lane(world_root, terrain, Threat.Type.LANE, _start, _heading, grown(LENGTH), grown(WIDTH), SlagTongue.REACH))


func _go_live() -> void:
	pours += 1
	slag.run_out(terrain, _start, _heading, grown(LENGTH), grown(WIDTH))
	machine.burst("timber_dust", _start)


func _on_burned(hard: bool, out: Vector3) -> void:
	if _player() != null:
		hit_player.emit(FIRST_BURN if hard else BURN, out * SHOVE + Vector3.UP * 2.0)


func _on_scorched(unit: Node3D) -> void:
	if fleet == null or fleet.combat == null:
		return
	fleet.combat.strike(unit, "shell", PACK_BURN)
	fleet.discover("slag_spill", unit.global_position)


func on_struck(kind_hit: String, _part: String, _result: Dictionary) -> void:
	note_player_bait(kind_hit)
	var to_ball := _flat_to_ball()
	if phase != Phase.WARN or not kind_hit in ["ram", "slam"] or to_ball.normalized().dot(_heading) > -BACK:
		return
	boiled += 1
	broken_by = "boiled"
	_fill = 0.0
	machine.burst("crack_debris", global_position + Vector3.UP * 1.8, 18)
	if fleet != null:
		fleet.discover("slag_spill", global_position)
	_stagger()
	stun_left = maxf(stun_left, BOIL_STUN)
	_rest = maxf(_rest, BOIL_STUN)
	if fleet != null and fleet.combat != null:
		fleet.combat.strike.call_deferred(self, "shell", BOIL)


func _pose() -> void:
	var delta := get_physics_process_delta_time()
	slag.step(delta, _real_ball(), self)
	if phase == Phase.LIVE:
		_fill = maxf(0.0, 1.0 - _t / POURS_S)
	elif phase == Phase.ROAM and not stunned() and not recovering():
		_fill = minf(1.0, _fill + delta / REFILL_S)
	_show_melt()


func _show_melt() -> void:
	if _pot < 0:
		return
	var hangs: Transform3D = machine.skeleton.global_transform * machine.skeleton.get_bone_global_pose(_pot)
	var pins := hangs.origin
	var high := lerpf(EMPTY, FULL, _fill)
	var wide := sqrt(maxf(0.01, BOWL * BOWL - high * high)) * body_size
	_melt.visible = _fill > 0.02
	_melt.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y).scaled(Vector3(wide, 1.0, wide)), pins + Vector3.UP * high * body_size)
	_melt_look.set_shader_parameter("heat", 0.75 + 0.25 * maxf(_warn_progress(), 0.0))
	_melt_look.set_shader_parameter("flow", 0.25)
	# A thread at the lip for the last part of the warning, then the whole sheet.
	var thread := smoothstep(0.55, 1.0, _warn_progress()) * 0.18 if phase == Phase.WARN else 0.0
	var pouring := thread if phase == Phase.WARN else (minf(1.0, 0.3 + _t * 8.0) * smoothstep(0.0, 0.25, _fill) if phase == Phase.LIVE else 0.0)
	_stream.visible = pouring > 0.01
	if not _stream.visible:
		return
	var lip := hangs * _lip
	var fall := maxf(0.1, lip.y - Telegraph.ground_under(terrain, lip) - 0.05)
	_stream.global_transform = Transform3D(Basis(Vector3.UP, atan2(_heading.x, _heading.z)).scaled_local(Vector3(0.8 * pouring * body_size, fall, 1.0)), lip)
	_stream_look.set_shader_parameter("flow", 3.0)


func _reset_tool_for_pool() -> void:
	_fill = 1.0
	slag.stop()
	_stream.visible = false
