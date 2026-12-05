extends SceneTree

const Parts := preload("res://src/build/parts.gd")
const PartOffers := preload("res://src/build/part_offers.gd")
const Synergies := preload("res://src/build/synergies.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")

const PILOTS := ["pylon_engineer", "runner_gunner", "demolitions_caster", "tarn", "tally", "remembered_cannon"]
const RARITIES := [["common"], ["rare"], ["relic"], ["evolved"], ["common", "rare", "relic"]]
const NOT_MOVEMENT := ["weapon_damage", "weapon_rate", "weapon_range", "turret_damage", "harpoon_lock_deg"]
const FIVE := {
	"grip_tread": [["anchor"], "roll", "runner_gunner"],
	"live_line": [["arc"], "harpoon", ""],
	"vent_baffle": [["speed"], "boost", "tally"],
	"spring_shims": [["spiral"], "jump", "pylon_engineer"],
	"drop_weight": [["mass"], "haul", ""],
}
const EVOLUTIONS := {"tesla_pylon": ["focus_lens", "live_line"], "lightning_rod": ["arc_coil", "drop_weight"]}

var _t := preload("res://tests/support/t.gd").new("parts_pool_movement_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	Synergies.set_table(AlphaDefs)
	_t.check("the alpha table lists its parts", PartOffers.listed_only(), "offer_pool must read the alpha table")
	_pool_is_clear()
	_five_rows()
	_shared_verbs_act()
	_evolutions()
	quit(_t.verdict())


func _movement_mods(part_id: String) -> Array:
	var d: Resource = Parts.def(part_id)
	var found: Array = []
	for knob in d.mods:
		if not knob in NOT_MOVEMENT:
			found.append(knob)
	if d.cooldown_scale != 1.0:
		found.append("cooldown_scale")
	return found


func _pool_is_clear() -> void:
	var offered := 0
	var bad: Array = []
	for pilot in PILOTS:
		for rarities in RARITIES:
			for id in Parts.offer_pool(pilot, rarities):
				offered += 1
				var only: String = Parts.row(id).get("class_id", "")
				if only == "" and not _movement_mods(id).is_empty():
					bad.append("%s offered to %s with %s" % [id, pilot, _movement_mods(id)])
	_t.check("the pools are not empty", offered > 0, str(offered))
	_t.eq("no shared part in any pilot's pool carries a movement mod", bad, [])
	var listed_bad: Array = []
	for id in AlphaDefs.PARTS:
		var row: Dictionary = Parts.row(id)
		if row.get("class_id", "") == "" and not _movement_mods(id).is_empty():
			listed_bad.append(id)
	_t.eq("no shared part on the alpha list carries a movement mod", listed_bad, [])


func _five_rows() -> void:
	for id in FIVE:
		var want: Array = FIVE[id]
		var row: Dictionary = Parts.row(id)
		_t.check("%s is on the alpha list" % id, id in AlphaDefs.PARTS, "")
		_t.eq("%s tags" % id, row.get("tags", []), want[0])
		_t.eq("%s touches" % id, row.get("touches", ""), want[1])
		_t.eq("%s class_id" % id, row.get("class_id", ""), want[2])
		for pilot in PILOTS:
			var offered: bool = id in Parts.offer_pool(pilot, ["common"])
			_t.eq("%s is offered to %s only if shared or its own" % [id, pilot], offered, want[2] == "" or want[2] == pilot)
		if want[2] == "":
			_t.eq("%s has no movement mod" % id, _movement_mods(id), [])


func _shared_verbs_act() -> void:
	var live: Dictionary = Parts.row("live_line")
	_t.eq("live_line widens the harpoon lock cone and touches harpoon", [live.get("touches", ""), live.get("mods", {}).has("harpoon_lock_deg")], ["harpoon", true])
	_t.check("live_line no longer duplicates focus_lens's weapon range", not live.get("mods", {}).has("weapon_range"), "")
	var drop: Dictionary = Parts.row("drop_weight")
	_t.eq("drop_weight fires on a smash", drop.get("trigger", ""), "on_smash")
	_t.eq("drop_weight arms the pins a smash throws", drop.get("effect", {}).get("do", ""), "pin_bonus")
	_t.check("drop_weight no longer adds hull", not drop.has("max_hp_bonus"), "")


func _evolutions() -> void:
	for synergy in EVOLUTIONS:
		for pilot in PILOTS:
			var pool: Array = Parts.offer_pool(pilot, ["common"])
			for ingredient in EVOLUTIONS[synergy]:
				_t.check("%s ingredient %s is in %s's common pool" % [synergy, ingredient, pilot], ingredient in pool, "")
		var into: String = ""
		for key in Synergies.EVOLUTIONS:
			if Synergies.evolution_of(key) == synergy and Synergies.EVOLUTIONS[key] == EVOLUTIONS[synergy]:
				into = key
		_t.check("%s still evolves" % synergy, into != "" and Parts.EVOLVED.has(into), into)
