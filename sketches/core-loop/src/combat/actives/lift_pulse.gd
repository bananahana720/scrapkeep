extends RefCounted

const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")

const RANGE := 10.0
const HALF_ANGLE := 35.0
const SPREAD_PER_LEVEL := 10.0
const MAX_HALF_ANGLE := 75.0
const HEIGHT_BAND := 3.0
const BASE_DAMAGE := 6.0
const KNOCK := 18.0
const KNOCK_PER_CLASS := 12.0
const BONUS_KNOCK := 0.2
const ECHO_GAP := 0.2
const ECHO_SHARE := 0.6
const FAN_RADIUS := 1.6
const WAVE_S := 0.24
# Of the fan: how far out and how high, in shares of its reach and in metres.
const FAN_ROWS: Array[Vector2] = [Vector2(0.55, 0.06), Vector2(0.74, 0.16), Vector2(0.88, 0.32), Vector2(1.0, 0.62)]
const FAN_SHADER: Shader = preload("res://assets/shaders/shock_fan.gdshader")
const EDGE_STEP := 1.25
const CHAIN_RANGE := 8.0
const CHAIN_FALLOFF := 0.7
const COLOR := Palette.ARC
const KIND := "lift_pulse"
const IMPACT := "ram"
const SOURCE := "special"
const MODEL_PATH := "res://assets/models/actives/act_lift_pulse_coil.glb"

static var _model_scene: PackedScene

var ctx
var combat
var echoes: Array = []
var pulses := 0
var chain_hits := 0
var last_cone := {}
var _waves: Array = []


static func reset_for_tests() -> void:
	_model_scene = null


static func instantiate_model() -> Node3D:
	if _model_scene == null and ResourceLoader.exists(MODEL_PATH):
		_model_scene = ResourceLoader.load(MODEL_PATH) as PackedScene
	if _model_scene != null:
		return ActiveFx.dress_model(_model_scene.instantiate() as Node3D, true)
	return null


func setup(context, owner_combat) -> void:
	ctx = context
	combat = owner_combat


func clear() -> void:
	echoes.clear()
	for w in _waves:
		if is_instance_valid(w.get("node")):
			w["node"].queue_free()
		if is_instance_valid(w.get("coil")):
			w["coil"].queue_free()
	_waves.clear()


func damage() -> float:
	return ActiveFx.scaled_damage(ctx, BASE_DAMAGE)


func knock_for(bonus: int) -> float:
	var heft_class := 1
	if ctx.run != null and ctx.run.has_method("heft_class"):
		heft_class = int(ctx.run.heft_class())
	return (KNOCK + KNOCK_PER_CLASS * float(maxi(heft_class, 1) - 1)) * (1.0 + BONUS_KNOCK * float(bonus))


func half_angle() -> float:
	return minf(HALF_ANGLE + SPREAD_PER_LEVEL * float(ActiveFx.pattern_level(ctx, "spiral_wave")), MAX_HALF_ANGLE)


func cone(bonus: int) -> Dictionary:
	return {"origin": ctx.player.ball_position(), "forward": ActiveFx.flat_aim(ctx), "range": RANGE,
		"half_angle": half_angle(), "knock": knock_for(bonus), "damage": damage()}


static func inside(shape: Dictionary, at: Vector3) -> bool:
	var origin: Vector3 = shape["origin"]
	if absf(at.y - origin.y) > HEIGHT_BAND:
		return false
	var flat := Vector3(at.x - origin.x, 0.0, at.z - origin.z)
	if flat.length() > float(shape["range"]):
		return false
	if flat.length() < 0.01:
		return true
	return rad_to_deg(flat.angle_to(shape["forward"])) <= float(shape["half_angle"])


func fire(_rack, _row: Dictionary, bonus: int) -> int:
	var shape := cone(bonus)
	last_cone = shape
	var echo_count := ActiveFx.pattern_level(ctx, "cross_split")
	for i in echo_count:
		echoes.append({"cone": shape, "at": ECHO_GAP * float(i + 1), "share": ECHO_SHARE})
	var struck := _pulse(shape, 1.0)
	var jumps := ActiveFx.pattern_level(ctx, "chain_arc")
	if jumps > 0:
		for enemy in struck:
			if is_instance_valid(enemy) and not enemy.is_dead():
				_chain(shape, enemy, jumps)
	return 1 + echo_count


func _chain(shape: Dictionary, first: Node3D, jumps: int) -> void:
	var visited := [first]
	var at: Vector3 = first.global_position
	var dmg: float = shape["damage"]
	for jump in jumps:
		dmg *= CHAIN_FALLOFF
		var next: Node3D = null
		var best := CHAIN_RANGE
		for enemy in combat.get_tree().get_nodes_in_group("enemy"):
			if enemy in visited or enemy.is_dead() or not inside(shape, enemy.global_position):
				continue
			var distance: float = enemy.global_position.distance_to(at)
			if distance <= best:
				best = distance
				next = enemy
		if next == null:
			return
		visited.append(next)
		combat.effects.arc(at, next.global_position, ActiveFx.peak(COLOR))
		combat.apply_kit_hit(next, KIND, dmg, next.global_position - at, {"knock": float(shape["knock"]) * 0.3, "source": SOURCE, "impact": IMPACT})
		chain_hits += 1
		at = next.global_position


func step(delta: float) -> void:
	if not _waves.is_empty():
		var live_waves: Array = []
		for w in _waves:
			w["left"] = float(w["left"]) - delta
			var node = w.get("node")
			if float(w["left"]) <= 0.0 or not is_instance_valid(node):
				if is_instance_valid(node):
					node.queue_free()
				if is_instance_valid(w.get("coil")):
					w["coil"].queue_free()
			else:
				var f := 1.0 - float(w["left"]) / float(w["span"])
				var r := lerpf(FAN_RADIUS, float(w["reach"]), smoothstep(0.0, 1.0, f))
				(node as Node3D).scale = Vector3(r, 1.0 - 0.35 * f, r)
				var look: ShaderMaterial = w["look"]
				look.set_shader_parameter(&"age", f)
				live_waves.append(w)
		_waves = live_waves
	if echoes.is_empty():
		return
	var waiting: Array = []
	for echo in echoes:
		echo["at"] = float(echo["at"]) - delta
		if float(echo["at"]) <= 0.0:
			_pulse(echo["cone"], float(echo["share"]))
		else:
			waiting.append(echo)
	echoes = waiting


func _pulse(shape: Dictionary, share: float) -> Array:
	pulses += 1
	_draw(shape)
	var origin: Vector3 = shape["origin"]
	var struck: Array = []
	for enemy in combat.get_tree().get_nodes_in_group("enemy"):
		if enemy.is_dead() or not inside(shape, enemy.global_position):
			continue
		var away: Vector3 = enemy.global_position - origin
		away.y = 0.0
		if away.length() < 0.01:
			away = shape["forward"]
		combat.apply_kit_hit(enemy, KIND, float(shape["damage"]) * share, away, {"knock": float(shape["knock"]) * share, "source": SOURCE, "impact": IMPACT})
		struck.append(enemy)
	return struck


func _draw(shape: Dictionary) -> void:
	var origin: Vector3 = shape["origin"]
	var forward: Vector3 = shape["forward"]
	var reach: float = shape["range"]
	var half := deg_to_rad(float(shape["half_angle"]))
	combat.effects.ring(origin, FAN_RADIUS, ActiveFx.peak(COLOR))
	var lift := Vector3.UP * 0.4
	for side in [-1.0, 1.0]:
		var edge := forward.rotated(Vector3.UP, half * side)
		var steps := ceili(reach / EDGE_STEP)
		for i in steps:
			combat.effects.arc(origin + lift + edge * reach * float(i) / steps, origin + lift + edge * reach * float(i + 1) / steps, ActiveFx.peak(COLOR))
	var arc_steps := maxi(2, ceili(reach * half * 2.0 / EDGE_STEP))
	for i in arc_steps:
		var a := forward.rotated(Vector3.UP, lerpf(-half, half, float(i) / arc_steps))
		var b := forward.rotated(Vector3.UP, lerpf(-half, half, float(i + 1) / arc_steps))
		combat.effects.arc(origin + lift + a * reach, origin + lift + b * reach, ActiveFx.peak(COLOR))
	_spawn_shock_wave(origin, forward, reach, half)


# A low bowl of air, from a tail near the ball to a lip at its edge. How it looks is in shock_fan.gdshader.
static func build_shock_fan_mesh(half_rad: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	for i in segs:
		for row in FAN_ROWS.size() - 1:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var part := float(i + corner.x) / segs
				var turn := lerpf(-half_rad, half_rad, part)
				var ring: Vector2 = FAN_ROWS[row + corner.y]
				st.set_uv(Vector2(part, inverse_lerp(FAN_ROWS[0].x, FAN_ROWS[-1].x, ring.x)))
				st.add_vertex(Vector3(sin(turn) * ring.x, ring.y, -cos(turn) * ring.x))
	return st.commit()


static func _front_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FAN_SHADER
	mat.set_shader_parameter(&"tint", ActiveFx.peak(COLOR))
	mat.set_shader_parameter(&"white", FlashGuard.whiten(1.0))
	mat.render_priority = 1
	return mat


static func warm_view() -> Node3D:
	var view := MeshInstance3D.new()
	view.mesh = build_shock_fan_mesh(0.6)
	view.material_override = _front_material()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


func _spawn_shock_wave(origin: Vector3, forward: Vector3, reach: float, half_rad: float) -> void:
	if combat == null or not combat.is_inside_tree():
		return
	var node := MeshInstance3D.new()
	node.name = "LiftPulseWave"
	node.mesh = build_shock_fan_mesh(half_rad)
	var mat := _front_material()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	combat.add_child(node)
	node.global_position = origin + Vector3.UP * 0.2
	node.rotation.y = atan2(-forward.x, -forward.z)
	node.scale = Vector3(FAN_RADIUS, 1.0, FAN_RADIUS)
	var coil: Node3D = instantiate_model()
	if coil != null:
		coil.name = "LiftPulseCoil"
		combat.add_child(coil)
		coil.global_position = origin + Vector3.UP * 0.25
		coil.rotation.y = atan2(-forward.x, -forward.z)
	_waves.append({"look": mat, "node": node, "coil": coil, "left": WAVE_S, "span": WAVE_S, "reach": reach})
