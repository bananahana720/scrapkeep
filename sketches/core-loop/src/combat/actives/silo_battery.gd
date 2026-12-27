extends RefCounted

const ActiveFx := preload("res://src/combat/actives/active_fx.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")

const RINGS := 3
const RADIUS := 3.0
const BASE_DAMAGE := 30.0
const FALL := 0.45
const LOCK_REACH := 30.0
const AHEAD := 9.0
const SPREAD := 6.5
const KNOCK := 12.0
const CHAIN_RANGE := 8.0
const CHAIN_FALLOFF := 0.7
const COLOR := Palette.AMBER
const KIND := "silo"
const IMPACT := "cannon"
const SOURCE := "special"
const MODEL_PATH := "res://assets/models/actives/act_silo_battery_missile.glb"

static var _model_scene: PackedScene

var ctx
var combat
var rings: Array = []
var falling := -1.0
var strikes := 0
var _bonus_at_begin := 0
var _age := 0.0
var _warn := 0.0


static func reset_for_tests() -> void:
	_model_scene = null


static func instantiate_model() -> Node3D:
	if _model_scene == null and ResourceLoader.exists(MODEL_PATH):
		_model_scene = ResourceLoader.load(MODEL_PATH) as PackedScene
	if _model_scene != null:
		return ActiveFx.dress_model(_model_scene.instantiate() as Node3D, false)
	return null


static func build_shell_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull := Palette.CHARCOAL.lerp(Palette.STEEL, 0.35)
	var band := Palette.COPPER
	var nose := Palette.AMBER
	var sides := 8
	var profile := [
		[-0.85, 0.02, nose],
		[-0.45, 0.24, hull],
		[0.05, 0.26, band],
		[0.20, 0.26, hull],
		[0.62, 0.20, hull],
		[0.82, 0.32, band],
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
			st.set_color(c); st.add_vertex(p00); st.set_color(c); st.add_vertex(p01); st.set_color(c); st.add_vertex(p11)
			st.set_color(c); st.add_vertex(p00); st.set_color(c); st.add_vertex(p11); st.set_color(c); st.add_vertex(p10)
	st.generate_normals()
	return st.commit()


func setup(context, owner_combat) -> void:
	ctx = context
	combat = owner_combat


func clear() -> void:
	for entry in rings:
		if is_instance_valid(entry["ring"]):
			entry["ring"].queue_free()
		if is_instance_valid(entry.get("shell_view")):
			entry["shell_view"].queue_free()
	rings.clear()
	falling = -1.0


func cancel() -> void:
	clear()


func heft_class() -> int:
	if ctx.run == null:
		return 1
	if combat.heft_override >= 0.0:
		return ctx.run.raw_heft_class(combat.heft())
	return ctx.run.heft_class()


func count_for(bonus: int) -> int:
	return RINGS + maxi(0, heft_class() - 1) + ActiveFx.pattern_level(ctx, "cross_split") + bonus


func damage() -> float:
	return ActiveFx.scaled_damage(ctx, BASE_DAMAGE)


func begin(rack, row: Dictionary) -> void:
	if falling >= 0.0:
		_land()
	clear()
	_bonus_at_begin = int(rack.bonus)
	_warn = float(row.get("windup", 0.0)) + FALL
	_age = 0.0
	for at in _centres(count_for(_bonus_at_begin)):
		var ring: Node3D = Telegraph.ring(ctx.root, combat.ground, Threat.Type.INSTANT, at, RADIUS, 3.5, COLOR)
		rings.append({"ring": ring, "at": ring.center, "shells": 1})


func fire(rack, row: Dictionary, bonus: int) -> int:
	if falling >= 0.0 and not rings.is_empty():
		var extra := count_for(bonus)
		for i in extra:
			rings[i % rings.size()]["shells"] += 1
		falling = FALL
		for entry in rings:
			combat.effects.spark(entry["at"] + Vector3.UP * 6.0, ActiveFx.peak(COLOR))
			if not is_instance_valid(entry.get("shell_view")):
				entry["shell_view"] = _spawn_shell_view(entry["at"] + Vector3.UP * 14.0)
		return extra
	if rings.is_empty():
		begin(rack, row)
	for i in maxi(0, bonus - _bonus_at_begin):
		rings[i % rings.size()]["shells"] += 1
	falling = FALL
	var shells := 0
	for entry in rings:
		shells += int(entry["shells"])
		combat.effects.spark(entry["at"] + Vector3.UP * 6.0, ActiveFx.peak(COLOR))
		if is_instance_valid(entry.get("shell_view")):
			entry["shell_view"].queue_free()
		entry["shell_view"] = _spawn_shell_view(entry["at"] + Vector3.UP * 14.0)
	return shells


func _spawn_shell_view(at: Vector3) -> Node3D:
	if combat == null or not combat.is_inside_tree():
		return null
	var view: Node3D
	var model := instantiate_model()
	if model != null:
		view = Node3D.new()
		view.name = "SiloArtilleryShell"
		view.add_child(model)
	else:
		var mi := MeshInstance3D.new()
		mi.name = "SiloArtilleryShell"
		mi.mesh = build_shell_mesh()
		var mat := ActiveFx.hardware_material(Color.WHITE, 0.0, false)
		mat.vertex_color_is_srgb = true
		mat.emission_enabled = true
		mat.emission = ActiveFx.peak(COLOR)
		mat.emission_energy_multiplier = 0.65
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view = mi
	combat.add_child(view)
	view.global_position = at
	return view


func step(delta: float) -> void:
	if rings.is_empty():
		return
	_age += delta
	for entry in rings:
		if is_instance_valid(entry["ring"]):
			entry["ring"].set_progress(_age / maxf(_warn, 0.001))
		if falling >= 0.0 and is_instance_valid(entry.get("shell_view")):
			var f := clampf(1.0 - falling / FALL, 0.0, 1.0)
			(entry["shell_view"] as Node3D).global_position = (entry["at"] as Vector3) + Vector3.UP * lerpf(14.0, 0.6, f * f)
	if falling < 0.0:
		return
	falling -= delta
	if falling <= 0.0:
		_land()


func _land() -> void:
	var dmg := damage()
	var jumps := ActiveFx.pattern_level(ctx, "chain_arc")
	for entry in rings:
		var ring = entry["ring"]
		if not is_instance_valid(ring):
			continue
		var at: Vector3 = entry["at"]
		combat.effects.ring(at, RADIUS, ActiveFx.peak(COLOR))
		ctx.break_props(at, RADIUS, "silo_battery")
		var inside: Array = []
		for enemy in combat.get_tree().get_nodes_in_group("enemy"):
			if not enemy.is_dead() and ring.contains(enemy.global_position):
				inside.append(enemy)
		for shell in int(entry["shells"]):
			strikes += 1
			for enemy in inside:
				if enemy.is_dead():
					continue
				ActiveFx.strike_and_chain(combat, enemy, {
					"kind": KIND, "damage": dmg, "dir": enemy.global_position - at, "knock": KNOCK,
					"source": SOURCE, "impact": IMPACT, "jumps": jumps, "chain_range": CHAIN_RANGE,
					"chain_falloff": CHAIN_FALLOFF, "color": ActiveFx.peak(COLOR),
				})
	clear()


func _centres(count: int) -> Array:
	var ball: Vector3 = ctx.player.ball_position()
	var out: Array = []
	for target in combat.nearest_enemies(ball, LOCK_REACH, count):
		out.append(target.global_position)
	var forward := ActiveFx.flat_aim(ctx)
	var side := forward.cross(Vector3.UP).normalized()
	for i in count - out.size():
		var across := float(i % 3 - 1) * SPREAD
		var out_by := AHEAD + float(i / 3) * SPREAD
		out.append(ball + forward * out_by + side * across)
	return out
