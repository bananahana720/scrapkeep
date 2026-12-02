extends RefCounted

const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const HullMark := preload("res://src/world/hull_mark.gd")


const POWER_CONTRACT := {
	"weapon": Weapons.RAPID_LASER, "distance_m": 5.0, "neighbours": 3,
	"neighbour_spacing_m": 3.0, "ticks_per_second": 90,
}

var parts: Array = []
var mods := {}
var cooldown_scale := 1.0
var patterns := {}
var transformers: Array = []
var triggers := {}
var magnet := 1.0
var kill_scrap := 1.0
var max_hp_bonus := 0.0
var dials := {}
var synergies: Array = []
var w52_synergies: Array = []
var punch := 0.0
var panel_punch := 0.0
var adds := {}


static func counted_defs(held: Array) -> Array:
	var out: Array = []
	var copies := {}
	for part_id in held:
		var d: Resource = Parts.def(part_id)
		if d == null or not Synergies.evolution_live(part_id, held):
			continue
		copies[part_id] = copies.get(part_id, 0) + 1
		if not d.levels.is_empty():
			if copies[part_id] > 1:
				continue
			d = Parts.def_at(part_id, Parts.level_of(part_id, held))
		elif d.stack_rule != "hyperbolic" and d.stack_cap >= 1.0 and copies[part_id] > int(d.stack_cap):
			continue
		out.append(d)
	return out


static func from_parts(held: Array) -> RefCounted:
	var sheet: RefCounted = new()
	sheet.parts = held.duplicate()
	for d in counted_defs(held):
		sheet.fold_mods(d.mods)
		sheet.fold_patterns(d.patterns)
		sheet.fold_elements(d.elements)
		sheet.cooldown_scale *= d.cooldown_scale
		sheet.magnet *= d.magnet
		sheet.kill_scrap *= d.kill_scrap
		sheet.max_hp_bonus += d.max_hp_bonus
		sheet.punch += d.punch
	var counted_makers := Parts.maker_counts(held)
	sheet.synergies = Synergies.active(counted_makers)
	for key in sheet.synergies:
		sheet.fold_row(Synergies.ROWS[key])
	sheet.w52_synergies = Synergies.active_w52(counted_makers)
	for key in sheet.w52_synergies:
		sheet.fold_row(Synergies.ROWS_W52[key])
	return sheet


func clone() -> RefCounted:
	var out: RefCounted = get_script().new()
	out.parts = parts.duplicate(true)
	out.mods = mods.duplicate(true)
	out.cooldown_scale = cooldown_scale
	out.patterns = patterns.duplicate(true)
	out.transformers = transformers.duplicate(true)
	out.triggers = triggers.duplicate(true)
	out.magnet = magnet
	out.kill_scrap = kill_scrap
	out.max_hp_bonus = max_hp_bonus
	out.dials = dials.duplicate(true)
	out.synergies = synergies.duplicate(true)
	out.w52_synergies = w52_synergies.duplicate(true)
	out.punch = punch
	out.panel_punch = panel_punch
	out.adds = adds.duplicate(true)
	return out


func fold_row(row: Dictionary) -> void:
	fold_mods(row.get("mods", {}))
	fold_patterns(row.get("patterns", {}))
	fold_elements(row.get("elements", {}))
	fold_synergy_meta(row)


func fold_synergy_meta(row: Dictionary) -> void:
	for t in row.get("transformers", []):
		if not t in transformers:
			transformers.append(t)
	var row_dials: Dictionary = row.get("dials", {})
	for dial in row_dials:
		dials[dial] = dials.get(dial, 1.0) * row_dials[dial]


func fold_mods(part_mods: Dictionary) -> void:
	for knob in part_mods:
		mods[knob] = mods.get(knob, 1.0) * part_mods[knob]


func fold_patterns(part_patterns: Dictionary) -> void:
	for pattern in part_patterns:
		patterns[pattern] = patterns.get(pattern, 0) + part_patterns[pattern]


func fold_elements(part_elements: Dictionary) -> void:
	for action in part_elements:
		var list: Array = triggers.get(action, [])
		var given = part_elements[action]
		for element in (given if given is Array else [given]):
			if not element in list:
				list.append(element)
		triggers[action] = list


func apply(tuning, run) -> void:
	tuning.clear_mods()
	for knob in mods:
		tuning.set_mod(knob, mods[knob])
	for key in adds:
		tuning.set_add(key, adds[key])
	tuning.boost_cooldown_scale = cooldown_scale
	if run != null:
		var ceiling: float = HullMark.ceiling(run, run.base_max_hp() + max_hp_bonus)
		if not is_equal_approx(run.max_hp, ceiling):
			run.set_max_hp(ceiling)


func mod(knob: String) -> float:
	return mods.get(knob, 1.0)


func pattern_level(pattern_id: String) -> int:
	return patterns.get(pattern_id, 0)


func elements_for(action: String) -> Array:
	return triggers.get(action, [])


func dial(key: String) -> float:
	return dials.get(key, 1.0)


func active_w52_synergies() -> Array:
	if not w52_synergies.is_empty():
		return w52_synergies.duplicate()
	return Synergies.active_w52(Parts.maker_counts(parts))


func has_w52_synergy(id: String) -> bool:
	return id in active_w52_synergies()


func has_w52_evolution(part_id: String) -> bool:
	return Synergies.evolved_live(part_id, parts)


static func redline_spend_mult(redline) -> float:
	if redline == null or not redline.has_method("spend_bonus_mult"):
		return 1.0
	return float(redline.spend_bonus_mult())


func lattice_chain_jumps() -> int:
	if not "storm_lattice" in transformers or pattern_level("cross_split") == 0:
		return 0
	return Synergies.ROWS["storm_lattice"]["patterns"]["chain_arc"]


func power() -> float:
	var ids: Array = parts.duplicate()
	for _jump in lattice_chain_jumps():
		ids.append("chain_arc")
	var base: Resource = Weapons.base(POWER_CONTRACT["weapon"])
	var pattern: Resource = base.transformed(ids)
	var chain := 1.0
	for jump in mini(pattern.chain_jumps, POWER_CONTRACT["neighbours"]):
		chain += pow(pattern.chain_falloff, jump + 1)
	var rate: float = clampf(pattern.rate * mod("weapon_rate"), Pattern.MIN_RATE, Pattern.MAX_RATE) / base.rate
	var bolt_power: float = pattern.damage / base.damage * mod("weapon_damage") * rate * pattern.volley_size() * chain
	var vent_power := 0.0
	if "gatling_heart" in ids:
		var grow: Dictionary = Parts.micro_mutation("gatling_heart")
		if float(POWER_CONTRACT["distance_m"]) <= float(grow.get("radius_m", 5.5)):
			var every := float(maxi(1, int(grow.get("every_shots", 12))))
			vent_power = (rate / every) * (float(grow.get("damage_base", 18.0)) * mod("weapon_damage") / base.damage)
	return bolt_power + vent_power
