# smoke: timeout=60s
extends SceneTree

@warning_ignore_start("return_value_discarded")

# A run that ends early can still open another way to play whoever can be played: with a hard move, not only with a boss.

const AchievementsPage := preload("res://src/ui/achievements_page.gd")
const Achievements := preload("res://src/core/achievements.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const Profile := preload("res://src/core/profile.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("hard_moves_test")


func _initialize() -> void:
	for def: ClassDef in ClassDef.all():
		if not ClassDef.waits_for_body(def.id):
			_pilot(def.id)
	quit(_t.verdict())


func _pilot(pilot: String) -> void:
	var move := _hard_move(pilot)
	if not _t.check("%s has a hard move that opens another way to play" % pilot, move != ""):
		return
	var alt := MetaOptions.alt_opened_by(move)
	var opens := "Opens %s" % MetaOptions.alt_loadout(alt)["name"]
	var store := Profile.new("user://hard_moves_%s.json" % pilot)
	store.load_profile()
	_t.check("%s is shut at first" % alt, not MetaOptions.equip_alt_loadout(store, alt))
	_t.eq("the goals page says what %s opens" % move, AchievementsPage.reading(move, store, null)["text"],
		"%s %s." % [Achievements.row(move)["text"], opens])
	store.earn(move, 1.0)
	_t.check("%s can be worn after the move" % alt, MetaOptions.equip_alt_loadout(store, alt))
	_t.check("and its card says so", Achievements.toast_text(move).ends_with(opens))


func _hard_move(pilot: String) -> String:
	for id: String in Achievements.ROWS:
		var on: String = Achievements.ROWS[id]["on"]
		if on in ["synergy_discovered", "ultimate_landed"] and MetaOptions.alt_loadout(MetaOptions.alt_opened_by(id)).get("pilot") == pilot:
			return id
	return ""
