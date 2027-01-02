extends RefCounted

# What a rack says about a piece, before the hit and after it: its name, its mark and at most five words of what it does.

const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const Icons := preload("res://src/ui/icons.gd")
const OfferEffect := preload("res://src/ui/offer_effect.gd")
const Parts := preload("res://src/build/parts.gd")
const Ware := preload("res://src/build/ware.gd")
const StartPicks := preload("res://src/core/start_picks.gd")

const NAME_WORDS := 2
const WORDS := 5
const POCKET := {"name": "Pocket Belt", "effect": "Carry two pocket tools", "icon": "cons_pocket_belt"}
const REPAIR := {"name": "Repair", "effect": "Mends a third of you", "icon": "res_health"}
# Parts whose own lines are all longer than five words.
const SHORT := {
	"reserve_tank": "+1 special, +1 movement charge", "flywheel": "Speed refills a movement charge", "halo_rig": "Fires a wide shot ring",
	"static_burr": "Hits sometimes arc onward", "overpressure": "Every 8s, one +60% hit", "tumbler_bearing": "Hard landings refill air jump",
	"brace_frame": "Big landings blunt hits", "fast_hands": "Prices drop 8%", "echo_locator": "Vault pings every 12s",
	"long_leash": "Loaded lines wait longer", "debt_collector": "Cogs fire coin shots", "patch_tether": "Held pocket tool hits harder",
	"sunforged_core": "Timed shots load double hits", "overcharge_coil": "Release bursts, sometimes refills", "ten_pin": "Smashes bowl over three more",
	"strike_pocket": "Third quick bounce hits double", "ring_wave": "Hits send a pulse ring", "scrap_geyser": "Pickups sometimes blast machines",
	"domino_wire": "Knocked machines knock others", "slag_pike": "Every sixth volley fuses", "clean_break": "Kills burst on nearby machines",
	"impact_driver": "Bounces hit like a shot", "last_word": "Near death, next hit doubles", "slipstream": "Speeding up speeds you more",
	"rebound_skin": "Bounces blunt the next hits", "salvage_drone": "Kills sometimes triple your magnet", "par_chip": "Clock shows your best split",
	"barbed_reel": "Harpoon smashes arc onward", "boomerang_spool": "Shots come back once", "slag_furnace": "Every fifth kill drops slag",
	"cushion_rail": "Throws bounce off one wall", "yo_yo_reel": "Beat throws come back once",
	"basalt_ram": "Breaking walls cracks the ground", "storm_capacitor": "Air hits charge your landing",
}


# {"name", "effect", "mark"} for what hangs on a hook.
static func of(ware: Ware) -> Dictionary:
	match ware.kind:
		Ware.Kind.POCKET:
			return _plain(POCKET)
		Ware.Kind.REPAIR:
			return _plain(REPAIR)
		Ware.Kind.PART, Ware.Kind.DEAR, Ware.Kind.GIFT:
			pass
	return of_piece(ware.id)


static func of_piece(id: String) -> Dictionary:
	if Parts.has(id):
		return {"name": _first(Parts.display_name(id), NAME_WORDS), "effect": effect_of(id), "mark": EquipmentMarks.for_id(id)}
	return _plain(StartPicks.row(StartPicks.LISTS.keys()[0], id))


static func _plain(plain: Dictionary) -> Dictionary:
	return {"name": plain["name"], "effect": plain["effect"], "mark": Icons.texture(plain["icon"])}


static func effect_of(id: String) -> String:
	var part := Parts.row(id)
	for line: String in [SHORT.get(id, ""), part.get("verb", ""), part.get("text", ""), " ".join(PackedStringArray(OfferEffect.compare(id, [])))]:
		if line != "" and line.split(" ", false).size() <= WORDS:
			return line.left(1).to_upper() + line.substr(1).trim_suffix(".")
	return ""


static func _first(line: String, count: int) -> String:
	return " ".join(line.split(" ", false).slice(0, count))
