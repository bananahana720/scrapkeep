extends RefCounted

const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const Palette := preload("res://src/core/palette.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Elements := preload("res://src/build/elements.gd")

const RADIUS := 8.0
const BONUS_RADIUS := 0.65
const PULL_SECONDS := 0.55
const PULL_SPEED := 11.0
const BASE_DAMAGE := 26.0
const REACH_UP := 3.5
const LOCK_REACH := 24.0
const AHEAD := 9.0
const KNOCK := 6.0
const COLOR := Palette.ARC
const KIND := "magnet_sling"
const IMPACT := "ram"
const SOURCE := "item_proc"

var ctx
var combat
var buoys: Array = []
var snaps := 0
var total_pulled := 0


static func reset_for_tests() -> void:
	pass


static func instantiate_model() -> Node3D:
	var scene := preload("res://assets/models/actives/act_magnet_sling_pod.glb")
	return ActiveFx.dress_model(scene.instantiate() as Node3D)


static func build_buoy_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coil := Palette.COPPER
	var core := Palette.ARC
	var frame := Palette.CHARCOAL.lerp(Palette.STEEL, 0.35)
	var sides := 8
	var profile := [
		[-0.55, 0.08, frame],
		[-0.36, 0.34, coil],
		[-0.14, 0.26, core],
		[0.14, 0.26, core],
		[0.36, 0.34, coil],
		[0.55, 0.08, frame],
	]
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		for k in profile.size() - 1:
			var r0: Array = profile[k]
			var r1: Array = profile[k + 1]
			var p00 := d0 * float(r0[1]) + Vector3(0.0, float(r0[0]), 0.0)
			var p01 := d1 * float(r0[1]) + Vector3(0.0, float(r0[0]), 0.0)
			var p10 := d0 * float(r1[1]) + Vector3(0.0, float(r1[0]), 0.0)
			var p11 := d1 * float(r1[1]) + Vector3(0.0, float(r1[0]), 0.0)
			var c: Color = r1[2]
			st.set_color(c); st.add_vertex(p00)
			st.set_color(c); st.add_vertex(p01)
			st.set_color(c); st.add_vertex(p11)
			st.set_color(c); st.add_vertex(p00)
			st.set_color(c); st.add_vertex(p11)
			st.set_color(c); st.add_vertex(p10)
	st.generate_normals()
	return st.commit()


func setup(context, owner_combat) -> void:
	ctx = context
	combat = owner_combat


func clear() -> void:
	for b in buoys:
		if is_instance_valid(b.get("ring")):
			b["ring"].queue_free()
		if is_instance_valid(b.get("buoy_node")):
			b["buoy_node"].queue_free()
	buoys.clear()


func cancel() -> void:
	clear()


func radius_for(bonus: int) -> float:
	return RADIUS + BONUS_RADIUS * float(maxi(bonus, 0))


func snap_damage(scale := 1.0) -> float:
	return ActiveFx.scaled_damage(ctx, BASE_DAMAGE, scale)


func fire(rack, row: Dictionary, bonus: int) -> int:
	return _deploy(bonus, 1.0)


func fire_echo(_rack, _row: Dictionary, bonus: int, scale := 0.75) -> int:
	return _deploy(bonus, scale)


func _deploy(bonus: int, scale: float) -> int:
	var at := ActiveFx.target_spot(ctx, combat, LOCK_REACH, AHEAD)
	var r := radius_for(bonus)
	var ring: Node3D = Telegraph.own_ring(ctx.root, combat.ground, at, r, REACH_UP, COLOR)
	ring.set_progress(0.0)
	combat.effects.ring(ring.center, r, ActiveFx.peak(ActiveFx.OWN_TONE))
	combat.effects.spark(ring.center + Vector3.UP * 1.4, ActiveFx.peak(COLOR))
	var buoy_node: MeshInstance3D = null
	if combat != null and combat.is_inside_tree():
		buoy_node = MeshInstance3D.new()
		buoy_node.name = "MagnetSlingBuoy"
		buoy_node.mesh = build_buoy_mesh()
		var mat := ActiveFx.hardware_material(ActiveFx.peak(COLOR), 0.75, false)
		buoy_node.material_override = mat
		buoy_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		combat.add_child(buoy_node)
		buoy_node.global_position = ring.center + Vector3.UP * 1.15
	buoys.append({
		"ring": ring,
		"buoy_node": buoy_node,
		"at": ring.center,
		"radius": r,
		"left": PULL_SECONDS,
		"damage": snap_damage(scale),
		"pulled": 0,
	})
	return 1


func step(delta: float) -> void:
	if buoys.is_empty():
		return
	var kept: Array = []
	for b in buoys:
		var ring = b.get("ring")
		if not is_instance_valid(ring):
			continue
		b["left"] = float(b["left"]) - delta
		var progress := clampf(1.0 - maxf(0.0, float(b["left"])) / PULL_SECONDS, 0.0, 1.0)
		ring.set_progress(progress)
		var buoy_node = b.get("buoy_node")
		if is_instance_valid(buoy_node):
			(buoy_node as Node3D).rotate_y(delta * 5.0)
		var at: Vector3 = b["at"]
		var r: float = float(b["radius"])
		for enemy in combat.get_tree().get_nodes_in_group("enemy"):
			if not is_instance_valid(enemy) or enemy.is_dead():
				continue
			if not ring.contains(enemy.global_position):
				continue
			var enemy_kind := String(enemy.get("kind")) if enemy.get("kind") != null else ""
			if Elements.elite_rules(enemy_kind, false):
				continue
			var to_center := Vector3(at.x - enemy.global_position.x, 0.0, at.z - enemy.global_position.z)
			var dist := to_center.length()
			if dist > 0.6:
				var move := minf(dist - 0.5, PULL_SPEED * delta)
				enemy.global_position += to_center.normalized() * move
				b["pulled"] = int(b["pulled"]) + 1
				total_pulled += 1
				combat.effects.arc(at + Vector3.UP * 0.8, enemy.global_position + Vector3.UP * 0.6, ActiveFx.peak(COLOR))
		if float(b["left"]) <= 0.0:
			_snap(b)
			ring.queue_free()
			if is_instance_valid(b.get("buoy_node")):
				b["buoy_node"].queue_free()
		else:
			kept.append(b)
	buoys = kept


func _snap(b: Dictionary) -> void:
	snaps += 1
	var ring = b["ring"]
	var at: Vector3 = b["at"]
	var r: float = float(b["radius"])
	var dmg: float = float(b["damage"])
	combat.effects.ring(at, r, ActiveFx.peak(ActiveFx.OWN_TONE))
	combat.effects.spark(at + Vector3.UP * 1.2, ActiveFx.peak(COLOR))
	for enemy in combat.get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and not enemy.is_dead() and ring.contains((enemy as Node3D).global_position):
			var inward: Vector3 = at - (enemy as Node3D).global_position
			inward.y = 0.0
			combat.deal_proc_hit(enemy, KIND, dmg, inward, KNOCK, "", SOURCE, IMPACT)
