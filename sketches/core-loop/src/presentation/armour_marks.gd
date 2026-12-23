extends Node3D

const EventKinds := preload("res://src/core/event_kinds.gd")
const DamageFamilies := preload("res://src/combat/damage_families.gd")
const Palette := preload("res://src/core/palette.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")


const ICON_HEIGHT := 3.1
const ICON_SIZE := 0.52
const READ_STATES := {"resisted": "dented", "weak": "zzapped"}
const CODEX_OF := {"plated": "armour_plated", "wet": "armour_wet"}
const BADGE_SHADER := preload("res://assets/shaders/actor_armour_badge.gdshader")
const DullHit := preload("res://src/presentation/dull_hit.gd")

var ctx
var fx
var stamped: Array[String] = []

var _shown := {}
var _icon_mesh: Mesh
var _icon_material: Material
var _badge_queue: Array = []


static func reset_for_tests() -> void:
	if BADGE_SHADER.has_meta("icon_mesh"):
		BADGE_SHADER.remove_meta("icon_mesh")


func setup(ctx_ref, fx_ref = null) -> void:
	ctx = ctx_ref
	fx = fx_ref
	name = "ArmourMarks"
	_icon_mesh = icon_mesh()
	_icon_material = icon_material()
	ctx.events.enemy_spawned.connect(_on_spawned)
	ctx.events.enemy_struck.connect(_on_struck)
	ctx.events.run_started.connect(func(_class_id: String):
		_shown = {}
		_badged_armours = {}
		_badge_queue.clear()
		stamped.clear()
		set_process(false))
	set_process(false)


func _process(_delta: float) -> void:
	if _badge_queue.is_empty():
		set_process(false)
		return
	var budget := 2
	while budget > 0 and not _badge_queue.is_empty():
		var item: Variant = _badge_queue.pop_back()
		if not is_instance_valid(item) or not (item is Node3D):
			continue
		var enemy := item as Node3D
		if not enemy.has_node("ArmourIcon"):
			_badge(enemy)
			budget -= 1


var _badged_armours := {}


func known(armour: String) -> bool:
	var codex = ctx.codex if ctx != null else null
	return codex != null and CODEX_OF.has(armour) and codex.known(String(CODEX_OF[armour]))


func _on_spawned(enemy: Node3D, _kind: String) -> void:
	_badge(enemy)


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if not is_instance_valid(enemy) or not enemy.has_meta("armour_read") or DullHit.futile(ctx, enemy):
		return
	var read := String(enemy.get_meta("armour_read"))
	var armour := DamageFamilies.armour_of(enemy)
	if read == "" or armour == "":
		return
	var key := armour + ":" + read
	# No word over a machine a gun is shooting; a heavier blow says it.
	if not _shown.has(key) and not EventKinds.is_light_hit(kind) and _stamp(enemy, String(READ_STATES.get(read, ""))):
		_shown[key] = true
	if known(armour) and not _badged_armours.has(armour):
		_badged_armours[armour] = true
		_badge(enemy)
		for other in get_tree().get_nodes_in_group("enemy"):
			if is_instance_valid(other) and other is Node3D and other != enemy and DamageFamilies.armour_of(other) == armour and not other.has_node("ArmourIcon"):
				_badge_queue.append(other)
		if not _badge_queue.is_empty():
			set_process(true)


func _stamp(enemy: Node3D, state: String) -> bool:
	var text := word_text(state)
	if text == "" or fx == null or not fx.read_word(text, enemy, EventKinds.state_color(state)):
		return false
	stamped.append(text)
	return true


func _badge(enemy: Node3D) -> void:
	if not is_instance_valid(enemy) or enemy.has_node("ArmourIcon"):
		return
	var armour := DamageFamilies.armour_of(enemy)
	if armour == "" or not known(armour):
		return
	# A first armour read can badge the crew several frames after it switched
	# to distant silhouettes. Start in the same state as the rest of the rig.
	var icon := icon_view(_icon_mesh, _icon_material)
	icon.visible = not (enemy.has_method("is_proxy_rendered") and enemy.is_proxy_rendered())
	enemy.add_child(icon)


static func _badge_tri(st: SurfaceTool, a: Vector3, ua: Vector2, b: Vector3, ub: Vector2, c: Vector3, uc: Vector2, n: Vector3) -> void:
	var nn := n.normalized()
	var p1 := b
	var uv1 := ub
	var p2 := c
	var uv2 := uc
	if (p1 - a).cross(p2 - a).dot(nn) > 0.0:
		p1 = c
		uv1 = uc
		p2 = b
		uv2 = ub
	st.set_normal(nn)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_normal(nn)
	st.set_uv(uv1)
	st.add_vertex(p1)
	st.set_normal(nn)
	st.set_uv(uv2)
	st.add_vertex(p2)


static func _badge_quad(st: SurfaceTool, a: Vector3, ua: Vector2, b: Vector3, ub: Vector2, c: Vector3, uc: Vector2, d: Vector3, ud: Vector2, n: Vector3) -> void:
	_badge_tri(st, a, ua, b, ub, c, uc, n)
	_badge_tri(st, a, ua, c, uc, d, ud, n)


static func icon_mesh() -> Mesh:
	if BADGE_SHADER.has_meta("icon_mesh"):
		return BADGE_SHADER.get_meta("icon_mesh") as Mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := ICON_SIZE * 0.5
	var b := ICON_SIZE * 0.14
	var i := h - b
	var u0 := Vector2(0.0, 0.0)
	var u1 := Vector2(1.0, 0.0)
	var u2 := Vector2(1.0, 1.0)
	var u3 := Vector2(0.0, 1.0)
	var be := Vector2(0.05, 0.05)

	_badge_quad(st, Vector3(-i, -i, h), u0, Vector3(i, -i, h), u1, Vector3(i, i, h), u2, Vector3(-i, i, h), u3, Vector3.BACK)
	_badge_quad(st, Vector3(i, -i, -h), u0, Vector3(-i, -i, -h), u1, Vector3(-i, i, -h), u2, Vector3(i, i, -h), u3, Vector3.FORWARD)
	_badge_quad(st, Vector3(h, -i, i), u0, Vector3(h, -i, -i), u1, Vector3(h, i, -i), u2, Vector3(h, i, i), u3, Vector3.RIGHT)
	_badge_quad(st, Vector3(-h, -i, -i), u0, Vector3(-h, -i, i), u1, Vector3(-h, i, i), u2, Vector3(-h, i, -i), u3, Vector3.LEFT)
	_badge_quad(st, Vector3(-i, h, i), u0, Vector3(i, h, i), u1, Vector3(i, h, -i), u2, Vector3(-i, h, -i), u3, Vector3.UP)
	_badge_quad(st, Vector3(-i, -h, -i), u0, Vector3(i, -h, -i), u1, Vector3(i, -h, i), u2, Vector3(-i, -h, i), u3, Vector3.DOWN)

	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_badge_quad(st, Vector3(-i, sy * h, sz * i), be, Vector3(i, sy * h, sz * i), be, Vector3(i, sy * i, sz * h), be, Vector3(-i, sy * i, sz * h), be, Vector3(0.0, sy, sz))
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			_badge_quad(st, Vector3(sx * i, sy * h, -i), be, Vector3(sx * i, sy * h, i), be, Vector3(sx * h, sy * i, i), be, Vector3(sx * h, sy * i, -i), be, Vector3(sx, sy, 0.0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_badge_quad(st, Vector3(sx * h, -i, sz * i), be, Vector3(sx * h, i, sz * i), be, Vector3(sx * i, i, sz * h), be, Vector3(sx * i, -i, sz * h), be, Vector3(sx, 0.0, sz))
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_badge_tri(st, Vector3(sx * h, sy * i, sz * i), be, Vector3(sx * i, sy * h, sz * i), be, Vector3(sx * i, sy * i, sz * h), be, Vector3(sx, sy, sz))

	var built: ArrayMesh = st.commit()
	BADGE_SHADER.set_meta("icon_mesh", built)
	return built


static func icon_material() -> Material:
	var material := ShaderMaterial.new()
	material.shader = BADGE_SHADER
	material.resource_name = "armour_badge"
	material.set_shader_parameter("badge_color", EventKinds.state_color("plated"))
	material.set_shader_parameter("keyline_color", Palette.CHARCOAL)
	material.set_shader_parameter("rivet_color", Palette.SAND.lightened(0.18))
	return material


static func icon_view(mesh: Mesh, material: Material) -> MeshInstance3D:
	var icon := MeshInstance3D.new()
	icon.name = "ArmourIcon"
	icon.mesh = mesh
	icon.material_override = material
	icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	icon.position = Vector3.UP * ICON_HEIGHT
	icon.rotation = Vector3(0.0, PI * 0.25, PI * 0.25)
	return icon


static func word_text(state: String) -> String:
	return String(EventKinds.state_row(state).get("word", ""))


static func warm_views() -> Array[Node3D]:
	var views: Array[Node3D] = [icon_view(icon_mesh(), icon_material())]
	for state in READ_STATES.values():
		var label := PlayerFx.word_label(PlayerFx.word_font())
		label.text = word_text(state)
		views.append(label)
	return views
