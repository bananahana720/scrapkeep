extends RefCounted

const Parts := preload("res://src/build/parts.gd")
const Hotwire := preload("res://src/build/hotwire_rules.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const ItemEffects := preload("res://src/build/item_effects.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const Relics := preload("res://src/build/relics.gd")
const Gadgets := preload("res://src/combat/actives/active_defs.gd")


# The short read sits under the picture. The focused offer still gives every condition and trade-off.
const PATTERNS := {
	"arc_coil": "Arc slam", "barrage_spring": "Kill reload", "boomerang_spool": "Return shot",
	"cushion_rail": "Bank throw", "yo_yo_reel": "Throw returns",
	"flywheel": "Speed refill",
	"frost_vane": "Ice trail", "galvanic_rounds": "Live water",
	"gutter_guard": "Jump refill", "impact_driver": "Bounce hit", "jet_vent": "Cloak dash",
	"par_chip": "Best split", "re_rack": "Relaunch",
	"relay_convergence": "Fast relay", "rime_heart": "Ice road", "rime_rounds": "Ice shots",
	"spiral_wave": "Spiral shot", "synergy_lens": "Pair hints",
	"tumbler_bearing": "Jump refill",
	"arc_prism": "Chain rays", "command_grid": "Twin tethers", "fault_hammer": "Aftershock",
	"furnace_core": "Slag burst", "grapeshot_press": "Knockback", "gyro_foundry": "Orbit shocks",
	"hoar_barrel": "Frost pierce", "whiplash_spool": "Return pull",
}
const RELIC_SWAPS := {
	"arc_ring": "Shock rings", "auger_slam": "Drill slam", "bank_arc": "Live wire",
	"cable_cluster": "Wire bombs", "cannon_lane_walk": "Long barrage", "cannon_mortar": "Mortar ring",
	"cannon_rush_wake": "Rush trail", "claw_rake": "Return hit", "claw_whirl": "Claw swing",
	"crater_slam": "Crater slam", "fan_burst": "Triple burst", "halo_discharge": "Shock halo",
	"ledger_echo": "Echo pulse", "link_double": "Chain hit", "point_blank": "Close blast",
	"rail_vault": "Hot reload", "rend_drag": "Crater pull", "snare_detonate": "Air trap",
	"stamp_ink": "Stamp boost", "sticky_rain": "Triple mines", "thermite_slam": "Fire slam",
}
const RELIC_BOOSTS := {
	"bank_arc": "wire hit", "cable_cluster": "bomb hit", "cannon_lane_walk": "2nd call",
	"claw_whirl": "swing", "fan_burst": "follow-up", "ledger_echo": "echo",
}
const MODS := {
	"weapon_range": "range", "weapon_damage": "damage", "weapon_rate": "fire rate",
	"cruise": "speed", "drive_accel": "thrust", "dash_impulse": "dash",
	"rope_range": "reach", "harpoon_lock_deg": "hook aim", "slingshot_boost": "launch",
	"jump_speed": "jump", "reel_speed": "reel",
}
const CHANCE := {
	"deflect_plate": "deflect", "domino_wire": "domino", "echo_charge": "echo", "frost_barb": "frost",
	"hairline_fracture": "double hit", "scrap_geyser": "blast", "static_burr": "arc",
}
const CELLS := {
	"cell_weapon": "weapon", "cell_movement": "move", "cell_special": "special", "cell_smash": "smash",
	"cap_relay": "special", "cloak_flask": "blink", "sprint_cell": "sprint",
}


static func compare(id: String, held: Array) -> Array:
	if Parts.is_grapple_mutation_part(id):
		return _hook(Parts.grapple_mutation(id))
	if id.begins_with("active:"):
		var gadget: Dictionary = Gadgets.ROWS.get(id.trim_prefix("active:"), {})
		return ["%ds" % gadget.recharge, "refill"] if not gadget.is_empty() else []
	if Relics.is_relic(id):
		var relic := Relics.row(Relics.relic_of(id))
		if id == "relic:fault_tap":
			return ["1 charge", "slam"]
		if relic.has("cooldown"):
			return ["−" + _percent(1.0 - relic.cooldown), "wait"]
		if relic.has("charges"):
			return ["+%d" % relic.charges, "charge" if relic.charges == 1 else "charges"]
		if relic.has("overdrive") and RELIC_BOOSTS.has(relic.swap):
			return ["+" + _percent(relic.overdrive - 1.0), RELIC_BOOSTS[relic.swap]]
		if relic.get("contact_element", "") == "arc":
			return ["Shock water"]
		if RELIC_SWAPS.has(relic.get("swap", "")):
			return [RELIC_SWAPS[relic.swap]]
	match id:
		"cracked_plating":
			return ["−%d" % Parts.BURDEN_HP, "max health"]
		"thin_pickings":
			return ["−" + _percent(Parts.BURDEN_SCRAP_LOSS), "kill scrap"]
		"slack_coil":
			return ["−" + _percent(Parts.BURDEN_MAGNET_LOSS), "magnet"]
	if id == "riveted_shell":
		return [_percent(Hotwire.RIVETED_SHARE), "armour if fast"]
	if id == "spark_tread":
		return ["+" + _percent(Hotwire.BONUS), "impact"]
	var d := Parts.offer_def(id, held)
	if d == null:
		return []
	var e: Dictionary = d.effect
	if ItemGen.is_generated(id):
		return _forged(e)
	if PATTERNS.has(id):
		return [PATTERNS[id]]
	if CHANCE.has(id):
		return [_percent(e.chance), CHANCE[id]]
	if CELLS.has(id):
		return ["+%d" % d.charges.values().front(), CELLS[id]]
	match id:
		"anchor_spring", "fast_hands":
			return ["−" + _percent(e.per), "wait" if id == "anchor_spring" else "prices"]
		"backwash", "basalt_ram", "faultline_cap":
			return ["%dm" % e.length, "wake" if id == "backwash" else "crack"]
		"ballast_drum":
			return ["+%d" % e.mass, "heft"]
		"barbed_reel":
			return ["%dm" % e.reach, "arc"]
		"beacon_lamp", "echo_locator":
			return ["%ds" % e.every, "beacon" if id == "beacon_lamp" else "vault"]
		"brace_frame", "rebound_skin":
			return ["%ds" % e.window, "guard"]
		"brass_drum":
			return ["+%d" % Pattern.TRANSFORMERS.brass_drum.add.mag, "rounds"]
		"chain_arc":
			return ["+%d" % d.patterns.chain_arc, "target"]
		"cross_split":
			return ["%d" % (1 + Pattern.TRANSFORMERS.cross_split.add.arms), "shots"]
		"debt_collector":
			return ["%dm" % e.reach, "coin shot"]
		"fan_spread":
			return ["%d" % (1 + Pattern.TRANSFORMERS.fan_spread.add.count), "shots"]
		"glide_vane":
			return ["+" + _percent(1.0 / d.mods.glide_gravity - 1.0), "glide"]
		"halo_rig":
			return ["%d" % (1 + Pattern.TRANSFORMERS.halo.add.arms), "ring bolts"]
		"heavy_breech":
			return ["+" + _percent(Pattern.TRANSFORMERS.heavy_breech.mul.damage - 1.0), "damage"]
		"helix_drill":
			return ["+%d" % Pattern.TRANSFORMERS.helix_drill.add.pierce, "pierce"]
		"load_dividend":
			return ["+" + _percent(Parts.BURDEN_PAYOUT_CAP), "hit cap"]
		"patch_tether":
			return ["+" + _percent(d.stacked(e.per, 1)), "if held"]
		"prism_splitter":
			return ["%d–%d" % [e.base_rays + e.per_stack, e.max_rays], "rays"]
		"reserve_tank":
			return ["+%d" % (d.charges.movement + d.charges.special), "charges"]
		"scrap_armor":
			return ["+%d" % e.per, "HP/%d heft" % e.mass]
		"shock_liner":
			return [_percent(e.share), "return"]
		"slag_pike":
			return ["×%d" % e.cap_mult, "max hit"]
		"storm_capacitor":
			return ["%sm" % str(float(e.radius)).trim_suffix(".0"), "shock"]
		"cache_key":
			return ["+%d" % e.amount, "scrap"]
		"clean_break", "ring_wave", "warhead_slug":
			return ["%sm" % str(float(e.radius)).trim_suffix(".0"), "blast"]
		"crush_guard", "quick_spool":
			return ["−" + _percent(d.stacked(e.per, 1)), "taken" if id == "crush_guard" else "wait"]
		"drop_weight", "pin_setter":
			return ["+" + _percent(e.bonus), "impact"]
		"feedback_loop":
			return ["+%ss" % e.seconds, "cloak"]
		"last_word", "strike_pocket":
			return ["×%d" % (1.0 + e.bonus if id == "last_word" else e.mult), "at low HP" if id == "last_word" else "bounce"]
		"long_lane", "momentum_thief", "slipstream", "spring_hull":
			return ["+" + _percent(e.gain), "speed"]
		"long_leash":
			return ["×%d" % e.load_mult, "line hold"]
		"orbital_flywheel":
			return ["%d–%d" % [e.count, e.max_count], "orbits"]
		"overcharge_coil":
			return [_percent(e.refund), "refill"]
		"overpressure":
			return ["+" + _percent(e.bonus), "hit"]
		"salvage_drone":
			return ["×%d" % e.magnet, "magnet"]
		"second_bell":
			return ["%ds" % e.delay, "echo"]
		"slag_furnace":
			return ["%ds" % e.duration_s, "molten"]
		"spare_cell":
			return ["%ds" % e.every, "refill"]
		"spare_frame":
			return ["1", "revive"]
		"ten_pin":
			return ["+%d" % e.count, "hits"]
		"vault_battery":
			return ["+%d" % e.count, "vault"]
		"wrong_way_down":
			return ["%d" % e.walls, "walls"]
		"no_floor":
			return ["%d" % e.most_throws, "throws"]
		"ramrod":
			return ["%d" % (e.through + 1), "machines"]
		"the_pot":
			return ["%d" % e.hoops, "rams"]
		"warden_ward":
			return [_percent(e.floor), "rescue"]
	if d.max_hp_bonus > 0.0:
		return ["+%d" % d.max_hp_bonus, "health"]
	if d.magnet > 1.0:
		return ["+" + _percent(d.magnet - 1.0), "magnet"]
	for key in MODS:
		if d.mods.has(key):
			return ["+" + _percent(d.mods[key] - 1.0), MODS[key]]
	if d.cooldown_scale < 1.0:
		return ["−" + _percent(1.0 - d.cooldown_scale), "wait"]
	return []


static func _hook(hook: Dictionary) -> Array:
	match hook.id:
		"det_cord":
			return ["1–%d" % hook.max_nodes, "blasts"]
		"dragnet_siphon":
			return ["%dm" % hook.vacuum_radius_m, "loot pull"]
		"hot_wire":
			return ["%d" % hook.damage_base, "slice damage"]
		"live_bus":
			return ["%ds" % hook.charge_duration_s, "charge"]  # gone-name-ok
		"sonic_snap_sling":
			return ["+%d m/s" % hook.burst_speed, "launch"]
		"tether_slam":
			return ["×%d" % hook.crush_mult, "crush"]
		"wrecking_flail":
			return ["+%d" % hook.heft_bonus, "heft tier"]
	return []


static func fitted_forge(d: Resource, copies: int) -> String:
	if not ItemGen.is_generated(d.id):
		return ""
	var effect: Dictionary = d.effect.duplicate()
	var key := ItemEffects.stack_key(effect["do"])
	if not key.is_empty() and effect.has(key):
		effect[key] = ItemEffects.stacked(d, key, copies)
	var when: String = ItemGen.TRIGGER_WHEN[d.trigger].format(effect)
	return when.replace("rebound", "bounce") + "  " + " ".join(_forged(effect))


static func _forged(effect: Dictionary) -> Array:
	match effect.get("do", ""):
		"zap":
			return [_percent(effect.chance), "zap"]
		"burst":
			return ["%dm" % effect.radius, "blast"]
		"speed":
			return ["+" + _percent(effect.gain), "speed"]
		"grant_charge":
			return ["+1", "move"]
		"return_arc":
			return [_percent(effect.share), "return"]
		"arm_hit":
			return ["+" + _percent(effect.bonus), "next hit"]
	return []


static func _percent(share: float) -> String:
	return "%d%%" % roundi(share * 100.0)
