extends "res://src/world/device.gd"

const Heavy := preload("res://src/core/heavy.gd")
const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const TierMark := preload("res://src/build/tier_mark.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const StageMap := preload("res://src/world/stage_map.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")


const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const Altar := preload("res://src/world/ambush_altar.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const RamRule := preload("res://src/world/ram_rule.gd")
const SPRINT_SPEED := 8.0
const WALL_REACH := 3.0
const SLAM_REACH := 7.0
const HALF_W := 6.0
const HALF_D := 5.0
const HEIGHT := 6.0
const SINK := 1.5
const PICKS := 3
const PICK_RARITIES := ["common", "rare"]
const PEDESTALS := [Vector3(-4.0, 0.0, -3.0), Vector3(0.0, 0.0, -3.5), Vector3(4.0, 0.0, -3.0)]
const PEDESTAL_REACH := 1.7
const RELIC_CHANCE := 0.2
const LANE_OFFSET := 6.0
const LANE_EDGE := 4.0
const LANE_LEVEL_SPAN := 2.0
const LANE_LEVEL_RISE := 1.0
const RIM_STRIP := 0.2
const RIM_GLOW := {"sealed": 1.6, "fired": 2.4}

enum { SEALED, OPEN, PICKING, TAKEN }

const FLAG_MODEL := "res://assets/models/world_one/keeper_flag.glb"
const FLAG_SCALE := 3.0
const FLAG_SETTLE_S := 0.8
const FLAG_SPRUNG_FROM := 0.15
const FLAG_CLOTH := "FlagCloth"
const FLAG_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float sway = 1.0;
varying vec2 cloth_uv;
varying float fold;
void vertex() {
	// VERTEX.x runs along the fly (0..0.6) from the hoist; VERTEX.y runs across height (-0.2..0.2).
	cloth_uv = vec2(clamp(VERTEX.x / 0.6, 0.0, 1.0), clamp((VERTEX.y + 0.2) / 0.4, 0.0, 1.0));
	float fly = cloth_uv.x;
	float t = TIME * 2.2;
	float wave = sin(t - fly * 4.0);
	VERTEX.z += wave * fly * 0.07 * sway;
	VERTEX.y += (sin(t * 0.7 + fly * 2.0) * 0.02 - 0.03 * fly * fly) * sway;
	fold = wave * fly * sway;
}
void fragment() {
	// Keep the GLB sand vertex colour as base, lifted to sun-bleached worn sand/cream so it never reads muddy in shade.
	vec3 sand = mix(COLOR.rgb, vec3(0.76, 0.68, 0.51), 0.72);
	vec3 copper = vec3(0.50, 0.25, 0.11);
	vec3 ink = vec3(0.08, 0.07, 0.065);
	// Woven canvas grain so the cloth reads as fabric rather than a flat card.
	float warp = sin(cloth_uv.x * 210.0) * 0.5 + 0.5;
	float weft = sin(cloth_uv.y * 140.0) * 0.5 + 0.5;
	float weave = (warp * 0.5 + weft * 0.5 - 0.5) * 0.06;
	vec3 col = sand * (1.0 + weave + fold * 0.08);
	// Copper hoist sleeve tying the cloth to the pole, plus slightly darker stitched border hem.
	float hoist = 1.0 - smoothstep(0.065, 0.085, cloth_uv.x);
	float edge_d = min(min(cloth_uv.y, 1.0 - cloth_uv.y), 1.0 - cloth_uv.x);
	float hem = 1.0 - smoothstep(0.045, 0.065, edge_d);
	col = mix(col, sand * 0.82, hem * 0.72);
	col = mix(col, copper, hoist);
	// Bold charcoal crossed mark ("spent / taken") readable from 25 m, never mint.
	vec2 p = (cloth_uv - vec2(0.55, 0.5)) * vec2(1.5, 1.0);
	float box_mask = step(abs(p.x), 0.35) * step(abs(p.y), 0.35);
	float d1 = abs(p.x - p.y);
	float d2 = abs(p.x + p.y);
	float stroke = (1.0 - smoothstep(0.08, 0.105, min(d1, d2))) * box_mask;
	col = mix(col, ink, stroke * 0.94);
	ALBEDO = col;
	BACKLIGHT = col * 0.42;
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
}
"""

var _signal: SalvageSignal
var state := SEALED
var offers: Array = []
var taken := ""
var consumable_dropped := ""
var relic_guaranteed := false
var relic_chance := RELIC_CHANCE
var _wall: Node3D
var _back: Node3D
var _shell: MeshInstance3D
var _lid: Node3D
var _chest: Vector3
var _opening := -1.0
var _tray: MeshInstance3D
var _clamps: MeshInstance3D
var _rim_glow: StandardMaterial3D
var _balloon: StaticBody3D
var _pedestals: Array = []
var _inside: Array = []
var _front_state := {}
var _front_half_w := HALF_W
var _front_h := HEIGHT
var _front_z := HALF_D
var flag: Node3D
const MODEL := "res://assets/models/world_one/cracked_cache.glb"
const REQUIRED := ["CacheShell", "CacheRoof", "CacheWall", "CacheChest", "CacheLid", "CachePedestal"]
const FINISH := {"device_concrete": 0, "device_metal": 1}


func _init() -> void:
	family = "secret"


func build() -> void:
	var kit := parts()
	var chest := Vector3.ZERO
	if spec.has("hook"):
		var consumables := load("res://src/build/consumables.gd") as Script
		var socket := to_local(spec.hook)
		_balloon = consumables.spawn_balloon(socket, INF)
		add_child(_balloon)
		cylinder(0.065, socket.y, socket * 0.5, Palette.solid(Palette.BRASS))
		ctx.events.harpoon_bit.connect(_on_hook)
		display_tool(Vector3.UP * 3.5, 2.0)
	else:
		if not relic_guaranteed and not spec.has("risk"):
			var lane := global_position + global_basis.z * LANE_OFFSET
			if lane_clear(ctx.terrain.map().play_rect, lane, ctx.terrain.height):
				global_position = lane
				global_position.y = ctx.terrain.height(lane.x, lane.z)
		var front_info := SecretFronts.from_spec(spec)
		if not front_info.is_empty():
			_front_state = SecretFronts.build(self, front_info, Callable(self, "_front_wall_body"))
			SecretFronts.run_out(self, String(front_info.get("housing", "")), ctx.terrain.height)
			_wall = _front_state["wall"]
			var fsz: Vector3 = _front_state["size"]
			_front_half_w = fsz.x * 0.5
			_front_h = fsz.y
			_front_z = fsz.z * 0.5
			set_meta("front", String(front_info["front"]))
			set_meta("front_state", _front_state)
			chest = _front_state["reward_at"]
		else:
			if kit.is_empty():
				_build_greybox()
			else:
				_build_model(kit)
			display_tool(Vector3(0.0, HEIGHT + 1.0, HALF_D - 0.6), 2.5)
			_build_rim_glow()
			_clamps = hang_clamps(self)
			var seal_at := Vector3(0, HEIGHT * 0.5, HALF_D + 1.75)
			_signal = SalvageSignal.mount(self, seal_at, Interactables.row(family).shape, 1.36, ground_y(seal_at))
			chest.z = -HALF_D + 1.2
		ctx.events.slammed.connect(_on_slammed)
	chest.y = ground_y(chest)
	_chest = chest
	_build_chest(kit, chest)
	_tray = Altar.Hopper.hardware(self, "CacheTray", _tray_mesh)
	_tray.position = chest
	_build_pedestals(kit)
	ctx.events.world_fact.connect(_on_world_fact)
	if ctx.events.has_signal("interact_fired"):
		ctx.events.interact_fired.connect(_on_interact_fired)


func _on_hook(body: Node3D, _point: Vector3) -> void:
	if body == _balloon and state == SEALED:
		system.fire(self)


static func lane_clear(rect: Rect2, at: Vector3, height: Callable) -> bool:
	if not rect.grow(-LANE_EDGE).has_point(Vector2(at.x, at.z)):
		return false
	var east: float = height.call(at.x + LANE_LEVEL_SPAN, at.z)
	var west: float = height.call(at.x - LANE_LEVEL_SPAN, at.z)
	var north: float = height.call(at.x, at.z + LANE_LEVEL_SPAN)
	var south: float = height.call(at.x, at.z - LANE_LEVEL_SPAN)
	return maxf(absf(east - west), absf(north - south)) <= LANE_LEVEL_RISE


func _build_greybox() -> void:
	var concrete := PropMeshes.weathered_material(Palette.VERDIGRIS, 0.84, 0.14, 0.0, "cache_concrete")
	var groove := Palette.solid(Palette.CHARCOAL)
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.6, 0.45, 0.0, "cache_trim")
	var crack_glow := Palette.solid(Palette.LEDGER_CREAM, 0.95)
	var tall := HEIGHT + SINK
	var mid := tall * 0.5 - SINK
	_back = box(Vector3(HALF_W * 2.0 + 2.0, tall, 1.0), Vector3(0.0, mid, -HALF_D - 0.5), concrete, true)
	for s in [-1.0, 1.0]:
		box(Vector3(1.0, tall, HALF_D * 2.0 + 2.0), Vector3(s * (HALF_W + 0.5), mid, 0.0), concrete, true)
		box(Vector3(0.45, HEIGHT, 0.65), Vector3(s * (HALF_W + 0.85), HEIGHT * 0.5, HALF_D + 0.75), copper, false)
	box(Vector3(HALF_W * 2.0 + 2.0, 1.0, HALF_D * 2.0 + 2.0), Vector3(0.0, HEIGHT + 0.5, 0.0), concrete, true)
	box(Vector3(HALF_W * 2.0 + 2.2, 0.35, 0.3), Vector3(0.0, HEIGHT * 0.55, HALF_D + 1.05), groove)
	_wall = box(Vector3(HALF_W * 2.0, tall, 1.0), Vector3(0.0, mid, HALF_D + 0.5), PropMeshes.weathered_material(Palette.SANDSTONE, 0.88, 0.08, 0.0, "cache_wall"), true)
	for k in 3:
		var crack := box(Vector3(HALF_W * 1.3, 0.22, 1.12), Vector3(0.0, -1.2 + k * 1.6, 0.0), crack_glow, false, _wall)
		crack.rotation.z = 0.5 - k * 0.45


func _build_chest(kit: Array, chest: Vector3) -> void:
	if not kit.is_empty():
		var body := ModelKit.attach(kit, "CacheChest", self)
		body.position = chest
		_lid = ModelKit.attach(kit, "CacheLid", self)
		_lid.position = chest + Vector3.UP * 1.35
		var look: Dictionary = GuideMarks.WORLD_LOOKS.get(int(ctx.run.world), {}) if ctx != null and ctx.run != null else {}
		if look.has("cache_iron"):
			var iron := Palette.solid(look["cache_iron"])
			iron.albedo_texture = Palette.painted_texture()
			iron.uv1_triplanar = true
			iron.uv1_scale = Vector3.ONE / 1.4
			iron.roughness = 0.84
			iron.metallic = 0.22
			body.material_override = iron
			_lid.material_override = iron
		return
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.6, 0.45, 0.0, "cache_trim")
	box(Vector3(2.0, 1.2, 1.4), chest + Vector3.UP * 0.6, PropMeshes.weathered_material(Palette.VERDIGRIS, 0.72, 0.35, 0.0, "cache_chest"))
	box(Vector3(2.08, 0.2, 1.48), chest + Vector3.UP * 0.8, copper)
	_lid = box(Vector3(2.1, 0.3, 1.5), chest + Vector3.UP * 1.35, copper)


func _build_pedestals(kit: Array) -> void:
	for spot in PEDESTALS:
		var at: Vector3 = spot + Vector3.UP * ground_y(spot)
		var pedestal := Node3D.new()
		pedestal.position = at
		pedestal.visible = false
		add_child(pedestal)
		if kit.is_empty():
			cylinder(0.8, 0.6, Vector3.UP * 0.3, Palette.solid(Palette.CHARCOAL), pedestal)
		else:
			ModelKit.attach(kit, "CachePedestal", pedestal)
		var gem := Node3D.new()
		gem.name = "Gem"
		gem.position = Vector3.UP * 1.4
		pedestal.add_child(gem)
		var label := WorldPrompt.new()
		label.attach(pedestal, Vector3.UP * 2.6, Interactables.REACH * 2.0)
		pedestal.add_child(label)
		_pedestals.append({"node": pedestal, "gem": gem, "label": label, "at": at})


func stand_down() -> void:
	if _balloon != null and ctx.events.harpoon_bit.is_connected(_on_hook):
		ctx.events.harpoon_bit.disconnect(_on_hook)
	if ctx.events.slammed.is_connected(_on_slammed):
		ctx.events.slammed.disconnect(_on_slammed)


func reach_point() -> Vector3:
	return to_global(_chest + Vector3.UP)


func ready_now() -> bool:
	return state == OPEN


func visual_state() -> String:
	match state:
		SEALED:
			return "armed"
		OPEN:
			return "active"
		PICKING:
			return "active"
		_:
			return "spent"


func gauge() -> float:
	return clampf(_approach() / _bar(), 0.0, 1.0) if state == SEALED and _wall != null else -1.0


func terms() -> String:
	return "pick one part"


func broken() -> bool:
	return state != SEALED


# The ball's speed into the wall's outer face, in m/s.
func _approach() -> float:
	var v: Vector3 = ctx.player.state.velocity
	return -v.dot(global_basis.z)


func tick(delta: float) -> void:
	if _opening >= 0.0:
		_opening += delta
		_swing(_opening)
		if _opening >= Altar.SWING:
			_opening = -1.0
			_release()
	match state:
		SEALED:
			if _wall != null:
				_watch_wall()
		PICKING:
			_watch_pedestals()


func _front_wall_body(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


# Whether a ram opens it, now.
func waits_for_ram() -> bool:
	return state == SEALED and _wall != null


# The foot of its front, z straight out.
func ram_face() -> Transform3D:
	return global_transform * Transform3D(Basis(), Vector3(0.0, 0.0, _front_z if not _front_state.is_empty() else (HALF_D + 1.0)))


func _watch_wall() -> void:
	var local := to_local(ctx.player.ball_position())
	var toward := _approach()
	var wall_z := to_local(ram_face().origin).z
	var hw := _front_half_w if not _front_state.is_empty() else HALF_W
	var wh := _front_h if not _front_state.is_empty() else HEIGHT
	var ahead := local.z - wall_z
	if ahead < -1.0 or ahead > WALL_REACH + maxf(0.0, toward) / 30.0 or absf(local.x) > hw + 1.0 or local.y > wh + 2.0:
		return
	var sprinting: bool = ctx.player.kit.sprinting
	if (toward >= _bar() or (sprinting and toward >= SPRINT_SPEED)) and _meant(sprinting):
		crumble()
	elif ahead <= RamRule.CONTACT_M and local.y < wh:
		RamRule.refuse(ctx, self, ram_face().translated_local(Vector3.UP * maxf(local.y, RamRule.MARK_LOW_M)), toward)


func _bar() -> float:
	var cruise: float = ctx.tuning.f("cruise")
	return RamRule.risk_bar(cruise) if spec.has("risk") else RamRule.bar(cruise)


func _meant(sprinting: bool) -> bool:
	return not spec.has("risk") or RamRule.meant(ctx.player.state.velocity, ctx.player.held_heading(), global_basis.z.normalized(), sprinting)


func _on_slammed(at: Vector3, _strength: float, _flatness: float) -> void:
	if state != SEALED:
		return
	var local := to_local(at)
	var wall_z := _front_z if not _front_state.is_empty() else HALF_D
	var hw := _front_half_w if not _front_state.is_empty() else HALF_W
	if local.z > wall_z - 1.0 and local.z < wall_z + SLAM_REACH and absf(local.x) <= hw + 1.0:
		crumble()


func crumble() -> void:
	if state != SEALED or _wall == null:
		return
	state = OPEN
	if _signal != null:
		_signal.finish(false)
	var at: Vector3 = _wall.global_position
	_wall.position += Vector3.DOWN * 400.0
	_wall.visible = false
	if not _front_state.is_empty():
		SecretFronts.break_open(self, _front_state, self, Callable(), ctx.player.state.velocity, ctx.player.ball_position())
	if spec.has("risk"):
		if UiTokens.reduced_motion or not is_inside_tree():
			_lower_shutter(1.0)
		else:
			var gate := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			gate.tween_method(_lower_shutter, 0.0, 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _rim_glow != null:
		_rim_glow.emission_energy_multiplier = FlashGuard.emit(RIM_GLOW.fired)
	ctx.events.world_fact.emit("wall_crumbled", at)
	ctx.events.world_fact.emit("route_opened", at)


func _lower_shutter(open: float) -> void:
	_back.position.y = (HEIGHT - SINK) * 0.5 - 8.0 * open
	if _shell != null:
		_shell.set_blend_shape_value(_shell.find_blend_shape_by_name("Open"), open)


static func hang_clamps(parent: Node3D) -> MeshInstance3D:
	var clamps: MeshInstance3D = Altar.Hopper.hardware(parent, "CacheClamps", _clamp_mesh)
	clamps.set_instance_shader_parameter("post", 1.0)
	return clamps


static func _clamp_mesh() -> ArrayMesh:
	var st := Altar.Hopper.metal()
	for side in [-1.0, 1.0]:
		var x: float = side * 6.42
		Altar.Hopper.plate(st, Vector3(x, 4.15, 6.24), Vector3(0.88, 7.7, 0.56), Altar.Hardware.IRON)
		Altar.Hopper.plate(st, Vector3(x, 7.42, 5.68), Vector3(1.16, 0.9, 2.0), Altar.Hardware.ORANGE)
		Altar.Hopper.plate(st, Vector3(x, 4.1, 6.55), Vector3(0.24, 6.8, 0.14), Altar.Hardware.LAMP, 1.4)
	return st.commit()


static func _tray_mesh() -> ArrayMesh:
	var st := Altar.Hopper.metal()
	Altar.Hopper.plate(st, Vector3(0, 1.19, 0), Vector3(2.18, 0.14, 1.58), Altar.Hardware.LAMP, 1.3)
	return st.commit()


func _swing(elapsed: float) -> void:
	var t := clampf(elapsed / Altar.SWING, 0.0, 1.0)
	var arm := Vector3.BACK * 0.76
	_lid.rotation.x = -lerpf(0.06, 1.68, 1.0 - (1.0 - t) * (1.0 - t))
	_lid.position = _chest + Vector3.UP * 1.35 - arm + _lid.basis * arm


func _release() -> void:
	if spent or UiTokens.reduced_motion:
		return
	var mouth := _chest + Vector3.UP * 1.4
	Altar.spill(self, mouth, ctx)
	FxLibrary.burst(self, "brass_spark", to_global(mouth), 14, Palette.BRASS)
	FxLibrary.burst(self, "steam_puff", to_global(mouth), 6)


# The wall is down and the chest stands empty.
func stand_spent() -> void:
	super()
	state = TAKEN
	prompt.anchor.hide()
	if _signal != null:
		_signal.finish(false)
	if _wall != null:
		_wall.position += Vector3.DOWN * 400.0
		_wall.visible = false
	if not _front_state.is_empty():
		SecretFronts.stand_open(self, _front_state)
	if spec.has("risk"):
		_lower_shutter(1.0)
		spec.erase("risk")
		dismiss_tool()
	_swing(Altar.SWING)
	_dim()


func fire() -> bool:
	if spent or state == PICKING:
		return false
	state = PICKING
	prompt.anchor.hide()
	var animate := EnemyMotion.motion_scale > 0.0 and not UiTokens.reduced_motion and is_inside_tree()
	_opening = 0.0 if animate else -1.0
	_swing(0.0 if animate else Altar.SWING)
	var relic := ""
	if spec.has("risk"):
		offers = Parts.roll_high_impact(system.luck(id), ["rare"], ctx.run.class_id(), ctx.run.parts, PICKS, [], {}, ctx.run.stage)
		if relic_guaranteed:
			relic = _relic_offer()
	else:
		offers = Parts.roll(system.luck(id), PICK_RARITIES, ctx.run.class_id(), ctx.run.parts, PICKS)
		relic = _relic_offer()
	if relic != "":
		if offers.size() < PICKS:
			offers.append(relic)
		else:
			offers[offers.size() - 1] = relic
	offers = _same_offers(offers)
	var ball: Vector3 = ctx.player.ball_position()
	_inside.clear()
	for i in _pedestals.size():
		var p: Dictionary = _pedestals[i]
		var shown := i < offers.size()
		p["node"].visible = shown
		_inside.append(_on(p, ball))
		if not shown:
			continue
		if animate:
			var ped: Node3D = p["node"]
			var top_y := ped.position.y
			ped.position.y = top_y - 0.85
			var ptw := ped.create_tween()
			ptw.tween_interval(float(i) * 0.06)
			ptw.tween_property(ped, "position:y", top_y, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var d: Resource = Parts.offer_def(offers[i], ctx.run.parts)
		var rarity: String = d.rarity if d != null else "common"
		_set_gem(p["gem"], rarity)
		p["label"].set_parts(Parts.display_name(offers[i]), d.verb, Parts.icon_of(offers[i]))
	return true


# A chest opened before the run was closed holds the parts it showed then.
func _same_offers(drawn: Array) -> Array:
	var given = _given()
	if given == null or id == "":
		return drawn
	var key := "offers/" + id
	var before: Variant = given.left_of(key)
	if before is Array and before.size() <= PICKS and before.all(func(part): return part is String and Parts.def(part) != null):
		return before.duplicate()
	given.take(key, drawn.duplicate())
	return drawn


# A pedestal gem is its rarity's mark (TierMark): the rung's shape in the rung's colour.
static func _set_gem(holder: Node3D, rarity: String) -> void:
	for child in holder.get_children():
		holder.remove_child(child)
		child.queue_free()
	var mark := TierMark.mark(rarity, Palette.solid(gem_color(rarity), 2.0))
	# Device surfaces take colour from the mesh (device_props_asset_test); primitives read white.
	for m: MeshInstance3D in mark.find_children("*", "MeshInstance3D", true, false):
		m.material_override.vertex_color_use_as_albedo = true
	holder.add_child(mark)


# A pedestal gem wears its rarity's rung of the item ladder, the colour the reward card uses.
static func gem_color(rarity: String) -> Color:
	var id := ItemGen.resolve_rarity(rarity)
	return ItemGen.RARITY[id if id != "" else "common"]["color"]


# The relic part this cache holds, or "". Only a relic of this stage's world the pilot can use
# for an empty slot.
func _relic_offer() -> String:
	var tree = ctx.player.tree if ctx.player != null else null
	var pool := Relics.eligible(ctx.run.class_id(), Relics.held(ctx.run.parts), tree, ctx.stages.world_of(ctx.run.stage), true)
	if pool.is_empty():
		return ""
	var rng: RandomNumberGenerator = system.luck(id + ":relic")
	var roll := rng.randf()
	var pick := rng.randi()
	if not relic_guaranteed and roll >= relic_chance:
		return ""
	return Relics.part_of(pool[pick % pool.size()])


func _on(p: Dictionary, ball: Vector3) -> bool:
	var at: Vector3 = to_global(p["at"])
	return Vector2(ball.x - at.x, ball.z - at.z).length() <= PEDESTAL_REACH and absf(ball.y - at.y) < 3.0


# A pedestal takes the ball that rolls onto it, not one already standing there when
# the chest opened, so opening never picks for you.
func _watch_pedestals() -> void:
	var ball: Vector3 = ctx.player.ball_position()
	for i in offers.size():
		var now := _on(_pedestals[i], ball)
		if now and not _inside[i]:
			take(i)
			return
		_inside[i] = now


func take(index: int) -> void:
	if spent or index < 0 or index >= offers.size():
		return
	taken = offers[index]
	state = TAKEN
	spent = true
	_dim()
	for p in _pedestals:
		p["node"].visible = false
	ctx.run.add_part(taken, "cache")
	if spec.has("risk"):
		system.commit_risk(self)
	ctx.events.world_fact.emit("cache_spent", global_position)


func _dim() -> void:
	if _tray != null:
		_tray.set_instance_shader_parameter("lit", 0.0)
	if _clamps != null:
		_clamps.set_instance_shader_parameter("lit", 0.0)
	if _rim_glow != null:
		_rim_glow.albedo_color = Palette.CHARCOAL
		_rim_glow.emission_enabled = false
		_rim_glow.emission_energy_multiplier = 0.0


func _collision_box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	body.position = at
	add_child(body)
	return body


func _build_model(kit: Array) -> void:
	var tall := HEIGHT + SINK
	var mid := tall * 0.5 - SINK
	_back = _collision_box(Vector3(HALF_W * 2.0 + 2.0, tall, 1.0), Vector3(0.0, mid, -HALF_D - 0.5))
	var sides: Array[StaticBody3D] = [_back]
	for s in [-1.0, 1.0]:
		sides.append(_collision_box(Vector3(1.0, tall, HALF_D * 2.0 + 2.0), Vector3(s * (HALF_W + 0.5), mid, 0.0)))
	_collision_box(Vector3(HALF_W * 2.0 + 2.0, 1.0, HALF_D * 2.0 + 2.0), Vector3(0.0, HEIGHT + 0.5, 0.0))
	_wall = _collision_box(Vector3(HALF_W * 2.0, tall, 1.0), Vector3(0.0, mid, HALF_D + 0.5))
	var panel := ModelKit.attach(kit, "CacheWall", _wall)
	panel.position = Vector3.ZERO
	_shell = ModelKit.attach(kit, "CacheShell", self)
	var roof := ModelKit.attach(kit, "CacheRoof", self)
	Heavy.mark(_wall, "rock", tall, [panel], true)
	for side in sides:
		Heavy.mark(side, "rock", tall, [_shell, roof])


func _build_rim_glow() -> void:
	_rim_glow = StandardMaterial3D.new()
	_rim_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_rim_glow.albedo_color = Color.BLACK
	_rim_glow.vertex_color_use_as_albedo = true
	_rim_glow.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_rim_glow.emission_enabled = true
	_rim_glow.emission = Palette.SAND
	_rim_glow.emission_energy_multiplier = FlashGuard.emit(RIM_GLOW.sealed)
	var strip := MeshInstance3D.new()
	strip.name = "CacheRimGlow"
	var bar := CapsuleMesh.new()
	bar.radius = RIM_STRIP * 0.5
	bar.height = HALF_W * 2.0
	bar.radial_segments = 8
	bar.rings = 2
	strip.mesh = bar
	strip.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	strip.position = Vector3(0.0, HEIGHT - RIM_STRIP, HALF_D + 1.28)
	strip.material_override = _rim_glow
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)


static func parts() -> Array:
	return ModelKit.device_parts(MODEL, REQUIRED, ModelKit.DEVICE_SLOTS,
		func(mat: StandardMaterial3D, arrays: Array) -> Material:
			if not FINISH.has(mat.resource_name):
				return mat
			return StageMap.dressed_surface(Color.WHITE, FINISH[mat.resource_name],
				ModelKit.vertex_span(arrays[Mesh.ARRAY_VERTEX]), Palette.CHARCOAL, mat))


static func model_part(part_name: String, parent: Node3D) -> MeshInstance3D:
	return ModelKit.attach(parts(), part_name, parent)


# The cache's own chest with its lid shut, painted one colour, for whatever else carries one.
static func painted_chest(parent: Node3D, color: Color) -> MeshInstance3D:
	var paint := Palette.solid(color)
	paint.albedo_texture = Palette.painted_texture()
	paint.uv1_triplanar = true
	paint.uv1_scale = Vector3.ONE / 1.4
	var chest := model_part("CacheChest", parent)
	chest.material_override = paint
	var lid := model_part("CacheLid", chest)
	lid.position = Vector3.UP * 1.35
	lid.material_override = paint
	return chest


func _on_world_fact(kind: String, at: Vector3) -> void:
	if kind != "cache_spent" or at != global_position:
		return
	_drop_consumable()
	if flag != null:
		return
	var at_flag := Vector3(-HALF_W + 1.2, HEIGHT + 1.0, HALF_D - 0.6) if _wall != null else Vector3.UP * 1.3
	flag = raise_flag(self, to_global(at_flag), UiTokens.reduced_motion)


func _on_interact_fired(fam: String, device_id: String, _at: Vector3) -> void:
	if fam == family and device_id == id:
		_drop_consumable()


func _drop_consumable() -> void:
	if consumable_dropped != "" or system == null:
		return
	var given = _given()
	if given != null and id != "":
		if given.taken("drop/" + id):
			return
		given.take("drop/" + id)
	var consumables := load("res://src/build/consumables.gd") as Script
	consumable_dropped = consumables.roll_id(system.luck(id + ":consumable"))
	if consumable_dropped != "" and ctx != null and ctx.spawner != null and ctx.spawner.has_method("drop_consumable"):
		var lead: Vector3 = (ctx.player.planar_velocity() * 0.08).limit_length(1.6)
		var landing := Vector3.BACK * 0.5 + global_basis.inverse() * lead
		landing.y = ground_y(landing)
		var drop: Node3D = ctx.spawner.drop_consumable(consumable_dropped, to_global(landing))
		if drop != null and _opening >= 0.0:
			var start := to_global(_chest + Vector3.UP * 1.35)
			var end := drop.global_position
			drop.global_position = start
			var flight := drop.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			flight.tween_interval(Altar.SWING)
			flight.tween_method(func(t: float) -> void:
				drop.global_position = start.lerp(end, t) + Vector3.UP * (5.6 * t * (1.0 - t))
			, 0.0, 1.0, 0.34)


func _exit_tree() -> void:
	if ctx != null and ctx.events != null and ctx.events.has_signal("interact_fired") and ctx.events.interact_fired.is_connected(_on_interact_fired):
		ctx.events.interact_fired.disconnect(_on_interact_fired)


static func raise_flag(parent: Node3D, at: Vector3, still := false) -> Node3D:
	var packed: PackedScene = load(FLAG_MODEL) as PackedScene if ResourceLoader.exists(FLAG_MODEL) else null
	var raised: Node3D = packed.instantiate() as Node3D if packed != null else null
	if raised == null:
		return null
	raised.name = "KeeperFlag"
	var pole := StandardMaterial3D.new()
	pole.vertex_color_use_as_albedo = true
	pole.roughness = 0.7
	var cloth := ShaderMaterial.new()
	cloth.shader = Shader.new()
	cloth.shader.code = FLAG_SHADER
	cloth.set_shader_parameter("sway", 0.0 if still else 1.0)
	for view: MeshInstance3D in raised.find_children("*", "MeshInstance3D", true, false):
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.material_override = cloth if String(view.name) == FLAG_CLOTH else pole
	parent.add_child(raised)
	raised.global_position = at
	raised.scale = Vector3.ONE * FLAG_SCALE
	if not still:
		raised.scale = Vector3(FLAG_SCALE, FLAG_SCALE * FLAG_SPRUNG_FROM, FLAG_SCALE)
		raised.create_tween().tween_property(raised, "scale", Vector3.ONE * FLAG_SCALE, FLAG_SETTLE_S) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	return raised
