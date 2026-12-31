extends RefCounted


const Palette := preload("res://src/core/palette.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")

const CATEGORY := "build"
const AT := 2

static var table = null


static func reset_for_tests() -> void:
	table = null

const ROWS := {
	"ballast_rig": {
		"name": "Ballast Rig", "maker": "spillway_works", "tags": ["frost"], "color": Palette.RUST,
		"text": "Your dash trails frost that freezes water into road.",
		"elements": {"dash": "frost"},
	},
	"shatter_crew": {
		"name": "Shatter Crew", "maker": "spillway_works", "tags": ["frost", "kinetic"], "color": Palette.COPPER,
		"text": "Shots freeze water where they land, and ice you shatter hits harder.",
		"elements": {"shot": "frost"}, "dials": {"shatter_damage": 1.5},
	},
	"wrecking_ball": {
		"name": "Wrecking Ball", "maker": "fleet_surplus", "tags": ["speed", "kinetic"],
		"text": "Rams send out a shockwave that hits everything around the target.",
		"transformers": ["wrecking_ball"], "wakes_on": "pair",
		"callout": {"a": "double_feed", "b": "hot_rivets", "words": "Rams send waves"},
	},
	"glacier_hull": {
		"name": "Glacier Hull", "maker": "fleet_surplus", "tags": ["mass", "frost"],
		"text": "Hard landings crack out a frost ring that hits machines near you and freezes water.",
		"transformers": ["glacier_hull"],
		"callout": {"a": "slag_rounds", "b": "rivet_plating", "words": "Landings burst ice"},
	},
	"shrapnel_bloom": {
		"name": "Shrapnel Bloom", "maker": "redjaw", "tags": ["split", "kinetic"],
		"text": "Kills burst into shrapnel that hits up to three machines nearby.",
		"transformers": ["shrapnel_bloom"],
		"callout": {"a": "cross_split", "b": "pin_setter", "words": "Kills spray shards"},
	},
	"storm_lattice": {
		"name": "Storm Lattice", "maker": "redjaw", "tags": ["chain", "split"],
		"text": "Every fragment of a cross split jumps to a neighbour.",
		"transformers": ["storm_lattice"], "patterns": {"chain_arc": 1},
		"callout": {"a": "cross_split", "b": "hairline_fracture", "words": "Bolts jump gaps"},
	},
	"tesla_pylon": {
		"name": "Tesla Pylon", "maker": "mind_glass", "tags": ["anchor", "arc"],
		"text": "Mounted or hooked at fast speed and above, arcs leap from you to the two nearest machines twice a second.",
		"transformers": ["tesla_pylon"],
		"callout": {"a": "focus_lens", "b": "live_line", "words": "Tethers spark arcs"},
	},
	"live_wire": {
		"name": "Live Wire", "maker": "mind_glass", "tags": ["arc"], "color": Palette.ARC,
		"text": "Every slam bursts an arc, and shots spark where they land.",
		"elements": {"slam": "arc", "shot": "arc"},
	},
	"pinwheel": {
		"name": "Pinwheel", "maker": "highdraft_roosts", "tags": ["spiral", "speed"],
		"text": "At fast speed and above you spin a blade ring that cuts the machines you pass.",
		"transformers": ["pinwheel"],
		"callout": {"a": "loose_trigger", "b": "long_barrel", "words": "Speed spins blades"},
	},
	"hair_trigger": {
		"name": "Hair Trigger", "maker": "highdraft_roosts", "tags": ["arc", "speed"], "color": Palette.AMBER,
		"text": "Your dash trails arc that electrifies water.",
		"elements": {"dash": "arc"},
	},
	"storm_front": {
		"name": "Storm Front", "maker": "waking", "tags": ["frost", "mass"], "color": Palette.SLATE,
		"text": "Every slam cracks out a frost ring that freezes water and lays ice.",
		"elements": {"slam": "frost"},
	},
	"thermal_shock": {
		"name": "Thermal Shock", "maker": "waking", "tags": ["frost", "arc"],
		"text": "A slam's arc shatters nearby ice into a shard nova at double damage, then fresh ice freezes around you.",
		"transformers": ["thermal_shock"], "elements": {"slam": ["arc", "frost"]}, "dials": {"shatter_damage": 2.0},
		"callout": {"a": "spiral_wave", "b": "echo_locator", "words": "Slams shatter ice"},
	},
	"linked_spiral": {
		"name": "Linked Spiral", "maker": "waking", "tags": ["spiral", "chain"],
		"text": "Corkscrew shots jump to a neighbour and arc back to the first target.",
		"transformers": ["linked_spiral"], "found": "A spiral carrying chain links its arcs into a ring.",
		"callout": {"a": "spiral_wave", "b": "brace_frame", "words": "Arcs swing back"},
	},
	"lightning_rod": {
		"name": "Lightning Rod", "maker": "moss", "tags": ["arc", "mass"],
		"text": "Every piece of scrap you pick up sparks an arc at the nearest machine.",
		"transformers": ["lightning_rod"],
		"callout": {"a": "arc_coil", "b": "drop_weight", "words": "Scrap fires arcs"},
	},
	"slag_vent": {
		"name": "Slag Vent", "maker": "redjaw", "tags": ["kinetic", "mass"], "color": Palette.COPPER,
		"text": "Hot rams vent molten blasts and detonations shatter slagged machines.",
		"transformers": ["slag_vent"],
		"dials": {"redline_shatter": 1.75, "slag_vent_boost_refund": 0.45},
		"callout": {"a": "slag_furnace", "b": "barbed_reel", "words": "Rams vent slag"},
	},
	"pack_relay": {
		"name": "Pack Relay", "maker": "spillway_works", "tags": ["anchor", "arc"], "color": Palette.AMBER,
		"text": "Everything that fights for you speeds up together and zaps one machine.",
		"transformers": ["pack_relay"],
		"dials": {"relay_tether_mult": 1.65, "relay_overclock_s": 3.0},
		"callout": {"a": "cap_relay", "b": "overcharge_coil", "words": "Allies share arcs"},
	},
}

const EVOLUTIONS := {
	"breaker_drive": ["double_feed", "hot_rivets"],
	"bladestorm_rotor": ["spiral_wave", "loose_trigger"],
	"storm_mast": ["focus_lens", "live_line"],
	"grounding_spike": ["arc_coil", "drop_weight"],
	"grapeshot_press": ["cross_split", "pin_setter"],
	"hoar_barrel": ["frost_barb", "rime_rounds"],
	"fault_hammer": ["echo_locator", "brace_frame"],
}
const EVOLVED_FROM := {
	"breaker_drive": "wrecking_ball",
	"bladestorm_rotor": "pinwheel",
	"storm_mast": "tesla_pylon",
	"grounding_spike": "lightning_rod",
	"grapeshot_press": "shrapnel_bloom",
	"hoar_barrel": "shatter_crew",
	"fault_hammer": "thermal_shock",
}

const EVOLUTIONS_W50 := {
	"gyro_foundry": ["orbital_flywheel", "basalt_ram"],
	"arc_prism": ["prism_splitter", "galvanic_rounds"],
	"whiplash_spool": ["boomerang_spool", "long_leash"],
}

const EVOLUTIONS_W52 := {
	"furnace_core": ["slag_furnace", "barbed_reel"],
	"command_grid": ["cap_relay", "overcharge_coil"],
}

const _EVOLUTION_TABLES := [EVOLUTIONS, EVOLUTIONS_W50, EVOLUTIONS_W52]

const _EVOLVED_FROM_EXPANSION := {
	"gyro_foundry": "storm_front",
	"arc_prism": "live_wire",
	"whiplash_spool": "lightning_rod",
	"furnace_core": "slag_vent",
	"command_grid": "pack_relay",
}


static func row(trick_id: String) -> Dictionary:
	return ROWS.get(trick_id, {})


static func _collect_evolutions(tables: Array) -> Dictionary:
	var out := {}
	for evo_table in tables:
		for into in evo_table:
			out[into] = (evo_table[into] as Array).duplicate()
	return out


static func all_evolutions() -> Dictionary:
	return _collect_evolutions([EVOLUTIONS, EVOLUTIONS_W50])


static func all_evolutions_w52() -> Dictionary:
	return _collect_evolutions(_EVOLUTION_TABLES)


static func all_evolved_from() -> Dictionary:
	var out := EVOLVED_FROM.duplicate(true)
	for into in EVOLUTIONS_W50:
		out[into] = _EVOLVED_FROM_EXPANSION[into]
	return out


static func all_evolved_from_w52() -> Dictionary:
	var out := EVOLVED_FROM.duplicate(true)
	out.merge(_EVOLVED_FROM_EXPANSION)
	return out


static func in_play(trick_id: String) -> bool:
	return table == null or table.synergy_in_play(trick_id)


# `"wakes_on": "pair"`: only the two parts its callout names wake it, never two others of its maker.
static func pair_only(trick_id: String) -> bool:
	return row(trick_id).get("wakes_on", "") == "pair"


# The tricks any two parts of a maker wake.
static func of_maker(maker: String) -> Array:
	return ROWS.keys().filter(func(key): return ROWS[key]["maker"] == maker and in_play(key) and not pair_only(key))


static func active(counted: Dictionary, held: Array) -> Array:
	return ROWS.keys().filter(func(key): return in_play(key) and (
		_holds_all(held, [callout(key)["a"], callout(key)["b"]]) if pair_only(key)
		else _any_two(ROWS[key]["maker"], int(counted.get(ROWS[key]["maker"], 0)), held)))


# Any two parts of a maker wake its other tricks, unless those two are just a pair-only trick's own.
static func _any_two(maker: String, count: int, held: Array) -> bool:
	if count != AT:
		return count > AT
	for key in ROWS:
		if pair_only(key) and ROWS[key]["maker"] == maker and _holds_all(held, [callout(key)["a"], callout(key)["b"]]):
			return false
	return true


# The other half of a pair-only trick, or "".
static func other_half(trick_id: String, part_id: String) -> String:
	if not pair_only(trick_id):
		return ""
	var call := callout(trick_id)
	if part_id == call["a"]:
		return call["b"]
	return call["a"] if part_id == call["b"] else ""


static func completed_by(counted: Dictionary, held: Array, part_id: String, maker: String) -> String:
	for key in ROWS:
		var other := other_half(key, part_id)
		if other != "" and other in held and in_play(key):
			return key
	var count := int(counted.get(maker, 0))
	if maker == "" or _any_two(maker, count, held) or not _any_two(maker, count + 1, held + [part_id]):
		return ""
	var tricks := of_maker(maker)
	return tricks[0] if not tricks.is_empty() else ""


static func started_by(counted: Dictionary, maker: String) -> String:
	if maker == "" or int(counted.get(maker, 0)) != 0:
		return ""
	var tricks := of_maker(maker)
	return tricks[0] if not tricks.is_empty() else ""


static func told_on_wake(trick_id: String) -> bool:
	return ROWS.has(trick_id) and ROWS[trick_id].get("transformers", []).is_empty()


static func element(trick_id: String) -> String:
	var elements: Dictionary = ROWS.get(trick_id, {}).get("elements", {})
	if elements.is_empty():
		return ""
	var first = elements.values()[0]
	return String(first[0] if first is Array else first)


static func callout(trick_id: String) -> Dictionary:
	return row(trick_id).get("callout", {})


static func declarations(maker_name: Callable) -> Array:
	var cards: Array = []
	for key in ROWS:
		if not in_play(key):
			continue
		var row: Dictionary = ROWS[key]
		var paired := pair_only(key)
		cards.append({
			"id": key,
			"category": CATEGORY,
			"name": row["name"],
			"hint": "Two %s parts made for each other" % maker_name.call(row["maker"]) if paired else "Two different %s parts" % maker_name.call(row["maker"]),
			"clue": "the part that fits it" if paired else "another %s part" % maker_name.call(row["maker"]),
			"text": row["text"],
			"maker": row["maker"],
			"tags": row["tags"],
		})
	return cards


static func evolutions_ready(held: Array) -> Array:
	var ready: Array = []
	for evo_table in _EVOLUTION_TABLES:
		for into in evo_table:
			if not into in held and _holds_all(held, evo_table[into]):
				ready.append(into)
	return ready


static func completing_evolution(held: Array, pool: Array) -> String:
	for evo_table in _EVOLUTION_TABLES:
		for into in evo_table:
			if into in held:
				continue
			var pair: Array = evo_table[into]
			if pair.size() != 2:
				continue
			if pair[0] in held and not pair[1] in held and pair[1] in pool:
				return String(pair[1])
			if pair[1] in held and not pair[0] in held and pair[0] in pool:
				return String(pair[0])
	return ""


static func evolution_pair(part_id: String) -> Array:
	for evo_table in _EVOLUTION_TABLES:
		if evo_table.has(part_id):
			return evo_table[part_id]
	return []


static func evolution_live(part_id: String, held) -> bool:
	var pair := evolution_pair(part_id)
	return pair.is_empty() or _holds_all(held, pair)


static func evolved_live(part_id: String, held) -> bool:
	var pair := evolution_pair(part_id)
	return not pair.is_empty() and part_id in held and _holds_all(held, pair)


static func evolution_of(part_id: String) -> String:
	if EVOLVED_FROM.has(part_id):
		return EVOLVED_FROM[part_id]
	return String(_EVOLVED_FROM_EXPANSION.get(part_id, ""))


static func in_evolution(part_id: String) -> bool:
	for evo_table in _EVOLUTION_TABLES:
		if evo_table.has(part_id):
			return true
		for into in evo_table:
			if part_id in evo_table[into]:
				return true
	return false


static func evolution_problems(table: Dictionary, grew_from: Dictionary, known: Callable) -> Array:
	var found: Array = []
	var owner := {}
	for into in table:
		var pair: Array = table[into]
		if pair.size() != 2 or pair[0] == pair[1]:
			found.append("%s is not a pair of two different parts" % into)
		for part_id in pair:
			if not known.call(part_id):
				found.append("%s names an unknown ingredient %s" % [into, part_id])
			if table.has(part_id):
				found.append("%s takes the Evolved part %s as an ingredient" % [into, part_id])
			if owner.has(part_id) and owner[part_id] != into:
				found.append("%s shares the ingredient %s with %s" % [into, part_id, owner[part_id]])
			owner[part_id] = into
		var origin := String(grew_from.get(into, ""))
		if not ROWS.has(origin):
			found.append("%s names no trick it grew out of" % into)
	return found


static func _holds_all(held, parts: Array) -> bool:
	for part_id in parts:
		if not part_id in held:
			return false
	return true


const CROSS_SYSTEM := {
	"demolition_derby": {
		"name": "Demolition Derby",
		"systems": ["mass", "speed"],
		"tags": ["mass", "speed"],
		"color": Palette.AMBER,
		"text": "Smash heavy obstacles to refill boost and send debris flying 12 m.",
		"radius_m": 12.0,
		"damage_base": 24.0,
		"knock": 10.0,
	},
	"pendulum_tesla": {
		"name": "Pendulum Tesla",
		"systems": ["anchor", "arc"],
		"tags": ["anchor", "arc"],
		"color": Palette.ARC,
		"text": "Swing to zap machines along your line and refill 15% special.",
		"cable_width_m": 1.8,
		"damage_base": 18.0,
		"special_charge_share": 0.15,
	},
	"ricochet_canyon": {
		"name": "Ricochet Canyon",
		"systems": ["bounce", "split"],
		"tags": ["bounce", "split"],
		"color": Palette.COPPER,
		"text": "Shoot from a wall. Shards seek machines and bounce twice more.",
		"extra_bounces": 2,
		"home_reach_m": 26.0,
		"home_turn": 0.75,
	},
	"thermobaric_dunk": {
		"name": "Thermobaric Dunk",
		"systems": ["heat", "kinetic"],
		"tags": ["heat", "kinetic"],
		"color": Palette.RUST,
		"text": "Slam a hot machine from above. Neighbours fly up and explode on landing.",
		"launch_radius_m": 10.0,
		"launch_speed": 14.0,
		"detonate_radius_m": 6.5,
		"detonate_damage": 28.0,
		"pin_timeout_s": 1.6,
	},
	"gravity_ledger": {
		"name": "Gravity Ledger",
		"systems": ["pull", "mass"],
		"tags": ["pull", "mass"],
		"color": Palette.VERDIGRIS,
		"text": "Pull machines together to crush them and shake loose cogs.",
		"cluster_radius_m": 5.5,
		"crush_damage": 22.0,
		"cog_count": 3,
		"cooldown_s": 0.35,
	},
	"catalyst_cartridge": {
		"name": "Catalyst Cartridge",
		"systems": ["consumable", "active"],
		"tags": ["consumable", "active"],
		"color": Palette.SAND,
		"text": "Use a pocket item to refill 40% of your gadget.",
		"active_charge_gain": 0.40,
		"burst_radius_m": 8.0,
	},
}

const CROSS_SYSTEM_W50 := {
	"overclocked_circuit": {
		"name": "Overclocked Circuit",
		"systems": ["speed", "arc"],
		"tags": ["speed", "arc"],
		"color": Palette.ARC,
		"text": "Shoot at speed to spark a 9 m shockwave.",
		"radius_m": 9.0,
		"damage_base": 20.0,
		"cooldown_s": 0.45,
		"min_tier": 2,
	},
	"orbital_furnace": {
		"name": "Orbital Furnace",
		"systems": ["orbital", "heat"],
		"tags": ["spiral", "arc"],
		"color": Palette.COPPER,
		"text": "Satellites scorch machines and spread molten slag.",
		"bonus_damage_mult": 1.45,
		"slag_radius_bonus": 1.5,
	},
	"scrap_magnetron": {
		"name": "Scrap Magnetron",
		"systems": ["magnet", "arc"],
		"tags": ["mass", "arc"],
		"color": Palette.VERDIGRIS,
		"text": "Every 4th scrap or cog pickup fires an 8 m magnetic arc ring.",
		"pickup_threshold": 4,
		"radius_m": 8.0,
		"damage_base": 22.0,
		"cooldown_s": 0.50,
	},
	"railgun_ricochet": {
		"name": "Railgun Ricochet",
		"systems": ["pierce", "bounce"],
		"tags": ["kinetic", "chain"],
		"color": Palette.LEDGER,
		"text": "Bounced piercing bolts accelerate +40% and strike +35% harder.",
		"speed_mult": 1.40,
		"damage_mult": 1.35,
		"max_stacks": 2,
	},
	"ghost_conductor": {
		"name": "Ghost Conductor",
		"systems": ["husk", "arc"],
		"tags": ["arc", "chain"],
		"color": Palette.AMBER,
		"text": "Live wires to your husks zap machines that cross them.",
		"link_width_m": 1.8,
		"damage_base": 18.0,
		"tick_cooldown_s": 0.50,
		"max_links": 4,
	},
	"heavy_dividend": {
		"name": "Heavy Dividend",
		"systems": ["burden", "mass"],
		"tags": ["mass", "kinetic"],
		"color": Palette.COPPER,
		"text": "With enough heft, hit 12% harder per burden, up to 60%.",
		"per_burden": 0.12,
		"cap_bonus": 0.60,
	},
}


static func all_cross_system() -> Dictionary:
	var out := CROSS_SYSTEM.duplicate(true)
	for key in CROSS_SYSTEM_W50:
		out[key] = (CROSS_SYSTEM_W50[key] as Dictionary).duplicate(true)
	return out


static func cross_system_ids(include_w50 := true) -> Array:
	return (CROSS_SYSTEM.keys() + CROSS_SYSTEM_W50.keys()) if include_w50 else CROSS_SYSTEM.keys()


const CROSS_SYSTEM_NAMES: Array[String] = [
	"mass", "speed", "anchor", "arc", "bounce", "split", "heat", "kinetic",
	"pull", "consumable", "active", "orbital", "magnet", "pierce", "husk", "burden",
]


static func cross_system_row_read(id: String) -> Dictionary:
	if CROSS_SYSTEM.has(id):
		return CROSS_SYSTEM[id] as Dictionary
	if CROSS_SYSTEM_W50.has(id):
		return CROSS_SYSTEM_W50[id] as Dictionary
	return {}


static func cross_system_row(id: String) -> Dictionary:
	var row := cross_system_row_read(id)
	return row.duplicate(true) if not row.is_empty() else {}


static func system_uses_context(system: String) -> bool:
	return system in ["mass", "pull", "consumable", "active", "husk", "burden"]


static func _cross_pair(id: String) -> Array:
	var row := cross_system_row_read(id)
	if row.is_empty():
		return []
	var systems: Array = row.get("systems", [])
	return systems if systems.size() == 2 else []


static func _pair_counts_awake(ctx_a: bool, ctx_b: bool, count_a: int, only_a: String, count_b: int, only_b: String) -> bool:
	if (ctx_a and ctx_b) or (ctx_a and count_b > 0) or (ctx_b and count_a > 0):
		return true
	return count_a > 0 and count_b > 0 and (count_a >= 2 or count_b >= 2 or only_a != only_b)


static func pair_uses_context(id: String) -> bool:
	var systems := _cross_pair(id)
	return not systems.is_empty() and (system_uses_context(String(systems[0])) or system_uses_context(String(systems[1])))


static func add_part_systems(part_id: String, tags: Array, bits: int, sys_count: Dictionary, sys_only: Dictionary) -> void:
	for sys in CROSS_SYSTEM_NAMES:
		if part_matches_system(sys, part_id, tags, bits):
			var n := int(sys_count.get(sys, 0)) + 1
			sys_count[sys] = n
			if n == 1:
				sys_only[sys] = part_id


static func index_part_systems(held: Array, part_info: Callable) -> Dictionary:
	var sys_count := {}
	var sys_only := {}
	var seen := {}
	for raw_id in held:
		seen[String(raw_id)] = true
	for key in seen:
		var part_id := String(key)
		if not evolution_live(part_id, seen):
			continue
		var info: Dictionary = part_info.call(part_id) if part_info.is_valid() else {}
		var tags: Array = info.get("tags", [])
		add_part_systems(part_id, tags, int(info.get("bits", 0)), sys_count, sys_only)
	return {"count": sys_count, "only": sys_only}


static func pair_awake_indexed(id: String, sys_count: Dictionary, sys_only: Dictionary, context := {}) -> bool:
	var systems := _cross_pair(id)
	if systems.is_empty():
		return false
	var sys_a := String(systems[0])
	var sys_b := String(systems[1])
	return _pair_counts_awake(
		_context_has_system(sys_a, context), _context_has_system(sys_b, context),
		int(sys_count.get(sys_a, 0)), String(sys_only.get(sys_a, "")),
		int(sys_count.get(sys_b, 0)), String(sys_only.get(sys_b, "")))


static func cross_system_active(held: Array, part_info: Callable, context := {}) -> Array:
	var idx := index_part_systems(held, part_info)
	var sys_count: Dictionary = idx["count"]
	var sys_only: Dictionary = idx["only"]
	var out: Array = []
	for id in cross_system_ids(true):
		if pair_awake_indexed(id, sys_count, sys_only, context):
			out.append(id)
	return out


static func cross_system_awake(id: String, held: Array, part_info: Callable, context := {}) -> bool:
	var systems := _cross_pair(id)
	if systems.is_empty():
		return false
	var sys_a := String(systems[0])
	var sys_b := String(systems[1])
	var ctx_a := _context_has_system(sys_a, context)
	var ctx_b := _context_has_system(sys_b, context)
	if ctx_a and ctx_b:
		return true
	if held.is_empty():
		return false
	var seen := {}
	for raw_id in held:
		seen[String(raw_id)] = true
	var count_a := 0
	var only_a := ""
	var count_b := 0
	var only_b := ""
	for key in seen:
		var part_id := String(key)
		if not evolution_live(part_id, seen):
			continue
		var info: Dictionary = part_info.call(part_id) if part_info.is_valid() else {}
		var tags: Array = info.get("tags", [])
		var bits: int = int(info.get("bits", 0))
		if not ctx_a and part_matches_system(sys_a, part_id, tags, bits):
			count_a += 1
			if count_a == 1:
				only_a = part_id
		if not ctx_b and part_matches_system(sys_b, part_id, tags, bits):
			count_b += 1
			if count_b == 1:
				only_b = part_id
		if _pair_counts_awake(ctx_a, ctx_b, count_a, only_a, count_b, only_b):
			return true
	return false


static func cross_system_declarations(include_w50 := false) -> Array:
	var source: Dictionary = all_cross_system() if include_w50 else CROSS_SYSTEM
	var cards: Array = []
	for key in source:
		var row: Dictionary = source[key]
		var systems: Array = row["systems"]
		cards.append({
			"id": key,
			"category": CATEGORY,
			"name": row["name"],
			"hint": "%s + %s" % [String(systems[0]).capitalize(), String(systems[1]).capitalize()],
			"clue": "Pair %s with %s" % [String(systems[0]), String(systems[1])],
			"text": row["text"],
			"systems": systems.duplicate(),
			"tags": row["tags"].duplicate(),
		})
	return cards


static func all_cross_system_declarations() -> Array:
	return cross_system_declarations(true)


static func cross_system_problems() -> Array:
	var found: Array = []
	var pairs := {}
	var all := all_cross_system()
	for id in all:
		var row: Dictionary = all[id]
		for key in ["name", "text", "systems", "tags", "color"]:
			if not row.has(key):
				found.append("%s missing %s" % [id, key])
		var systems: Array = row.get("systems", [])
		if systems.size() != 2 or String(systems[0]) == String(systems[1]):
			found.append("%s must pair two distinct systems" % id)
		else:
			var a := String(systems[0])
			var b := String(systems[1])
			var pk := (a + "+" + b) if a < b else (b + "+" + a)
			if pairs.has(pk):
				found.append("%s duplicates system pair %s of %s" % [id, pk, pairs[pk]])
			pairs[pk] = id
		if String(row.get("text", "")).strip_edges().is_empty():
			found.append("%s has empty text" % id)
	return found


static func part_matches_system(system: String, part_id: String, tags: Array, bits: int) -> bool:
	match system:
		"mass":
			return "mass" in tags
		"speed":
			return "speed" in tags
		"anchor":
			return "anchor" in tags
		"arc":
			return "arc" in tags or "chain" in tags
		"bounce":
			return ShotBits.has(bits, ShotBits.bit("bounce")) or "chain" in tags or "bounce" in tags
		"split":
			return ShotBits.has(bits, ShotBits.bit("split")) or "split" in tags
		"heat":
			return ShotBits.has(bits, ShotBits.bit("heat")) or "arc" in tags or "heat" in tags or part_id == "slag_furnace"
		"kinetic":
			return "kinetic" in tags or part_id in ["drop_weight", "fault_hammer", "ram_plow", "basalt_ram"]
		"pull":
			return ShotBits.has(bits, ShotBits.bit("pull")) or "anchor" in tags or "pull" in tags
		"consumable":
			return "consumable" in tags or part_id == "patch_tether"
		"active":
			return "active" in tags
		"orbital":
			return part_id in ["orbital_flywheel", "gyro_foundry"]
		"magnet":
			return part_id in ["magnet_spool", "magnet_coil", "scrap_gravity", "debt_collector"]
		"pierce":
			return ShotBits.has(bits, ShotBits.bit("pierce")) or "kinetic" in tags or part_id in ["helix_drill", "slag_pike", "horizon_optic"]
		"husk":
			return part_id in ["link_clips", "link_double"]
		"burden":
			return part_id in ["load_dividend", "debt_collector", "cracked_plating", "thin_pickings", "slack_coil"]
	return false


static func _context_has_system(system: String, context: Dictionary) -> bool:
	if context.is_empty():
		return false
	match system:
		"mass":
			return int(context.get("heft_class", 0)) >= 2 or float(context.get("mass", 0.0)) >= 120.0
		"pull":
			return bool(context.get("has_pull", false))
		"consumable":
			return bool(context.get("has_consumable", false))
		"active":
			return bool(context.get("has_active", false))
		"husk":
			return bool(context.get("has_husk", false))
		"burden":
			return int(context.get("burden_count", 0)) > 0 or bool(context.get("has_burden", false))
		_:
			return bool(context.get("has_" + system, false))
