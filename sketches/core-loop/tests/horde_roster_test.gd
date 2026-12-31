extends SceneTree
# guards: src/combat/rogue.gd flash _refresh_priority
# guards: src/combat/rival.gd look_who_leads

const Coat := preload("res://src/combat/salvage_cast.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const Game := preload("res://src/game.gd")
const Roster := preload("res://src/combat/roster.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Director := preload("res://src/world/director.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("horde_roster_test")
var _game
var _here: Vector3
var _serial := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	for tick in 10:
		await physics_frame
	for e in get_nodes_in_group("enemy"):
		_game.combat.spatial_hash.remove(e)
		e.free()
	_game.combat.horde_pool.clear()
	await physics_frame
	_here = _game.player.shown_position()
	await _assembled_warden()
	_roster()
	_tools()
	_burrow()
	_affixes()
	_swaps()
	_lost_plate()
	for hz in [60, 90, 120]:
		_flash(hz)
	await _returned_machine()
	_game.free()
	await process_frame
	quit(_t.verdict())


func _spawn(kind: String) -> Enemy:
	var spot := _here + Vector3.FORWARD * (135.0 + 5.0 * floorf(_serial / 12.0)) + Vector3.RIGHT * (5.0 * (_serial % 12) - 30.0)
	_serial += 1
	var actor := _game.combat.spawn_enemy(kind, spot) as Enemy
	actor.set_hitstop_frozen(true)
	actor.set_lod_horde_context(_serial, true)
	return actor


func _assembled_warden() -> void:
	var body := _spawn("warden")
	body.set_lod_tier(Enemy.LodTier.NEAR)
	body.cache_lod_nodes()
	await process_frame
	await process_frame
	var hero := body.get_node_or_null("HeroWarden") as Node3D
	var missing := []
	if hero != null:
		for part: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
			if part.mesh != null and part.layers != 0 and part.is_visible_in_tree() and not body.hull_parts().has(part):
				missing.append(part.name)
	_t.check("The assembled Warden clears the ball after replacing its temporary hull", hero != null and missing.is_empty() and _clears_lens(body, hero), str(missing))
	_game.combat.spatial_hash.remove(body)
	body.free()


func _roster() -> void:
	var leaders := ["linker", "foreman", "dispatcher", "warden", "miniboss", "crew_fitter"]
	var kinds := Roster.ROWS.keys() + Rogue.ROWS.keys()
	for id in Fleet.SCRIPTS:
		if id not in kinds:
			kinds.append(id)
	var missing := []
	var lost := []
	var blocked := []
	var missed := []
	var silhouettes := {}
	for kind in kinds:
		if not Roster.built(kind):
			continue
		var body := _spawn(kind)
		if body.kind != kind:
			missing.append(kind)
		var start := body.lod_tier
		var row: Dictionary = Rogue.ROWS.get(kind, {})
		var whole: bool = kind in leaders or row.get("drawn_whole", false)
		body.set_lod_tier(Enemy.LodTier.NEAR)
		if not _clears_lens(body, body):
			blocked.append(kind)
		if row.get("hits_by_parts", false):
			body.flash()
			if body.flash_amount() > 0.0:
				missed.append(kind)
		elif not _carries_hit(body, whole):
			missed.append(kind)
		if whole:
			if not body.is_shadow_caster_kind() or body.is_proxy_rendered() or start != Enemy.LodTier.NEAR:
				lost.append(kind)
			continue
		body.set_lod_tier(Enemy.LodTier.FAR)
		if not body.is_proxy_rendered() or body.visual_root().is_visible_in_tree():
			missing.append(kind)
		silhouettes[kind] = true
	_t.check("Every wave actor has a real body", Director.KIND_NAMES.all(func(kind): return kind in kinds))
	_t.check("Pack leaders and bosses keep their tools from their first frame", lost.is_empty(), str(lost))
	_t.check("A strike lights every rig on contact and survives a change of distance, save one that sheds a part instead", missed.is_empty(), str(missed))
	_t.check("Every other rig hands off to one distance batch", missing.is_empty(), str(missing))
	var baked := {}
	var bland := []
	var enamel := {}
	var lobber: Mesh
	for batch in _game.find_children("HordeFarProxy*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = batch.multimesh
		var shell := mm.mesh
		var name := shell.resource_name
		var paint: PackedColorArray = shell.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if name == "plated_brute":
			enamel[name] = paint
		elif name == "lobber":
			lobber = shell
		var varied := false
		for color in paint:
			if color != paint[0]:
				varied = true
				break
		if not varied or shell.get_surface_count() != 1 or shell.get_aabb().size.length() < 1.0:
			bland.append(name)
		baked[name] = true
	_t.check("The foreground opens around the ball and returns behind it", blocked.is_empty(), str(blocked))
	_t.check("The three worlds keep their own painted silhouettes", baked == silhouettes and bland.is_empty(), str(bland))

	_t.check("The distant lobber keeps its lamp, its cream bucket and its stones", _is_made_of(lobber, [[8, 0], [0, 3], [12, -1]]))
	_t.check("The distant boar keeps the eyes in its mask", _has_dye(enamel.get("plated_brute", PackedColorArray()), Coat.GLASS))


func _carries_hit(body: Enemy, whole: bool) -> bool:
	# Sample the visible enamel on the contact frame, including those rigs
	# whose active material lives on a surface rather than on the whole part.
	var rest := {}
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or part.layers == 0 or not part.is_visible_in_tree():
			continue
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i) as BaseMaterial3D
			if paint != null:
				rest[paint] = paint.albedo_color
	body.flash()
	# A body wider than the cream's reach keeps its paint and takes the cream as a layer round the place struck.
	if body.radius > Enemy.HIT_CREAM_M:
		var worn := body.find_children("*", "MeshInstance3D", true, false).any(func(part: MeshInstance3D):
			var layer := part.material_overlay as ShaderMaterial
			return layer != null and float(layer.get_shader_parameter("weight")) > 0.0)
		if not worn or whole:
			return worn
		body.set_lod_tier(Enemy.LodTier.FAR)
		var told: bool = body.is_proxy_rendered() and body.crowd_tint().r > 1.0
		body.set_lod_tier(Enemy.LodTier.NEAR)
		return told
	if not body.shader_instances().is_empty():
		if DisplayServer.get_name() == "headless":
			return body.crowd_tint().r > 1.0
		var flash = body.shader_instances()[0].get_instance_shader_parameter("inst_flash_albedo")
		return flash is Vector4 and flash.w > 0.0 and flash.w < 0.55
	for paint: BaseMaterial3D in rest:
		var struck := paint.albedo_color
		if struck == rest[paint] or not paint.emission_enabled:
			continue
		if whole:
			return true
		body.set_lod_tier(Enemy.LodTier.FAR)
		var handed_off: bool = body.is_proxy_rendered() and paint.albedo_color == rest[paint] and body.crowd_tint().r > 1.0
		body.set_lod_tier(Enemy.LodTier.NEAR)
		return handed_off and paint.albedo_color == struck
	return false


# A machine's faces say what they are made of: [row of MATERIALS, row of PAINTS or -1] in tools/blender/machines/kit.py.
func _is_made_of(shell: Mesh, wanted: Array) -> bool:
	if shell == null or shell.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null:
		return false
	var found := {}
	for at: Vector2 in shell.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
		found[[int(at.x * 16.0), int(at.y * 16.0)]] = true
		found[[int(at.x * 16.0), -1]] = true
	return wanted.all(func(row): return found.has(row))


func _has_dye(paint: PackedColorArray, finish: int) -> bool:
	var row: Dictionary = Coat.FINISHES[finish]
	var sample: Color = row.dye.srgb_to_linear()
	if finish == Coat.IRON:
		# Enamel varies across a bevel. Look for the cold steel in shadow.
		for color in paint:
			if color.r < 0.12 and color.b > color.r * 1.7 and color.g > color.r:
				return true
		return false
	var expected := (sample * float(row.get("gain", 1.0))).clamp()
	for color in paint:
		if Vector3(color.r - expected.r, color.g - expected.g, color.b - expected.b).length_squared() <= 0.0004:
			return true
	return false


func _tools() -> void:
	for id in ["reactor_relic", "boom_tender"]:
		var unit := _spawn(id)
		unit.set_lod_tier(Enemy.LodTier.NEAR)
		var rig := unit.visual_root()
		var count := 0
		for part: MultiMeshInstance3D in rig.find_children("*", "MultiMeshInstance3D", true, false):
			count += part.multimesh.instance_count * part.multimesh.mesh.get_faces().size()
			part.hide()
		var hull := HordeSkin.new().capture(rig).get_faces().size()
		var batch := _game.find_child("HordeFarProxy_" + id, true, false) as MultiMeshInstance3D
		var mesh := batch.multimesh.mesh
		_t.check("%s carries every vent or float into the same draw" % id,
			count > 0 and mesh.get_faces().size() == hull + count and mesh.get_surface_count() == 1,
			str([hull, count, mesh.get_faces().size()]))
	var caster := _spawn("netcaster")
	caster.set_lod_tier(Enemy.LodTier.NEAR)
	var frame := Node3D.new()
	var net := caster.find_child("NetcasterNet", true, false).duplicate() as MeshInstance3D
	net.transform = Transform3D.IDENTITY
	frame.add_child(net)
	var sheet := HordeSkin.new().capture(frame).get_faces()
	var holes := 0
	for x in 23:
		for y in 15:
			var at := Vector3(x * 0.1 - 1.1, y * 0.1 - 0.7, 0.0)
			if not _intersects(sheet, at):
				holes += 1
	_t.check("A distant net has both visible strands and open sky between them",
		holes > 95 and holes < 290, str(holes))
	frame.free()


func _burrow() -> void:
	var unit := _spawn("burrower")
	var marker := unit.find_child("BurrowMarker", true, false) as MeshInstance3D
	var claws := unit.find_child("BreachClaws", true, false) as MultiMeshInstance3D
	var crew := unit.find_child("BurrowBody", true, false) as MeshInstance3D
	if crew == null and unit.machine != null:
		crew = unit.machine.skin
	var batch := _game.find_child("HordeFarProxy_burrower", true, false) as MultiMeshInstance3D
	if not _t.check("The underground crew has a distant warning", marker != null and claws != null and crew != null and batch != null):
		return
	var shell := batch.multimesh.mesh
	var count := marker.mesh.get_faces().size() + claws.multimesh.instance_count * claws.multimesh.mesh.get_faces().size()
	_t.check("A buried crew shows only its ground marker and closed claws",
		shell.get_faces().size() == count and shell.get_aabb().end.y < 0.0 and shell.get_aabb().position.y > -unit.half_height - 1.0,
		str([shell.get_faces().size(), count, shell.get_aabb()]))
	for tier: int in [Enemy.LodTier.FAR, Enemy.LodTier.MID, Enemy.LodTier.NEAR]:
		unit.set_lod_tier(tier)
		var near := tier == Enemy.LodTier.NEAR
		_t.check("The crossing has one warning and no solid hull at tier %d" % tier,
			unit.is_proxy_rendered() != near and marker.is_visible_in_tree() == near and claws.is_visible_in_tree() == near
			and not crew.is_visible_in_tree() and not unit.get_collision_layer_value(3))


func _intersects(points: PackedVector3Array, at: Vector3) -> bool:
	for i in range(0, points.size(), 3):
		if Geometry3D.segment_intersects_triangle(at + Vector3.BACK, at + Vector3.FORWARD,
				points[i], points[i + 1], points[i + 2]) != null:
			return true
	return false


func _affixes() -> void:
	var plate := _game.combat.spawn_enemy("chaser", _here + Vector3.FORWARD * 140.0, EliteAffixes.PLATED) as Enemy
	_t.check("The plated variant keeps its armour cue out of the batch", plate.is_shadow_caster_kind() and not plate.is_proxy_rendered())
	var lost := []
	var index := 0
	for id in EliteAffixes.ROWS:
		var kind: String = ["chaser", "drill_crew", "kite_drone"][index % 3]
		index += 1
		var actor := _spawn(kind)
		actor.set_lod_tier(Enemy.LodTier.FAR)
		var started := actor.is_proxy_rendered()
		var applied := EliteAffixes.apply_to_enemy(actor, id, int(EliteAffixes.row(id).biome))
		var rig := actor.elite_cue()
		if not started or not applied or actor.is_proxy_rendered() or not actor.is_shadow_caster_kind() \
				or rig == null or not rig.is_visible_in_tree() or rig.get_meta("affix_id") != id \
				or not _clears_lens(actor, rig) or not _opens_part(actor, rig.get_node_or_null("AffixCrown") as MeshInstance3D):
			lost.append(id)
	_t.check("Every affix takes its crown out of the batch before drawing", lost.is_empty(), str(lost))


func _swaps() -> void:
	var left := _spawn("hooker")
	var right := _spawn("hooker")
	left.set_lod_tier(Enemy.LodTier.FAR)
	right.set_lod_tier(Enemy.LodTier.FAR)
	var batch := _game.find_child("HordeFarProxy_hooker", true, false) as MultiMeshInstance3D
	_t.check("One batch accepts independent enamel highlights", batch.multimesh.use_colors)
	var slot := left.proxy_slot
	right.flash()
	var lit := right.crowd_tint()
	left.set_proxy_rendered(false)
	_t.check("A hit travels with the survivor into the retired slot", right.proxy_slot == slot and lit.r > 1.0)
	left.set_proxy_rendered(true)
	if DisplayServer.get_name() != "headless":
		var mm := batch.multimesh
		_t.check("A swapped slot keeps its actual per-instance paint", mm.get_instance_color(slot).is_equal_approx(lit))
		_t.check("A reused slot starts unlit", mm.get_instance_color(left.proxy_slot).is_equal_approx(Color.WHITE))


func _flash(hz: int) -> void:
	var ranks: Array[Enemy] = []
	for kind in ["chaser", "swatter", "line_cutter", "drill_crew"]:
		var unit := _spawn(kind)
		unit.set_hitstop_frozen(false)
		unit.set_lod_tier(Enemy.LodTier.FAR)
		unit.flash()
		ranks.append(unit)
	var brightest := 0.0
	for unit in ranks:
		brightest = maxf(brightest, unit.crowd_tint().r)
	_t.check("All four contacts light their own paint immediately at %d Hz" % hz,
		ranks.all(func(e): return e.is_proxy_rendered() and e.crowd_tint().r > 1.0) and brightest < 2.2)
	var guarded := FlashGuard.on
	FlashGuard.on = true
	_t.check("Photosensitive mode also softens distant hits at %d Hz" % hz,
		ranks.all(func(e): return e.crowd_tint().r < 1.35))
	FlashGuard.on = guarded
	var frame := Engine.get_physics_frames()
	var released := {}
	var peaks := {}
	for unit in ranks:
		peaks[unit] = Vector2(unit.crowd_tint().r, 0.0)
	for tick in range(1, ceili(0.20 * hz) + 1):
		for unit in ranks:
			unit.step_lod_due(1.0 / hz, frame + tick)
			if unit.crowd_tint().r > peaks[unit].x:
				peaks[unit] = Vector2(unit.crowd_tint().r, tick)
			if unit.flash_amount() <= 0.0 and not released.has(unit):
				released[unit] = tick
	var times := peaks.values().map(func(p): return p.y)
	_t.check("Adjacent impacts peak on different frames at %d Hz" % hz,
		times.max() - times.min() >= hz * 0.03, str(times))
	_t.check("Releases are staggered across the row at %d Hz" % hz,
		released.size() == ranks.size() and released.values().max() - released.values().min() > hz * 0.04, str(released.values()))
	_t.check("No stale hit returns with a distant rig at %d Hz" % hz, ranks.all(
		func(e): return e.crowd_tint() == Color.WHITE and e.flash_amount() == 0.0))


func _returned_machine() -> void:
	var unit := _spawn("chaser")
	unit.set_hitstop_frozen(false)
	unit.set_lod_tier(Enemy.LodTier.NEAR)
	unit.flash()
	var parts := unit.shader_instances()
	var glows := func(part: GeometryInstance3D) -> bool:
		var paint: Variant = part.get_instance_shader_parameter("inst_flash_albedo")
		if not paint is Vector4:
			return false
		var white: Vector4 = paint
		return white.w > 0.0
	var lit := parts.any(glows)
	var holder := unit.get_parent()
	holder.remove_child(unit)
	holder.add_child(unit)
	for tick in 60:
		await physics_frame
	var _ok := _t.check("A hit machine taken out of the tree and put back loses its white", lit and unit.flash_amount() == 0.0 and not parts.any(glows), str([lit, unit.flash_amount()]))
	var near: SpatialHash = _game.combat.spatial_hash
	near.remove(unit)
	unit.free()


func _clears_lens(body: Enemy, rig: Node3D) -> bool:
	var largest: MeshInstance3D
	var span := 0.0
	for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or part.layers == 0 or not part.is_visible_in_tree():
			continue
		var size := part.get_aabb().size.length()
		if size > span:
			largest = part
			span = size
	return _opens_part(body, largest)


func _opens_part(body: Enemy, part: MeshInstance3D) -> bool:
	if part == null or not part.is_visible_in_tree() or part.mesh == null:
		return false
	if body.shader_instances().has(part):
		return true
	var span := part.get_aabb().size.length()
	var cover := Cover.new()
	var at := part.global_transform * part.get_aabb().get_center()
	var rest := part.material_override
	cover.present([body], at + Vector3.BACK * 10.0, at + Vector3.FORWARD * 3.0, 1.2)
	var opens := cover.covers(part) and part.material_override == rest
	cover.present([body], at + Vector3.BACK * (span + 10.0), at + Vector3.BACK * (span + 1.0), 1.2)
	var closes := not cover.covers(part) and part.material_override == rest
	cover.clear()
	return opens and closes


func _lost_plate() -> void:
	var cover := Cover.new()
	var body := Enemy.new()
	body.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(body)
	var parts := []
	for at in [Vector3.BACK, Vector3.BACK * 2.0]:
		var plate := MeshInstance3D.new()
		plate.mesh = BoxMesh.new()
		plate.material_override = StandardMaterial3D.new()
		body.visual_root().add_child(plate)
		plate.position = at
		parts.append(plate)
	var eye := Vector3.BACK * 6.0
	cover.present([body], eye, Vector3.ZERO, 1.0)
	var both := cover.covers(parts[0]) and cover.covers(parts[1])
	parts[0].free()
	cover.present([body], eye, Vector3.ZERO, 1.0)
	var kept := cover.covers(parts[1])
	body.position.x = 4.0
	cover.present([body], eye, Vector3.ZERO, 1.0)
	_t.check("Dropping a plate leaves the other cutaway live and able to close", both and kept and not cover.covers(parts[1]))
	body.free()
