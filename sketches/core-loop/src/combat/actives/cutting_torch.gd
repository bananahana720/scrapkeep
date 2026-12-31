extends RefCounted

const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const BEAM_SECONDS := 1.6
const BONUS_SECONDS := 0.25
const REACH := 14.0
const WIDTH := 0.9
const SWEEP := 3.5
const BURN := 60.0
const CUT_DAMAGE := 7.5
const FAN_DEG := 12.0
const HEAT_STEPS := 8
# The ring closes round the machine as it heats: metres off its hull, cold and hot.
const GLOW_REACH := Vector2(2.2, 0.6)
const GLOW_LINE := 0.3
const GLOW_UP := 0.7
const GLOW_COLD := Palette.VERDIGRIS
const LIFT := 0.5
const KNOCK := 0.0
# Teal, "mine", like the pilot's own lightning: red is danger only, and amber is the goal.
const COLOR := Color("28f6db")
const FLAME := preload("res://assets/shaders/torch_flame.gdshader")
const CARD: Array[Vector2] = [Vector2(0, -1), Vector2(0, 1), Vector2(1, -1), Vector2(1, -1), Vector2(0, 1), Vector2(1, 1)]
const GUIDE_VALVE := 0.35
const GUIDE_FLAME := 1.5
const KIND := "torch"
const IMPACT := "runner"
const SOURCE := "special"
const LAYER := "active_cutting_torch_%d"
const ID := "cutting_torch"
const MODEL_PATH := "res://assets/models/actives/act_cutting_torch_nozzle.glb"

static var _model_scene: PackedScene

var ctx
var combat
var guiding := false
var beam_left := 0.0
var heading := Vector3.FORWARD
var cuts := 0
var lanes: Array = []
var _beams := 1
var _burn := BURN
var _heat := {}
var _glow := {}
var _beam_mesh: ImmediateMesh
var _beam_view: MeshInstance3D
var _nozzle_view: Node3D


static func reset_for_tests() -> void:
	_model_scene = null


static func instantiate_model() -> Node3D:
	if _model_scene == null and ResourceLoader.exists(MODEL_PATH):
		_model_scene = ResourceLoader.load(MODEL_PATH) as PackedScene
	if _model_scene != null:
		return ActiveFx.dress_model(_model_scene.instantiate() as Node3D, false)
	return null


func setup(context, owner_combat) -> void:
	ctx = context
	combat = owner_combat


func clear() -> void:
	_heat.clear()
	_glow.clear()
	_end()
	if is_instance_valid(_beam_view):
		_beam_view.queue_free()
	_beam_view = null
	_beam_mesh = null
	if is_instance_valid(_nozzle_view):
		_nozzle_view.queue_free()
	_nozzle_view = null


func cancel() -> void:
	_end()


func _end() -> void:
	guiding = false
	beam_left = 0.0
	_erase()
	if _beam_mesh != null:
		_beam_mesh.clear_surfaces()
	if is_instance_valid(_nozzle_view):
		_nozzle_view.visible = false


func beams_for() -> int:
	return 1 + ActiveFx.pattern_level(ctx, "spiral_wave")


func burn() -> float:
	return ActiveFx.scaled_damage(ctx, CUT_DAMAGE, BURN / CUT_DAMAGE)


func begin(_rack, _row: Dictionary) -> void:
	_beams = beams_for()
	heading = ActiveFx.flat_aim(ctx)
	guiding = true
	_commit()


func fire(_rack, _row: Dictionary, bonus: int) -> int:
	if not guiding:
		_beams = beams_for()
		heading = ActiveFx.flat_aim(ctx)
	# Fired twice at once, the second beam burns on from the first.
	var burning := 0.0 if guiding else maxf(0.0, beam_left)
	guiding = false
	_burn = burn()
	beam_left = burning + BEAM_SECONDS + BONUS_SECONDS * bonus
	_commit()
	return _beams


func step(delta: float) -> void:
	if not guiding and beam_left <= 0.0:
		return
	_turn(delta)
	_commit()
	if guiding:
		return
	_cut(delta)
	beam_left -= delta
	if beam_left <= 0.0:
		_end()


func _turn(delta: float) -> void:
	var want := ActiveFx.flat_aim(ctx)
	var angle := heading.angle_to(want)
	var turn := SWEEP * delta
	heading = want if angle <= turn else heading.slerp(want, turn / angle).normalized()


func _commit() -> void:
	var from: Vector3 = ctx.player.ball_position()
	lanes.clear()
	for i in _beams:
		var offset := 0.0 if _beams == 1 else lerpf(-0.5, 0.5, float(i) / float(_beams - 1)) * deg_to_rad(FAN_DEG) * float(_beams - 1)
		var dir := heading.rotated(Vector3.UP, offset)
		var lane := {"kind": "line", "from": from, "to": _reach(from, dir), "width": WIDTH, "fill": 0.0 if guiding else 1.0}
		lanes.append(lane)
		ctx.player.indicator.set_shape(LAYER % i, ctx.player.yours(lane.duplicate()))
	_draw_beams_3d()
	_update_nozzle_view(from)


func _update_nozzle_view(from: Vector3) -> void:
	if combat == null or not combat.is_inside_tree():
		return
	if not is_instance_valid(_nozzle_view):
		var inst := instantiate_model()
		if inst == null:
			return
		_nozzle_view = Node3D.new()
		_nozzle_view.name = "CuttingTorchNozzle"
		_nozzle_view.add_child(inst)
		combat.add_child(_nozzle_view)
	_nozzle_view.visible = guiding or beam_left > 0.0
	if _nozzle_view.visible:
		var pos := from + Vector3.UP * LIFT
		_nozzle_view.global_position = pos
		if heading.length_squared() > 0.0001:
			_nozzle_view.look_at(pos + heading, Vector3.UP)


static func _flame_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FLAME
	mat.render_priority = 1
	mat.set_shader_parameter(&"tint", COLOR)
	return mat


# One card with all that the flame's corners carry, so its shader is ready before the first cut.
static func warm_view() -> Node3D:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in CARD:
		mesh.surface_set_normal(Vector3.FORWARD)
		mesh.surface_set_uv(corner)
		mesh.surface_set_color(Color(0.0, 1.0, corner.x))
		mesh.surface_add_vertex(Vector3.FORWARD * corner.x)
	mesh.surface_end()
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = _flame_material()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


func _ensure_beam_view() -> void:
	if _beam_mesh != null and is_instance_valid(_beam_view):
		return
	if combat == null or not combat.is_inside_tree():
		return
	_beam_mesh = ImmediateMesh.new()
	_beam_view = MeshInstance3D.new()
	_beam_view.name = "CuttingTorchBeams"
	_beam_view.mesh = _beam_mesh
	_beam_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_view.material_override = _flame_material()
	_beam_view.top_level = true
	combat.add_child(_beam_view)


# One flame per lane: two crossed corners of a card that the shader turns to the eye, and a card where it bites.
# The normal is the way the flame goes. Colour: r is the bite, g how open the valve is.
func _draw_beams_3d() -> void:
	_ensure_beam_view()
	if _beam_mesh == null:
		return
	_beam_mesh.clear_surfaces()
	if lanes.is_empty():
		return
	(_beam_view.material_override as ShaderMaterial).set_shader_parameter(&"light", ActiveFx.peak(Color.WHITE).a)
	var still := MotionPrefs.reduced_motion or FlashGuard.on
	(_beam_view.material_override as ShaderMaterial).set_shader_parameter(&"alive", 0.0 if still else 1.0)
	_beam_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for lane in lanes:
		var a: Vector3 = (lane["from"] as Vector3) + Vector3.UP * LIFT
		var b: Vector3 = (lane["to"] as Vector3) + Vector3.UP * LIFT
		var span := b - a
		if span.length_squared() < 0.001:
			continue
		var valve := GUIDE_VALVE if guiding else 1.0
		# While it is only lit, a short flame stands at the nozzle and the line on the ground shows the way.
		var tip := a + span * (GUIDE_FLAME / maxf(GUIDE_FLAME, span.length())) if guiding else b
		for corner: Vector2 in CARD:
			_flame_corner(a.lerp(tip, corner.x), span, Vector2(a.distance_to(tip) * corner.x, corner.y), Color(0.0, valve, corner.x))
		if not guiding:
			for corner: Vector2 in CARD:
				_flame_corner(b, span, Vector2(corner.x * 2.0 - 1.0, corner.y), Color(1.0, valve, 0.0))
	_beam_mesh.surface_end()


func _flame_corner(at: Vector3, way: Vector3, uv: Vector2, color: Color) -> void:
	_beam_mesh.surface_set_normal(way.normalized())
	_beam_mesh.surface_set_uv(uv)
	_beam_mesh.surface_set_color(color)
	_beam_mesh.surface_add_vertex(at)


func _reach(from: Vector3, dir: Vector3) -> Vector3:
	var to := from + dir * REACH
	var space: PhysicsDirectSpaceState3D = combat.get_viewport().get_world_3d().direct_space_state
	var cover := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * LIFT, to + Vector3.UP * LIFT, Hitscan.WORLD))
	return Vector3(cover["position"].x, from.y, cover["position"].z) if not cover.is_empty() else to


func _field() -> Variant:
	var build = ctx.get("build") if ctx != null else null
	return build.get("field") if build != null else null


func _cut(delta: float) -> void:
	var field = _field()
	for enemy in combat.get_tree().get_nodes_in_group("enemy"):
		if enemy.is_dead() or not _in_lanes(enemy):
			continue
		var id: int = enemy.get_instance_id()
		var heat: float = float(_heat.get(id, 0.0)) + _burn * delta
		var bite := maxf(CUT_DAMAGE * _burn / BURN, _plate(enemy))
		if heat >= bite:
			cuts += 1
			combat.effects.spark(enemy.global_position + Vector3.UP, ActiveFx.peak(COLOR))
			combat.apply_kit_hit(enemy, KIND, heat, enemy.global_position - ctx.player.ball_position(), {"knock": KNOCK, "source": SOURCE, "impact": IMPACT})
			if field != null:
				if field.has_method("apply"):
					field.apply("heat", enemy.global_position, ID)
				if field.has_method("touch"):
					field.touch(enemy, "heat")
			heat = 0.0
			_glow.erase(id)
		elif bite > CUT_DAMAGE * _burn / BURN:
			show_heat(enemy, id, heat / bite)
		_heat[id] = heat


func show_heat(enemy: Node3D, id: int, fraction: float) -> void:
	var shown := floori(fraction * HEAT_STEPS)
	if shown <= int(_glow.get(id, 0)):
		return
	_glow[id] = shown
	var hot := float(shown) / HEAT_STEPS
	var at := enemy.global_position
	@warning_ignore("unsafe_method_access")
	combat.effects.hoop(enemy, GLOW_UP, combat.enemy_hull(enemy) + lerpf(GLOW_REACH.x, GLOW_REACH.y, hot), GLOW_LINE, ActiveFx.peak(GLOW_COLD.lerp(COLOR, 0.5 + 0.5 * hot)))
	combat.effects.spark(at + Vector3.UP, ActiveFx.peak(GLOW_COLD.lerp(COLOR, hot)))
	if hot >= 0.5:
		var field = _field()
		if field != null and field.has_method("touch"):
			field.touch(enemy, "heat")
	ctx.events.active_heat.emit(ID, at, hot)


func _in_lanes(enemy: Node3D) -> bool:
	var hull: float = combat.enemy_hull(enemy)
	for lane in lanes:
		if combat.in_line(lane["from"], lane["to"], lane["width"], enemy.global_position, hull):
			return true
	return false


func _plate(enemy: Node3D) -> float:
	if enemy.has_method("fight") and enemy.fight() == "posture":
		return 0.0
	if enemy.has_method("plating_for"):
		return maxf(0.0, enemy.plating_for(KIND, "") - combat.shred_of(enemy))
	return 0.0


func _erase() -> void:
	lanes.clear()
	if ctx == null or ctx.player == null or ctx.player.indicator == null:
		return
	for i in _beams:
		ctx.player.indicator.clear(LAYER % i)
