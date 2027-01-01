extends Node

# The guns open a machine and the ball finishes it. When something other than the ball brings a machine down to what one
# ram at cruising speed would wreck, it breaks down, once: a crack of metal, a torn plate that hangs from its side and
# dark smoke. A machine that one ram would wreck at full health never shows it: there the guns opened nothing.
# It only reads health. It changes no damage, and Thunder.SET_UP holds its strengths.
# Two raised plates with a bright inside were tried first. A fresh viewer took them for shields.

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")

const Thunder := preload("res://src/core/thunder.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const DamageFamilies := preload("res://src/combat/damage_families.gd")

const MARK := &"ram_ready"
const SHAPE := &"ram_ready_shape"
# The torn plate, in shares of the body's radius.
const SHELL_R := 0.98
const SHELL_ARC := deg_to_rad(62.0)
const SHELL_HIGH := 0.9
const SHELL_THICK := 0.1
const SHELL_STEPS := 6
const CORNER := 0.42
const TORN_EDGE := [0.0, 0.05, 0.12, 0.34, 0.29, 0.2, 0.5]
const OPEN := deg_to_rad(152.0)
const POP_S := 0.16
# It hangs by one upper corner and moves late, after each jolt of the body, never by itself: a damped pendulum.
const HANG_HZ := 1.9
const HANG_DAMP := 0.16
const HANG_PULL := 0.055
const HANG_MOST := deg_to_rad(48.0)
const TORN := deg_to_rad(24.0)
# Where it hangs is looked up on the machine's own metal: lines from its right side inwards, at these heights and places
# along it, in shares of its box. The first is the best place.
const HOLD_HIGH := [0.7, 0.58, 0.82, 0.46, 0.34]
const HOLD_ALONG := [0.62, 0.5, 0.74, 0.38]
# Only on its body: a tall mast or a long arm reaches far beyond this many radii.
const HOLD_BODY := Vector3(1000.0, 1.25, 1.1)
# A place this much further in than the outermost one, in shares of the radius, lies behind other metal.
const HOLD_DEEP := 0.45
# No metal found, or its part is gone: look again after this long.
const HOLD_AGAIN_S := 0.4
# Black smoke is what a burning machine shows from afar: a narrow foot at the seam that widens and leans, about three
# machines tall. A real one stands five tall, but that would hide the park. It stays where it was left, so a machine on
# the move trails it. Speeds and size in shares of the radius.
const PUFFS := 24
const PUFF_S := 1.5
const PUFF_RISE := 4.1
const PUFF_SIZE := 1.7
# A machine is drawn this much wider than the round body it collides with.
const DRAWN := 1.5
# It burns on the metal nearest to this place, looked up from above on these spots.
const SEAM := Vector3(0.3, 0.55, 0.0)
const ROOFS := [Vector2(0.3, 0.0), Vector2(0.0, 0.0), Vector2(0.15, 0.3), Vector2(0.15, -0.3), Vector2(-0.3, 0.0)]
# Only the machines nearest to the ball burn. The rest keep their torn plate: ten columns would hide the park.
const BURNING := 4
const PUFF_LEAN := Vector3(0.9, 0.0, 0.5)
# It burns where it leaves the body, pale: red is danger and amber is the goal.
const FLAME := Color(1.75, 1.3, 0.75, 1.0)
# Bare metal, dark on its face and pale where it tore.
const FACE := Palette.STEEL_PLATE
const TEAR := Palette.LEDGER_CREAM
const SOOT := Color(0.07, 0.06, 0.07, 0.95)
const ASH := Color(0.30, 0.28, 0.28, 0.0)

# How often it opened a machine, and how many of those the ball then struck.
var opened := 0
var finished := 0
var _ctx: Variant
var _audio: Node
var _juice: Node
# The machines struck since the last step. Their health settles after the blow is told.
var _struck := {}
var _lids := {}
var _clock := 0.0
var _heard_at := -INF
var _shell: ArrayMesh
var _puff: Mesh


func setup(ctx: Variant, audio: Node, juice: Node) -> void:
	_ctx = ctx
	_audio = audio
	_juice = juice
	make_look()
	SignalLifetime.listen(self, ctx.events.enemy_struck, _on_struck)
	SignalLifetime.listen(self, ctx.events.stage_entered, _on_stage)


func make_look() -> void:
	_shell = _bent(SHELL_R, SHELL_R + SHELL_THICK, 0.0, SHELL_HIGH, SHELL_ARC)
	_puff = _puff_card()


func _on_stage(_stage: int, _retry: bool) -> void:
	clear()


static func ready_for_ram(enemy: Node) -> bool:
	return enemy != null and enemy.has_meta(MARK)


func clear() -> void:
	for id: int in _lids.keys():
		_shut(id, false)
	_struck.clear()


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if not Thunder.on or not is_instance_valid(enemy):
		return
	if Thunder.is_ball(kind) or kind == Thunder.SWUNG or kind == Thunder.THROWN:
		if _lids.has(enemy.get_instance_id()):
			finished += 1
		return
	_struck[enemy.get_instance_id()] = enemy


func _physics_process(delta: float) -> void:
	_clock += delta
	for id: int in _struck.keys():
		# While the ball sprints or hauls, a ram is worth more than it will be: ask again after.
		if _ctx.player.kit.sprinting or _ctx.player.kit.winching:
			break
		var enemy: Variant = _struck[id]
		_struck.erase(id)
		if is_instance_valid(enemy) and not _lids.has(id) and _opens(enemy):
			open(enemy)
	for id: int in _lids.keys():
		_swing(id, delta)
	_burn()


func _opens(enemy: Node3D) -> bool:
	if not enemy.has_method("fight") or enemy.call("fight") != "" or enemy.call("is_dead") or not enemy.is_inside_tree():
		return false
	# Without a full fight nobody can tell what a ram does, so the sign promises nothing.
	if not _ctx.spawner.has_method("resolve"):
		return false
	var hit: Dictionary = _ctx.spawner.resolve(enemy, "ram", _ctx.player.tuning.tier_cruise())
	# A plate that swallows the ram whole, or armour that dulls it: the sign may only promise what the ram then does.
	if enemy.has_method("absorbs_hit") and enemy.call("absorbs_hit", hit):
		return false
	var ram := float(hit["dealt"])
	if bool(hit.get("full", false)):
		ram *= DamageFamilies.mult(DamageFamilies.armour_of(enemy), "ram", "")
	return float(enemy.get("hp")) <= ram and float(enemy.get("max_hp")) > ram


func open(enemy: Node3D) -> void:
	opened += 1
	enemy.set_meta(MARK, true)
	var size := float(enemy.get("radius")) * DRAWN
	var hinge := Node3D.new()
	hinge.name = "LooseLid"
	# The radius is in metres of the world; the body has a scale of its own.
	hinge.scale = Vector3.ONE * size / maxf(0.01, enemy.global_basis.get_scale().x)
	var arm := Node3D.new()
	arm.position = Vector3(SHELL_R * 0.8, 0.1, CORNER)
	hinge.add_child(arm)
	var plate := MeshInstance3D.new()
	plate.mesh = _shell
	plate.position = Vector3(-SHELL_R * 0.8, 0.0, -CORNER)
	arm.add_child(plate)
	enemy.add_child(hinge)
	hinge.add_child(_smoke(size))
	_lids[enemy.get_instance_id()] = {"enemy": enemy, "hinge": hinge, "at": _clock, "hp": float(enemy.get("hp")), "was": enemy.global_position,
		"speed": Vector3.ZERO, "swing": Vector2.ZERO, "rate": Vector2(0.0, 3.0), "part": null, "spot": Vector3.ZERO, "look": 0.0}
	_hold(_lids[enemy.get_instance_id()])
	if _clock - _heard_at < float(Thunder.SET_UP["gap_s"]):
		return
	_heard_at = _clock
	if _audio != null:
		_audio.play_at("enemy_struck", enemy.global_position, float(Thunder.SET_UP["db"]), float(Thunder.SET_UP["pitch"]), "SFX", String(Thunder.SET_UP["sound"]))
	if _juice != null:
		_juice.rumble("ram_ready")


func _burn() -> void:
	var ball: Vector3 = _ctx.player.shown_position()
	var near := _lids.values()
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ball.distance_squared_to(a["was"]) < ball.distance_squared_to(b["was"]))
	for i in near.size():
		var smoke: CPUParticles3D = near[i]["hinge"].get_node(^"Smoke")
		smoke.emitting = i < BURNING


func _swing(id: int, delta: float) -> void:
	var lid: Dictionary = _lids[id]
	var enemy: Variant = lid["enemy"]
	if not is_instance_valid(enemy) or enemy.is_dead() or not Thunder.on or enemy.hp > float(lid["hp"]) + 0.01:
		_shut(id)
		return
	lid["hp"] = float(enemy.hp)
	var age := _clock - float(lid["at"])
	var share := clampf(age / POP_S, 0.0, 1.0)
	var hinge: Node3D = lid["hinge"]
	var was: Vector3 = lid["was"]
	var speed_was: Vector3 = lid["speed"]
	var speed: Vector3 = (enemy.global_position - was) / delta
	var jolt := (speed - speed_was).limit_length(12.0) * hinge.global_basis.orthonormalized()
	lid["was"] = enemy.global_position
	lid["speed"] = speed
	var swing: Vector2 = lid["swing"]
	var rate: Vector2 = lid["rate"] - Vector2(jolt.x, jolt.z) * HANG_PULL * TAU * HANG_HZ
	rate -= (swing * (TAU * HANG_HZ) + rate * 2.0 * HANG_DAMP) * TAU * HANG_HZ * delta
	swing = (swing + rate * delta).limit_length(HANG_MOST)
	lid["swing"] = swing
	lid["rate"] = rate
	_hold(lid)
	(hinge.get_child(0) as Node3D).rotation = Vector3((TORN + swing.y) * share, 0.0, -(OPEN + swing.x) * share)


# The plate stays on the metal it tore from, also when that part moves. Without metal to hold it, it is not drawn.
func _hold(lid: Dictionary) -> void:
	var hinge: Node3D = lid["hinge"]
	var arm: Node3D = hinge.get_child(0)
	var held: Variant = lid["part"]
	if not is_instance_valid(held) or not held.is_visible_in_tree():
		if _clock < float(lid["look"]):
			return
		lid["look"] = _clock + HOLD_AGAIN_S
		var enemy: Node3D = lid["enemy"]
		var smoke: Node3D = hinge.get_node(^"Smoke")
		smoke.position = seam_of(enemy) / hinge.scale.x
		var found := metal_of(enemy)
		arm.visible = not found.is_empty()
		if found.is_empty():
			return
		held = found["part"]
		lid["part"] = held
		lid["spot"] = found["spot"]
	var part: Node3D = held
	var spot: Vector3 = lid["spot"]
	arm.global_position = part.global_transform * spot


# What is drawn of its body: every view and the way from its body into it.
static func metal_views(enemy: Node3D) -> Array:
	var into := enemy.global_transform.affine_inverse()
	var own := enemy.get_node_or_null(^"LooseLid")
	var out := []
	for one: Node in enemy.call("drawn_parts") if enemy.has_method("drawn_parts") else enemy.find_children("*", "MeshInstance3D", true, false):
		var view := one as MeshInstance3D
		if view != null and view.mesh != null and view.is_visible_in_tree() and not view.top_level and (own == null or not own.is_ancestor_of(view)):
			out.append([view, into * view.global_transform])
	return out


# Building the shape of a mesh takes milliseconds, so it is done once, before the fight (BakeWarm.death_warm).
static func _shape_of(mesh: Mesh) -> TriangleMesh:
	if not mesh.has_meta(SHAPE):
		mesh.set_meta(SHAPE, mesh.generate_triangle_mesh())
	return mesh.get_meta(SHAPE)


static func warm(enemy: Node3D) -> void:
	if enemy.has_method("fight") and enemy.call("fight") == "":
		metal_of(enemy)


# Where a line through the body first meets metal: its part, the place on it, and the same place on the body.
static func _meets(views: Array, from: Vector3, to: Vector3) -> Dictionary:
	var hit := {}
	var least := INF
	for row: Array in views:
		var view: MeshInstance3D = row[0]
		var place: Transform3D = row[1]
		var back := place.affine_inverse()
		# A mesh of lines has no metal to meet.
		var shape := _shape_of(view.mesh)
		if shape == null:
			continue
		var met := shape.intersect_segment(back * from, back * to)
		if met.is_empty():
			continue
		var spot: Vector3 = met["position"]
		var at := place * spot
		if at.distance_squared_to(from) < least:
			least = at.distance_squared_to(from)
			hit = {"part": view, "spot": spot, "at": at}
	return hit


static func _body_radius(enemy: Node3D) -> float:
	return float(enemy.get("radius")) / maxf(0.01, enemy.global_basis.get_scale().x)


static func _body_box(enemy: Node3D, views: Array) -> AABB:
	var box := AABB()
	for i in views.size():
		var view: MeshInstance3D = views[i][0]
		var place: Transform3D = views[i][1]
		var room := place * view.get_aabb()
		box = room if i == 0 else box.merge(room)
	var most := HOLD_BODY * _body_radius(enemy)
	return box.intersection(AABB(-most, most * 2.0))


# The part and the place on it where the plate hangs, on the machine's right side.
static func metal_of(enemy: Node3D) -> Dictionary:
	var views := metal_views(enemy)
	var box := _body_box(enemy, views)
	var best := {}
	var most := -INF
	for high: float in HOLD_HIGH:
		for along: float in HOLD_ALONG:
			var from := box.position + box.size * Vector3(1.01, high, along)
			var hit := _meets(views, from, from - Vector3.RIGHT * box.size.x)
			if hit.is_empty():
				continue
			var at: Vector3 = hit["at"]
			if at.x > most + _body_radius(enemy) * HOLD_DEEP:
				most = at.x
				best = hit
	return best


# Where it burns, on its body.
static func seam_of(enemy: Node3D) -> Vector3:
	var views := metal_views(enemy)
	var box := _body_box(enemy, views)
	var size := _body_radius(enemy) * DRAWN
	var best := SEAM * size
	# Dug in, only its mound shows.
	if not views.is_empty():
		best.y = minf(best.y, box.end.y)
	var least := INF
	for roof: Vector2 in ROOFS:
		var hit := _meets(views, Vector3(roof.x * size, box.end.y + 0.1, roof.y * size), Vector3(roof.x * size, box.position.y, roof.y * size))
		var at: Vector3 = hit.get("at", Vector3.INF)
		if not hit.is_empty() and at.distance_squared_to(SEAM * size) < least:
			least = at.distance_squared_to(SEAM * size)
			best = at
	return best


# One card that faces the lens: a lumpy cloud with a lighter upper left side.
static func _puff_card() -> QuadMesh:
	var image := Image.create_empty(64, 64, true, Image.FORMAT_RGBA8)
	var lumps: Array[Vector3] = [Vector3(0.0, 0.0, 0.7), Vector3(-0.36, 0.26, 0.46), Vector3(0.38, 0.12, 0.5), Vector3(-0.14, -0.4, 0.46), Vector3(0.32, -0.34, 0.43), Vector3(-0.52, -0.14, 0.36), Vector3(0.1, 0.5, 0.38)]
	for y in 64:
		for x in 64:
			var at := Vector2(x + 0.5, y + 0.5) / 32.0 - Vector2.ONE
			var cover := 0.0
			var light := 0.55
			for lump in lumps:
				var off := (at - Vector2(lump.x, lump.y)) / lump.z
				var inside := 1.0 - smoothstep(0.5, 1.0, off.length())
				if inside > 0.0:
					cover = maxf(cover, inside)
					light = maxf(light, 0.55 + 0.45 * smoothstep(-0.1, 0.75, off.dot(Vector2(-0.55, -0.83))))
			image.set_pixel(x, y, Color(light, light, light, cover))
	image.generate_mipmaps()
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.albedo_texture = ImageTexture.create_from_image(image)
	var card := QuadMesh.new()
	card.material = look
	return card


func _smoke(size: float) -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	# Puffs would not grow with their parent, but their speed would.
	smoke.scale = Vector3.ONE / size
	smoke.mesh = _puff
	smoke.amount = PUFFS
	smoke.lifetime = PUFF_S
	smoke.preprocess = PUFF_S * 0.4
	smoke.local_coords = false
	smoke.direction = Vector3.UP
	smoke.spread = 7.0
	smoke.gravity = PUFF_LEAN * size
	smoke.initial_velocity_min = PUFF_RISE * 0.8 * size
	smoke.initial_velocity_max = PUFF_RISE * 1.2 * size
	smoke.angle_max = 360.0
	smoke.scale_amount_min = PUFF_SIZE * 0.85 * size
	smoke.scale_amount_max = PUFF_SIZE * 1.2 * size
	var swell := Curve.new()
	for point: Vector2 in [Vector2(0.0, 0.3), Vector2(0.4, 0.62), Vector2(1.0, 1.0)]:
		swell.add_point(point)
	smoke.scale_amount_curve = swell
	var age := Gradient.new()
	age.offsets = PackedFloat32Array([0.0, 0.1, 0.2, 0.62, 1.0])
	age.colors = PackedColorArray([FLAME, FLAME, SOOT, SOOT, ASH])
	smoke.color_ramp = age
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return smoke


func _shut(id: int, smoke_stays := true) -> void:
	var lid: Dictionary = _lids[id]
	_lids.erase(id)
	if is_instance_valid(lid["hinge"]):
		# No new puffs, but those in the air rise and thin out as before. Only an emitting cloud keeps moving when it
		# changes its parent, so it stops after that.
		if smoke_stays:
			var smoke: CPUParticles3D = lid["hinge"].get_node(^"Smoke")
			var burnt := smoke.emitting
			smoke.emitting = true
			smoke.reparent(self)
			smoke.emitting = false
			get_tree().create_timer(PUFF_S if burnt else 0.0, false).timeout.connect(smoke.queue_free)
		lid["hinge"].queue_free()
	if is_instance_valid(lid["enemy"]):
		lid["enemy"].remove_meta(MARK)


# A bent plate from its bottom at `low` up to `high`, bowed around the body on the +X side.
static func _bent(inner: float, outer: float, low: float, high: float, arc: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tear := SurfaceTool.new()
	tear.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SHELL_STEPS:
		var from := arc * (float(i) / SHELL_STEPS - 0.5)
		var to := arc * (float(i + 1) / SHELL_STEPS - 0.5)
		var ring := func(angle: float, r: float, y: float) -> Vector3: return Vector3(cos(angle) * r, y, sin(angle) * r)
		var a: Array = [ring.call(from, inner, low), ring.call(to, inner, low), ring.call(to, inner, high), ring.call(from, inner, high)]
		var b: Array = [ring.call(from, outer, low), ring.call(to, outer, low), ring.call(to, outer, high), ring.call(from, outer, high)]
		for face: Array in [a, b]:
			face[2].y -= TORN_EDGE[(i + 1) % TORN_EDGE.size()] * high
			face[3].y -= TORN_EDGE[i % TORN_EDGE.size()] * high
		_quad(tool, a[0], a[1], a[2], a[3])
		_quad(tool, b[1], b[0], b[3], b[2])
		_quad(tear, a[3], a[2], b[2], b[3])
		_quad(tool, a[1], a[0], b[0], b[1])
		if i == 0:
			_quad(tear, b[0], a[0], a[3], b[3])
		if i == SHELL_STEPS - 1:
			_quad(tear, a[1], b[1], b[2], a[2])
	tool.generate_normals()
	tear.generate_normals()
	var mesh := tear.commit(tool.commit())
	mesh.surface_set_material(0, _metal(FACE, "ram_ready_lid"))
	mesh.surface_set_material(1, _metal(TEAR, "ram_ready_tear"))
	return mesh


static func _metal(color: Color, tag: String) -> StandardMaterial3D:
	var metal: StandardMaterial3D = PropMeshes.weathered_material(color, 0.6, 0.35, 0.0, tag, false).duplicate()
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	return metal


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for corner: Vector3 in [a, b, c, a, c, d]:
		tool.add_vertex(corner)
