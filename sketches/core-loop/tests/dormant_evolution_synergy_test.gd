extends SceneTree

# Behavioral proof that dormant evolved parts never lend tags, shot bits, or IDs to
# cross-system synergies across slow, indexed, ItemEffects, and HUD readout paths,
# while ordinary items, active recipes, reacquires, duplicates, and context stay intact.

const Synergies := preload("res://src/build/synergies.gd")
const ItemEffects := preload("res://src/build/item_effects.gd")
const BuildReadout := preload("res://src/ui/build_readout.gd")
const T := preload("res://tests/support/t.gd")

const COMPANIONS := [
	[],
	["chain_arc"],
	["relay_convergence"],
	["long_spool"],
	["rivet_plating"],
	["tread_plating"],
	["slag_rounds"],
	["debt_collector"],
]

const CONTEXTS := [
	{},
	{"has_husk": true},
	{"heft_class": 2},
	{"has_pull": true},
	{"has_burden": true},
]

var _t := T.new("dormant_evolution_synergy_test")
var _cross_ids: Array = []
var _info: Callable
var _fx: RefCounted


func _initialize() -> void:
	_cross_ids = Synergies.cross_system_ids(true)
	_info = Callable(ItemEffects, "part_synergy_info")
	_fx = ItemEffects.new(null)
	_check_storm_mast_and_grapeshot()
	_check_active_recipe_and_id_matches()
	_check_context_and_ordinary_items()
	_check_generated_dormancy_sweep()
	_check_seeded_inventory_walk()
	quit(_t.verdict())


func _active_slow(held: Array, context: Dictionary) -> Array:
	var out: Array = []
	for id in _cross_ids:
		if Synergies.cross_system_awake(String(id), held, _info, context):
			out.append(id)
	return out


func _active_fx_for(held: Array, context: Dictionary) -> Array:
	var out: Array = []
	for id in _cross_ids:
		if _fx.has_cross_synergy_for(String(id), held, context):
			out.append(id)
	return out


func _active_fx_refreshed(held: Array, context: Dictionary) -> Array:
	var fresh := ItemEffects.new(null)
	fresh.refresh(held)
	var list := fresh.cross_synergies(context)
	for id in _cross_ids:
		var want: bool = id in list
		if fresh.has_cross_synergy(String(id), context) != want:
			return ["MISMATCH:" + String(id)]
	return list


func _active_hud(held: Array, context: Dictionary) -> Array:
	var rows: Array = BuildReadout.describe(held, context).get("cross_synergies", [])
	var out: Array = []
	for row in rows:
		out.append(String(row.get("id", "")))
	return out


func _check_parity(held: Array, context: Dictionary, check_hud := true) -> Dictionary:
	var slow := _active_slow(held, context)
	var indexed := Synergies.cross_system_active(held, _info, context)
	var fx_for := _active_fx_for(held, context)
	var fx_ref := _active_fx_refreshed(held, context)
	var ok := slow == indexed and slow == fx_for and slow == fx_ref
	var detail := "slow=%s indexed=%s fx_for=%s fx_ref=%s" % [slow, indexed, fx_for, fx_ref]
	if check_hud:
		var hud := _active_hud(held, context)
		ok = ok and slow == hud
		detail += " hud=%s" % [hud]
	return {"ok": ok, "active": slow, "detail": detail}


func _check_storm_mast_and_grapeshot() -> void:
	# Concrete case 1: storm_mast (focus_lens + live_line) -> pendulum_tesla (anchor + arc).
	var held: Array = ["focus_lens", "live_line", "storm_mast"]
	var p := _check_parity(held, {})
	_t.check("active storm_mast wakes pendulum_tesla on all paths",
		p["ok"] and "pendulum_tesla" in p["active"] and _fx.evolved_live_for("storm_mast", held), p["detail"])

	# Scrap focus_lens in-place -> storm_mast dormant, cannot lend anchor/pull.
	held.erase("focus_lens")
	p = _check_parity(held, {})
	_t.check("scrapping focus_lens puts storm_mast dormant and drops pendulum_tesla",
		p["ok"] and not "pendulum_tesla" in p["active"] and not _fx.evolved_live_for("storm_mast", held), p["detail"])

	# Duplicate dormant storm_mast and duplicate remaining ingredient stay dormant.
	p = _check_parity(["live_line", "live_line", "storm_mast", "storm_mast"], {})
	_t.check("duplicate dormant storm_mast never wakes pendulum_tesla",
		p["ok"] and not "pendulum_tesla" in p["active"], p["detail"])

	# Scrap live_line instead -> storm_mast cannot lend arc to pendulum_tesla or ghost_conductor,
	# while live ordinary focus_lens still supplies pull to gravity_ledger under mass context.
	var only_focus: Array = ["focus_lens", "storm_mast"]
	var p_pt := _check_parity(only_focus, {})
	var p_gc := _check_parity(only_focus, {"has_husk": true})
	var p_gl := _check_parity(only_focus, {"heft_class": 2})
	_t.check("scrapping live_line drops pendulum_tesla and ghost_conductor while retaining focus_lens gravity_ledger",
		p_pt["ok"] and not "pendulum_tesla" in p_pt["active"]
		and p_gc["ok"] and not "ghost_conductor" in p_gc["active"]
		and p_gl["ok"] and "gravity_ledger" in p_gl["active"],
		"%s | %s | %s" % [p_pt["detail"], p_gc["detail"], p_gl["detail"]])

	# Reacquire focus_lens in-place on the same array -> sync_held invalidates and wakes again.
	held.append("focus_lens")
	p = _check_parity(held, {})
	_t.check("reacquiring focus_lens wakes storm_mast and pendulum_tesla again",
		p["ok"] and "pendulum_tesla" in p["active"] and _fx.evolved_live_for("storm_mast", held), p["detail"])

	# Duplicate ingredient survives scrapping one copy, goes dormant when the last copy is scrapped.
	var dup_ing: Array = ["focus_lens", "focus_lens", "live_line", "storm_mast"]
	dup_ing.erase("focus_lens")
	p = _check_parity(dup_ing, {})
	var kept_ok: bool = p["ok"] and "pendulum_tesla" in p["active"] and _fx.evolved_live_for("storm_mast", dup_ing)
	dup_ing.erase("focus_lens")
	var p2 := _check_parity(dup_ing, {})
	_t.check("duplicate ingredient stays live after one scrap and sleeps after the second",
		kept_ok and p2["ok"] and not "pendulum_tesla" in p2["active"] and not _fx.evolved_live_for("storm_mast", dup_ing),
		"%s -> %s" % [p["detail"], p2["detail"]])

	# Concrete case 2: grapeshot_press (cross_split + pin_setter) + chain_arc -> ricochet_canyon (bounce + split).
	var gheld: Array = ["cross_split", "pin_setter", "chain_arc", "grapeshot_press"]
	var gp_live := _check_parity(gheld, {})
	gheld.erase("cross_split")
	var gp_dormant := _check_parity(gheld, {})
	var gp_dup := _check_parity(["pin_setter", "chain_arc", "grapeshot_press", "grapeshot_press"], {})
	gheld.append("cross_split")
	var gp_reacq := _check_parity(gheld, {})
	_t.check("grapeshot_press drops ricochet_canyon on cross_split scrap and restores on reacquire",
		gp_live["ok"] and "ricochet_canyon" in gp_live["active"]
		and gp_dormant["ok"] and not "ricochet_canyon" in gp_dormant["active"]
		and gp_dup["ok"] and not "ricochet_canyon" in gp_dup["active"]
		and gp_reacq["ok"] and "ricochet_canyon" in gp_reacq["active"],
		"live=%s dormant=%s dup=%s reacq=%s" % [gp_live["detail"], gp_dormant["detail"], gp_dup["detail"], gp_reacq["detail"]])


func _check_active_recipe_and_id_matches() -> void:
	# command_grid (cap_relay + overcharge_coil) uniquely supplies anchor/pull (neither ingredient has it).
	var pair_only: Array = ["cap_relay", "overcharge_coil"]
	var active_tail: Array = ["cap_relay", "overcharge_coil", "command_grid"]
	var active_head: Array = ["command_grid", "cap_relay", "overcharge_coil"]
	var active_sn: Array = [&"command_grid", &"cap_relay", &"overcharge_coil"]
	var dormant: Array = ["cap_relay", "command_grid"]

	var p_only := _check_parity(pair_only, {"heft_class": 2})
	var p_tail := _check_parity(active_tail, {"heft_class": 2})
	var p_head := _check_parity(active_head, {"heft_class": 2})
	var p_sn := _check_parity(active_sn, {"heft_class": 2}, false)
	var p_dorm := _check_parity(dormant, {"heft_class": 2})
	_t.check("active command_grid lends anchor/pull regardless of order or StringName, dormant does not",
		p_only["ok"] and not "pendulum_tesla" in p_only["active"] and not "gravity_ledger" in p_only["active"]
		and p_tail["ok"] and "pendulum_tesla" in p_tail["active"] and "gravity_ledger" in p_tail["active"]
		and p_head["ok"] and p_head["active"] == p_tail["active"]
		and p_sn["ok"] and p_sn["active"] == p_tail["active"]
		and p_dorm["ok"] and not "pendulum_tesla" in p_dorm["active"] and not "gravity_ledger" in p_dorm["active"],
		"only=%s tail=%s head=%s dorm=%s" % [p_only["detail"], p_tail["detail"], p_head["detail"], p_dorm["detail"]])

	# ID-matched evolutions: gyro_foundry (orbital) and fault_hammer (kinetic) must not leak when dormant.
	var gf_dorm := _check_parity(["basalt_ram", "slag_furnace", "gyro_foundry"], {})
	var gf_live := _check_parity(["orbital_flywheel", "basalt_ram", "slag_furnace", "gyro_foundry"], {})
	var fh_dorm := _check_parity(["arc_coil", "fault_hammer"], {})
	var fh_ctx := _check_parity(["fault_hammer"], {"has_pull": true, "has_burden": true})
	_t.check("ID-matched dormant gyro_foundry and fault_hammer do not wake orbital_furnace/thermobaric_dunk/context pairs",
		gf_dorm["ok"] and not "orbital_furnace" in gf_dorm["active"]
		and gf_live["ok"] and "orbital_furnace" in gf_live["active"]
		and fh_dorm["ok"] and not "thermobaric_dunk" in fh_dorm["active"]
		and fh_ctx["ok"] and not "gravity_ledger" in fh_ctx["active"] and not "heavy_dividend" in fh_ctx["active"],
		"gf_dorm=%s fh_dorm=%s fh_ctx=%s" % [gf_dorm["detail"], fh_dorm["detail"], fh_ctx["detail"]])


func _check_context_and_ordinary_items() -> void:
	# Dormant storm_mast alone cannot pair with context, but context-only pairs still wake.
	var p_husk := _check_parity(["storm_mast"], {"has_husk": true})
	var p_mass := _check_parity(["storm_mast"], {"heft_class": 2})
	var p_cat := _check_parity(["storm_mast"], {"has_consumable": true, "has_active": true})
	var p_gl := _check_parity(["storm_mast"], {"has_pull": true, "heft_class": 2})
	_t.check("dormant storm_mast never pairs with context, while dual-context pairs stay awake",
		p_husk["ok"] and not "ghost_conductor" in p_husk["active"]
		and p_mass["ok"] and not "gravity_ledger" in p_mass["active"]
		and p_cat["ok"] and "catalyst_cartridge" in p_cat["active"]
		and p_gl["ok"] and "gravity_ledger" in p_gl["active"],
		"husk=%s mass=%s cat=%s gl=%s" % [p_husk["detail"], p_mass["detail"], p_cat["detail"], p_gl["detail"]])

	# Ordinary items and single-part no-self-pair rule stay intact.
	var p_ord_pt := _check_parity(["long_spool", "arc_coil"], {})
	var p_ord_rc := _check_parity(["chain_arc", "cross_split"], {})
	var p_solo := _check_parity(["pylon_capacitor"], {})
	var p_solo_dup := _check_parity(["pylon_capacitor", "pylon_capacitor"], {})
	var p_idx := Synergies.index_part_systems(["live_line", "storm_mast"], _info)
	var idx_clean: bool = int(p_idx["count"].get("anchor", 0)) == 0 and int(p_idx["count"].get("pull", 0)) == 0 \
		and int(p_idx["count"].get("arc", 0)) == 1 and String(p_idx["only"].get("arc", "")) == "live_line"
	_t.check("ordinary pairs stay awake, duplicated solo parts cannot self-pair, and index_part_systems excludes dormant",
		p_ord_pt["ok"] and "pendulum_tesla" in p_ord_pt["active"]
		and p_ord_rc["ok"] and "ricochet_canyon" in p_ord_rc["active"]
		and p_solo["ok"] and not "pendulum_tesla" in p_solo["active"]
		and p_solo_dup["ok"] and not "pendulum_tesla" in p_solo_dup["active"]
		and idx_clean,
		"ord_pt=%s solo_dup=%s idx=%s" % [p_ord_pt["detail"], p_solo_dup["detail"], p_idx])


func _check_generated_dormancy_sweep() -> void:
	var all_evos := Synergies.all_evolutions_w52()
	var mismatches: Array = []
	var checked := 0
	for raw_into in all_evos:
		var into := String(raw_into)
		var pair: Array = all_evos[into]
		var a := String(pair[0])
		var b := String(pair[1])
		# Active recipe parity across orderings and duplicates.
		var live_orders: Array = [
			[a, b, into],
			[into, b, a],
			[into, a, b, a, into],
		]
		for variant in live_orders:
			var pv := _check_parity(variant, {}, false)
			checked += 1
			if not pv["ok"] or not _fx.evolved_live_for(into, variant):
				mismatches.append(["live", into, variant, pv["detail"]])
		# Dormant equivalence across every missing-ingredient subset, companion, and context.
		var missing_bases: Array = [[a], [b], []]
		for base in missing_bases:
			for comp in COMPANIONS:
				var without: Array = base + comp
				if Synergies.evolution_live(into, without):
					continue
				var with_dormant: Array = without + [into]
				var with_front_dup: Array = [into] + without + [into]
				for ctx in CONTEXTS:
					var expected := Synergies.cross_system_active(without, _info, ctx)
					var p_d := _check_parity(with_dormant, ctx, false)
					var p_f := _check_parity(with_front_dup, ctx, false)
					checked += 2
					if not p_d["ok"] or p_d["active"] != expected or _fx.evolved_live_for(into, with_dormant):
						mismatches.append(["dormant", into, with_dormant, ctx, p_d["active"], expected])
					if not p_f["ok"] or p_f["active"] != expected:
						mismatches.append(["front_dup", into, with_front_dup, ctx, p_f["active"], expected])
					if mismatches.size() >= 8:
						break
				if mismatches.size() >= 8:
					break
			# HUD check on representative dormant pair per evolution.
			var hud_without: Array = base + ["chain_arc"]
			var hud_with: Array = hud_without + [into]
			var ph := _check_parity(hud_with, {"has_husk": true}, true)
			var ph_exp := _active_hud(hud_without, {"has_husk": true})
			checked += 1
			if not ph["ok"] or ph["active"] != ph_exp:
				mismatches.append(["hud", into, hud_with, ph["active"], ph_exp])
	_t.check("all 12 evolutions obey dormancy equivalence and active parity across generated combinations",
		checked >= 2000 and mismatches.is_empty(),
		"%d checks, first mismatches=%s" % [checked, mismatches.slice(0, 4)])


func _check_seeded_inventory_walk() -> void:
	var all_evos := Synergies.all_evolutions_w52()
	var pool: Array = ["chain_arc", "long_spool", "rivet_plating", "tread_plating", "pylon_capacitor", "debt_collector"]
	for raw_into in all_evos:
		for ing in all_evos[raw_into]:
			var s := String(ing)
			if not s in pool:
				pool.append(s)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261212
	var held: Array = []
	var scrapped: Array = []
	var mismatches: Array = []
	var evo_ids: Array = all_evos.keys()
	for step in 60:
		var action := rng.randi_range(0, 4)
		if held.size() < 2 or action <= 1:
			# Pick a new part or reacquire a scrapped ingredient.
			if not scrapped.is_empty() and rng.randi_range(0, 1) == 0:
				held.append(scrapped.pop_back())
			else:
				held.append(pool[rng.randi_range(0, pool.size() - 1)])
			for ready in Synergies.evolutions_ready(held):
				held.append(String(ready))
		elif action == 2 and not held.is_empty():
			# Scrap an ordinary/ingredient part in-place (leaving any evolution behind).
			var idx := rng.randi_range(0, held.size() - 1)
			var removed := String(held[idx])
			if not all_evos.has(removed):
				held.remove_at(idx)
				scrapped.append(removed)
		elif action == 3 and not held.is_empty():
			# Duplicate an existing entry (tests duplicate ordinary, ingredient, or dormant evolution).
			held.append(held[rng.randi_range(0, held.size() - 1)])
		elif not held.is_empty():
			# Same-size in-place swap (exercises sync_held hash invalidation at constant size).
			held[rng.randi_range(0, held.size() - 1)] = pool[rng.randi_range(0, pool.size() - 1)]
		var ctx: Dictionary = CONTEXTS[step % CONTEXTS.size()]
		var live_only: Array = []
		for raw_id in held:
			var pid := String(raw_id)
			if Synergies.evolution_live(pid, held):
				live_only.append(pid)
		var expected := Synergies.cross_system_active(live_only, _info, ctx)
		var p := _check_parity(held, ctx, step % 3 == 0)
		if not p["ok"] or p["active"] != expected:
			mismatches.append([step, held.duplicate(), ctx, p["active"], expected, p["detail"]])
			break
		for raw_into in evo_ids:
			var eid := String(raw_into)
			if _fx.evolved_live_for(eid, held) != Synergies.evolved_live(eid, held):
				mismatches.append(["evolved_live_for", step, eid, held.duplicate()])
				break
		if not mismatches.is_empty():
			break
	_t.check("60 seeded pickup/scrap/duplicate/swap/reacquire steps agree across all paths and live-only oracle",
		mismatches.is_empty(), str(mismatches))
