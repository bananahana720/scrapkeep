extends Node3D

const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Palette := preload("res://src/core/palette.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")


static func reset_for_tests() -> void:
	PropMeshes.reset_for_tests()


const RING := 5.0
const SINK := 1.5
const WIDTH := 8.0
const COG_PRICES := {
	"reroll_base": 30, "reroll_growth": 1.5, "cell_base": 40, "cell_growth": 1.6, "sell_share": 0.5,
	"weigh_lump": 50, "mass_per_cog": 2.0,
}
const RESTOCK := 2.5
const AVOID_BEACON := 55.0
const AVOID_SPAWN := 25.0
const SPACING := 40.0
const ALONG_LINE := 0.55

const PRICE_SHOW_M := 78.0
const PRICE_HIDE_M := 92.0
const DETAIL_SHOW_M := 22.0
const DETAIL_HIDE_M := 26.0
const PRICE_FONT_PX := 22
const DETAIL_FONT_PX := 16
const BURST_SECONDS := 0.45
const SHUTTER_SPEED := 5.0
const SHUTTER_DELAY := 0.32
const SIGN_LAYER := 2
const TOP_BAND_PAD := 6.0
const SIGN_SIDE_MARGIN := 12.0
const SIGN_BOTTOM_MARGIN := 12.0
# A badge keeps this far from a card, and once moved aside stays aside until it is this much
# further clear again, so it never flickers at an edge.
const CARD_GAP := 6.0
const CARD_RELEASE := 12.0

const KIND_LINE := "line"
const KIND_REPAIR := "repair"
const KIND_DEAR := "dear"

const COLOR_LINE := Palette.AMBER
const COLOR_REPAIR := Color("59e3b8")
const COLOR_DEAR := Palette.ARC
const COLOR_DIM := Color("2a3138")

# A counter bought at speed says what it gave on the HUD's message line.
signal receipt(text: String, color: Color)

const INGOT_TIERS := [1, 2, 3]
const INGOT_RARITY := {1: "common", 2: "rare", 3: "relic"}
const INGOT_NAMES := {1: "Common Scrap Ingot", 2: "Rare Scrap Ingot", 3: "Relic Scrap Ingot"}

var _rng: RandomNumberGenerator
var _class_id := ""
var _stage := 1
var _fabs: Array[Dictionary] = []
var _scrappers: Array[Dictionary] = []
var _presses: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []
var _sign_layer: CanvasLayer
var _sign_canvas: Control
var _last_ball := Vector3.INF
var _last_cogs := 0
var _last_hp := 1.0
var _last_max_hp := 1.0
var _shutter_mesh_cache: ArrayMesh
var _ring_burst_mesh_cache: ArrayMesh


static func price(part_id: String, stage: int, purchases := 0) -> int:
	return RingRows.part_price(stage, _tier(part_id), purchases)


static func off_shelf_price(tier: int, stage: int, purchases := 0) -> int:
	return RingRows.part_price(stage, tier, purchases)


static func hoop_price(part_id: String, stage: int, purchases := 0) -> int:
	return RingRows.part_price(stage, _tier(part_id), purchases)


static func _tier(part_id: String) -> int:
	if Relics.is_relic(part_id):
		return 3
	var d: Resource = Parts.def(part_id)
	return d.tier if d != null else 1


static func kind_color(kind: String) -> Color:
	match kind:
		KIND_REPAIR:
			return COLOR_REPAIR
		KIND_DEAR:
			return COLOR_DEAR
		_:
			return COLOR_LINE


func _ensure_sign_layer() -> void:
	if is_instance_valid(_sign_layer):
		return
	_sign_layer = CanvasLayer.new()
	_sign_layer.name = "RingSignLayer"
	_sign_layer.layer = SIGN_LAYER
	add_child(_sign_layer)
	_sign_canvas = _RingSigns.new(self)
	_sign_canvas.name = "RingSigns"
	_sign_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sign_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign_layer.add_child(_sign_canvas)


func _ready() -> void:
	_ensure_sign_layer()


func lay_out(terrain, stage: int, class_id: String, rng: RandomNumberGenerator, held: Array) -> void:
	clear()
	_rng = rng
	_class_id = class_id
	_stage = stage
	var map_obj = terrain.map_for(stage) if terrain != null and terrain.has_method("map_for") else null
	var spots: Array = map_obj.ring_spots if map_obj != null and "ring_spots" in map_obj else []
	if not spots.is_empty():
		for spot in spots:
			var foot: Vector3 = Vector3(spot.at.x, spot.y, spot.at.y) if spot.has("y") else terrain.drop_point(spot.at.x, spot.at.y, 0.0)
			_add(foot, spot.facing, held, "", spot.kind, stage)
		return
	var want := 1 + stage
	var beacon: Vector3 = terrain.beacon_point(stage)
	var spawn: Vector3 = terrain.spawn_point(stage)
	var placed: Array[Vector3] = []
	for line in terrain.scrap_lines(stage):
		if placed.size() >= want:
			break
		var from: Vector2 = line[0]
		var to: Vector2 = line[1]
		var spot := from.lerp(to, ALONG_LINE)
		var at: Vector3 = terrain.drop_point(spot.x, spot.y, 0.0)
		if _flat(at, beacon) < AVOID_BEACON or _flat(at, spawn) < AVOID_SPAWN:
			continue
		var crowded := false
		for other in placed:
			if _flat(at, other) < SPACING:
				crowded = true
		if crowded:
			continue
		var dir := to - from
		var facing := Vector3(dir.x, 0.0, dir.y).normalized()
		placed.append(at)
		_add(at, facing, held, "", KIND_LINE, stage)


func add_dear_ring(at: Vector3, facing: Vector3, relic_id: String, stage := -1) -> Dictionary:
	if relic_id == "":
		return {}
	var st := _stage if stage < 0 else stage
	if RingRows.dear_price(st) <= 0:
		return {}
	var norm := facing.normalized() if facing.length_squared() > 0.001 else Vector3.FORWARD
	return _add(at, norm, [], Relics.part_of(relic_id), KIND_DEAR, st)


func add_repair_ring(at: Vector3, facing: Vector3, stage := -1) -> Dictionary:
	var st := _stage if stage < 0 else stage
	var norm := facing.normalized() if facing.length_squared() > 0.001 else Vector3.FORWARD
	return _add(at, norm, [], "", KIND_REPAIR, st)


func has_kind(kind: String) -> bool:
	for fab in _fabs:
		if String(fab.get("kind", KIND_LINE)) == kind:
			return true
	return false


func price_of(fab: Dictionary, _held: Array = []) -> int:
	var st := int(fab.get("stage", _stage))
	var kind := String(fab.get("kind", KIND_LINE))
	match kind:
		KIND_REPAIR:
			return RingRows.repair_price(st, RingRows.REPAIR_SHARE)
		KIND_DEAR:
			return RingRows.dear_price(st)
		_:
			return RingRows.part_price(st, _tier(String(fab.get("part_id", ""))), int(fab.get("purchases", 0)))


func can_buy(fab: Dictionary, cogs: int, hp := 1.0, max_hp := 1.0) -> bool:
	if bool(fab.get("closed", false)) or float(fab.get("restock", 0.0)) > 0.0:
		return false
	var kind := String(fab.get("kind", KIND_LINE))
	if kind == KIND_REPAIR and hp >= max_hp - 0.01:
		return false
	return cogs >= price_of(fab)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func clear() -> void:
	for fab in _fabs:
		if is_instance_valid(fab.get("node")):
			(fab["node"] as Node).queue_free()
	_fabs.clear()
	for station in _scrappers:
		if is_instance_valid(station.get("node")):
			(station["node"] as Node).queue_free()
	_scrappers.clear()
	for station in _presses:
		if is_instance_valid(station.get("node")):
			(station["node"] as Node).queue_free()
	_presses.clear()
	for burst in _bursts:
		if is_instance_valid(burst.get("node")):
			(burst["node"] as Node).queue_free()
	_bursts.clear()
	if is_instance_valid(_sign_canvas):
		_sign_canvas.queue_redraw()


static func tier_of(part_id: String) -> int:
	return clampi(_tier(part_id), INGOT_TIERS[0], INGOT_TIERS[-1])


static func can_scrap(part_id: String, run) -> bool:
	if run == null or part_id == "" or not (part_id in run.parts):
		return false
	var d: Resource = Parts.def(part_id)
	return d != null and d.patterns.is_empty() and not Relics.is_relic(part_id) and String(d.rarity) != "relic"


static func _ingot_store(run) -> Dictionary:
	if run == null:
		return {1: 0, 2: 0, 3: 0}
	var raw: Dictionary = run.scrap_ingots
	if raw.is_empty():
		raw = {1: 0, 2: 0, 3: 0}
		run.scrap_ingots = raw
	for t in INGOT_TIERS:
		if not raw.has(t):
			raw[t] = 0
	return raw


static func scrap_ingots(run) -> Dictionary:
	var store := _ingot_store(run)
	return {1: int(store.get(1, 0)), 2: int(store.get(2, 0)), 3: int(store.get(3, 0))}


static func ingot_count(run, tier: int) -> int:
	if not tier in INGOT_TIERS:
		return 0
	return int(_ingot_store(run).get(tier, 0))


static func reset_ingots(run) -> void:
	if run == null:
		return
	run.scrap_ingots = {1: 0, 2: 0, 3: 0}


static func ingots_to_doc(run) -> Dictionary:
	var counts := scrap_ingots(run)
	return {"1": int(counts[1]), "2": int(counts[2]), "3": int(counts[3])}


static func ingots_from_doc(run, doc) -> bool:
	if run == null or not (doc is Dictionary):
		return false
	var next := {}
	for t in INGOT_TIERS:
		var raw = doc.get(str(t), doc.get(t, 0))
		if not (typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT) or not is_finite(float(raw)) \
				or float(raw) < 0.0 or float(raw) != floorf(float(raw)):
			return false
		next[t] = int(raw)
	run.scrap_ingots = next
	return true


static func scrap_part(run, part_id: String, build = null) -> Dictionary:
	if run == null or part_id == "" or run.parts.is_empty():
		return {"ok": false, "reason": "empty", "part_id": part_id}
	if not (part_id in run.parts):
		return {"ok": false, "reason": "not_held", "part_id": part_id}
	if not can_scrap(part_id, run):
		return {"ok": false, "reason": "welded", "part_id": part_id}
	var tier := tier_of(part_id)
	if not run.remove_part(part_id):
		return {"ok": false, "reason": "not_held", "part_id": part_id}
	var store := _ingot_store(run)
	store[tier] = int(store.get(tier, 0)) + 1
	if build != null and build.has_method("recompute"):
		build.recompute()
	return {
		"ok": true,
		"reason": "ok",
		"part_id": part_id,
		"tier": tier,
		"rarity": String(INGOT_RARITY.get(tier, "common")),
		"ingot_name": String(INGOT_NAMES.get(tier, "Scrap Ingot")),
		"ingots": int(store[tier]),
	}


static func press_quote(target_id: String, fuel_id: String, run) -> Dictionary:
	if run == null or target_id == "":
		return {"ok": false, "reason": "empty", "part_id": target_id}
	var d: Resource = Parts.def(target_id)
	if d == null or Relics.is_relic(target_id) or String(d.rarity) == "relic":
		return {"ok": false, "reason": "invalid_target", "part_id": target_id}
	if Parts.stacked_out(target_id, run.parts) or Parts.maxed(target_id, run.parts):
		return {"ok": false, "reason": "capped", "part_id": target_id}
	var tier := tier_of(target_id)
	var ingot := fuel_id == "" and int(run.scrap_ingots.get(tier, 0)) > 0
	if not ingot and (fuel_id == target_id or not can_scrap(fuel_id, run) or tier_of(fuel_id) != tier):
		return {"ok": false, "reason": "no_fuel", "part_id": target_id, "tier": tier}
	return {"ok": true, "reason": "ok", "part_id": target_id, "tier": tier,
		"paid_kind": "ingot" if ingot else "part", "sacrificed": fuel_id}


static func press_part(run, target_part_id: String, rng: RandomNumberGenerator = null, build = null, fuel_id := "") -> Dictionary:
	var quote := press_quote(target_part_id, fuel_id, run)
	if not quote.ok and quote.reason == "no_fuel" and fuel_id == "" and rng != null:
		# Legacy seeded presses explicitly request a random same-tier part.
		var fuel: Array = run.parts.filter(func(id):
			return id != target_part_id and tier_of(id) == quote.tier and can_scrap(id, run))
		if not fuel.is_empty():
			quote = press_quote(target_part_id, fuel[rng.randi_range(0, fuel.size() - 1)], run)
	if not quote.ok:
		return quote
	var store := _ingot_store(run)
	if quote.paid_kind == "ingot":
		store[quote.tier] -= 1
	elif not run.remove_part(quote.sacrificed):
		return {"ok": false, "reason": "no_fuel", "part_id": target_part_id}
	run.add_part(target_part_id, "part_press")
	if build != null and build.has_method("recompute"):
		build.recompute()
	quote["ingots_left"] = store[quote.tier]
	return quote


func add_scrapper_at(at: Vector3, facing := Vector3.FORWARD) -> Dictionary:
	var node := Node3D.new()
	node.name = "WorldScrapper"
	add_child(node)
	node.global_position = at
	if facing.length_squared() > 0.001:
		node.global_basis = Basis.looking_at(facing.normalized(), Vector3.UP)
	var rec := {"kind": "scrapper", "at": at, "facing": facing, "node": node, "uses": 0}
	_scrappers.append(rec)
	return rec


func add_press_at(at: Vector3, facing: Vector3, part_id: String) -> Dictionary:
	var node := Node3D.new()
	node.name = "WorldPartPress"
	add_child(node)
	node.global_position = at
	if facing.length_squared() > 0.001:
		node.global_basis = Basis.looking_at(facing.normalized(), Vector3.UP)
	var rec := {"kind": "part_press", "part_id": part_id, "tier": tier_of(part_id), "at": at, "facing": facing, "node": node, "uses": 0}
	_presses.append(rec)
	return rec


func scrappers() -> Array[Dictionary]:
	return _scrappers


func presses() -> Array[Dictionary]:
	return _presses


func use_press(press: Dictionary, run, rng: RandomNumberGenerator = null, build = null) -> Dictionary:
	var res := press_part(run, String(press.get("part_id", "")), rng, build)
	if bool(res.get("ok", false)):
		press["uses"] = int(press.get("uses", 0)) + 1
	return res


func records() -> Array[Dictionary]:
	return _fabs


func add_at(at: Vector3, facing: Vector3, part_id: String, stage := 1) -> Dictionary:
	return _add(at, facing, [], part_id, KIND_LINE, stage)


func _add(at: Vector3, facing: Vector3, held: Array, part_id := "", kind := KIND_LINE, stage := -1) -> Dictionary:
	var st := _stage if stage < 0 else stage
	if part_id == "" and kind == KIND_LINE:
		part_id = _roll(held)
	var node := Node3D.new()
	node.name = "Ring_%s" % kind
	add_child(node)
	node.global_position = at
	node.global_basis = Basis.looking_at(facing.normalized(), Vector3.UP)
	var fab := {
		"kind": kind,
		"stage": st,
		"purchases": 0,
		"closed": false,
		"part_id": part_id,
		"at": at,
		"facing": facing.normalized(),
		"width": WIDTH,
		"node": node,
		"last": 0.0,
		"fresh": true,
		"restock": 0.0,
		"affordable": false,
		"full_hull": false,
		"sign_shown": false,
		"detail_shown": false,
		"sign_rect": Rect2(),
		"shutter_pos": 0.0,
		"shutter_target": 0.0,
	}
	_build_hoop(fab)
	_fabs.append(fab)
	return fab


func _roll(held: Array) -> String:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
	var rarities := Parts.source_rarities("fabricator", _stage)
	var picks: Array = Parts.roll_for_stage(_rng, rarities, _class_id, held, 1, _stage, [], {}, _stage >= Parts.WORLD_ESCALATION_STAGE_W3) \
		if _stage >= Parts.WORLD_ESCALATION_STAGE_W2 \
		else Parts.roll(_rng, rarities, _class_id, held, 1)
	return picks[0] if not picks.is_empty() else "hot_rivets"


func roll_press_target(held: Array, stage := -1) -> String:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
	var at_stage := _stage if stage < 0 else stage
	var rarities: Array = ["rare"] if at_stage >= Parts.WORLD_ESCALATION_STAGE_W2 else ["common", "rare"]
	var picks: Array = Parts.roll_high_impact(_rng, rarities, _class_id, held, 1, [], {}, at_stage, false)
	return String(picks[0]) if not picks.is_empty() else "hot_rivets"


func step(ball: Vector3, delta: float, cogs: int, held: Array, hp := 1.0, max_hp := 1.0) -> Array[Dictionary]:
	_last_ball = ball
	_last_cogs = cogs
	_last_hp = hp
	_last_max_hp = max_hp
	var crossings: Array[Dictionary] = []
	for fab in _fabs:
		var kind := String(fab.get("kind", KIND_LINE))
		if float(fab["restock"]) > 0.0:
			fab["restock"] = maxf(0.0, float(fab["restock"]) - delta)
			if float(fab["restock"]) <= 0.0 and kind == KIND_LINE and not bool(fab.get("closed", false)):
				fab["part_id"] = _roll(held)
				fab["shutter_target"] = 0.0
				_refresh_glyph(fab)
		var rel: Vector3 = ball - (fab["at"] as Vector3)
		var along: float = rel.dot(fab["facing"])
		var side: float = absf(rel.dot((fab["facing"] as Vector3).cross(Vector3.UP).normalized()))
		var was: float = along if bool(fab["fresh"]) else float(fab["last"])
		fab["fresh"] = false
		fab["last"] = along
		var crossed: bool = signf(was) != signf(along) and was != 0.0 and absf(was - along) <= 8.0
		var active: bool = float(fab["restock"]) <= 0.0 and not bool(fab.get("closed", false))
		if crossed and side <= WIDTH * 0.5 + 0.5 and rel.y > -1.5 and rel.y < RING * 2.0 - SINK and active:
			crossings.append(fab)
		_refresh_label(fab, cogs, held, hp, max_hp)
	return crossings


func sold(fab: Dictionary) -> void:
	var kind := String(fab.get("kind", KIND_LINE))
	fab["purchases"] = int(fab.get("purchases", 0)) + 1
	fab["shutter_target"] = 1.0
	fab["shutter_delay"] = SHUTTER_DELAY
	_spawn_burst(fab["at"] as Vector3, fab["facing"] as Vector3, kind_color(kind))
	if kind == KIND_LINE:
		fab["restock"] = RESTOCK
	else:
		fab["closed"] = true
		if kind == KIND_REPAIR:
			receipt.emit("Hull +%d%%" % roundi(RingRows.REPAIR_SHARE * 100.0), COLOR_REPAIR)
	_refresh_glyph(fab)


func _spawn_burst(at: Vector3, facing: Vector3, color: Color) -> void:
	if not is_inside_tree():
		return
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = "RingPurchaseBurst"
	if _ring_burst_mesh_cache == null:
		var torus := TorusMesh.new()
		torus.inner_radius = 3.72
		torus.outer_radius = 4.02
		torus.rings = 32
		torus.ring_segments = 8
		_ring_burst_mesh_cache = _array_mesh_from_primitive(torus)
	mesh_node.mesh = _ring_burst_mesh_cache
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color, FlashGuard.alpha(0.75))
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = FlashGuard.emit(1.8, 0.85)
	mesh_node.material_override = mat
	add_child(mesh_node)
	mesh_node.global_position = at + Vector3.UP * (RING - SINK)
	var b := Basis.looking_at(facing.normalized(), Vector3.UP)
	mesh_node.global_basis = b * Basis(Vector3.RIGHT, PI * 0.5)
	_bursts.append({"node": mesh_node, "mat": mat, "age": 0.0, "color": color})


static func _array_mesh_from_primitive(prim: PrimitiveMesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(prim, 0)
	return st.commit()


func _build_hoop(fab: Dictionary) -> void:
	var node: Node3D = fab["node"]
	var kind := String(fab.get("kind", KIND_LINE))
	var accent := kind_color(kind)
	var views := RecipeProps.base("fabricator_hoop", node, Transform3D.IDENTITY)
	RecipeProps.shells("fabricator_hoop", node, Transform3D.IDENTITY)
	fab["state_views"] = RecipeProps.steel_views(views)
	# Floor chevrons point through the ring in the direction of travel.
	var chevron_mesh := _crafted_chevron_mesh()
	var chevrons: Array[MeshInstance3D] = []
	for dir in [-1.0, 1.0]:
		var chevron := MeshInstance3D.new()
		chevron.name = "GuideChevronF" if dir > 0.0 else "GuideChevronB"
		chevron.mesh = chevron_mesh
		var cmat := Palette.unshaded(Color(accent, FlashGuard.alpha(0.75)))
		chevron.material_override = cmat
		chevron.rotation = Vector3(-PI * 0.5 * dir, 0.0, 0.0)
		chevron.position = Vector3(0.0, 0.15, -3.5 * dir)
		chevron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(chevron)
		chevrons.append(chevron)
	fab["chevrons"] = chevrons
	# Thin translucent inner ring glow (no physics collider).
	var aura := MeshInstance3D.new()
	aura.name = "InnerAura"
	var aura_mesh := TorusMesh.new()
	aura_mesh.inner_radius = 3.55
	aura_mesh.outer_radius = 4.05
	aura_mesh.rings = 28
	aura_mesh.ring_segments = 8
	aura.mesh = aura_mesh
	var amat := StandardMaterial3D.new()
	amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	amat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	amat.cull_mode = BaseMaterial3D.CULL_DISABLED
	amat.albedo_color = Color(accent, FlashGuard.alpha(0.26))
	aura.material_override = amat
	aura.position = Vector3(0.0, RING - SINK, 0.0)
	aura.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(aura)
	fab["aura"] = aura
	fab["aura_mat"] = amat
	# Thin steady lit line on the hoop's inner edge so unaffordable rings still read as a hoop at 80 m.
	var edge_line := MeshInstance3D.new()
	edge_line.name = "InnerEdgeLine"
	var edge_torus := TorusMesh.new()
	edge_torus.inner_radius = 3.92
	edge_torus.outer_radius = 4.04
	edge_torus.rings = 32
	edge_torus.ring_segments = 6
	edge_line.mesh = _array_mesh_from_primitive(edge_torus)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	emat.cull_mode = BaseMaterial3D.CULL_DISABLED
	emat.albedo_color = Color(accent, FlashGuard.alpha(0.78))
	edge_line.material_override = emat
	edge_line.position = Vector3(0.0, RING - SINK, 0.0)
	edge_line.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	edge_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(edge_line)
	fab["edge_line"] = edge_line
	fab["edge_line_mat"] = emat
	# Sleek circular iris shutter disc (visual only, zero colliders, translucent brushed steel).
	var shutter_mat := StandardMaterial3D.new()
	shutter_mat.albedo_color = Color(0.36, 0.43, 0.49, 0.62)
	shutter_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shutter_mat.metallic = 0.45
	shutter_mat.roughness = 0.42
	shutter_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _shutter_mesh_cache == null:
		var disc := CylinderMesh.new()
		disc.top_radius = 3.92
		disc.bottom_radius = 3.92
		disc.height = 0.16
		disc.radial_segments = 24
		_shutter_mesh_cache = _array_mesh_from_primitive(disc)
	var shutter := MeshInstance3D.new()
	shutter.name = "ShutterIris"
	shutter.mesh = _shutter_mesh_cache
	shutter.material_override = shutter_mat
	shutter.position = Vector3(0.0, RING - SINK, 0.0)
	shutter.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	shutter.scale = Vector3(0.001, 1.0, 0.001)
	shutter.visible = false
	shutter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(shutter)
	fab["shutter_iris"] = shutter
	# Distinct bold 3D silhouette topper on top of the ring (readable at 120 m without colour).
	var topper := Node3D.new()
	topper.name = "PartGem"
	topper.position = Vector3(0.0, RING * 2.0 - SINK + (2.3 if kind == KIND_DEAR else 1.85), 0.0)
	node.add_child(topper)
	var topper_meshes: Array[MeshInstance3D] = []
	match kind:
		KIND_REPAIR:
			var cross := MeshInstance3D.new()
			cross.name = "RepairCross"
			cross.mesh = _crafted_cross_mesh()
			cross.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			topper.add_child(cross)
			topper_meshes.append(cross)
		KIND_DEAR:
			var spire := MeshInstance3D.new()
			spire.name = "RelicSpire"
			spire.mesh = _crafted_relic_spire_mesh()
			spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			topper.add_child(spire)
			topper_meshes.append(spire)
			var halo_a := MeshInstance3D.new()
			halo_a.name = "RelicHaloA"
			halo_a.mesh = _crafted_halo_mesh(1.55)
			halo_a.rotation = Vector3(0.45, 0.0, 0.35)
			halo_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			topper.add_child(halo_a)
			topper_meshes.append(halo_a)
			var halo_b := MeshInstance3D.new()
			halo_b.name = "RelicHaloB"
			halo_b.mesh = _crafted_halo_mesh(1.9)
			halo_b.rotation = Vector3(-0.55, 0.8, -0.3)
			halo_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			topper.add_child(halo_b)
			topper_meshes.append(halo_b)
		_:
			var gem := MeshInstance3D.new()
			gem.name = "LineHexNut"
			gem.mesh = _crafted_gem_mesh()
			gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			topper.add_child(gem)
			topper_meshes.append(gem)
	fab["glyph"] = topper
	fab["topper_meshes"] = topper_meshes
	_paint_state(fab, false)
	_refresh_glyph(fab)


static func _crafted_chevron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bar_offset in [0.0, -0.58]:
		var scale_w := 1.0 if bar_offset == 0.0 else 0.72
		for side in [-1.0, 1.0]:
			var s: float = float(side)
			var arm_len := 1.32 * scale_w
			var angle := s * 0.62
			var center := Vector3(s * 0.48 * scale_w, 0.24 + float(bar_offset), 0.0)
			var xf := Transform3D(Basis(Vector3.BACK, angle), center)
			PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(arm_len, 0.28, 0.14), 0.035, 0.6, xf)
	st.generate_tangents()
	return st.commit()


static func _crafted_gem_mesh() -> ArrayMesh:
	# Bold hex-prism diamond with caliper collar for Line (part) rings.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3(0.0, 0.72, 0.0), 1.1, 0.08, 1.15, 6, 0.05, 0.85)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, 1.25, 1.25, 0.34, 6, 0.06, 0.85)
	PropMeshes.bevel_cyl(st, Vector3(0.0, -0.72, 0.0), 0.08, 1.1, 1.15, 6, 0.05, 0.85)
	for sx in [-1.52, 1.52]:
		PropMeshes.bevel_box(st, Vector3(sx, 0.0, 0.0), Vector3(0.28, 1.35, 0.38), 0.04, 0.8)
	st.generate_tangents()
	return st.commit()


static func _crafted_cross_mesh() -> ArrayMesh:
	# Oversized bold 3D Cross (+) for Repair rings (unmistakable at 120 m without colour).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.88, 2.85, 0.56), 0.07, 0.85)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(2.85, 0.88, 0.56), 0.07, 0.85)
	st.generate_tangents()
	return st.commit()


static func _crafted_relic_spire_mesh() -> ArrayMesh:
	# Tall crowned relic star/spire for Dear rings.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3(0.0, 1.05, 0.0), 0.58, 0.06, 1.75, 4, 0.04, 0.9)
	PropMeshes.bevel_cyl(st, Vector3(0.0, -0.95, 0.0), 0.06, 0.58, 1.55, 4, 0.04, 0.9)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(1.15, 1.15, 1.15), 0.16, 0.9,
		Transform3D(Basis(Vector3.BACK, PI * 0.25) * Basis(Vector3.RIGHT, PI * 0.25), Vector3.ZERO))
	st.generate_tangents()
	return st.commit()


static func _crafted_halo_mesh(radius: float) -> ArrayMesh:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.13
	torus.outer_radius = radius + 0.13
	torus.rings = 24
	torus.ring_segments = 8
	return _array_mesh_from_primitive(torus)


func _refresh_glyph(fab: Dictionary) -> void:
	var kind := String(fab.get("kind", KIND_LINE))
	var accent := kind_color(kind)
	if kind == KIND_LINE:
		var d: Resource = Parts.def(String(fab["part_id"]))
		if d != null:
			accent = _rarity_color(String(d.rarity))
	var closed := bool(fab.get("closed", false)) or float(fab["restock"]) > 0.0
	var topper: Node3D = fab["glyph"]
	topper.visible = not closed
	fab["accent"] = accent
	fab["seen_cogs"] = -1
	_apply_affordance_look(fab, bool(fab.get("affordable", false)))


static func _rarity_color(rarity: String) -> Color:
	var id := ItemGen.resolve_rarity(rarity)
	return ItemGen.RARITY[id if id != "" else "common"]["color"]


static func sign_state(fab: Dictionary) -> String:
	if bool(fab.get("affordable", false)):
		return "buy"
	if bool(fab.get("full_hull", false)):
		return "full"
	return "poor"


func sign_rect(fab: Dictionary) -> Rect2:
	return fab.get("sign_rect", Rect2())


func sign_drawn_words() -> PackedStringArray:
	if is_instance_valid(_sign_canvas):
		return (_sign_canvas as _RingSigns).drawn_words()
	return PackedStringArray()


func sign_words(fab: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if bool(fab.get("closed", false)) or float(fab.get("restock", 0.0)) > 0.0:
		return out
	out.append(str(price_of(fab)))
	var detail := short_item_label(fab)
	if detail != "":
		out.append(detail)
	return out


func _apply_affordance_look(fab: Dictionary, ready: bool) -> void:
	var kind := String(fab.get("kind", KIND_LINE))
	var accent: Color = fab.get("accent", kind_color(kind))
	var closed := bool(fab.get("closed", false)) or float(fab["restock"]) > 0.0
	var lit := ready and not closed
	var sig := [lit, closed, accent]
	if fab.get("look_sig", []) == sig:
		return
	fab["look_sig"] = sig
	var mat := StandardMaterial3D.new()
	if lit:
		mat.albedo_color = accent
		mat.emission_enabled = true
		mat.emission = accent
		mat.emission_energy_multiplier = FlashGuard.emit(2.2, 0.95)
		mat.metallic = 0.25
		mat.roughness = 0.28
	else:
		mat.albedo_color = COLOR_DIM
		mat.emission_enabled = false
		mat.metallic = 0.5
		mat.roughness = 0.72
	for mi: MeshInstance3D in fab.get("topper_meshes", []):
		if is_instance_valid(mi):
			mi.material_override = mat
	for ch: MeshInstance3D in fab.get("chevrons", []):
		if is_instance_valid(ch):
			ch.visible = not closed
			ch.material_override = Palette.unshaded(Color(accent, FlashGuard.alpha(0.75))) if lit else Palette.unshaded(Color(COLOR_DIM, 0.35))
	var aura: MeshInstance3D = fab.get("aura")
	if is_instance_valid(aura):
		aura.visible = lit
	var edge_line: MeshInstance3D = fab.get("edge_line")
	if is_instance_valid(edge_line):
		edge_line.visible = not closed
		var emat: StandardMaterial3D = fab.get("edge_line_mat")
		if emat != null:
			emat.albedo_color = Color(kind_color(kind), FlashGuard.alpha(0.78))
	_paint_state(fab, lit)


func _refresh_label(fab: Dictionary, cogs: int, held: Array, hp := 1.0, max_hp := 1.0) -> void:
	var kind := String(fab.get("kind", KIND_LINE))
	var restocking := float(fab["restock"]) > 0.0
	var closed := bool(fab.get("closed", false))
	var full_hull := kind == KIND_REPAIR and hp >= max_hp - 0.01
	var cost := price_of(fab, held)
	var ready := (not closed) and (not restocking) and (not full_hull) and cogs >= cost
	if int(fab.get("seen_cogs", -1)) == cogs and int(fab.get("seen_purchases", -1)) == int(fab.get("purchases", 0)) \
			and bool(fab.get("seen_restock", false)) == restocking and bool(fab.get("seen_closed", false)) == closed \
			and bool(fab.get("full_hull", false)) == full_hull and bool(fab.get("affordable", false)) == ready:
		return
	fab["seen_cogs"] = cogs
	fab["seen_purchases"] = int(fab.get("purchases", 0))
	fab["seen_restock"] = restocking
	fab["seen_closed"] = closed
	fab["full_hull"] = full_hull
	fab["affordable"] = ready
	_apply_affordance_look(fab, ready)


static func state_tint(ready: bool, kind := KIND_LINE) -> Color:
	return kind_color(kind) if ready else Palette.SLATE.darkened(0.45)


func _paint_state(fab: Dictionary, ready: bool) -> void:
	var kind := String(fab.get("kind", KIND_LINE))
	var tint := state_tint(ready, kind)
	for view: GeometryInstance3D in fab["state_views"]:
		view.set_instance_shader_parameter("state_tint", tint)


static func prompt_title(part_id: String) -> String:
	var words: PackedStringArray = Parts.display_name(part_id).split(" ", false)
	return " ".join(words.slice(0, WorldPrompt.TITLE_WORDS))


static func short_item_label(fab: Dictionary) -> String:
	var kind := String(fab.get("kind", KIND_LINE))
	match kind:
		KIND_REPAIR:
			return "+%d%% hull" % roundi(RingRows.REPAIR_SHARE * 100.0)
		KIND_DEAR:
			var rname := Relics.name_of(Relics.relic_of(String(fab.get("part_id", ""))))
			return " ".join(rname.split(" ", false).slice(0, 3))
		_:
			return prompt_title(String(fab.get("part_id", "")))


func _process(delta: float) -> void:
	var motion_on := not MotionPrefs.reduced_motion
	for fab in _fabs:
		var kind := String(fab.get("kind", KIND_LINE))
		var ready := bool(fab.get("affordable", false))
		var closed := bool(fab.get("closed", false)) or float(fab["restock"]) > 0.0
		var topper: Node3D = fab["glyph"]
		if is_instance_valid(topper) and ready and not closed and motion_on:
			if kind == KIND_DEAR:
				topper.rotate_y(delta * 1.45)
				var meshes: Array = fab.get("topper_meshes", [])
				if meshes.size() > 1 and is_instance_valid(meshes[1]):
					meshes[1].rotate_z(delta * 1.1)
				if meshes.size() > 2 and is_instance_valid(meshes[2]):
					meshes[2].rotate_x(-delta * 0.9)
			else:
				topper.rotate_y(delta * 2.2)
		# Animate visual-only circular iris shutter after a brief delay so the camera clears the arch first.
		var cur := float(fab.get("shutter_pos", 0.0))
		var tgt := float(fab.get("shutter_target", 0.0))
		var dly := float(fab.get("shutter_delay", 0.0))
		if dly > 0.0:
			dly = maxf(0.0, dly - delta)
			fab["shutter_delay"] = dly
		elif not is_equal_approx(cur, tgt):
			cur = move_toward(cur, tgt, delta * SHUTTER_SPEED)
			fab["shutter_pos"] = cur
		var iris: MeshInstance3D = fab.get("shutter_iris")
		if is_instance_valid(iris):
			var show_shutter := cur > 0.01
			iris.visible = show_shutter
			if show_shutter:
				var s := maxf(0.001, cur)
				iris.scale = Vector3(s, 1.0, s)
	# Advance purchase light bursts.
	var i := _bursts.size() - 1
	while i >= 0:
		var burst: Dictionary = _bursts[i]
		var age := float(burst["age"]) + delta
		burst["age"] = age
		var node: MeshInstance3D = burst["node"]
		if age >= BURST_SECONDS or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_bursts.remove_at(i)
		else:
			var t := age / BURST_SECONDS
			node.scale = Vector3.ONE * lerpf(1.0, 2.35, t)
			var mat: StandardMaterial3D = burst["mat"]
			var col: Color = burst["color"]
			mat.albedo_color = Color(col, FlashGuard.alpha(0.75) * (1.0 - t))
			mat.emission_energy_multiplier = FlashGuard.emit(1.8, 0.85) * (1.0 - t)
		i -= 1
	if is_instance_valid(_sign_canvas):
		_sign_canvas.queue_redraw()


# `want` slid off any card, under it, over it or to a side of it: {rect, side}. It keeps the
# side it took last while that side is free. An empty rect when there is no room at all.
static func beside_cards(want: Rect2, view_size: Vector2, cards: Array[Rect2], last_side: int) -> Dictionary:
	var gap := CARD_GAP + (CARD_RELEASE if last_side != 0 else 0.0)
	if not cards.any(func(card: Rect2): return want.intersects(card.grow(gap))):
		return {"rect": want, "side": 0}
	var low := Vector2(SIGN_SIDE_MARGIN, WorldPrompt.top_band_y(view_size) + TOP_BAND_PAD)
	var high := Vector2(view_size.x - want.size.x - SIGN_SIDE_MARGIN, view_size.y - want.size.y - SIGN_BOTTOM_MARGIN).max(low)
	var best := {"rect": Rect2(), "side": 0}
	var best_cost := INF
	for card in cards:
		var around := card.grow(CARD_GAP + 1.0)
		var spots: Array[Vector2] = [Vector2(want.position.x, around.end.y), Vector2(want.position.x, around.position.y - want.size.y),
			Vector2(around.end.x, want.position.y), Vector2(around.position.x - want.size.x, want.position.y)]
		for i in spots.size():
			var spot := Rect2(spots[i].clamp(low, high).round(), want.size)
			if cards.any(func(other: Rect2): return spot.intersects(other.grow(CARD_GAP))):
				continue
			var cost := spot.position.distance_to(want.position) - (CARD_RELEASE * 4.0 if i + 1 == last_side else 0.0)
			if cost < best_cost:
				best_cost = cost
				best = {"rect": spot, "side": i + 1}
	return best


class _RingSigns:
	extends Control

	var _owner_node: Node3D
	var _drawn_words := PackedStringArray()

	func _init(owner_node: Node3D) -> void:
		_owner_node = owner_node

	func drawn_words() -> PackedStringArray:
		return _drawn_words

	static func badge_layout(view_size: Vector2, anchor_screen: Vector2, topper_screen: Vector2, topper_behind: bool, box_size: Vector2) -> Rect2:
		var view := Rect2(Vector2.ZERO, view_size)
		if topper_behind or not view.has_point(topper_screen):
			return Rect2()
		var min_y: float = WorldPrompt.top_band_y(view_size) + TOP_BAND_PAD
		var max_y: float = maxf(min_y, view_size.y - box_size.y - SIGN_BOTTOM_MARGIN)
		var x: float = clampf(anchor_screen.x - box_size.x * 0.5, SIGN_SIDE_MARGIN, maxf(SIGN_SIDE_MARGIN, view_size.x - box_size.x - SIGN_SIDE_MARGIN))
		var y: float = clampf(anchor_screen.y - box_size.y, min_y, max_y)
		return Rect2(Vector2(x, y).round(), box_size.round())

	func _draw() -> void:
		_drawn_words = PackedStringArray()
		if _owner_node == null or not _owner_node.is_inside_tree():
			return
		var cam := get_viewport().get_camera_3d()
		if cam == null or get_tree().paused:
			return
		var view := get_viewport().get_visible_rect()
		var font := WorldPrompt.sign_font()
		var ball: Vector3 = _owner_node._last_ball
		var from := ball if ball.is_finite() else cam.global_position
		var cards := ScreenCards.rects(get_tree())
		for fab in _owner_node._fabs:
			if bool(fab.get("closed", false)) or float(fab.get("restock", 0.0)) > 0.0:
				fab["sign_shown"] = false
				fab["detail_shown"] = false
				fab["sign_rect"] = Rect2()
				continue
			var kind := String(fab.get("kind", KIND_LINE))
			var topper_h := 2.3 if kind == KIND_DEAR else 1.85
			var kind_h := 6.6 if kind == KIND_DEAR else 5.5
			var topper_pos: Vector3 = (fab["at"] as Vector3) + Vector3.UP * (RING * 2.0 - SINK + topper_h)
			var anchor: Vector3 = (fab["at"] as Vector3) + Vector3.UP * (RING * 2.0 - SINK + kind_h)
			var dist := from.distance_to(fab["at"] as Vector3)
			var was_shown := bool(fab.get("sign_shown", false))
			var show := dist <= (PRICE_HIDE_M if was_shown else PRICE_SHOW_M)
			var topper_behind := cam.is_position_behind(topper_pos)
			var topper_screen := cam.unproject_position(topper_pos) if not topper_behind else Vector2.INF
			if not show or topper_behind or not view.has_point(topper_screen):
				fab["sign_shown"] = show and not topper_behind and view.has_point(topper_screen)
				fab["detail_shown"] = false
				fab["sign_rect"] = Rect2()
				continue
			fab["sign_shown"] = true
			var screen := cam.unproject_position(anchor)
			var was_detail := bool(fab.get("detail_shown", false))
			var show_detail := dist <= (DETAIL_HIDE_M if was_detail else DETAIL_SHOW_M)
			fab["detail_shown"] = show_detail
			var state: String = _owner_node.sign_state(fab)
			var ready := state == "buy"
			var full_hull := state == "full"
			var accent: Color = _owner_node.kind_color(kind)
			var cost := int(_owner_node.price_of(fab))
			var price_str := str(cost)
			var price_w := font.get_string_size(price_str, HORIZONTAL_ALIGNMENT_LEFT, -1, PRICE_FONT_PX).x
			var cog_sz := 20.0
			var pad_x := 10.0
			var pad_y := 5.0
			var gap := 6.0
			var carrier_w := 10.0
			var box_w := pad_x * 2.0 + carrier_w + gap + cog_sz + gap + price_w
			var box_h := maxf(cog_sz, font.get_height(PRICE_FONT_PX)) + pad_y * 2.0
			var detail: String = _owner_node.short_item_label(fab) if show_detail else ""
			var detail_w: float = font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_FONT_PX).x if detail != "" else 0.0
			var detail_h: float = 4.0 + font.get_height(DETAIL_FONT_PX) if detail != "" else 0.0
			var rect := badge_layout(view.size, screen, topper_screen, topper_behind, Vector2(box_w, box_h))
			if rect.size != Vector2.ZERO:
				var wide := maxf(box_w, detail_w)
				var whole := Rect2(rect.position.x + (rect.size.x - wide) * 0.5, rect.position.y, wide, rect.size.y + detail_h)
				var spot: Dictionary = _owner_node.beside_cards(whole, view.size, cards, int(fab.get("sign_side", 0)))
				fab["sign_side"] = spot["side"]
				var free: Rect2 = spot["rect"]
				rect = Rect2(free.position + Vector2((wide - rect.size.x) * 0.5, 0.0), rect.size) if free.has_area() else Rect2()
			fab["sign_rect"] = rect
			if rect.size == Vector2.ZERO:
				fab["sign_shown"] = false
				fab["detail_shown"] = false
				continue
			_drawn_words.append(price_str)
			var bg := Color("0d161ee6") if ready else Color("171b20d8")
			var border: Color = accent if ready else Color("5c6670")
			var ink := Color("f5fbff") if ready else Color("8c96a0")
			draw_colored_polygon(_chamfer_poly(rect, 6.0), bg)
			draw_polyline(_closed_poly(_chamfer_poly(rect, 6.0)), border, 2.2 if ready else 1.5, true)
			# Colour-independent shape carrier: diamond dot when affordable, X slash when blocked, dash when full hull.
			var cx: float = rect.position.x + pad_x + carrier_w * 0.5
			var cy: float = rect.position.y + rect.size.y * 0.5
			if ready:
				var d := 4.5
				draw_colored_polygon(PackedVector2Array([
					Vector2(cx, cy - d), Vector2(cx + d, cy), Vector2(cx, cy + d), Vector2(cx - d, cy)
				]), accent)
			elif full_hull:
				draw_line(Vector2(cx - 4.5, cy), Vector2(cx + 4.5, cy), ink, 2.4, true)
			else:
				draw_line(Vector2(cx - 4.0, cy - 4.0), Vector2(cx + 4.0, cy + 4.0), ink, 2.2, true)
				draw_line(Vector2(cx - 4.0, cy + 4.0), Vector2(cx + 4.0, cy - 4.0), ink, 2.2, true)
			# Crisp vector cog icon beside the price.
			var cog_center := Vector2(rect.position.x + pad_x + carrier_w + gap + cog_sz * 0.5, cy)
			_draw_cog(cog_center, cog_sz * 0.45, border if ready else ink, bg)
			if not ready and not full_hull:
				# Diagonal slash over cog reinforces cannot-afford without colour.
				draw_line(cog_center + Vector2(-8, 8), cog_center + Vector2(8, -8), Color("e07b6e"), 2.2, true)
			var text_pos := Vector2(cog_center.x + cog_sz * 0.5 + gap, cy + (font.get_ascent(PRICE_FONT_PX) - font.get_descent(PRICE_FONT_PX)) * 0.5)
			draw_string_outline(font, text_pos, price_str, HORIZONTAL_ALIGNMENT_LEFT, -1, PRICE_FONT_PX, 4, Color(0, 0, 0, 0.85))
			draw_string(font, text_pos, price_str, HORIZONTAL_ALIGNMENT_LEFT, -1, PRICE_FONT_PX, ink)
			if detail != "":
				_drawn_words.append(detail)
				var dx := clampf(rect.position.x + (rect.size.x - detail_w) * 0.5, SIGN_SIDE_MARGIN, maxf(SIGN_SIDE_MARGIN, view.size.x - detail_w - SIGN_SIDE_MARGIN))
				var dpos := Vector2(dx, rect.end.y + 4.0 + font.get_ascent(DETAIL_FONT_PX))
				draw_string_outline(font, dpos, detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_FONT_PX, 4, Color(0, 0, 0, 0.85))
				draw_string(font, dpos, detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_FONT_PX, accent if ready else ink)

	func _draw_cog(center: Vector2, r: float, fg: Color, hole: Color) -> void:
		var pts := PackedVector2Array()
		var teeth := 8
		for i in teeth * 4:
			var a := TAU * float(i) / float(teeth * 4)
			var rad := r * (1.0 if (i % 4) in [1, 2] else 0.72)
			pts.append(center + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(pts, fg)
		draw_circle(center, r * 0.34, hole)

	static func _chamfer_poly(r: Rect2, c: float) -> PackedVector2Array:
		var x0 := r.position.x
		var y0 := r.position.y
		var x1 := r.end.x
		var y1 := r.end.y
		return PackedVector2Array([
			Vector2(x0 + c, y0), Vector2(x1 - c, y0),
			Vector2(x1, y0 + c), Vector2(x1, y1 - c),
			Vector2(x1 - c, y1), Vector2(x0 + c, y1),
			Vector2(x0, y1 - c), Vector2(x0, y0 + c),
		])

	static func _closed_poly(poly: PackedVector2Array) -> PackedVector2Array:
		var out := poly.duplicate()
		if not out.is_empty():
			out.append(out[0])
		return out
