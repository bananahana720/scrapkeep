extends Node3D

const Thunder := preload("res://src/core/thunder.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Footing := preload("res://src/combat/footing.gd")
# A loose part leaves a face too steep to lie on at this speed.
const SLIDE_OFF := 4.0
const AppShell := preload("res://src/core/app_shell.gd")
const Palette := preload("res://src/core/palette.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const ShellBreak := preload("res://src/presentation/shell_break.gd")
const ShellBurst := preload("res://src/presentation/shell_burst.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")


const REST_SWAY := {"style": "sway", "amplitude": 0.045, "beats": 3.0}
const PARTS_MIN := 3
const PARTS_MAX := 8
const SECONDS_MAX := 0.7
const REST_CLOCK := 1.0
const LOW_PART_CAP := 4
const GRAVITY := 18.0
const HULK_PIVOT := Vector3.UP * 0.6
const SHELL_GRAVITY := 32.0
const SHRINK := 0.5
const SPECK := 0.01
const TICK_STEPS := [0.0, 0.5, 1.0, 0.5]

static var motion_scale := 1.0
static var headless_idle := false

var seconds := 0.5
var style := "scatter"
var t := 0.0
var _pieces: Array = []
var _gravity := GRAVITY
var _power := 1.0
var _finish := {}
var ground := Callable()
var rest := 0.0
var _dull := 0.0
const BOUNCE := 0.3
const HEAVY_BOUNCE := 0.46
const HEAVY_CONTACT := 4.0
const HEAVY_HOP := 3.75
const SKID := 0.55
const SETTLE_SPEED := 0.8
const LAND_REST := 0.9
# A part as big as a machine is seen to get smaller. It lies longer and goes down into the ground, in its own size.
const SINK_REST := 3.4
const SINK_S := 0.7
const SPIN_STILL := 0.01
# Wreckage must not look like a machine that lives: from the first figure to the second, in seconds after the break, its
# paint goes dull (inst_dim). The blow itself is still seen in full colour.
const DULL_S := Vector2(0.08, 0.4)
const TIP_PULL := 26.0
const FALLS_FROM := 0.6
# A part this much longer than it is thin does not stay standing on its end.
const STANDS := 1.25
# So many sides a bent part is tried on, and how much higher than on the lowest its middle may lie.
const BED_LOOKS := 60
const BED_LOW := 1.08

const TAG_NAME := "ShiftOverTag"
const MAX_TAGS := 8
const TAG_LIFE := 0.9
const TAG_REST := 0.8
const TAG_GRAVITY := 22.0
const TAG_BOUNCE := 0.45
const TAG_SKID := 0.6
const TAG_UP := 7.4
const TAG_OUT := 2.4
const TAG_SPIN := 12.0
const TAG_SIZE := Vector3(0.40, 0.03, 0.21)
const TAG_HOLE := 0.032
const TAG_LIFT := 0.9
static var _tag_mesh: ArrayMesh
static var _tag_material: StandardMaterial3D
static var _shard_mesh: ArrayMesh
static var _shard_material: StandardMaterial3D
static var _scatter_materials := {}
static var _live_tags: Array = []
# All machines together never leave more loose parts than this about.
const LIVE_PARTS := 40
const OWN_PARTS := 3
const ROLL_REST := 2.4
const ROLL_DRAG := 0.85
const ROLL_FALLS := 1.6
static var _live: Array = []
# The ticks in which the last crew machines broke.
static var _broke: Array[int] = []
static var _enemy_script: GDScript


static func reset_for_tests() -> void:
	_tag_mesh = null
	_tag_material = null
	_shard_mesh = null
	_shard_material = null
	_scatter_materials.clear()
	_live_tags.clear()
	_live.clear()
	_broke.clear()


class ShiftOverTag extends Node3D:
	var ground := Callable()
	var velocity := Vector3.ZERO
	var spin := Vector3.ZERO
	var spin_scale := 1.0
	var turn := Basis.IDENTITY
	var t := 0.0
	var bounces := 0
	var landed := false
	var _visual: MeshInstance3D
	var _half_thick := 0.06
	# Of many tags in one tick only the first is dressed at once, the others in their own first step.
	var dress := Callable()

	func mount_visual(mesh_ref: ArrayMesh, mat_ref: StandardMaterial3D, initial_turn: Basis) -> void:
		turn = initial_turn
		_visual = MeshInstance3D.new()
		_visual.name = "BrassTag"
		_visual.mesh = mesh_ref
		_visual.material_override = mat_ref
		_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.basis = turn
		add_child(_visual)

	func visual_basis() -> Basis:
		return _visual.basis if _visual != null else turn

	func life() -> float:
		return TAG_LIFE + (TAG_REST if ground.is_valid() else 0.0)

	func floor_y() -> float:
		if not ground.is_valid():
			return -INF
		return float(ground.call(global_position.x, global_position.z)) + _half_thick

	func _physics_process(delta: float) -> void:
		if dress.is_valid():
			dress.call()
			dress = Callable()
		t += delta
		var total := life()
		var size := clampf((total - t) / (TAG_LIFE * SHRINK), SPECK, 1.0)
		if not landed and spin_scale > 0.0 and spin.length_squared() > 0.0:
			turn = turn.rotated(spin.normalized(), spin.length() * spin_scale * delta)
		if _visual != null and (not landed or size < 1.0):
			_visual.basis = turn * size
		if not landed:
			velocity.y -= TAG_GRAVITY * delta
			global_position += velocity * delta
			var y_floor := floor_y()
			if global_position.y <= y_floor and velocity.y <= 0.0:
				global_position.y = y_floor
				if velocity.y < -SETTLE_SPEED:
					velocity.y = -velocity.y * TAG_BOUNCE
					velocity.x *= TAG_SKID
					velocity.z *= TAG_SKID
					spin = spin * TAG_SKID if spin.length() * TAG_SKID > SPIN_STILL else Vector3.ZERO
					bounces += 1
				else:
					velocity = Vector3.ZERO
					spin = Vector3.ZERO
					landed = true
					var yaw := atan2(turn.z.x, turn.z.z)
					turn = Basis(Vector3.UP, yaw)
					if _visual != null:
						_visual.basis = turn * size
		if t >= total:
			queue_free()


static func tag_cap() -> int:
	return maxi(1, MAX_TAGS / 2) if GraphicsPreset.current == "low" else MAX_TAGS


static func live_tag_count() -> int:
	_prune_live_tags()
	return _live_tags.size()


static func _prune_live_tags() -> void:
	var kept: Array = []
	for tag in _live_tags:
		if is_instance_valid(tag) and not (tag as Node).is_queued_for_deletion():
			kept.append(tag)
	_live_tags = kept


static func _drop_live_tag(tag: Node) -> void:
	_live_tags.erase(tag)


static func _is_ordinary_kind(kind: String) -> bool:
	if _enemy_script == null:
		_enemy_script = load("res://src/combat/enemy.gd") as GDScript
	return _enemy_script.is_ordinary_kind(kind)


static func _st_quad(st: SurfaceTool, quad: Array, normal: Vector3, color: Color) -> void:
	var a: Vector3 = quad[0]
	var b: Vector3 = quad[1]
	var c: Vector3 = quad[2]
	var d: Vector3 = quad[3]
	var verts := [a, b, c, a, c, d] if (c - a).cross(b - a).dot(normal) > 0.0 else [a, c, b, a, d, c]
	for v in verts:
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(v)


static func _st_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	_st_quad(st, [p[3], p[2], p[6], p[7]], Vector3.UP, color)
	_st_quad(st, [p[0], p[4], p[5], p[1]], Vector3.DOWN, color)
	_st_quad(st, [p[4], p[7], p[6], p[5]], Vector3.BACK, color)
	_st_quad(st, [p[0], p[1], p[2], p[3]], Vector3.FORWARD, color)
	_st_quad(st, [p[1], p[5], p[6], p[2]], Vector3.RIGHT, color)
	_st_quad(st, [p[0], p[3], p[7], p[4]], Vector3.LEFT, color)


static func _st_prism(st: SurfaceTool, center: Vector3, dims: Vector2, color: Color) -> void:
	var radius := dims.x
	var hy := dims.y * 0.5
	var sides := 12
	var top_c := center + Vector3(0.0, hy, 0.0)
	var bot_c := center + Vector3(0.0, -hy, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var t0 := top_c + d0 * radius
		var t1 := top_c + d1 * radius
		var b0 := bot_c + d0 * radius
		var b1 := bot_c + d1 * radius
		var side_n := (d0 + d1).normalized()
		_st_quad(st, [b0, b1, t1, t0], side_n, color)
		for tri in [[top_c, t1, t0, Vector3.UP], [bot_c, b0, b1, Vector3.DOWN]]:
			var v0: Vector3 = tri[0]
			var v1: Vector3 = tri[1]
			var v2: Vector3 = tri[2]
			var n: Vector3 = tri[3]
			var ordered := [v0, v1, v2] if (v2 - v0).cross(v1 - v0).dot(n) > 0.0 else [v0, v2, v1]
			for v in ordered:
				st.set_normal(n)
				st.set_color(color)
				st.add_vertex(v)


static func _build_tag_mesh() -> ArrayMesh:
	if _tag_mesh != null:
		return _tag_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A worn work tag: cut corners, a real hole with the torn end of its wire still in it, and what was punched into it.
	var worn := Palette.BRASS.darkened(0.42)
	var half := TAG_SIZE * 0.5
	var cut := half.z * 0.45
	var eye := Vector3(-half.x + half.z * 0.62, 0.0, 0.0)
	var rim: Array[Vector3] = []
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var along := Vector3(corner.x * (half.x - cut), 0.0, corner.y * half.z)
		var beside := Vector3(corner.x * half.x, 0.0, corner.y * (half.z - cut))
		rim.append_array([beside, along] if corner.x * corner.y > 0.0 else [along, beside])
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var up := Vector3.UP * half.y
		for part in 3:
			var from := a.lerp(b, part / 3.0)
			var to := a.lerp(b, (part + 1) / 3.0)
			var hole_from := eye + (from - eye).normalized() * TAG_HOLE
			var hole_to := eye + (to - eye).normalized() * TAG_HOLE
			_st_quad(st, [hole_from + up, from + up, to + up, hole_to + up], Vector3.UP, worn)
			_st_quad(st, [hole_from - up, from - up, to - up, hole_to - up], Vector3.DOWN, worn)
			_st_quad(st, [from - up, from + up, to + up, to - up], (b - a).cross(Vector3.UP).normalized() * signf((b - a).cross(Vector3.UP).dot(a + b)), Palette.BRASS)
			_st_quad(st, [hole_from - up, hole_from + up, hole_to + up, hole_to - up], (eye * 2.0 - hole_from - hole_to).normalized(), Palette.CHARCOAL)
	for row: Array in [[0.30, 0.11], [0.02, 0.15], [-0.26, 0.08]]:
		var length: float = row[1]
		_st_box(st, Vector3(half.x * 0.62 - length * 0.5, 0.0, half.z * float(row[0]) * 1.6), Vector3(length, TAG_SIZE.y + 0.004, 0.016), Palette.CHARCOAL)
	for i in 5:
		var turn := lerpf(-0.4, 3.4, i / 4.0)
		_st_box(st, eye + Vector3(-0.045 + cos(turn) * 0.05, sin(turn) * 0.05, 0.006 * i), Vector3(0.034, 0.022, 0.012), Palette.STEEL_RIM)
	_tag_mesh = st.commit()
	return _tag_mesh


static func _build_tag_material() -> StandardMaterial3D:
	if _tag_material != null:
		return _tag_material
	_tag_material = Palette.solid(Color.WHITE, 0.0)
	Palette.brass_finish(_tag_material)
	_tag_material.vertex_color_use_as_albedo = true
	_tag_material.albedo_texture = Palette.painted_texture()
	_tag_material.uv1_triplanar = true
	_tag_material.uv1_scale = Vector3.ONE / 1.4
	LoosePaint.own(_tag_material, 0.0, true)
	return _tag_material


static func _build_shard_mesh() -> ArrayMesh:
	if _shard_mesh != null:
		return _shard_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_box(st, Vector3.ZERO, Vector3(0.42, 0.14, 0.34), Palette.RUST)
	_st_box(st, Vector3(0.0, 0.075, 0.0), Vector3(0.32, 0.04, 0.24), Palette.CHARCOAL)
	_st_prism(st, Vector3(-0.12, 0.08, 0.08), Vector2(0.032, 0.045), Palette.BRASS)
	_st_prism(st, Vector3(0.12, 0.08, -0.08), Vector2(0.032, 0.045), Palette.BRASS)
	_shard_mesh = st.commit()
	return _shard_mesh


static func _build_shard_material() -> StandardMaterial3D:
	if _shard_material != null:
		return _shard_material
	_shard_material = Palette.solid(Color.WHITE, 0.0)
	_shard_material.vertex_color_use_as_albedo = true
	_shard_material.albedo_texture = Palette.painted_texture()
	_shard_material.uv1_triplanar = true
	_shard_material.uv1_scale = Vector3.ONE / 1.4
	return _shard_material


static func _styled_scatter_material(mat: Material) -> Material:
	if mat == null:
		return null
	if not (mat is StandardMaterial3D):
		return mat
	var std := mat as StandardMaterial3D
	if std.vertex_color_use_as_albedo or std.albedo_texture != null:
		return std
	if _scatter_materials.has(std):
		return _scatter_materials[std]
	var copy := std.duplicate() as StandardMaterial3D
	copy.albedo_texture = Palette.painted_texture()
	if copy.emission_texture == null:
		copy.uv1_triplanar = true
		copy.uv1_scale = Vector3.ONE / 1.4
	copy.set_meta("scatter_source", std)
	_scatter_materials[std] = copy
	return copy


static func scatter_source(mat: Material) -> Material:
	if mat != null and mat.has_meta("scatter_source"):
		var src = mat.get_meta("scatter_source")
		if src is Material:
			return src as Material
	return null


static func pop_shift_tag(enemy: Node3D, kind: String, direction: Vector3, land := Callable()) -> Node3D:
	if enemy == null or enemy.get_parent() == null or not _is_ordinary_kind(kind):
		return null
	_prune_live_tags()
	var horde_on := enemy.is_inside_tree() and enemy.get_tree() != null and enemy.get_tree().root != null and bool(enemy.get_tree().root.get_meta("crowd_paced", false))
	var cap := mini(tag_cap(), 3) if horde_on else tag_cap()
	while _live_tags.size() >= cap:
		var oldest: Node = _live_tags.pop_front()
		if is_instance_valid(oldest) and not oldest.is_queued_for_deletion():
			oldest.queue_free()
	var tag := ShiftOverTag.new()
	tag.name = TAG_NAME
	enemy.get_parent().add_child(tag)
	tag.tree_exiting.connect(_drop_live_tag.bind(tag))
	# One that has not stepped yet was popped by this same blow.
	var crowd := _live_tags.any(func(other: Node) -> bool: return (other as ShiftOverTag).t == 0.0)
	_live_tags.append(tag)
	var at := enemy.global_position
	tag.global_position = at + Vector3.UP * TAG_LIFT
	var seed_hash := absi(hash(Vector3i(at.round())))
	var angle := TAU * float(seed_hash % 31) / 31.0
	var toss := Vector3(direction.x, 0.0, direction.z)
	toss = toss.normalized() if toss.length_squared() > 0.001 else Vector3(cos(angle), 0.0, sin(angle))
	tag.velocity = toss * TAG_OUT + Vector3.UP * TAG_UP
	var axis := Vector3(-toss.z, 0.35, toss.x).normalized()
	tag.spin = axis * TAG_SPIN
	tag.spin_scale = motion_scale
	var turn := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, 0.45)
	if crowd:
		tag.dress = tag.mount_visual.bind(_build_tag_mesh(), _build_tag_material(), turn)
	else:
		tag.mount_visual(_build_tag_mesh(), _build_tag_material(), turn)
	if land.is_valid():
		tag.ground = land
	return tag


static func active() -> bool:
	return headless_idle or not AppShell.headless()


static func _number(row: Dictionary, field: String) -> bool:
	return row.get(field) is float or row.get(field) is int


static func rig_motion(kind: String) -> Dictionary:
	var row: Dictionary = WindupRows.ROWS.get(kind, {})
	var idle: Dictionary = row.get("idle", REST_SWAY)
	var hover: bool = idle.style == "hover"
	return {"idle": idle.style, "move": "bank" if hover else "stomp", "death": "spin_down" if hover else "collapse"}


static func attack_clock(kind: String, enemy: Object) -> float:
	var spec: Dictionary = WindupRows.ROWS.get(kind, {})
	if spec.is_empty() or spec.attacks.is_empty():
		return REST_CLOCK
	var lead := float(WindupRows.row(kind, enemy, String(spec.attacks.keys()[0])).get("lead_seconds", 0.0))
	return lead if lead > 0.0 else REST_CLOCK


static func idle_offset(idle: Dictionary, clock: float, period: float) -> Vector3:
	var amp := float(idle.get("amplitude", 0.0)) * motion_scale
	if amp <= 0.0 or period <= 0.0:
		return Vector3.ZERO
	var turn := fposmod(clock / period, 1.0)
	var wave := sin(TAU * turn)
	match String(idle.get("style", "")):
		"bob":
			return Vector3(0.0, amp * wave, 0.0)
		"sway":
			return Vector3(amp * wave, 0.0, 0.0)
		"breathe":
			return Vector3(0.0, amp * wave * wave, 0.0)
		"hover":
			return Vector3(amp * 0.6 * cos(TAU * turn), amp * 0.8 * wave, 0.0)
		"tick":
			return Vector3(0.0, amp * float(TICK_STEPS[int(turn * TICK_STEPS.size()) % TICK_STEPS.size()]), 0.0)
	return Vector3.ZERO


static func pose_basis(spec: Dictionary) -> Basis:
	var pose: Dictionary = spec.get("pose", {})
	if pose.is_empty():
		return Basis.IDENTITY
	return Basis(Vector3.RIGHT, -deg_to_rad(float(pose.get("degrees", 0.0))))


const REPEAT_SCALE := 0.6
# How many of its own parts a crew machine leaves, and one of a crowd.
const MACHINE_PIECES := 6
const CROWD_PIECES := 2
const LOW_MACHINE_PIECES := 3
# When several break within this time the first keeps all its pieces, the next
# ones show fewer: nobody can follow a dozen, and they cost.
const TOGETHER_S := 0.3
const TOGETHER_PIECES := [6, 3, 3, 3, 2]


static func part_count(death: Dictionary) -> int:
	var parts := int(death.get("parts", PARTS_MIN))
	return mini(parts, LOW_PART_CAP) if GraphicsPreset.current == "low" else parts


static func split_time(kind: String) -> float:
	var death: Dictionary = WindupRows.ROWS.get(kind, {}).get("death", {})
	return float(death.get("shell", {}).get("split", INF)) if motion_scale > 0.0 else INF


# What a crew machine is made of, taken off where it stands now, in the world:
# {node, weight, rolls}, biggest first. What hung on another part leaves on its
# own. With `tools` only what it hit with comes off, and what hangs on that stays.
static func machine_pieces(machine, most: int, tools := false) -> Array:
	if not is_instance_valid(machine):
		return []
	if GraphicsPreset.current == "low":
		most = mini(most, LOW_MACHINE_PIECES)
	var rows := {}
	for row in machine.parts():
		rows[String(row.name)] = row
	var pieces := []
	for part_name in rows:
		if tools and not rows[part_name].get("tool", false):
			continue
		var open := [machine.take_off(part_name)]
		while not open.is_empty():
			var part: Node3D = open.pop_back()
			if part == null:
				continue
			if not tools:
				for hung in part.get_children():
					var at: Transform3D = part.transform * hung.transform
					part.remove_child(hung)
					hung.transform = at
					open.append(hung)
			var row: Dictionary = rows.get(String(part.name), rows[part_name])
			pieces.append({"node": part, "weight": row.weight, "rolls": row.rolls, "bulk": _bulk(part)})
	pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.bulk > b.bulk)
	# One wheel runs on, however small, as long as the three biggest keep their place.
	var wheel := pieces.find_custom(func(piece: Dictionary) -> bool: return piece.rolls)
	if wheel >= most and most > LOW_MACHINE_PIECES:
		pieces.insert(most - 1, pieces.pop_at(wheel))
	for spare in pieces.slice(most):
		spare.node.free()
	return pieces.slice(0, most)


# An elite's crest flies with the parts it stood on.
static func _with_crest(pieces: Array, kind: String, wreck: Dictionary) -> Array:
	var shell: Dictionary = WindupRows.ROWS.get(kind, {}).get("death", {}).get("shell", {})
	if pieces.is_empty() or shell.is_empty() or wreck.get("crest") == null:
		return pieces
	var view := MeshInstance3D.new()
	ShellBreak.mount(view, 0, shell, Vector3.FORWARD, 0.0, 1.0, wreck.crest)
	view.position += pieces[0].node.transform.origin
	return pieces + [{"node": view, "weight": 0.4, "rolls": false}]


static func _bulk(part: Node3D) -> float:
	return part.mesh.get_aabb().get_volume() if part is MeshInstance3D and part.mesh != null else 0.0


# Two parts per crowded kill share one draw. One reserved pair carries
# an elite's actual machinery and crest, even after its body is recycled.
static func scatter_crowd(pool, body: Node3D, kind: String, direction: Vector3, land: Callable, tint: Color, wreck: Dictionary) -> void:
	var death: Dictionary = WindupRows.ROWS.get(kind, {}).get("death", {})
	var shell: Dictionary = death.get("shell", {})
	var size := float(shell.get("size", 1.0))
	var on_land := Callable()
	var at := body.global_position
	# A crew machine shows two of its own as long as there is room for them.
	if motion_scale > 0.0 and active() and live_parts() + CROWD_PIECES <= LIVE_PARTS:
		if break_machine(body.get("machine"), kind, pool.scatter_space(), direction, land, 0.0, wreck.merged({"limit": CROWD_PIECES})) != null:
			return
	if motion_scale > 0.0 and active():
		if land.is_valid():
			at.y = maxf(at.y, float(land.call(at.x, at.z)) + size * 0.5)
		var stage: Node3D = pool.scatter_space()
		if not shell.is_empty() and (wreck.elite or wreck.crest != null) and not stage.has_node("DeathScatter"):
			var reserved := wreck.duplicate()
			reserved.merge({"limit": 2, "parent": stage})
			if scatter(body, kind, direction, land, 0.0, reserved) != null:
				return
		_crowd_burst(at, Vector3.ZERO, stage, clampf(size, 0.65, 1.15), wreck.finish)
		on_land = _crowd_burst.bind(stage, 0.82, wreck.finish, land)
	var count := mini(2, int(death.get("parts", 2)))
	pool.spawn_death_scatter(at, direction, count, float(death.get("seconds", 0.5)), String(death.get("style", "scatter")),
		land, shell.get("paint", tint), size, wreck.finish, on_land)


static func _crowd_burst(at: Vector3, velocity: Vector3, stage: Node3D, power: float, finish: Dictionary, land := Callable()) -> void:
	var label := "Landing" if land.is_valid() else "Breakup"
	var burst := stage.get_node_or_null(label) as ShellBurst
	if burst == null:
		burst = ShellBurst.new()
		burst.name = label
		stage.add_child(burst)
	if burst.visible:
		return
	if land.is_valid():
		burst.land(at, power, finish, velocity, land)
	else:
		burst.fire(at, power, false, finish)


# A crew machine breaks into what it is made of. Null when it has no such parts.
static func break_machine(machine, kind: String, parent: Node, direction: Vector3, land := Callable(), speed := 0.0, wreck := {}, tools := false) -> Node3D:
	var most := mini(_pieces_now(), int(wreck.get("limit", MACHINE_PIECES)))
	var flown := fling_parts(_with_crest(machine_pieces(machine, most, tools), kind, wreck), parent, direction, land, speed, wreck)
	if flown != null:
		_broke.append(Engine.get_physics_frames())
	return flown


static func _pieces_now() -> int:
	var since := Engine.get_physics_frames() - ceili(TOGETHER_S * Engine.physics_ticks_per_second)
	_broke.assign(_broke.filter(func(tick: int) -> bool: return tick > since))
	return TOGETHER_PIECES[mini(_broke.size(), TOGETHER_PIECES.size() - 1)]


# For the warm-up behind the curtain: every piece flies however many broke just
# before, and the first machine of the fight still breaks as richly as ever.
static func scatter_alone(enemy: Node3D, kind: String, direction: Vector3) -> Node3D:
	_broke.clear()
	var out := scatter(enemy, kind, direction)
	_broke.clear()
	return out


static func scatter(enemy: Node3D, kind: String, direction: Vector3, land := Callable(), speed := 0.0, wreck := {}) -> Node3D:
	var death: Dictionary = WindupRows.ROWS.get(kind, {}).get("death", {})
	var parent: Node = wreck.get("parent", enemy.get_parent())
	if death.is_empty() or parent == null:
		return null
	if not wreck.has("shed"):
		var flown := break_machine(enemy.get("machine"), kind, parent, direction, land, speed, wreck)
		if flown != null:
			return flown
	var shell: Dictionary = death.get("shell", {})
	var shed: Dictionary = wreck.get("shed", {})
	if not shed.is_empty():
		shell = {"kit": shed.kit, "size": float(shell.get("size", 1.0)) * float(shed.size), "paint": shell.get("paint", Palette.RUST)}
	var finish: Dictionary = wreck.get("finish", {})
	var crest: ArrayMesh = wreck.get("crest")
	var sources := _parts_of(enemy) if shell.is_empty() else []
	var node: Node3D = (load("res://src/presentation/enemy_motion.gd") as GDScript).new()
	node.name = "DeathScatter"
	node.style = String(death.style)
	node._finish = finish
	node.seconds = float(death.seconds)
	parent.add_child(node, true)
	var at := enemy.global_position
	var moving := motion_scale > 0.0 and active()
	if land.is_valid() and moving:
		node.ground = land
		node.rest = LAND_REST
	var weight: Dictionary = wreck.get("weight", {})
	if weight.is_empty():
		weight = ImpactLook.death(kind, crest != null or wreck.get("elite", false))
	node._power = float(weight.fx_scale)
	if not shell.is_empty():
		node._gravity = SHELL_GRAVITY
		if speed > 0.0:
			at = enemy.global_transform * HULK_PIVOT
		elif node.ground.is_valid():
			# A burrower can die halfway through its emergence.
			var clearance := float(ShellBreak.KITS[shell.kit].get("radius", 0.94)) * float(shell.size)
			at.y = maxf(at.y, float(land.call(at.x, at.z)) + clearance)
	node.global_transform = Transform3D(Basis.IDENTITY, at)
	var material: Material = null
	if not sources.is_empty():
		material = sources[0]["material"]
	var throw := Vector3(direction.x, 0.0, direction.z)
	throw = throw.normalized() if throw.length_squared() > 0.0001 else Vector3.ZERO
	var count := mini(int(shed.get("parts", part_count(death))), int(wreck.get("limit", PARTS_MAX)))
	var seed_hash := absi(hash(Vector3i(at.round())))
	if not shell.is_empty() and throw.is_zero_approx():
		throw = Vector3.FORWARD.rotated(Vector3.UP, TAU * (seed_hash % 31) / 31.0)
	# Some kits are already cut from the machine itself.
	var own := _own_parts(wreck.get("loose", [])) if not shell.is_empty() and not ShellBreak.KITS[shell.kit].get("own", false) else []
	var wheels := ShellBreak.rolls(shell).size() if not shell.is_empty() and shed.is_empty() and moving and node.ground.is_valid() and not wreck.has("limit") else 0
	if GraphicsPreset.current == "low":
		wheels = mini(wheels, 1)
	_make_room(count + wheels)
	_live.append(node)
	for i in count:
		var piece := MeshInstance3D.new()
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := 0.0
		var out := Vector3.ZERO
		if shell.is_empty():
			angle = TAU * (float(i) + float((seed_hash >> (i % 16)) % 7) / 14.0) / float(count)
			out = Vector3(cos(angle), 0.0, sin(angle))
		node.add_child(piece)
		var flight: Dictionary
		if not shell.is_empty():
			flight = ShellBreak.mount(piece, i, shell, throw, speed, motion_scale, crest if i == mini(2, count - 1) else null)
		elif sources.size() >= 2:
			var src: Dictionary = sources[i % sources.size()]
			piece.mesh = src["mesh"]
			piece.material_override = _styled_scatter_material(src["override"])
			if piece.material_override == null:
				var overrides: Array = src["surfaces"]
				for surface in overrides.size():
					piece.set_surface_override_material(surface, _styled_scatter_material(overrides[surface]))
			piece.global_transform = src["xform"]
			var again := i / sources.size()
			if again > 0:
				var turn := Basis(out.cross(Vector3.UP).normalized(), PI * 0.5 * float(again) + float(seed_hash % 5) * 0.3)
				var xform: Transform3D = src["xform"]
				piece.basis = turn * xform.basis * REPEAT_SCALE
				piece.global_position = xform.origin + out * 0.3 * float(again)
		else:
			piece.mesh = _build_shard_mesh()
			var shard_scale := 1.0 - 0.07 * float(i % 4)
			piece.basis = Basis(Vector3.UP, angle) * Basis.from_scale(Vector3.ONE * shard_scale)
			var unbaked := BakeLook.unbaked(material)
			piece.material_override = _styled_scatter_material(unbaked) if unbaked != null else _build_shard_material()
			piece.position = out * 0.4 + Vector3.UP * 0.6
		if flight.is_empty():
			# Segmented bodies shed their authored pieces in the same burst.
			flight = {"velocity": _throw(node.style, out, throw), "spin": _spin_for(node.style, out), "dust": i < 2}
		if not finish.is_empty():
			flight.velocity *= Vector3(finish.peel, finish.lift, finish.peel)
		if moving and flight.dust and (i == 0 or node.ground.is_valid()):
			var burst := ShellBurst.new()
			piece.add_child(burst)
			flight.burst = burst
			if i == 0:
				burst.fire(at, node._power, false, finish)
		var box := piece.mesh.get_aabb()
		# The first piece is the heavy heart of it. The next ones are its own.
		if i > 0 and i <= own.size() and piece.name != "AffixCrown":
			box = _wear_own(piece, own[i - 1])
		var own_view := piece.get_node_or_null(^"Own") as MeshInstance3D
		var touch := edges(piece.mesh) if own_view == null else own_view.transform * edges(own_view.mesh)
		piece.set_meta("edges", touch)
		flight.merge({"node": piece, "turn": piece.basis, "aabb": box, "edges": touch, "landed": false, "bounced": false})
		node._pieces.append(flight)
	for i in wheels:
		var wheel := MeshInstance3D.new()
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(wheel)
		var flight := ShellBreak.mount_roll(wheel, i, shell, throw, speed)
		wheel.set_meta("rim", flight.rim)
		flight.merge({"node": wheel, "turn": wheel.basis, "aabb": wheel.mesh.get_aabb(), "landed": false, "bounced": false})
		node._pieces.append(flight)
		node.rest = ROLL_REST
	_open_round_ball(node)
	return node


# A piece may fly between the lens and the ball. Its paint opens there, as it did on the machine.
static func _open_round_ball(wreckage: Node3D) -> void:
	for view: MeshInstance3D in wreckage.find_children("*", "MeshInstance3D", true, false):
		if not view is ShellBurst:
			dress_loose(view)


# The paint a loose part flies in. What is warmed before a fight must wear it too.
static func dress_loose(view: MeshInstance3D) -> void:
	EnemyModelKit.wear(view)
	LoosePaint.wear_view(view, LoosePaint.size_of(view, [view]))


# One part of an older body on its own, off a machine that may still be alive.
static func fling(part: Node3D, parent: Node, direction: Vector3, land := Callable()) -> Node3D:
	var own := _own_parts([part])
	if own.is_empty():
		return null
	var view := MeshInstance3D.new()
	view.mesh = own[0].mesh
	view.material_override = own[0].material_override
	for surface in own[0].get_surface_override_material_count():
		view.set_surface_override_material(surface, own[0].get_surface_override_material(surface))
	view.transform = own[0].global_transform
	return fling_parts([{"node": view, "weight": 1.0, "rolls": false}], parent, direction, land)


# Nothing goes straight ahead: the ball is coming that way.
const FLING_SIDE := [4.8, -5.6, 6.6, -3.9, 3.4, -7.0]
const STRUCK_HIGH := 1.2
const FLING_UP := [6.4, 5.0, 7.2, 8.6, 4.4, 6.0]


# Loose parts that still stand where they were, in the world: {node, weight,
# rolls}. Light ones fly far, heavy ones drop. Round ones run on.
static func fling_parts(rows: Array, parent: Node, direction: Vector3, land := Callable(), speed := 0.0, wreck := {}) -> Node3D:
	var held := []
	for row in rows:
		if row.node is MeshInstance3D and row.node.mesh != null:
			held.append(row)
		elif row.node is Node and row.node.get_parent() == null:
			row.node.free()
	if held.is_empty() or parent == null:
		for row in held:
			if row.node.get_parent() == null:
				row.node.free()
		return null
	_make_room(held.size())
	var node: Node3D = (load("res://src/presentation/enemy_motion.gd") as GDScript).new()
	node.name = "LooseParts"
	node._gravity = SHELL_GRAVITY
	node._finish = wreck.get("finish", {})
	node._power = float(wreck.get("weight", {}).get("fx_scale", 1.0))
	node.seconds = SECONDS_MAX
	if land.is_valid():
		node.ground = land
		node.rest = LAND_REST
	parent.add_child(node, true)
	var at: Vector3 = held[0].node.transform.origin
	node.global_transform = Transform3D(Basis.IDENTITY, at)
	_live.append(node)
	var way := Vector3(direction.x, 0.0, direction.z).normalized()
	if way.is_zero_approx():
		way = Vector3.FORWARD
	var side := Vector3.UP.cross(way)
	var lone := _pieces_now() == TOGETHER_PIECES[0]
	for i in held.size():
		var view: MeshInstance3D = held[i].node
		var light := 1.0 / sqrt(maxf(0.25, float(held[i].weight)))
		var world := view.transform
		var rolls: bool = held[i].rolls and land.is_valid()
		var piece := MeshInstance3D.new()
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(piece)
		# A part that keeps a bent shape brings the points of it: its mesh only knows the straight one.
		var given: Dictionary = held[i]
		var bent: PackedVector3Array = given.get("points", PackedVector3Array())
		var box := _hold(piece, view, world, rolls, bent)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Without a shadow a heavy wreck seems to hover. One each, and none once many break together.
		if i == 0 and Thunder.on and lone and GraphicsPreset.current != "low":
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var lane: float = FLING_SIDE[i % FLING_SIDE.size()]
		# A heavy piece takes none of the ball's speed: it drops behind instead of going down the road with it.
		var carried := speed * 0.45 if float(held[i].weight) <= 1.0 else 0.0
		var touch: PackedVector3Array = view.transform * (edges(view.mesh) if bent.is_empty() else bent)
		if not rolls:
			piece.set_meta("edges", touch)
		var flight := {"node": piece, "turn": piece.basis, "aabb": box, "edges": touch, "landed": false, "bounced": false, "dust": false,
			"velocity": (way * (4.0 + carried) + side * lane + Vector3.UP * float(FLING_UP[i % FLING_UP.size()])) * light * motion_scale,
			"spin": (way.cross(Vector3.UP) * -9.0 + Vector3.UP * lane * 0.4) * light * motion_scale}
		if given.has("sinks") and land.is_valid():
			flight.sinks = true
			node.set("rest", SINK_REST)
		if rolls:
			var grown := world.basis.get_scale().x
			var rim := Vector2(maxf(box.size.y, box.size.z), box.size.x) * 0.5
			piece.set_meta("rim", rim)
			flight.merge({"roll": rim.x * grown, "rim": rim, "size": grown, "rolled": 0.0, "tip": 0.0, "curl": 0.22 if lane <= 0.0 else -0.22})
			node.rest = ROLL_REST
		node._pieces.append(flight)
	if not wreck.is_empty() and motion_scale > 0.0 and active():
		var burst := ShellBurst.new()
		var first: Dictionary = node._pieces[0]
		first.node.add_child(burst)
		first.burst = burst
		first.dust = true
		# On a tall machine the biggest part stands far above the place the ball struck.
		if Thunder.on and land.is_valid():
			at.y = minf(at.y, float(land.call(at.x, at.z)) + STRUCK_HIGH)
		burst.fire(at, node._power, false, node._finish)
	_open_round_ball(node)
	return node


# How hard armour is thrown, as if a ball at this speed had carried it along.
const PLATE_RUSH := 18.0


# Sparks and chunks where the plate sat, and the plate flies off the machine, away from the ball. Takes the plate over.
# Null without a plate to show, or without a world to fly in.
static func fling_plate(plate: Node3D, at: Transform3D, machine: Node3D, stage: Node3D, ball: Vector3, land := Callable(), points := PackedVector3Array()) -> Node3D:
	if stage == null or not machine.is_inside_tree():
		if plate != null:
			plate.free()
		return null
	var _sparks := FxLibrary.burst(stage, "brass_spark", at.origin, 14)
	var _chunks := FxLibrary.burst(stage, "plate_chunks", at.origin, 10)
	if plate == null:
		return null
	plate.transform = at
	var out := machine.global_position - ball
	out.y = 0.0
	var dir := out.normalized() if out.length() > 0.1 else -machine.global_basis.z
	# It leaves with the blow and lies on the ground like every other part. One that was bent brings its points and sinks
	# away as it is.
	var loose := {"node": plate, "weight": 1.0, "rolls": false}
	if not points.is_empty():
		loose.merge({"sinks": true, "points": points})
	return fling_parts([loose], stage, dir, land, PLATE_RUSH)


static func live_parts() -> int:
	_live = _live.filter(func(held) -> bool: return is_instance_valid(held) and not held.is_queued_for_deletion())
	return _live.reduce(func(sum: int, held) -> int: return sum + held._pieces.size(), 0)


# The oldest wreck goes first. It has lain there longest.
static func _make_room(wanted: int) -> void:
	while live_parts() + wanted > LIVE_PARTS and not _live.is_empty():
		_live.pop_front().queue_free()


# One rigid mesh per named part. A mesh bent by a skeleton cannot leave it.
static func _own_parts(loose: Array) -> Array:
	var own := []
	for part in loose:
		if own.size() >= OWN_PARTS:
			break
		var best: MeshInstance3D = null
		var meshes: Array = part.find_children("*", "MeshInstance3D", true, false)
		if part is MeshInstance3D:
			meshes.append(part)
		for mi in meshes:
			if mi.mesh == null or mi.skin != null or not mi.is_visible_in_tree():
				continue
			if best == null or mi.mesh.get_aabb().get_volume() > best.mesh.get_aabb().get_volume():
				best = mi
		if best != null:
			own.append(best)
	return own


# A copy of one of the machine's own meshes takes the piece's place.
static func _wear_own(piece: MeshInstance3D, source: MeshInstance3D) -> AABB:
	var view := MeshInstance3D.new()
	view.name = "Own"
	view.mesh = source.mesh
	view.material_override = source.material_override
	for surface in source.get_surface_override_material_count():
		view.set_surface_override_material(surface, source.get_surface_override_material(surface))
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.mesh = null
	return _hold(piece, view, source.global_transform, false)


# The piece turns about the middle of what it holds, not about the machine it
# sat on. A round part is held with its axle, its thinnest side, along x.
static func _hold(piece: MeshInstance3D, view: MeshInstance3D, world: Transform3D, round_part: bool, bent := PackedVector3Array()) -> AABB:
	var box := view.mesh.get_aabb()
	if not bent.is_empty():
		box = AABB(bent[0], Vector3.ZERO)
		for point in bent:
			box = box.expand(point)
	var middle := box.get_center()
	var turn := Basis.IDENTITY
	if round_part:
		match box.size.min_axis_index():
			Vector3.AXIS_Y:
				turn = Basis(Vector3.BACK, -PI * 0.5)
			Vector3.AXIS_Z:
				turn = Basis(Vector3.UP, PI * 0.5)
	view.transform = Transform3D(turn, turn * -middle)
	piece.add_child(view)
	piece.global_transform = world * Transform3D(turn.inverse(), middle)
	return Transform3D(turn, Vector3.ZERO) * AABB(box.position - middle, box.size)


static func _spin_for(death_style: String, out: Vector3) -> Vector3:
	match death_style:
		"collapse":
			return out.cross(Vector3.UP) * 3.8 + Vector3(0.0, 1.2, 0.0)
		"spin_down":
			return Vector3(0.0, 9.5, 0.0) + out.cross(Vector3.UP) * 4.0
		"pop":
			return out.cross(Vector3.UP) * 8.5 + Vector3(0.0, 3.0, 0.0)
	return out.cross(Vector3.UP) * 6.0


static func _parts_of(enemy: Node3D) -> Array:
	var parts := []
	for found in enemy.find_children("*", "GeometryInstance3D", true, false):
		# A plain part under a finished body is hidden by its layers alone.
		if not (found as Node3D).is_visible_in_tree() or (found as VisualInstance3D).layers == 0:
			continue
		if found is MeshInstance3D and (found as MeshInstance3D).mesh != null:
			var mi := found as MeshInstance3D
			var surfaces := []
			if mi.material_override == null:
				for i in mi.mesh.get_surface_count():
					var ov := mi.get_surface_override_material(i) if i < mi.get_surface_override_material_count() else null
					surfaces.append(ov if ov != null else mi.get_active_material(i))
			parts.append({"mesh": mi.mesh, "override": mi.material_override, "surfaces": surfaces,
				"material": mi.material_override if mi.material_override != null else mi.get_active_material(0), "xform": mi.global_transform})
		elif found is MultiMeshInstance3D:
			var mmi := found as MultiMeshInstance3D
			var mm := mmi.multimesh
			if mm == null or mm.mesh == null or mm.transform_format != MultiMesh.TRANSFORM_3D or mm.use_colors:
				continue
			for i in mini(mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count, mm.instance_count):
				parts.append({"mesh": mm.mesh, "override": mmi.material_override, "surfaces": [],
					"material": mmi.material_override if mmi.material_override != null or mm.mesh.get_surface_count() == 0 else mm.mesh.surface_get_material(0),
					"xform": mmi.global_transform * mm.get_instance_transform(i)})
	return parts


static func _throw(death_style: String, out: Vector3, throw: Vector3) -> Vector3:
	match death_style:
		"collapse":
			return out * 1.2 + throw + Vector3.UP * 0.5
		"spin_down":
			return out * 1.5 + throw * 2.0 + Vector3.UP * 2.0
		"pop":
			return out * 6.0 + throw * 2.0 + Vector3.UP * 3.0
	return out * 3.0 + throw * 4.0 + Vector3.UP * 4.0


func floor_at(piece: MeshInstance3D) -> float:
	if not ground.is_valid():
		return -INF
	var at := global_transform * piece.position
	var low := 0.0
	if piece.has_meta("rim"):
		low = _rim_low(piece.basis, piece.get_meta("rim"))
	elif piece.has_meta("edges"):
		low = _low(piece.basis, piece.get_meta("edges"))
	return float(ground.call(at.x, at.z)) - global_position.y + low


# The points of a mesh that can touch the ground, kept with the mesh: its box has corners where there is no metal, and
# a wreck that rests on one of those hovers.
const EDGE_LOOK := 600
static func edges(mesh: Mesh) -> PackedVector3Array:
	if mesh.has_meta(&"edges"):
		return mesh.get_meta(&"edges")
	var points := PackedVector3Array()
	for surface in mesh.get_surface_count():
		points.append_array(mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	var found := {}
	var skip := maxi(1, ceili(float(points.size()) / EDGE_LOOK))
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for z: int in [-1, 0, 1]:
				var way := Vector3(x, y, z)
				var most := -INF
				var best := Vector3.ZERO
				for i in range(0, points.size(), skip):
					if way.dot(points[i]) > most:
						most = way.dot(points[i])
						best = points[i]
				found[best] = true
	var out := PackedVector3Array(found.keys())
	mesh.set_meta(&"edges", out)
	return out


# How far these points reach below the middle.
static func _low(pose: Basis, points: PackedVector3Array) -> float:
	var up := Vector3(pose.x.y, pose.y.y, pose.z.y)
	var low := 0.0
	for point in points:
		low = maxf(low, -up.dot(point))
	return low


# The side a bent part lies down on, seen from the part itself: of all on which its middle is low, the one nearest to
# `down`. A box round a bent part says nothing about where it lies firmly.
static func _bed(down: Vector3, points: PackedVector3Array) -> Vector3:
	var middle := Vector3.ZERO
	for point in points:
		middle += point / points.size()
	var ways := PackedVector3Array()
	var highs := PackedFloat32Array()
	var lowest := INF
	for i in BED_LOOKS:
		var up := 1.0 - 2.0 * (i + 0.5) / BED_LOOKS
		var way := Vector3(sqrt(1.0 - up * up), up, 0.0).rotated(Vector3.UP, i * PI * (3.0 - sqrt(5.0)))
		var high := _above(way, middle, points)
		var _way := ways.append(way)
		var _high := highs.append(high)
		lowest = minf(lowest, high)
	var best := down
	var near := INF
	for i in BED_LOOKS:
		var off := ways[i].angle_to(down)
		if highs[i] <= lowest * BED_LOW and off < near:
			near = off
			best = ways[i]
	# From there it settles until its middle is as low as it gets: then it lies on a whole side.
	var least := _above(best, middle, points)
	var step := 0.2
	while step > 0.004:
		var across := best.cross(Vector3.UP if absf(best.y) < 0.9 else Vector3.RIGHT).normalized()
		var from := best
		for i in 8:
			var way := (from + across.rotated(from, i * TAU / 8.0) * step).normalized()
			var high := _above(way, middle, points)
			if high < least:
				least = high
				best = way
		if best == from:
			step *= 0.5
	return best


# How high the middle is over the ground when a part lies with this side down.
static func _above(way: Vector3, middle: Vector3, points: PackedVector3Array) -> float:
	var far := 0.0
	for point in points:
		far = maxf(far, way.dot(point - middle))
	return far


# A part does not come to rest on an edge: it falls over onto a side of its box, slowly at first. True when it lies.
func _tip(piece: Dictionary, delta: float) -> bool:
	var pose: Basis = piece.turn
	var turn := pose.orthonormalized()
	var box: AABB = piece.aabb
	var size := box.size
	var most := -INF
	var side := Vector3.DOWN
	if "sinks" in piece:
		if not piece.has("bed"):
			piece.bed = _bed(turn.inverse() * Vector3.DOWN, piece.edges)
		var bed: Vector3 = piece.bed
		side = turn * bed
	var tall := size.max_axis_index() if size[size.max_axis_index()] > STANDS * size[size.min_axis_index()] else -1
	for i in 3:
		if i == tall or piece.has("bed"):
			continue
		var broad := size[(i + 1) % 3] * size[(i + 2) % 3]
		var way: Vector3 = turn[i] * (-1.0 if turn[i].y > 0.0 else 1.0)
		if -way.y * broad > most:
			most = -way.y * broad
			side = way
	var left := side.angle_to(Vector3.DOWN)
	if left < 0.01:
		return true
	piece.falls = float(piece.falls) + TIP_PULL * delta
	piece.turn = pose.rotated(side.cross(Vector3.DOWN).normalized(), minf(left, float(piece.falls) * delta))
	return false


# How far a round part reaches below its middle. rim is its radius and half its
# width in the mesh, with the axle along x.
static func _rim_low(pose: Basis, rim: Vector2) -> float:
	var axle := pose.x.normalized()
	return (rim.x * sqrt(maxf(0.0, 1.0 - axle.y * axle.y)) + rim.y * absf(axle.y)) * pose.x.length()


func life() -> float:
	return seconds + rest


func _go_dull() -> void:
	var now := clampf((t - DULL_S.x) / (DULL_S.y - DULL_S.x), 0.0, 1.0)
	if now == _dull:
		return
	_dull = now
	for view: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if not view is ShellBurst:
			view.set_instance_shader_parameter(&"inst_dim", now)


func _physics_process(delta: float) -> void:
	t += delta
	_go_dull()
	var left := clampf((1.0 - t / life()) / SHRINK, SPECK, 1.0) if rest == 0.0 \
		else clampf((life() - t) / (seconds * SHRINK), SPECK, 1.0)
	var spin_mult := 3.0 if style == "spin_down" else 1.0
	var has_ground := ground.is_valid()
	var world := global_transform
	for piece in _pieces:
		var mi: MeshInstance3D = piece.node
		# One that never came to lie has no ground to go into, so it goes like the others.
		var sinks: bool = "sinks" in piece and piece.landed
		var size := 1.0 if sinks else left
		if piece.landed:
			if sinks:
				_sink(piece)
			elif size < 1.0:
				# It shrinks down to the ground it lies on, not round its middle in the air.
				if not piece.has("lies"):
					piece.lies = mi.position.y
					piece.low = _low(piece.turn, piece.edges)
				mi.basis = (piece.turn as Basis) * size
				mi.position.y = float(piece.lies) - float(piece.low) * (1.0 - size)
			continue
		if piece.has("roll") and piece.bounced:
			_roll_on(piece, world, delta, size)
			continue
		var spin: Vector3 = (piece.spin as Vector3) * spin_mult
		var turn: Basis = piece.turn
		if spin.length_squared() > 0.0:
			turn = turn.rotated(spin.normalized(), spin.length() * delta)
			piece.turn = turn
		if "falls" in piece:
			piece.flat = _tip(piece, delta)
			turn = piece.turn
		var v: Vector3 = piece.velocity
		v.y -= _gravity * delta
		var pose := Transform3D(turn * size, mi.position + v * delta)
		if has_ground:
			var at := world * pose.origin
			at.y = float(ground.call(at.x, at.z))
			var low := _rim_low(pose.basis, piece.rim) if piece.has("rim") else _low(pose.basis, piece.edges)
			var floor_y := at.y - world.origin.y + low
			if pose.origin.y < floor_y:
				pose.origin.y = floor_y
				# Nothing lies on a face it could not stand on: it goes off downhill and falls on.
				if Footing.too_steep(ground, at.x, at.z):
					var off := -Footing.uphill(ground, at.x, at.z).normalized() * SLIDE_OFF
					v = Vector3(off.x, minf(v.y, 0.0), off.y)
				# A corner can swing below the floor while the centre is rising.
				# Clear that corner without consuming the rebound a second time.
				elif v.y <= 0.0:
					v = _bounce(piece, at, v)
		mi.transform = pose
		piece.velocity = v
	if t >= life():
		queue_free()


# Slowly at first, until the ground closes over its highest point.
func _sink(piece: Dictionary) -> void:
	var gone := clampf(1.0 - (life() - t) / SINK_S, 0.0, 1.0)
	if gone <= 0.0:
		return
	var mi: MeshInstance3D = piece.node
	if not piece.has("lies"):
		piece.lies = mi.position.y
		var turn: Basis = piece.turn
		piece.low = _low(turn, piece.edges) + _low(turn * -1.0, piece.edges)
	mi.position.y = float(piece.lies) - float(piece.low) * gone * gone


# On its rim it runs like a wheel: downhill faster, uphill slower, and once it
# is slow it tips over.
func _roll_on(piece: Dictionary, world: Transform3D, delta: float, size: float) -> void:
	var mi: MeshInstance3D = piece.node
	var v: Vector3 = piece.velocity
	var flat := Vector3(v.x, 0.0, v.z)
	var speed := flat.length()
	var way := flat / speed if speed > 0.01 else mi.basis.z.slide(Vector3.UP).normalized() * -1.0
	var at := world * mi.position
	var here := float(ground.call(at.x, at.z))
	var slope := (float(ground.call(at.x + way.x, at.z + way.z)) - here)
	speed = maxf(0.0, speed * exp(-ROLL_DRAG * delta) - GRAVITY * 0.4 * clampf(slope, -0.6, 0.6) * delta)
	way = way.rotated(Vector3.UP, float(piece.curl) * delta)
	if speed < ROLL_FALLS:
		piece.tip = minf(PI * 0.5, float(piece.tip) + (0.4 + float(piece.tip) * 5.0) * delta)
		speed = maxf(0.0, speed - 1.5 * delta)
	piece.rolled = float(piece.rolled) + speed * delta / float(piece.roll)
	v = Vector3(way.x * speed, v.y - _gravity * delta, way.z * speed)
	var next := mi.position + v * delta
	var stand := Basis(way.cross(Vector3.UP), Vector3.UP, -way)
	var pose := Basis(way, float(piece.tip) * signf(piece.curl)) * stand * Basis(Vector3.RIGHT, -float(piece.rolled)) * Basis.from_scale(Vector3.ONE * size * float(piece.size))
	var spot := world * next
	var under := float(ground.call(spot.x, spot.z)) - world.origin.y + _rim_low(pose, piece.rim)
	if next.y < under:
		next.y = under
		v.y = -v.y * BOUNCE if v.y < -2.5 else 0.0
	# It runs off a face it could not stand on.
	if Footing.too_steep(ground, spot.x, spot.z):
		var off := -Footing.uphill(ground, spot.x, spot.z).normalized() * maxf(speed, SLIDE_OFF)
		v.x = off.x
		v.z = off.y
	piece.velocity = v
	mi.transform = Transform3D(pose, next)


func _bounce(piece: Dictionary, at: Vector3, v: Vector3) -> Vector3:
	if piece.has("roll"):
		piece.bounced = true
		return Vector3(v.x * 0.9, -v.y * BOUNCE, v.z * 0.9)
	var heavy: bool = piece.dust and not piece.bounced and v.y < -HEAVY_CONTACT
	if heavy and piece.has("burst"):
		piece.burst.land(at, _power, _finish, v, ground)
	piece.bounced = true
	# Leave enough clearance for a spinning corner on the first rebound.
	# The minimum is below the speed that qualifies a heavy contact.
	v.y = maxf(HEAVY_HOP, -v.y * HEAVY_BOUNCE) if heavy else (-v.y * BOUNCE if v.y < -SETTLE_SPEED else 0.0)
	v.x *= SKID
	v.z *= SKID
	var next_spin: Vector3 = piece.spin * SKID
	piece.spin = next_spin if next_spin.length() > SPIN_STILL and v.y > 0.0 else Vector3.ZERO
	if v.y == 0.0 and not piece.has("falls"):
		piece.falls = FALLS_FROM
	if v.y == 0.0 and piece.get("flat", false) and v.x * v.x + v.z * v.z < 0.02:
		piece.landed = true
		return Vector3.ZERO
	return v


static func warm_views(holder: Node3D) -> void:
	var tag := MeshInstance3D.new()
	tag.mesh = _build_tag_mesh()
	tag.material_override = _build_tag_material()
	tag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(tag)
	var shard := MeshInstance3D.new()
	shard.mesh = _build_shard_mesh()
	shard.material_override = _build_shard_material()
	shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(shard)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.1, 0.1)
	var emissive := Palette.solid(Palette.SLATE, 0.0)
	emissive.emission_enabled = true
	emissive.emission = Palette.RUST
	for base_mat: Material in [Palette.solid(Palette.RUST, 0.0), Palette.solid(Palette.BRASS, 0.0), emissive]:
		var s := MeshInstance3D.new()
		s.mesh = quad
		s.material_override = _styled_scatter_material(base_mat)
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(s)
