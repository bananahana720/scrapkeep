extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const BuildSheet := preload("res://src/build/build_sheet.gd")
const StatCache := preload("res://src/build/stat_cache.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const BuffLedger := preload("res://src/core/buff_ledger.gd")
const Palette := preload("res://src/core/palette.gd")
const Redline := preload("res://src/combat/redline.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("experience_first_combat_builds_test")
var _game
var _combat
var _player
var _source := Intent.Scripted.new()
var _booted := false
var _steps: Array = []
var _index := 0


func _initialize() -> void:
	_check_synergies_and_partner_bait()
	_check_stat_cache_folding()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	if not _booted:
		_boot()
		return false
	if _index >= _steps.size():
		_clear_enemies(true)
		_game.free()
		quit(_t.verdict())
		return true
	_steps[_index].call()
	_index += 1
	return false


func _boot() -> void:
	_booted = true
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_combat = _game.ctx.spawner
	_player.set_physics_process(false)
	_steps = [
		_check_pack_relay_nixie_buff,
		_check_reward_ceremony_w52_safe,
		_check_baited_kill_tether_and_payoff,
		_check_elite_affix_sculpted_silhouettes,
	]


func _clear_enemies(immediate := false) -> void:
	for enemy in get_nodes_in_group("enemy"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemy")
			if immediate:
				enemy.free()
			else:
				enemy.queue_free()


func _spawn_dummy(at: Vector3, hp := 1000.0) -> Node3D:
	var e = preload("res://src/combat/chaser.gd").new()
	e.name = "XpFirstDummy_%d" % randi()
	_game.ctx.root.add_child(e)
	e.global_position = at
	e.hp = hp
	e.max_hp = hp
	e.plating = 0.0
	e.kind = "chaser"
	e.add_to_group("enemy")
	return e


func _set_parts(part_list: Array) -> void:
	_game.ctx.run.parts.clear()
	for pid in part_list:
		_game.ctx.run.parts.append(String(pid))
	_game.build.recompute()


func _maker_label(maker: String) -> String:
	return String(MakerSets.SETS.get(maker, {}).get("name", maker))


func _check_synergies_and_partner_bait() -> void:
	var saved_table = Synergies.table
	Synergies.table = null
	_t.eq("all sixteen maker sets", Synergies.ROWS.size(), 16)
	_t.eq("Synergies.all_evolutions size pinned at 10", Synergies.all_evolutions().size(), 10)
	_t.eq("Synergies.all_evolutions_w52 size is 12", Synergies.all_evolutions_w52().size(), 12)
	var all_decls := Synergies.declarations(_maker_label)
	var all_ids := all_decls.map(func(c): return String(c["id"]))
	_t.eq("every set declares exactly one card", all_ids, Synergies.ROWS.keys())
	_t.check("the journal includes Slag Vent and Pack Relay",
		all_decls.size() == 16 and "slag_vent" in all_ids and "pack_relay" in all_ids,
		"size=%d ids=%s" % [all_decls.size(), all_ids])
	for trick_id in ["slag_vent", "pack_relay"]:
		var call := Synergies.callout(trick_id)
		_t.check("Synergies.callout resolves W52 %s with 3 words" % trick_id,
			not call.is_empty() and WordBudget.words_in(String(call.get("words", ""))) == 3
			and Parts.has(String(call.get("a", ""))) and Parts.has(String(call.get("b", ""))),
			str(call))
	var pool := ["barbed_reel", "slag_furnace", "overcharge_coil", "cap_relay", "hot_rivets"]
	_t.eq("completing_archetype_part baits barbed_reel for furnace_core",
		Parts.completing_archetype_part(["cross_split", "slag_furnace"], pool), "barbed_reel")
	_t.eq("completing_archetype_part baits slag_furnace for furnace_core",
		Parts.completing_archetype_part(["cross_split", "barbed_reel"], pool), "slag_furnace")
	_t.eq("completing_archetype_part baits overcharge_coil for command_grid",
		Parts.completing_archetype_part(["frost_barb", "cap_relay"], pool), "overcharge_coil")
	_t.eq("completing_archetype_part baits cap_relay for command_grid",
		Parts.completing_archetype_part(["frost_barb", "overcharge_coil"], pool), "cap_relay")
	_t.eq("planted control: completed furnace_core stops baiting its ingredients",
		Parts.completing_archetype_part(["cross_split", "slag_furnace", "barbed_reel", "furnace_core"], ["barbed_reel", "slag_furnace"]),
		"")
	Synergies.table = saved_table


func _check_stat_cache_folding() -> void:
	var cache := StatCache.new()
	var slag_held := ["slag_furnace", "barbed_reel", "furnace_core"]
	var slag_sheet := cache.sync(slag_held)
	var slag_ref := BuildSheet.from_parts(slag_held)
	_t.check("StatCache folds slag_vent transformers, dials, and synergies",
		slag_sheet.synergies.has("slag_vent")
		and "slag_vent" in slag_sheet.transformers
		and is_equal_approx(slag_sheet.dial("redline_shatter"), 1.75)
		and var_to_str(slag_sheet.synergies) == var_to_str(slag_ref.synergies)
		and var_to_str(slag_sheet.transformers) == var_to_str(slag_ref.transformers)
		and var_to_str(slag_sheet.dials) == var_to_str(slag_ref.dials),
		"synergies=%s trans=%s dials=%s" % [slag_sheet.synergies, slag_sheet.transformers, slag_sheet.dials])
	var dropped_slag := cache.sync(["slag_furnace", "furnace_core"])
	_t.check("StatCache drops slag_vent and furnace_core when ingredient leaves",
		not dropped_slag.synergies.has("slag_vent")
		and not "slag_vent" in dropped_slag.transformers
		and not Synergies.evolved_live("furnace_core", dropped_slag.parts),
		"synergies=%s trans=%s" % [dropped_slag.synergies, dropped_slag.transformers])
	var relay_held := ["cap_relay", "overcharge_coil", "command_grid"]
	var relay_sheet := cache.sync(relay_held)
	var relay_ref := BuildSheet.from_parts(relay_held)
	_t.check("StatCache folds pack_relay transformers, dials, and synergies",
		relay_sheet.synergies.has("pack_relay")
		and "pack_relay" in relay_sheet.transformers
		and is_equal_approx(relay_sheet.dial("relay_tether_mult"), 1.65)
		and is_equal_approx(relay_sheet.dial("relay_overclock_s"), 3.0)
		and var_to_str(relay_sheet.synergies) == var_to_str(relay_ref.synergies)
		and var_to_str(relay_sheet.dials) == var_to_str(relay_ref.dials),
		"synergies=%s dials=%s" % [relay_sheet.synergies, relay_sheet.dials])


func _check_pack_relay_nixie_buff() -> void:
	_clear_enemies()
	_combat._start_attempt()
	var centre: Vector3 = _player.ball_position()
	var foe := _spawn_dummy(centre + Vector3(4.0, 0.0, 0.0), 1000.0)
	_set_parts([])
	_game.ctx.buffs.clear()
	var dry_hits: int = _combat.trigger_pack_relay(centre, "test", [foe])
	_t.check("planted control: trigger_pack_relay without pack_relay posts no NixieRail buff",
		dry_hits == 0 and _game.ctx.buffs.active_rows(4).is_empty(),
		"hits=%d rows=%s" % [dry_hits, _game.ctx.buffs.active_rows(4)])
	_set_parts(["cap_relay", "overcharge_coil"])
	_combat.trigger_pack_relay(centre, "test", [foe])
	var rows: Array = _game.ctx.buffs.active_rows(4)
	var found: Dictionary = {}
	for row in rows:
		if String(row.get("id", "")) == "pack_relay_overclock":
			found = row
			break
	_t.check("trigger_pack_relay posts amber chain timer row to BuffLedger for NixieRail",
		not found.is_empty()
		and String(found.get("icon", "")) == "chain"
		and (found.get("tone", Color.BLACK) as Color).is_equal_approx(Palette.AMBER)
		and String(found.get("kind", "")) == BuffLedger.KIND_TIMER
		and is_equal_approx(float(found.get("duration_s", 0.0)), 3.0),
		str(found))
	_game.ctx.buffs.clear()


func _check_reward_ceremony_w52_safe() -> void:
	_set_parts(["slag_furnace", "barbed_reel"])
	var ceremony = _game.presentation.get("ceremony")
	var find: Dictionary = ceremony.find_of("barbed_reel", "gate") if ceremony != null else {}
	_t.check("RewardCeremony.find_of handles W52 synergy parts without error",
		ceremony != null and String(find.get("part", "")) == "barbed_reel"
		and String(find.get("partner", "")) == "slag_furnace"
		and String(find.get("link", "")) == "lit",
		str(find))


func _check_baited_kill_tether_and_payoff() -> void:
	_clear_enemies()
	_combat._start_attempt()
	_combat.heft_override = 1.0
	var centre: Vector3 = _player.ball_position()
	var foe := _spawn_dummy(centre + Vector3(3.0, 0.0, 0.0), 500.0)
	_set_parts([])
	_player.redline.set_mode(Redline.OFF)
	_player.state.boost_cooldown = 2.0
	_combat.effects.clear()
	_combat.reset_w52_telemetry()
	_game.ctx.events.environment_baited_kill.emit(centre + Vector3(2.0, 0.0, 0.0), "works_surge")
	_t.check("planted control: baited kill without synergy or redline emits 0 procs and 0 marks",
		_combat.w52_proc_count("environment_baited_kill") == 0
		and is_equal_approx(_player.state.boost_cooldown, 2.0)
		and _combat.effects.live_mark_count() == 0,
		"procs=%d cd=%.2f marks=%d" % [_combat.w52_proc_count("environment_baited_kill"), _player.state.boost_cooldown, _combat.effects.live_mark_count()])

	_set_parts(["slag_furnace", "barbed_reel"])
	_player.redline.set_mode(Redline.ON)
	_player.redline.value = 10.0
	_player.state.boost_cooldown = 2.0
	_combat.effects.clear()
	_combat.reset_w52_telemetry()
	var hp0: float = foe.hp
	_game.ctx.events.environment_baited_kill.emit(centre + Vector3(2.0, 0.0, 0.0), "works_surge")
	_combat._step_deferred_procs()
	_t.check("environment_baited_kill refunds boost, deals splash, keeps ProcDepthOne",
		_combat.w52_proc_count("environment_baited_kill") == 1
		and _combat.max_w52_proc_depth == 1
		and _player.state.boost_cooldown < 1.5
		and foe.hp < hp0
		and _combat.effects.live_mark_count() >= 2,
		"procs=%d depth=%d cd=%.2f hp=%.1f->%.1f marks=%d" % [
			_combat.w52_proc_count("environment_baited_kill"),
			_combat.max_w52_proc_depth,
			_player.state.boost_cooldown,
			hp0, foe.hp,
			_combat.effects.live_mark_count()])
	_combat.effects.clear()
	_game.ctx.events.environment_baited_kill.emit(centre + Vector3(40.0, 0.0, 0.0), "works_surge")
	_t.eq("baited kill with no splash targets still draws both ring and arc return tether",
		_combat.effects.live_mark_count(), 2)
	_combat.heft_override = -1.0


func _check_elite_affix_sculpted_silhouettes() -> void:
	_clear_enemies()
	var ball: Vector3 = _player.ball_position()
	var at: Vector3 = _game.ctx.terrain.drop_point(ball.x + 8.0, ball.z, 1.8)
	var signatures := {}
	var boxes := {}
	var brute = _combat.spawn_enemy("plated_brute", at)
	for affix_id in EliteAffixes.ROWS:
		var row := EliteAffixes.row(affix_id)
		var mounted := EliteAffixes.apply_to_enemy(brute, affix_id, row.biome)
		var cue: Node3D = brute.elite_cue()
		var rigs: Array = brute.visual_root().find_children("EliteAffix*", "Node3D", false, false)
		_t.check("one rig for %s on re-equip" % affix_id, mounted and rigs == [cue], str(rigs))
		var crown := cue.get_node_or_null("AffixCrown") as MeshInstance3D
		var badge := cue.get_node_or_null("ShapeCarrier") as Label3D
		var mesh := crown.mesh as ArrayMesh if crown != null else null
		var total_verts := 0
		var verts_all := PackedVector3Array()
		if mesh != null:
			for s in mesh.get_surface_count():
				total_verts += mesh.surface_get_array_len(s)
				verts_all.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		_t.check("multi-material bolted attachment (<=3 surfaces), the crown of every elite and a separate floor ring for " + affix_id,
			cue.get_meta("affix_id", "") == affix_id and mesh != null and mesh.get_surface_count() >= 1 and mesh.get_surface_count() <= 3
			and total_verts >= 48 and cue.find_children("*", "MeshInstance3D", true, false).size() == 3 and crown.has_node("EliteMark"),
			str(cue))
		if mesh == null:
			return
		var aabb := mesh.get_aabb()
		_t.check("solid silhouette for " + affix_id, aabb.size[aabb.size.min_axis_index()] > 0.1, str(aabb))
		_t.check("resting equipment needs no label for " + affix_id,
			badge != null and badge.fixed_size and not badge.visible and badge.text == row.caption, str(badge))
		EliteAffixes.step_affix_rig(cue, 0.1, 1.0)
		_t.check("warning clears the moving crown for " + affix_id,
			badge.visible and badge.position.y > (crown.transform * aabb).end.y + 0.25, str(badge.position))
		signatures[hash(verts_all)] = affix_id
		boxes[affix_id] = aabb
	_t.eq("each elite has unique geometry", signatures.size(), EliteAffixes.ROWS.size())
	_t.check("rail dorsal lance is narrow and long fore-to-aft",
		(boxes["rail"] as AABB).size.x < 0.6 and (boxes["rail"] as AABB).size.z > 1.5,
		str(boxes["rail"]))
	_t.check("stamp hammerhead projects forward (+Z) and wide",
		(boxes["stamp"] as AABB).end.z > 0.7 and (boxes["stamp"] as AABB).size.x > 1.0,
		str(boxes["stamp"]))
	_t.check("rearblast cowling flares wide aft (-Z)",
		(boxes["rearblast"] as AABB).position.z < -0.9 and (boxes["rearblast"] as AABB).size.x > 1.2,
		str(boxes["rearblast"]))
	_t.check("arc_fence twin spires are tall and wide",
		(boxes["arc_fence"] as AABB).size.y > 1.0 and (boxes["arc_fence"] as AABB).size.x > 1.3,
		str(boxes["arc_fence"]))
	_t.check("slag_wake twin exhausts rake aft (-Z)",
		(boxes["slag_wake"] as AABB).position.z < -0.5 and (boxes["slag_wake"] as AABB).size.x > 1.0,
		str(boxes["slag_wake"]))
	brute.apply_elite_cue("")
	_t.check("planted control: empty affix clears elite cue", brute.elite_cue() == null, "")
	brute.free()
