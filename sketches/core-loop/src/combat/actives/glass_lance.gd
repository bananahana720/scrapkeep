extends RefCounted

const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const Palette := preload("res://src/core/palette.gd")

const BASE_DAMAGE := 34.0
const REACH := 40.0
const HALF_WIDTH := 0.9
const HEIGHT := 1.5
const SAMPLE := 2.5
const CLIMB := 12.0
const DIVE := 6.0
const RIDE_MIN := 0.4
const RIDE_MAX := 1.6
const SPEED := 120.0
const FAN_DEG := 7.0
const TELL_HOLD := 0.12
const DRAW_LIFT := 0.3
const KNOCK := 8.0
const CHAIN_RANGE := 8.0
const CHAIN_FALLOFF := 0.7
const COLOR := Color(0.78, 1.0, 0.62)
const SHARD_COLOR := Color(0.94, 1.0, 0.9)
const KIND := "lance"
const SOURCE := "special"
const MODEL_PATH := "res://assets/models/actives/act_glass_lance_spear.glb"

static var _model_scene: PackedScene

var ctx
var combat
var lances: Array = []
var pierced := 0
var _generation := 0


static func reset_for_tests() -> void:
	_model_scene = null


static func instantiate_model() -> Node3D:
	if _model_scene == null and ResourceLoader.exists(MODEL_PATH):
		_model_scene = ResourceLoader.load(MODEL_PATH) as PackedScene
	if _model_scene != null:
		var inst := _model_scene.instantiate() as Node3D
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).mesh
			if m != null and m.get_surface_count() > 0:
				var sm := StandardMaterial3D.new()
				sm.vertex_color_use_as_albedo = true
				sm.metallic = 0.45
				sm.roughness = 0.32
				(mi as MeshInstance3D).set_surface_override_material(0, sm)
		return inst
	return null


static func build_lance_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0.0, 0.0, -1.9)
	var tail := Vector3(0.0, 0.0, 1.4)
	var w := HALF_WIDTH * 0.55
	var h := 0.28
	var ring := [
		Vector3(0.0, h, -0.35),
		Vector3(w, 0.0, -0.35),
		Vector3(0.0, -h, -0.35),
		Vector3(-w, 0.0, -0.35),
	]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		st.set_color(SHARD_COLOR); st.add_vertex(tip)
		st.set_color(COLOR); st.add_vertex(b)
		st.set_color(COLOR); st.add_vertex(a)
		st.set_color(COLOR); st.add_vertex(a)
		st.set_color(COLOR); st.add_vertex(b)
		st.set_color(Color(COLOR.r, COLOR.g, COLOR.b, 0.45)); st.add_vertex(tail)
	st.generate_normals()
	return st.commit()


func setup(context, owner_combat) -> void:
	ctx = context
	combat = owner_combat


func clear() -> void:
	for lance in lances:
		var view = lance.get("view")
		if is_instance_valid(view):
			view.queue_free()
	lances.clear()
	_generation += 1


func count_for(bonus: int) -> int:
	return 1 + bonus + ActiveFx.pattern_level(ctx, "cross_split")


func damage() -> float:
	return ActiveFx.scaled_damage(ctx, BASE_DAMAGE)


func fire(_rack, _row: Dictionary, bonus: int) -> int:
	var count := count_for(bonus)
	var forward := ActiveFx.flat_aim(ctx)
	var from: Vector3 = ctx.player.ball_position()
	var dmg := damage()
	for i in count:
		var dir := forward.rotated(Vector3.UP, deg_to_rad(FAN_DEG * (float(i) - float(count - 1) * 0.5)))
		var lance := {"from": from, "dir": dir, "s": 0.0, "hit": {}, "damage": dmg, "heights": _skim(from, dir)}
		lance["view"] = _spawn_lance_view(lance)
		_tell(lance)
		lances.append(lance)
	return count


func _spawn_lance_view(lance: Dictionary) -> Node3D:
	if combat == null or not combat.is_inside_tree():
		return null
	var view: Node3D
	var model := instantiate_model()
	if model != null:
		view = Node3D.new()
		view.name = "GlassLanceSpear"
		view.add_child(model)
	else:
		var mi := MeshInstance3D.new()
		mi.name = "GlassLanceSpear"
		mi.mesh = build_lance_mesh()
		var mat := Palette.solid(ActiveFx.peak(COLOR), 1.8, false)
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.14
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view = mi
	combat.add_child(view)
	var pos := _point(lance, 0.0)
	view.global_position = pos
	var dir: Vector3 = lance["dir"]
	if dir.length_squared() > 0.0001:
		view.look_at(pos + dir, Vector3.UP)
	return view


func _skim(from: Vector3, dir: Vector3) -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	var terrain = ctx.terrain
	var flat: bool = terrain == null or not terrain.has_method("height")
	var ride: float = 0.0 if flat else clampf(from.y - float(terrain.height(from.x, from.z)), RIDE_MIN, RIDE_MAX)
	for k in int(ceil(REACH / SAMPLE)) + 1:
		var at := from + dir * minf(REACH, k * SAMPLE)
		var y: float = from.y if flat or k == 0 else float(terrain.height(at.x, at.z)) + ride
		heights.append(clampf(y, from.y - DIVE, from.y + CLIMB))
	return heights


static func band_y(lance: Dictionary, along: float) -> float:
	var heights: PackedFloat32Array = lance["heights"]
	var at := clampf(along / SAMPLE, 0.0, float(heights.size() - 1))
	var k := mini(int(at), heights.size() - 2)
	return lerpf(heights[k], heights[k + 1], at - k)


func _point(lance: Dictionary, along: float) -> Vector3:
	var at: Vector3 = lance["from"] + lance["dir"] * along
	return Vector3(at.x, band_y(lance, along) + DRAW_LIFT, at.z)


func _tell(lance: Dictionary) -> void:
	var life := REACH / SPEED + TELL_HOLD
	var side: Vector3 = lance["dir"].cross(Vector3.UP).normalized() * HALF_WIDTH
	var heights: PackedFloat32Array = lance["heights"]
	for k in heights.size() - 1:
		var a := _point(lance, k * SAMPLE)
		var b := _point(lance, minf(REACH, (k + 1) * SAMPLE))
		combat.effects.beam(a, b, ActiveFx.peak(COLOR), life)
		for edge in [side, -side]:
			combat.effects.beam(a + edge, b + edge, ActiveFx.peak(Color(COLOR, 0.45)), life)


func step(delta: float) -> void:
	if lances.is_empty():
		return
	var generation := _generation
	var flying: Array = []
	for lance in lances.duplicate():
		if not _fly(lance, delta):
			flying.append(lance)
		if _generation != generation:
			return
	lances = flying


func _fly(lance: Dictionary, delta: float) -> bool:
	var before: float = lance["s"]
	var after := minf(REACH, before + SPEED * delta)
	lance["s"] = after
	var from: Vector3 = lance["from"]
	var dir: Vector3 = lance["dir"]
	var head := _point(lance, after)
	combat.effects.beam(_point(lance, before), head, ActiveFx.peak(SHARD_COLOR), 0.08)
	var view = lance.get("view")
	if is_instance_valid(view):
		(view as Node3D).global_position = head
		if dir.length_squared() > 0.0001:
			(view as Node3D).look_at(head + dir, Vector3.UP)
	var generation := _generation
	for enemy in combat.get_tree().get_nodes_in_group("enemy"):
		if enemy.is_dead() or lance["hit"].has(enemy.get_instance_id()):
			continue
		var girth := ActiveFx.enemy_hull(enemy)
		var rel: Vector3 = enemy.global_position - from
		var along := rel.dot(dir)
		if along < 0.0 or along > REACH or along > after or along < before - girth - 0.5:
			continue
		var lateral := Vector3(rel.x, 0.0, rel.z) - dir * along
		if lateral.length() > HALF_WIDTH + girth or absf(enemy.global_position.y - band_y(lance, along)) > HEIGHT + girth:
			continue
		lance["hit"][enemy.get_instance_id()] = true
		_pierce(enemy, lance)
		if _generation != generation:
			return true
	if after >= REACH:
		if is_instance_valid(view):
			view.queue_free()
		return true
	return false


func _pierce(enemy: Node3D, lance: Dictionary) -> void:
	pierced += 1
	var dmg: float = lance["damage"]
	combat.effects.spark(enemy.global_position + Vector3.UP, ActiveFx.peak(SHARD_COLOR))
	ActiveFx.strike_and_chain(combat, enemy, {
		"kind": KIND, "damage": dmg, "dir": lance["dir"], "knock": KNOCK, "source": SOURCE,
		"jumps": ActiveFx.pattern_level(ctx, "chain_arc"), "chain_range": CHAIN_RANGE,
		"chain_falloff": CHAIN_FALLOFF, "color": ActiveFx.peak(COLOR),
	})
