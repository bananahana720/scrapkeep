extends RefCounted

const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const Palette := preload("res://src/core/palette.gd")

const ROCKETS := 4
const BASE_DAMAGE := 16.0
const SPLASH := 0.5
const BLAST_RADIUS := 3.0
const HIT_RADIUS := 1.4
const LOCK_REACH := 42.0
const SEEK_REACH := 24.0
const LAUNCH_SPEED := 18.0
const MAX_SPEED := 40.0
const ACCEL := 46.0
const TURN := 5.0
const TURN_LATE := 11.0
const FUEL := 2.6
const KNOCK := 14.0
const CHAIN_RANGE := 8.0
const CHAIN_FALLOFF := 0.7
const COLOR := Palette.AMBER
const KIND := "rocket"
const SOURCE := "special"
const MODEL_PATH := "res://assets/models/actives/act_scrap_rocket_pod.glb"

static var _model_scene: PackedScene

var ctx
var combat
var rockets: Array = []
var bursts := 0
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
				sm.roughness = 0.38
				(mi as MeshInstance3D).set_surface_override_material(0, sm)
		return inst
	return null


static func build_rocket_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull := Palette.STEEL.lerp(Palette.CHARCOAL, 0.35)
	var nose := Palette.AMBER
	var fin := Palette.COPPER
	var exhaust := Palette.SAND
	var sides := 6
	var r := 0.16
	var tip := Vector3(0.0, 0.0, -0.78)
	var shoulder_z := -0.34
	var tail_z := 0.42
	var nozzle_z := 0.56
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), sin(a0), 0.0)
		var d1 := Vector3(cos(a1), sin(a1), 0.0)
		var s0 := d0 * r + Vector3(0.0, 0.0, shoulder_z)
		var s1 := d1 * r + Vector3(0.0, 0.0, shoulder_z)
		var t0 := d0 * r + Vector3(0.0, 0.0, tail_z)
		var t1 := d1 * r + Vector3(0.0, 0.0, tail_z)
		var n0 := d0 * (r * 0.65) + Vector3(0.0, 0.0, nozzle_z)
		var n1 := d1 * (r * 0.65) + Vector3(0.0, 0.0, nozzle_z)
		st.set_color(nose); st.add_vertex(tip)
		st.set_color(nose); st.add_vertex(s1)
		st.set_color(nose); st.add_vertex(s0)
		st.set_color(hull); st.add_vertex(s0); st.set_color(hull); st.add_vertex(s1); st.set_color(hull); st.add_vertex(t1)
		st.set_color(hull); st.add_vertex(s0); st.set_color(hull); st.add_vertex(t1); st.set_color(hull); st.add_vertex(t0)
		st.set_color(exhaust); st.add_vertex(t0); st.set_color(exhaust); st.add_vertex(t1); st.set_color(exhaust); st.add_vertex(n1)
		st.set_color(exhaust); st.add_vertex(t0); st.set_color(exhaust); st.add_vertex(n1); st.set_color(exhaust); st.add_vertex(n0)
	# Four swept salvage tail fins.
	for f in 4:
		var ang := TAU * float(f) / 4.0
		var dir := Vector3(cos(ang), sin(ang), 0.0)
		var f0 := dir * r + Vector3(0.0, 0.0, 0.08)
		var f1 := dir * r + Vector3(0.0, 0.0, tail_z)
		var f2 := dir * (r * 2.25) + Vector3(0.0, 0.0, tail_z + 0.08)
		st.set_color(fin); st.add_vertex(f0); st.set_color(fin); st.add_vertex(f1); st.set_color(fin); st.add_vertex(f2)
		st.set_color(fin); st.add_vertex(f0); st.set_color(fin); st.add_vertex(f2); st.set_color(fin); st.add_vertex(f1)
	st.generate_normals()
	return st.commit()


func setup(context, owner_combat) -> void:
	ctx = context
	combat = owner_combat


func clear() -> void:
	for rocket in rockets:
		var view = rocket.get("view")
		if is_instance_valid(view):
			view.queue_free()
	rockets.clear()
	_generation += 1


func count_for(bonus: int) -> int:
	return ROCKETS + bonus + ActiveFx.pattern_level(ctx, "cross_split")


func damage() -> float:
	return ActiveFx.scaled_damage(ctx, BASE_DAMAGE)


func fire(_rack, _row: Dictionary, bonus: int) -> int:
	var count := count_for(bonus)
	var ball: Vector3 = ctx.player.ball_position()
	var forward := ActiveFx.flat_aim(ctx)
	var side := forward.cross(Vector3.UP).normalized()
	var targets: Array = combat.nearest_enemies(ball, LOCK_REACH, count)
	for target in targets:
		combat.effects.spark(target.global_position + Vector3.UP, ActiveFx.peak(COLOR))
	var dmg := damage()
	for i in count:
		var spread := 0.0 if count == 1 else lerpf(-1.0, 1.0, float(i) / float(count - 1))
		var dir := (forward + Vector3.UP * 0.7 + side * spread * 0.8).normalized()
		var spawn_pos := ball + Vector3.UP * 0.8 + side * spread * 0.6
		var view := _spawn_rocket_view(spawn_pos, dir)
		rockets.append({"pos": spawn_pos, "vel": dir * LAUNCH_SPEED, "view": view,
			"target": targets[i % targets.size()] if not targets.is_empty() else null,
			"fuel": FUEL, "damage": dmg})
	return count


func _spawn_rocket_view(at: Vector3, dir: Vector3) -> Node3D:
	if combat == null or not combat.is_inside_tree():
		return null
	var view: Node3D
	var model := instantiate_model()
	if model != null:
		view = Node3D.new()
		view.name = "ScrapRocketShell"
		view.add_child(model)
	else:
		var mi := MeshInstance3D.new()
		mi.name = "ScrapRocketShell"
		mi.mesh = build_rocket_mesh()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.metallic = 0.48
		mat.roughness = 0.38
		mat.emission_enabled = true
		mat.emission = ActiveFx.peak(COLOR)
		mat.emission_energy_multiplier = 0.55
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view = mi
	combat.add_child(view)
	view.global_position = at
	if dir.length_squared() > 0.0001:
		var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.96 else Vector3.FORWARD
		view.look_at(at + dir, up)
	return view


func step(delta: float) -> void:
	if rockets.is_empty():
		return
	var generation := _generation
	var flying: Array = []
	for rocket in rockets.duplicate():
		if not _fly(rocket, delta):
			flying.append(rocket)
		if _generation != generation:
			return
	rockets = flying


func _fly(rocket: Dictionary, delta: float) -> bool:
	var pos: Vector3 = rocket["pos"]
	var target = rocket["target"]
	if target == null or not is_instance_valid(target) or target.is_dead():
		target = combat.nearest_enemy(pos, SEEK_REACH)
		rocket["target"] = target
	var vel: Vector3 = rocket["vel"]
	var speed := minf(vel.length() + ACCEL * delta, MAX_SPEED)
	var heading := vel.normalized()
	if target != null:
		var want: Vector3 = (target.global_position + Vector3.UP * 0.6 - pos).normalized()
		var flown := 1.0 - float(rocket["fuel"]) / FUEL
		var turn := lerpf(TURN, TURN_LATE, flown) * delta
		var angle := heading.angle_to(want)
		heading = want if angle <= turn else heading.slerp(want, turn / angle).normalized()
	vel = heading * speed
	var next := pos + vel * delta
	combat.effects.arc(pos, next, ActiveFx.peak(COLOR))
	var view = rocket.get("view")
	if is_instance_valid(view):
		(view as Node3D).global_position = next
		if heading.length_squared() > 0.0001:
			var up := Vector3.UP if absf(heading.dot(Vector3.UP)) < 0.96 else Vector3.FORWARD
			(view as Node3D).look_at(next + heading, up)
	rocket["pos"] = next
	rocket["vel"] = vel
	rocket["fuel"] = float(rocket["fuel"]) - delta
	var struck = _contact(next)
	if struck != null or float(rocket["fuel"]) <= 0.0:
		_burst(rocket, struck)
		return true
	return false


func _contact(at: Vector3):
	for enemy in combat.get_tree().get_nodes_in_group("enemy"):
		if not enemy.is_dead() and enemy.global_position.distance_to(at) <= HIT_RADIUS + ActiveFx.enemy_hull(enemy):
			return enemy
	return null


func _burst(rocket: Dictionary, struck) -> void:
	bursts += 1
	var view = rocket.get("view")
	if is_instance_valid(view):
		view.queue_free()
	var at: Vector3 = rocket["pos"]
	var dmg: float = rocket["damage"]
	var push: Vector3 = rocket["vel"]
	combat.effects.ring(at, BLAST_RADIUS, ActiveFx.peak(COLOR))
	ctx.break_props(at, BLAST_RADIUS, "scrap_rocket")
	if struck != null:
		combat.apply_kit_hit(struck, KIND, dmg, push, {"knock": KNOCK, "source": SOURCE})
	for enemy in combat.nearest_enemies(at, BLAST_RADIUS, 16):
		if enemy != struck and not enemy.is_dead():
			combat.apply_kit_hit(enemy, KIND, dmg * SPLASH, enemy.global_position - at, {"knock": KNOCK * 0.6, "source": SOURCE})
	var jumps := ActiveFx.pattern_level(ctx, "chain_arc")
	if struck != null and jumps > 0:
		combat.chain_from(struck, at, {"damage": dmg, "chain_jumps": jumps, "chain_range": CHAIN_RANGE,
			"chain_falloff": CHAIN_FALLOFF, "color": ActiveFx.peak(COLOR), "kind": KIND, "knock": KNOCK, "source": SOURCE})
