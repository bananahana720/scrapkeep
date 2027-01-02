# smoke: timeout=60s
extends SceneTree

@warning_ignore_start("return_value_discarded")

# A run that ends early can still open another way to play whoever can be played: with a hard move, not only with a boss.

const AbilityState := preload("res://src/core/ability_state.gd")
const AchievementsPage := preload("res://src/ui/achievements_page.gd")
const Achievements := preload("res://src/core/achievements.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const Profile := preload("res://src/core/profile.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("hard_moves_test")


# Whose own kit has the move. Everybody else could not make it.
const MOVES := {
	"pylon_engineer": "ach_sable_parting_shot",
	"runner_gunner": "ach_rivet_line_true",
	"demolitions_caster": "ach_kest_tick_tick_boom",
	"tarn": "ach_tarn_dragged",
	"tally": "ach_tally_punch_tape",
	"remembered_cannon": "ach_cannon_recital",
	"line_splicer": "ach_patch_switchyard",
}
# A second way for each pilot who can be played, and the stock ability it stands in for.
const SECOND := {
	"ach_sable_cable_runs": ["pylon_engineer", "detonation_gauge"],
	"ach_rivet_full_breach": ["runner_gunner", "line_drive"],
	"ach_cannon_time_on_target": ["remembered_cannon", "cannon_plate"],
}
# These do all that the stock one does and more, so they have to refill slower.
const DEARER: Array[String] = ["halo_discharge", "rail_vault"]


func _initialize() -> void:
	for def: ClassDef in ClassDef.all():
		if MOVES.has(def.id):
			_pilot(def.id, MOVES[def.id], not ClassDef.waits_for_body(def.id))
		else:
			_t.check("%s cannot be played before there is a move" % def.id, ClassDef.waits_for_body(def.id))
	for move: String in SECOND:
		_pilot(SECOND[move][0], move, true)
		_price(move, SECOND[move][1])
	quit(_t.verdict())


func _price(move: String, stock: String) -> void:
	var now: String = MetaOptions.alt_loadout(MetaOptions.alt_opened_by(move))["swap"]
	var waits: float = AbilityState.ABILITIES[now]["cooldown"]
	var usual: float = AbilityState.ABILITIES[stock]["cooldown"]
	_t.check("%s costs something against %s" % [now, stock], waits > usual if now in DEARER else waits == usual, "%.1f s, usual %.1f s" % [waits, usual])


func _pilot(pilot: String, move: String, playable: bool) -> void:
	var alt := MetaOptions.alt_opened_by(move)
	var row := MetaOptions.alt_loadout(alt)
	if not _t.eq("%s opens another way to play its own pilot" % move, row.get("pilot"), pilot):
		return
	var store := Profile.new("user://hard_moves_%s.json" % move)
	store.load_profile()
	_t.check("%s is shut at first" % alt, not MetaOptions.equip_alt_loadout(store, alt))
	var opens := "New kit: %s" % row["name"]
	var told: String = AchievementsPage.reading(move, store, null)["text"]
	var secret: bool = Achievements.row(move).get("hidden", false)
	_t.eq("the goals page says what %s opens, unless it is a secret" % move, told.ends_with(" %s." % opens), playable and not secret)
	store.earn(move, 1.0)
	_t.check("%s can be worn after the move" % alt, MetaOptions.equip_alt_loadout(store, alt))
	_t.eq("and its card says so", Achievements.toast_text(move).ends_with(opens), playable)
