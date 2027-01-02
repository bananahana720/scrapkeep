extends RefCounted

const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const Relics := preload("res://src/build/relics.gd")


const ROLES := {"weapon": "weapon", "movement": "move", "special": "special", "smash": "smash", "line": "line",
	"ultimate": "ult"}
const WORDS := {
	"arc_caster": "arc caster",
	"arc_ring": "voltaic ring",
	"grapple": "harpoon",
	"detonation_gauge": "arc discharge",
	"halo_discharge": "halo discharge",
	"arc_slam": "arc slam",
	"crater_slam": "crater slam",
	"rapid_laser": "rapid laser",
	"fan_burst": "fan burst",
	"overdrive_sprint": "overdrive sprint", "gunner_sprint": "sprint",
	"overdrive_blast": "overdrive blast",
	"point_blank": "point blank",
	"shockwave_skid": "shockwave skid",
	"auger_slam": "auger slam",
	"sticky_charge": "sticky charges",
	"sticky_rain": "sticky rain",
	"smoke_blink": "smoke blink",
	"detonation_line": "detonation line",
	"snare_detonate": "snare detonate",
	"demo_slam": "demo slam",
	"thermite_slam": "thermite slam",
	"claw_sweep": "claw sweep",
	"claw_rake": "claw rake",
	"claw_pull": "claw pull",
	"clamp": "claw clamp",
	"rend_slam": "rend slam",
	"rend_drag": "rend drag",
	"ledger_reader": "wire-tap spike",
	"ledger_echo": "tape echo",
	"flywheel_surge": "tape-reel surge",
	"plate_return": "hostile audit",
	"stamp_slam": "card-punch slam",
	"stamp_ink": "ink punch",
	"gather_plate": "dispatch beacon",
	"link_clips": "jumper splice",
	"link_double": "double splice",
	"balance_due": "wire-tap spike",
	"cannon_lane": "cannon lane",
	"cannon_lane_walk": "walking lane",
	"cannon_recoil": "recoil split",
	"cannon_plate": "cannon plate",
	"cannon_mortar": "siege mortar",
	"cannon_rush": "rush ring",
	"cannon_rush_wake": "rush wake",
	"line_reel": "line reel",
	"ult_default": "ultimate",
	"harpoon": "harpoon line",
	"boost": "boost", "sidestep": "sidestep",
	"bank_shot": "bank shot", "bank_arc": "bank arc", "cable_run": "cable run", "ball_lightning": "ball lightning", "outpost": "outpost",
	"line_drive": "line drive", "rail_vault": "rail vault", "foundry_cutter": "foundry cutter", "prism_cutter": "prism cutter", "juggernaut_drive": "juggernaut drive",
	"cable_charge": "cable charge", "cable_cluster": "cable cluster", "windhover": "hovering mortar",
	"air_raid": "air raid", "minelayer": "minelayer",
	"claw_drag": "claw drag", "claw_whirl": "claw whirl", "redjaw_rend": "redjaw rend", "rake_run": "rake run", "vice_leap": "vice leap",
	"plate_audit": "audit trail", "plate_flywheel": "flywheel throw",
	"cannon_lane_charge": "lane charge",
	"cannon_fire_mission": "fire mission",
	"cannon_creeping_barrage": "creeping barrage",
	"cannon_plate_mortar": "plate mortar",
	"forked_lead": "forked lead", "wire_skip": "wire skip",
	"cross_connect": "cross connect", "ground_fault": "ground fault",
	"jumper_splice": "jumper splice", "switchyard": "switch yard",
}

const EXTRAS := {
	"vault": {"verb": "jump", "icon": "ab_sable_vault", "words": "vault kick", "card": true},
	"glide": {"verb": "jump", "icon": "ab_kest_glide", "words": "glide, rocket", "card": true},
	"pylon": {"verb": "interact", "icon": "ab_sable_mount", "words": "wall mount", "card": false},
}
const SLOT_VERBS := {"weapon": "select", "special": "select", "smash": "winch", "line": "select", "ultimate": "ultimate"}
const BAR_ROW := ["weapon", "special", "line", "ultimate"]

const FANTASY := {
	"pylon_engineer": "Vault off walls. Launch from pylons.",
	"runner_gunner": "Sprint through crowds. Throws skip between machines.",
	"demolitions_caster": "Vanish in smoke. Light the line.",
	"tarn": "Claw in close. Clamp, then rend.",
	"tally": "Pull them together. Discharge.",
	"remembered_cannon": "Fire downrange. Throws land like shells.",
	"line_splicer": "Live wire. Shoot again to reel throws back.",
}


static func _verb_key(verb: String, live: bool) -> String:
	return Glyphs.of(verb) if live else Bindings.glyph(verb)


static func _slot_key(slot: String, def, live: bool) -> String:
	if AbilityState.NUMBER.has(slot):
		var n := int(AbilityState.NUMBER[slot])
		var fallback := "key_%d" % n
		return Glyphs.of_action("cl_bay_%d" % n, fallback) if live else fallback
	return _verb_key(slot_verb(slot, def), live)


static func keys(def, live := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if def == null:
		return out
	for slot in BAR_ROW:
		var ability := String(def.get("%s_id" % slot))
		if ability == "":
			continue
		var key := _slot_key(slot, def, live)
		out.append(_record(def, slot, ability, key, "bar"))
	var movement_id := String(def.movement_id)
	var movement: Dictionary = AbilityState.ABILITIES.get(movement_id, {})
	var grapple: bool = "grapple" in movement.get("augments", [])
	if grapple:
		out.append(_record(def, AbilityState.MOVEMENT, movement_id, _verb_key("harpoon", live), "chip"))
		out.append(_shared(def, "boost", "chip", live))
	else:
		var step := _sidestep(def, live)
		if not step.is_empty():
			out.append(step)
		if step.is_empty() or step["key"] != _verb_key("harpoon", live):
			out.append(_shared(def, "harpoon", "chip", live))
		out.append(_record(def, AbilityState.MOVEMENT, movement_id, _verb_key("boost", live), "chip"))
	out.append(_record(def, AbilityState.SMASH, String(def.smash_id), _verb_key("haul", live), "chip"))
	for grant in movement.get("augments", []):
		if EXTRAS.has(grant):
			var extra: Dictionary = EXTRAS[grant]
			out.append({"slot": "extra", "ability": grant, "icon": extra["icon"], "key": _verb_key(extra["verb"], live),
				"words": extra["words"], "card": extra["card"], "row": "extra"})
	return out


static func fallback_icon(def, slot: String, fallback: String) -> String:
	var pilot := String(def.display_name).to_lower() if is_instance_valid(def) else ""
	return "ab_%s_%s" % [pilot, ROLES.get(slot, fallback)]


static func _record(def, slot: String, ability: String, key: String, row_name: String) -> Dictionary:
	var fallback := fallback_icon(def, slot, slot)
	return {"slot": slot, "ability": ability,
		"icon": AbilityState.icon_for(AbilityState.icons_for(def), slot, ability, fallback),
		"key": key, "words": WORDS.get(ability, ability.replace("_", " ")), "card": true, "row": row_name}


# Empty for a pilot without one. Where it has the hook's key, the hook is the third tool.
static func _sidestep(def: ClassDef, live := false) -> Dictionary:
	var movement: Dictionary = AbilityState.ABILITIES.get(String(def.movement_id), {})
	if not "sidestep" in movement.get("augments", []):
		return {}
	var out := _shared(def, "sidestep", "chip", live)
	out["key"] = _verb_key("harpoon" if ChallengeDials.f("kit.own_right_click") > 0.0 else "boost", live)
	return out


static func _shared(_def, verb: String, row_name: String, live := false) -> Dictionary:
	return {"slot": verb, "ability": verb, "icon": Bindings.icon("boost" if verb == "sidestep" else verb), "key": "" if verb == "sidestep" else _verb_key(verb, live),
		"words": WORDS.get(verb, verb), "card": true, "row": row_name}


# Before a pilot is chosen there is no kit, and every ball boosts.
static func slot_verb(slot: String, def) -> String:
	if slot != AbilityState.MOVEMENT:
		return SLOT_VERBS[slot]
	if def == null:
		return "boost"
	var movement: Dictionary = AbilityState.ABILITIES.get(String(def.movement_id), {})
	return "harpoon" if "grapple" in movement.get("augments", []) else "boost"


static func card_keys(def) -> Array[Dictionary]:
	return keys(def, true).filter(func(k): return k["card"])


static func card_keys_for(def, profile = null, sitting := false) -> Array[Dictionary]:
	var base := card_keys(def)
	if def == null or profile == null:
		return base
	var equipped := MetaOptions.equipped_alt_loadouts(profile, String(def.id), false, sitting)
	if equipped.is_empty():
		return base
	var out: Array[Dictionary] = []
	for rec in base:
		var copy := rec.duplicate(true)
		var slot := String(copy.get("slot", ""))
		if equipped.has(slot):
			var alt_id := String(equipped[slot])
			var alt := MetaOptions.alt_loadout(alt_id)
			var relic := Relics.row(String(alt.get("relic", "")))
			var swap_id := String(relic.get("swap", ""))
			if swap_id != "":
				copy["ability"] = swap_id
				copy["icon"] = AbilityState.icon_for(AbilityState.icons_for(def), slot, swap_id, copy.icon)
				copy["words"] = WORDS.get(swap_id, String(alt.get("name", swap_id.replace("_", " "))))
				copy["swapped"] = true
				copy["alt_id"] = alt_id
				copy["alt_name"] = String(alt.get("name", ""))
		out.append(copy)
	return out


static func by_key(def) -> Dictionary:
	var out := {}
	for record in keys(def):
		out[record["key"]] = record
	return out


static func fantasy(def) -> String:
	if def == null:
		return ""
	if def.two_guns:
		return "Let it come close. Step aside. Both guns load."
	if FANTASY.has(def.id):
		return FANTASY[def.id]
	var pitch: String = def.pitch
	var stop := pitch.find(". ")
	return pitch.left(stop + 1) if stop >= 0 else pitch
