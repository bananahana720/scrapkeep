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

const MARK := &"ram_ready"
# The torn plate, in shares of the body's radius.
const SHELL_R := 0.98
const SHELL_ARC := deg_to_rad(62.0)
const SHELL_HIGH := 0.9
const SHELL_THICK := 0.1
const SHELL_STEPS := 6
const CORNER := 0.42
const TORN_EDGE := [0.0, 0.16, 0.05, 0.3, 0.12, 0.42, 0.26]
const OPEN := deg_to_rad(118.0)
const POP_S := 0.16
# It hangs by one upper corner and moves late, after each jolt of the body, never by itself: a damped pendulum.
const HANG_HZ := 1.9
const HANG_DAMP := 0.16
const HANG_PULL := 0.055
const HANG_MOST := deg_to_rad(48.0)
const TORN := deg_to_rad(24.0)
# Black smoke is what a burning machine shows from afar: a narrow foot at the seam that widens and leans, about three
# machines tall. A real one stands five tall, but that would hide the park. It stays where it was left, so a machine on
# the move trails it. Speeds and size in shares of the radius.
const PUFFS := 24
const PUFF_S := 1.5
const PUFF_RISE := 4.1
const PUFF_SIZE := 1.7
# A machine is drawn this much wider than the round body it collides with.
const DRAWN := 1.5
const SEAM := Vector3(0.3, 0.55, 0.0)
# Only the machines nearest to the ball burn. The rest keep their torn plate: ten columns would hide the park.
const BURNING := 4
const PUFF_LEAN := Vector3(0.9, 0.0, 0.5)
# It burns where it leaves the body: orange tells the player to hit.
const FLAME := Color(1.7, 0.82, 0.16, 1.0)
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
var _iron: StandardMaterial3D
var _shell: ArrayMesh
var _puff: Mesh


func setup(ctx: Variant, audio: Node, juice: Node) -> void:
	_ctx = ctx
	_audio = audio
	_juice = juice
	_iron = PropMeshes.weathered_material(Palette.RUST, 0.7, 0.45, 0.0, "ram_ready_lid").duplicate()
	_iron.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shell = _bent(SHELL_R, SHELL_R + SHELL_THICK, 0.0, SHELL_HIGH, SHELL_ARC)
	_puff = _puff_card()
	SignalLifetime.listen(self, ctx.events.enemy_struck, _on_struck)
	SignalLifetime.listen(self, ctx.events.stage_entered, _on_stage)


func _on_stage(_stage: int, _retry: bool) -> void:
	clear()


static func ready_for_ram(enemy: Node) -> bool:
	return enemy != null and enemy.has_meta(MARK)


func clear() -> void:
	for id: int in _lids.keys():
		_shut(id)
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
			_open(enemy)
	for id: int in _lids.keys():
		_swing(id, delta)
	_burn()


func _opens(enemy: Node3D) -> bool:
	if not enemy.has_method("fight") or enemy.call("fight") != "" or enemy.call("is_dead") or not enemy.is_inside_tree():
		return false
	var ram := float(_ctx.spawner.resolve(enemy, "ram", _ctx.player.tuning.tier_cruise())["dealt"])
	return float(enemy.get("hp")) <= ram and float(enemy.get("max_hp")) > ram


func _open(enemy: Node3D) -> void:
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
	plate.material_override = _iron
	plate.position = Vector3(-SHELL_R * 0.8, 0.0, -CORNER)
	arm.add_child(plate)
	enemy.add_child(hinge)
	hinge.add_child(_smoke(size))
	_lids[enemy.get_instance_id()] = {"enemy": enemy, "hinge": hinge, "at": _clock, "hp": float(enemy.get("hp")), "was": enemy.global_position,
		"speed": Vector3.ZERO, "swing": Vector2.ZERO, "rate": Vector2(0.0, 3.0)}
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
	(hinge.get_child(0) as Node3D).rotation = Vector3((TORN + swing.y) * share, 0.0, -(OPEN + swing.x) * share)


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
	smoke.position = SEAM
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


func _shut(id: int) -> void:
	var lid: Dictionary = _lids[id]
	_lids.erase(id)
	if is_instance_valid(lid["hinge"]):
		lid["hinge"].queue_free()
	if is_instance_valid(lid["enemy"]):
		lid["enemy"].remove_meta(MARK)


# A bent plate from its bottom at `low` up to `high`, bowed around the body on the +X side.
static func _bent(inner: float, outer: float, low: float, high: float, arc: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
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
		_quad(tool, a[3], a[2], b[2], b[3])
		_quad(tool, a[1], a[0], b[0], b[1])
		if i == 0:
			_quad(tool, b[0], a[0], a[3], b[3])
		if i == SHELL_STEPS - 1:
			_quad(tool, a[1], b[1], b[2], a[2])
	tool.generate_normals()
	return tool.commit()


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for corner: Vector3 in [a, b, c, a, c, d]:
		tool.add_vertex(corner)
