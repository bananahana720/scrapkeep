extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")

const SRC := "res://src/"
const OWNERS: Array[String] = ["core/run_state.gd"]
const FIELD := "(?m)^(?:static\\s+|@[a-z0-9_]+(?:\\([^)]*\\))?\\s+)*var\\s+([a-z_][a-z0-9_]*)"
const WRITE := "(?<![A-Za-z0-9_])_?run\\.(?|(%s)\\b(?:\\[[^\\]\\n]*\\])*[ \\t]*(?:[-+*/]?=(?!=)|\\.(?:append|append_array|push_back|push_front|pop_back|pop_front|pop_at|erase|clear|assign|merge|remove_at|insert|sort|resize|fill|get_or_add)\\()|set\\(\"(%s)\")"

const HAND_INS: Array[String] = [
	"build/build.gd armor_mode",
	"build/build.gd brace_hook",
	"build/build.gd death_save_hook",
	"build/build.gd deflect_hook",
	"build/build.gd mitigation",
	"build/build.gd scrap_per_hp",
	"build/build.gd ward_hook",
	"build/build.gd wear_on",
	"combat/combat.gd specials",
	"combat/combat.gd taken_hook",
	"combat/ultimate.gd defend_hook",
	"combat/ultimate.gd ride_hook",
	"core/flow.gd route_seed",
	"dev/dev_fight.gd invulnerable",
	"dev/dev_fight.gd run_seed_override",
	"dev/dev_session.gd run_seed_override",
	"game.gd bot_driven",
]
const BAGS: Array[String] = [
	"boss/boss.gd extra",
	"build/build.gd extra",
	"build/build.gd metrics",
	"core/flow.gd extra",
	"core/hull_mark.gd trade_memory",
	"core/progress.gd extra",
	"core/shift_variants.gd extra",
	"core/work_orders.gd extra",
	"game.gd extra",
	"world/pockets/pocket_draw.gd pocket_draw_cache",
]
const AHEAD_PLAN: Array[String] = [
	"world/activities.gd pocket_draw_cache",
	"world/activities.gd stage",
	"world/activities.gd trade_memory",
]
const LIFECYCLE: Array[String] = [
	"core/flow.gd death_save_spent",
	"core/flow.gd landed",
	"core/flow.gd over",
	"core/flow.gd world",
	"core/progress.gd settled",
]
const COMPANION_DOCS: Array[String] = [
	"build/build.gd companion",
	"core/flow.gd companion",
	"presentation/companion_body.gd companion",
	"ui/companion_panel.gd companion",
	"ui/workshop.gd companion",
]
const MARKS: Array[String] = [
	"world/world.gd class_rewarded",
]
const PAY_HULL: Array[String] = [
	"build/consumables.gd hp",
	"build/consumables.gd since_damage",
	"combat/consumable_runtime.gd hp",
	"combat/consumable_runtime.gd since_damage",
	"world/stake_devices.gd hp",
	"world/stake_devices.gd since_damage",
	"world/trade_pockets.gd hp",
	"world/trade_pockets.gd since_damage",
]
const SPEND_CORES: Array[String] = [
	"build/consumables.gd bonus_cores",
	"world/stake_devices.gd bonus_cores",
]
const REFILL: Array[String] = [
	"game.gd hp",
]
const ADD_COMPANION_PIECE: Array[String] = [
	"world/activities.gd companion",
]
const RECORD_KILL: Array[String] = [
	"combat/combat.gd kill_tags",
]
const ADOPT_RELIC_PARTS: Array[String] = [
	"build/relic_sync.gd parts",
	"build/relic_sync.gd relics",
]
const MARK_PICK_OPENED: Array[String] = [
	"world/world.gd pick_opened",
]
const ADD_BREW: Array[String] = [
	"build/shop.gd brew",
	"build/shop.gd brew_stage",
]


class Recorder:
	var failed: Array[String] = []

	func check(label: String, ok: bool, _detail: String = "") -> bool:
		if not ok:
			failed.append(label)
		return ok


func _fields(t, owners: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for owner in owners:
		for hit in SourceScan.search(t, SourceScan.text(t, SRC + owner), FIELD):
			out.append(hit.get_string(1))
	return out


func _write_pattern(fields: Array[String]) -> String:
	var names := "|".join(fields)
	return WRITE % [names, names]


func run(t) -> void:
	t.eq("fixture control: the field pattern reads members, not locals",
		SourceScan.search(t, "static var foo := 1\n@export var bar := 2\n\tvar local := 3\nvar hp := 0.0\n", FIELD).map(func(m: RegExMatch) -> String: return m.get_string(1)),
		["foo", "bar", "hp"])
	var plant: Array[String] = ["hp", "parts", "settled", "over"]
	t.eq("fixture control: the write pattern reads assignments, mutators and set()",
		SourceScan.search(t, "\tctx.run.hp = 1.0\n\tif run.hp == 2.0:\n\tgame.run.parts.append(id)\n\t_run.settled.erase(id)\n\tmy_run.hp = 3.0\n\trun.set(\"over\", true)\n", _write_pattern(plant)).map(func(m: RegExMatch) -> String: return m.get_string(1)),
		["hp", "parts", "settled", "over"])
	var rec := Recorder.new()
	t.eq("an owner that does not open yields no field", _fields(rec, ["core/no_such_owner.gd"]), [] as Array[String])
	t.eq("an owner that does not open fails the read", rec.failed, ["source scan reads " + SRC + "core/no_such_owner.gd"])
	var fields := _fields(t, OWNERS)
	t.check("RunState fields are read from its source", "hp" in fields and "companion" in fields, "%d fields" % fields.size())
	var rows := {}
	var hits: Dictionary = SourceScan.captures(t, [SRC.trim_suffix("/")], _write_pattern(fields))
	for path in hits:
		var file := String(path).trim_prefix(SRC)
		if file in OWNERS:
			continue
		for row in hits[path]:
			rows["%s %s" % [file, row[1]]] = true
	var found: Array[String] = []
	found.assign(rows.keys())
	found.sort()
	var allowed: Array[String] = []
	for group in [HAND_INS, BAGS, AHEAD_PLAN, LIFECYCLE, COMPANION_DOCS, MARKS, PAY_HULL, SPEND_CORES, REFILL, ADD_COMPANION_PIECE, RECORD_KILL, ADOPT_RELIC_PARTS, MARK_PICK_OPENED, ADD_BREW]:
		allowed.append_array(group)
	allowed.sort()
	t.eq("only the listed src files write RunState fields from outside its owner", found, allowed)
