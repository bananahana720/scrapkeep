# smoke: solo (measures the time for a 36-enemy reaction burst)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Redline := preload("res://src/combat/redline.gd")
const Dunk := preload("res://src/combat/dunk.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const BuildSheet := preload("res://src/build/build_sheet.gd")
const ContentRegistry := preload("res://src/core/content_registry.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Palette := preload("res://src/core/palette.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const T := preload("res://tests/support/t.gd")

const BANNED := ["enemies", "foes", "refund", "recharge", "armour", "armor"]

var _t := T.new("archetype_synergies_elevation_test")
var _game
var _combat
var _player
var _source := Intent.Scripted.new()
var _booted := false
var _steps := []
var _index := 0
var _discoveries: Array = []


func _initialize() -> void:
	_check_pillar1_pure()
	_check_tables_words_and_registry()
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
	_game.events.synergy_discovered.connect(func(id, category, _first):
		if category == "build":
			_discoveries.append(id))
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_combat = _game.ctx.spawner
	_player.set_physics_process(false)
	_steps = [
		_check_archetype_kinetic_momentum,
		_check_archetype_overheat_risk_reward,
		_check_archetype_summon_trap,
		_check_journal_reload,
		_check_environment_baited_kill,
		_check_proc_depth_and_resets,
		_check_dense_proc_tick_budget,
	]


func _clear_enemies(immediate := false) -> void:
	for enemy in get_nodes_in_group("enemy"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemy")
			if immediate:
				enemy.free()
			else:
				enemy.queue_free()


func _spawn_dummy(at: Vector3, hp := 1000.0, plating := 0.0, kind := "chaser") -> Node3D:
	var e = preload("res://src/combat/chaser.gd").new()
	e.name = "W52Dummy_%d" % randi()
	_game.ctx.root.add_child(e)
	e.global_position = at
	e.hp = hp
	e.max_hp = hp
	e.plating = plating
	e.kind = kind
	e.add_to_group("enemy")
	return e


func _set_parts(part_list: Array) -> void:
	_game.ctx.run.parts.clear()
	for pid in part_list:
		_game.ctx.run.parts.append(String(pid))
	_game.build.recompute()


func _set_speed_tier(tier: int) -> void:
	var cruise: float = _player.tuning.f("cruise")
	var mult := 0.0
	match tier:
		SpeedTier.WALK:
			mult = 0.2
		SpeedTier.CRUISE:
			mult = 1.0
		SpeedTier.FAST:
			mult = 1.65
		SpeedTier.BLAZING:
			mult = 2.4
	var v := Vector3(cruise * mult, 0.0, 0.0)
	_player.state.velocity = v
	_player.state.tier = tier


func _check_pillar1_pure() -> void:
	var r := Redline.new()
	_t.check("redline off heat_ratio is 0 and not hot",
		is_equal_approx(r.value / Redline.MAX, 0.0) and not r.is_hot() and is_equal_approx(r.spend_bonus_mult(), 1.0),
		"ratio=%.2f hot=%s mult=%.2f" % [r.value / Redline.MAX, r.is_hot(), r.spend_bonus_mult()])
	r.set_mode(Redline.ON)
	_t.check("can_skim requires >= CRUISE", not r.can_skim(SpeedTier.WALK) and r.can_skim(SpeedTier.CRUISE), "")
	r.add_heat(Redline.HOT_AT)
	_t.check("redline hot accessors at HOT_AT",
		is_equal_approx(r.value / Redline.MAX, 0.5) and r.is_hot() and is_equal_approx(r.spend_bonus_mult(), Redline.HOT_SPEND_MIN_MULT)
		and is_equal_approx(BuildSheet.redline_spend_mult(r), Redline.HOT_SPEND_MIN_MULT),
		"ratio=%.2f mult=%.2f" % [r.value / Redline.MAX, r.spend_bonus_mult()])
	r.add_heat(Redline.MAX)
	_t.check("redline at MAX returns 1.75x spend bonus and positive boost refund",
		is_equal_approx(r.value / Redline.MAX, 1.0) and is_equal_approx(r.spend_bonus_mult(), Redline.REDLINE_SPEND_MULT)
		and r.skim_boost_refund() > 0.0 and r.spend_boost_refund() > 0.0,
		"mult=%.2f skim=%.2f spend=%.2f" % [r.spend_bonus_mult(), r.skim_boost_refund(), r.spend_boost_refund()])
	var d := Dunk.new()
	_t.check("dunk pressure scales with speed tier and hot redline",
		float(Dunk.cash_in_pressure(SpeedTier.WALK, false)["blast_mult"]) == 1.0
		and float(Dunk.cash_in_pressure(SpeedTier.FAST, false)["blast_mult"]) >= 1.5
		and float(Dunk.cash_in_pressure(SpeedTier.FAST, true)["blast_mult"]) >= 1.75
		and is_equal_approx(d.window_ratio(), 0.0),
		str(Dunk.cash_in_pressure(SpeedTier.FAST, true)))


func _check_tables_words_and_registry() -> void:
	_t.eq("every maker set has a single definition", Synergies.ROWS.size(), 16)
	_t.eq("base Synergies.EVOLUTIONS_W50 untouched at 3", Synergies.EVOLUTIONS_W50.size(), 3)
	_t.eq("base Synergies.all_evolutions untouched at 10", Synergies.all_evolutions().size(), 10)
	_t.check("both late maker sets in the journal", Synergies.ROWS.has_all(["slag_vent", "pack_relay"]))
	_t.eq("Synergies.EVOLUTIONS_W52 adds 2 evolutions", Synergies.EVOLUTIONS_W52.size(), 2)
	_t.eq("Synergies.all_evolutions_w52 totals 12", Synergies.all_evolutions_w52().size(), 12)
	var evo_probs := Synergies.evolution_problems(Synergies.all_evolutions_w52(), Synergies.all_evolved_from_w52(), Parts.has)
	_t.eq("all 12 evolutions disjoint and valid", evo_probs, [])
	var bad_evos := Synergies.all_evolutions_w52().duplicate(true)
	bad_evos["dup_evo"] = ["slag_furnace", "cap_relay"]
	_t.check("planted negative control: duplicate evolution ingredient caught",
		not Synergies.evolution_problems(bad_evos, Synergies.all_evolved_from_w52(), Parts.has).is_empty(), "")
	for key in ["slag_vent", "pack_relay"]:
		var row: Dictionary = Synergies.ROWS[key]
		var name_w := WordBudget.words_in(String(row["name"]))
		var text_w := WordBudget.words_in(String(row["text"]))
		var col: Color = row["color"]
		_t.check("W52 synergy %s word budget and non-HAZARD color" % key,
			name_w >= 1 and name_w <= 3 and text_w >= 1 and text_w <= 18 and not col.is_equal_approx(Palette.HAZARD),
			"name=%d text=%d" % [name_w, text_w])
		var lower := (String(row["name"]) + " " + String(row["text"])).to_lower()
		for bad in BANNED:
			_t.check("W52 synergy %s avoids banned word %s" % [key, bad], not lower.contains(bad), lower)
	for evo_id in Synergies.EVOLUTIONS_W52:
		_t.check("W52 evolution part exists: %s" % evo_id, Parts.has(evo_id), evo_id)
		var ed: Resource = Parts.def(evo_id)
		var syn_id := Synergies.evolution_of(evo_id)
		var syn_name := String(Synergies.row(syn_id).get("name", ""))
		_t.check("W52 evolution %s word caps and origin line" % evo_id,
			ed != null and WordBudget.words_in(Parts.display_name(evo_id)) <= 3
			and WordBudget.words_in(String(ed.verb)) <= 6 and WordBudget.words_in(String(ed.text)) <= 18
			and String(ed.text).ends_with("From %s." % syn_name),
			"%s | %s" % [ed.verb if ed != null else "", ed.text if ed != null else ""])
	_t.eq("furnace_core ready on pair", Synergies.evolutions_ready(["slag_furnace", "barbed_reel"]), ["furnace_core"])
	_t.eq("command_grid ready on pair", Synergies.evolutions_ready(["cap_relay", "overcharge_coil"]), ["command_grid"])
	_t.eq("planted control: single part wakes neither W52 synergy",
		Synergies.active(Parts.maker_counts(["slag_furnace"]), ["slag_furnace"]), [])
	_t.eq("planted control: single part readies no evolution",
		Synergies.evolutions_ready(["cap_relay"]), [])
	var sheet: RefCounted = BuildSheet.from_parts(["slag_furnace", "barbed_reel", "furnace_core"])
	_t.check("BuildSheet folds W52 synergies and evolutions",
		sheet.synergies.has("slag_vent") and Synergies.evolved_live("furnace_core", sheet.parts)
		and "slag_vent" in sheet.transformers, str(sheet.synergies))
	# Structural/reference/reachability validation across all tables; GOLDEN_HASHES are pinned by fold_registry.
	var reg_issues := ContentRegistry.validate(ContentRegistry.snapshot(), false)
	_t.eq("ContentRegistry.validate reports 0 issues", reg_issues, [])


func _check_archetype_kinetic_momentum() -> void:
	_clear_enemies()
	_combat._start_attempt()
	_combat.heft_override = 1.0
	var centre: Vector3 = _player.ball_position()
	var e1 := _spawn_dummy(centre + Vector3(3.0, 0.0, 0.0), 1000.0)
	var e2 := _spawn_dummy(centre + Vector3(5.0, 0.0, 1.0), 1000.0)
	var e3 := _spawn_dummy(centre + Vector3(5.0, 0.0, -1.0), 1000.0)

	_set_parts([])
	_player.redline.set_mode(Redline.OFF)
	_set_speed_tier(SpeedTier.WALK)
	var hp_base0: float = float(e1.hp) + float(e2.hp) + float(e3.hp)
	_combat.strike(e1, "stomp", 25.0)
	_combat._step_deferred_procs()
	var baseline_dealt: float = hp_base0 - (float(e1.hp) + float(e2.hp) + float(e3.hp))

	_set_parts(["rivet_plating", "tread_plating"])
	_player.redline.set_mode(Redline.ON)
	_player.redline.value = Redline.HOT_AT
	_set_speed_tier(SpeedTier.BLAZING)
	_player.state.boost_cooldown = 2.0
	_player.redline.skim(SpeedTier.BLAZING, centre)
	var cd_after_skim: float = _player.state.boost_cooldown
	_player.dunk.store(40.0, "slam", "runner_gunner", Palette.AMBER)
	var hp_kin0: float = float(e1.hp) + float(e2.hp) + float(e3.hp)
	_player.smash_landing = e1
	_combat.strike(e1, "stomp", 25.0)
	_player.smash_landing = null
	_combat._step_deferred_procs()
	var cd_after_dunk: float = _player.state.boost_cooldown
	var kinetic_dealt: float = hp_kin0 - (float(e1.hp) + float(e2.hp) + float(e3.hp))
	var ratio: float = kinetic_dealt / maxf(1.0, baseline_dealt)
	_t.check("Archetype 1 Kinetic/Momentum >= 1.5x compound output over flat baseline",
		ratio >= 1.5 and cd_after_skim < 2.0 and cd_after_dunk < cd_after_skim,
		"baseline=%.1f kinetic=%.1f ratio=%.2fx cd=%.2f->%.2f" % [baseline_dealt, kinetic_dealt, ratio, cd_after_skim, cd_after_dunk])


func _check_archetype_overheat_risk_reward() -> void:
	_clear_enemies()
	_combat._start_attempt()
	_combat.heft_override = 1.0
	var centre: Vector3 = _player.ball_position()
	var e1 := _spawn_dummy(centre + Vector3(3.0, 0.0, 0.0), 2000.0)
	var e2 := _spawn_dummy(centre + Vector3(5.0, 0.0, 1.5), 2000.0)
	var e3 := _spawn_dummy(centre + Vector3(5.0, 0.0, -1.5), 2000.0)

	_set_parts([])
	_player.redline.set_mode(Redline.ON)
	_player.redline.value = Redline.HOT_AT
	_set_speed_tier(SpeedTier.FAST)
	var hp_base0: float = float(e1.hp) + float(e2.hp) + float(e3.hp)
	_combat.strike(e1, "ram", 30.0)
	_player.redline.value = Redline.MAX
	_player.redline.spend("ram", e1.global_position, 30.0)
	_combat._step_deferred_procs()
	var baseline_dealt: float = hp_base0 - (float(e1.hp) + float(e2.hp) + float(e3.hp))

	_set_parts([])
	_game.ctx.run.add_part("slag_furnace", "gate")
	_game.ctx.run.add_part("barbed_reel", "gate")
	_t.eq("Slag Vent has one named build entry", _game.codex.entries("build").filter(func(c): return c["id"] == "slag_vent" and c["name"] == "Slag Vent").size(), 1)
	_t.check("Slag Vent waits for its first use", not _game.codex.known("slag_vent"), str(_game.codex.discovered()))
	_t.check("furnace_core auto-granted when slag_furnace + barbed_reel acquired",
		"furnace_core" in _game.ctx.run.parts and _game.build.has_transformer("slag_vent")
		and Synergies.evolved_live("furnace_core", _game.ctx.run.parts), str(_game.ctx.run.parts))

	_combat.reset_w52_telemetry()
	_combat._slag_vent_ready_at = -INF
	_player.redline.set_mode(Redline.ON)
	_player.redline.value = Redline.HOT_AT + 20.0
	_set_speed_tier(SpeedTier.BLAZING)
	_combat.apply_heat(e1, e1.global_position)
	_combat.apply_heat(e2, e2.global_position)
	_player.state.boost_cooldown = 2.0
	var hp_oh0: float = float(e1.hp) + float(e2.hp) + float(e3.hp)
	_combat.strike(e1, "ram", 30.0)
	_combat._step_deferred_procs()
	_player.redline.value = Redline.MAX
	_player.redline.spend("ram", e1.global_position, 30.0)
	_combat._step_deferred_procs()
	_t.eq("Slag Vent discovered once by combat", _discoveries.count("slag_vent"), 1)
	var overheat_dealt: float = hp_oh0 - (float(e1.hp) + float(e2.hp) + float(e3.hp))
	var ratio: float = overheat_dealt / maxf(1.0, baseline_dealt)
	_t.check("Archetype 2 Overheat/Risk-Reward >= 1.5x compound output + boost recovery",
		ratio >= 1.5 and _combat.w52_proc_count("slag_vent") >= 1
		and _combat.w52_proc_count("furnace_core") >= 1 and _player.state.boost_cooldown < 1.0,
		"baseline=%.1f overheat=%.1f ratio=%.2fx cd=%.2f" % [baseline_dealt, overheat_dealt, ratio, _player.state.boost_cooldown])


func _check_archetype_summon_trap() -> void:
	_clear_enemies()
	_combat._start_attempt()
	_combat.heft_override = 1.0
	var centre: Vector3 = _player.ball_position()
	var e1 := _spawn_dummy(centre + Vector3(4.0, 0.0, 0.0), 2000.0)
	var e2 := _spawn_dummy(centre + Vector3(7.0, 0.0, 1.5), 2000.0)
	var wreck_src := _spawn_dummy(centre + Vector3(2.0, 0.0, 2.0), 100.0)
	_combat.ally_husks.record_wreck(wreck_src)
	wreck_src.remove_from_group("enemy")
	wreck_src.queue_free()
	var raised: Array = _combat.ally_husks.raise_in_radius(centre, 10.0)
	_t.check("raised ally_husk unit for Summon/Trap test", raised.size() == 1, "raised=%d" % raised.size())
	var husk = raised[0]

	_set_parts([])
	var hp_base0: float = float(e1.hp) + float(e2.hp)
	_combat.ally_husk_hit(husk, e1, husk.effective_damage(), husk.global_position, 0)
	_combat._detonate({"pos": e1.global_position, "radius": 5.0, "damage": 20.0, "crit": false, "_source": "weapon"})
	_combat._step_deferred_procs()
	var baseline_dealt: float = hp_base0 - (float(e1.hp) + float(e2.hp))

	_set_parts([])
	_game.ctx.run.add_part("cap_relay", "gate")
	_game.ctx.run.add_part("overcharge_coil", "gate")
	_t.eq("Pack Relay has one named build entry", _game.codex.entries("build").filter(func(c): return c["id"] == "pack_relay" and c["name"] == "Pack Relay").size(), 1)
	_t.check("Pack Relay waits for its first use", not _game.codex.known("pack_relay"), str(_game.codex.discovered()))
	_t.check("command_grid auto-granted when cap_relay + overcharge_coil acquired",
		"command_grid" in _game.ctx.run.parts and _game.build.has_transformer("pack_relay")
		and Synergies.evolved_live("command_grid", _game.ctx.run.parts), str(_game.ctx.run.parts))

	_game.ctx.run.companion = {"id": "spil9", "sockets": ["primer_coil"]}
	_combat._sentry = {"at": centre + Vector3(1.5, 0.0, -2.0), "left": 8.0, "next": 2.0, "id": 1}
	var sticky_charge := {"pos": e1.global_position + Vector3(0.5, 0.0, 0.5), "radius": 5.0, "damage": 20.0, "crit": false, "_source": "weapon"}
	_combat.sticky.charges.append(sticky_charge)
	_combat.reset_w52_telemetry()
	var hp_sum0: float = float(e1.hp) + float(e2.hp)
	_combat.ally_husk_hit(husk, e1, husk.effective_damage(), husk.global_position, 0)
	_combat._step_deferred_procs()
	var overclocked_after: bool = _combat.ally_husks.has_overclocked()
	var sticky_boosted: bool = bool(sticky_charge.get("relay_overclock", false))
	_combat.sticky.charges.erase(sticky_charge)
	_combat._detonate(sticky_charge)
	_combat._step_deferred_procs()
	_t.eq("Pack Relay discovered once by combat", _discoveries.count("pack_relay"), 1)
	var summon_dealt: float = hp_sum0 - (float(e1.hp) + float(e2.hp))
	var ratio: float = summon_dealt / maxf(1.0, baseline_dealt)
	_t.check("Archetype 3 Summon/Trap >= 1.5x compound output + shared overclock",
		ratio >= 1.5 and overclocked_after and sticky_boosted
		and _combat.w52_proc_count("command_grid") >= 1,
		"baseline=%.1f summon=%.1f ratio=%.2fx overclock=%s sticky=%s" % [baseline_dealt, summon_dealt, ratio, overclocked_after, sticky_boosted])


func _check_journal_reload() -> void:
	_game.codex.flush_pending_io()
	var reader := preload("res://src/core/codex.gd").new()
	reader.setup(_game.events, _game.run, _game.flow, _game.storage_dir)
	for id in ["slag_vent", "pack_relay"]:
		_t.eq("%s saved once after first use" % id, reader.discovered().count(id), 1)
	_t.check("no unrelated discovery on reload", not reader.known("linked_spiral"), str(reader.discovered()))
	reader.free()


func _check_environment_baited_kill() -> void:
	_clear_enemies()
	_combat._start_attempt()
	_combat.heft_override = 1.0
	var centre: Vector3 = _player.ball_position()
	var e1 := _spawn_dummy(centre + Vector3(3.0, 0.0, 0.0), 500.0)
	_set_parts(["slag_furnace", "barbed_reel"])
	_player.redline.set_mode(Redline.ON)
	_player.redline.value = 10.0
	_player.state.boost_cooldown = 2.0
	_combat.reset_w52_telemetry()
	var hp0: float = e1.hp
	_game.ctx.events.environment_baited_kill.emit(centre + Vector3(1.5, 0.0, 0.0), "works_surge")
	_combat._step_deferred_procs()
	_t.check("environment_baited_kill triggers Depth-1 combat proc, boost refund, and heat",
		_combat.w52_proc_count("environment_baited_kill") == 1 and e1.hp < hp0
		and _player.state.boost_cooldown < 2.0 and _player.redline.value > 10.0,
		"procs=%d hp=%.1f->%.1f cd=%.2f heat=%.1f" % [_combat.w52_proc_count("environment_baited_kill"), hp0, e1.hp, _player.state.boost_cooldown, _player.redline.value])


func _check_proc_depth_and_resets() -> void:
	_clear_enemies()
	_combat._start_attempt()
	_set_parts(["slag_furnace", "barbed_reel", "furnace_core", "cap_relay", "overcharge_coil", "command_grid"])
	_combat.reset_w52_telemetry()
	var centre: Vector3 = _player.ball_position()
	var e1 := _spawn_dummy(centre + Vector3(3.0, 0.0, 0.0), 2000.0)
	var e2 := _spawn_dummy(centre + Vector3(4.5, 0.0, 1.0), 2000.0)
	_player.redline.set_mode(Redline.ON)
	_player.redline.value = Redline.MAX
	_set_speed_tier(SpeedTier.BLAZING)
	_combat.apply_heat(e1, e1.global_position)
	_combat.strike(e1, "ram", 30.0)
	_player.redline.spend("ram", e1.global_position, 30.0)
	_combat.trigger_pack_relay(centre, "stress", [e1, e2])
	_game.ctx.events.environment_baited_kill.emit(centre + Vector3(2.0, 0.0, 0.0), "hazard")
	_combat._step_deferred_procs()
	_t.check("ProcDepthOne holds under combined W52 bursts (depth <= 1, clean queue)",
		_combat.max_w52_proc_depth == 1 and _combat._deferred_procs.is_empty() and not _combat._in_w52_proc,
		"max_depth=%d queued=%d in_proc=%s" % [_combat.max_w52_proc_depth, _combat._deferred_procs.size(), _combat._in_w52_proc])
	_combat._on_player_died()
	_t.check("death cleanup clears W52 proc state cleanly",
		not _combat._in_w52_proc and _combat._w52_proc_depth == 0 and _combat._deferred_procs.is_empty(), "")


static func _time_scale() -> float:
	var raw := OS.get_environment("SMOKE_TIME_SCALE")
	if raw.is_valid_float():
		return clampf(float(raw), 1.0, 4.0)
	return 1.0


func _check_dense_proc_tick_budget() -> void:
	_clear_enemies()
	_combat._start_attempt()
	_combat.heft_override = 1.0
	_set_parts(["slag_furnace", "barbed_reel", "furnace_core", "cap_relay", "overcharge_coil", "command_grid"])
	_game.ctx.run.companion = {"id": "spil9", "sockets": ["primer_coil"]}
	var centre: Vector3 = _player.ball_position()
	var cluster: Array = []
	for i in 36:
		var angle := TAU * float(i) / 36.0
		var ring := 3.5 + float(i % 6) * 2.2
		cluster.append(_spawn_dummy(centre + Vector3(cos(angle) * ring, 0.0, sin(angle) * ring), 5000.0))
	for i in 12:
		_combat.apply_heat(cluster[i], (cluster[i] as Node3D).global_position)
	_player.redline.set_mode(Redline.ON)
	_player.redline.value = Redline.MAX
	_set_speed_tier(SpeedTier.BLAZING)
	_combat._sentry = {"at": centre + Vector3(2.0, 0.0, 0.0), "left": 8.0, "next": 0.5, "id": 1}
	var rounds := 10
	var t0 := SimClock.msec()
	for r in rounds:
		_combat._clock += 1.0
		_player.redline.value = Redline.MAX
		_combat.strike(cluster[0], "ram", 30.0)
		_player.redline.spend("ram", centre, 30.0)
		_combat._step_pack_relay(cluster)
		_combat._step_deferred_procs()
	var elapsed_ms := float(SimClock.msec() - t0) / float(rounds)
	var budget_ms := 16.0 * _time_scale()
	_t.check("dense 36-enemy multi-archetype proc tick stays within 60 fps frame budget",
		elapsed_ms < budget_ms and _combat.max_w52_proc_depth <= 1,
		"elapsed=%.3f ms/tick budget=%.1f ms over %d rounds max_depth=%d" % [elapsed_ms, budget_ms, rounds, _combat.max_w52_proc_depth])
