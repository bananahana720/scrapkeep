extends RefCounted

const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")

const MODE_OLD := "old"
const MODE_NEW := "new"
# The ordinary game keeps its guns until the player picks the new ones at the test bench.
const DEFAULT_MODE := MODE_OLD

const PROFILE_PATHS := {
	"arc_caster": "res://src/core/resources/weapons/arc_caster.tres",
	"pylon_turret": "res://src/core/resources/weapons/pylon_turret.tres",
	"rapid_laser": "res://src/core/resources/weapons/rapid_laser.tres",
	"sticky_charge": "res://src/core/resources/weapons/sticky_charge.tres",
	"claw_sweep": "res://src/core/resources/weapons/claw_sweep.tres",
	"ledger_reader": "res://src/core/resources/weapons/ledger_reader.tres",
	"cannon_lane": "res://src/core/resources/weapons/cannon_lane.tres",
	"forked_lead": "res://src/core/resources/weapons/forked_lead.tres",
}

const ALIASES := {
	"balance_due": "ledger_reader",
	"gather_plate": "ledger_reader",
	"link_clips": "ledger_reader",
	"arc_ring": "arc_caster",
	"fan_burst": "rapid_laser",
	"sticky_rain": "sticky_charge",
	"claw_rake": "claw_sweep",
	"ledger_echo": "ledger_reader",
	"cannon_lane_walk": "cannon_lane",
}

static var mode: String = DEFAULT_MODE
static var _cache: Dictionary[String, WeaponFeelProfile] = {}
static var _mode_rev: int = 0


static func reset_for_tests() -> void:
	mode = DEFAULT_MODE
	_cache.clear()
	_mode_rev = 0


static func is_new() -> bool:
	return mode == MODE_NEW


static func mode_rev() -> int:
	return _mode_rev


static func set_mode(next_mode: String) -> String:
	var clean := MODE_OLD if next_mode == MODE_OLD or next_mode == "legacy" else MODE_NEW
	if clean != mode:
		mode = clean
		_mode_rev += 1
	return mode


static func toggle_mode() -> String:
	return set_mode(MODE_OLD if is_new() else MODE_NEW)


static func mode_label() -> String:
	return "New hardware" if is_new() else "Old baseline"


static func canonical_id(weapon_id: String) -> String:
	if PROFILE_PATHS.has(weapon_id):
		return weapon_id
	if ALIASES.has(weapon_id):
		return String(ALIASES[weapon_id])
	return weapon_id


static func profile_path(weapon_id: String) -> String:
	var cid := canonical_id(weapon_id)
	return String(PROFILE_PATHS.get(cid, ""))


static func raw_profile_for(weapon_id: String) -> WeaponFeelProfile:
	var cid := canonical_id(weapon_id)
	if not PROFILE_PATHS.has(cid):
		return null
	if _cache.has(cid):
		return _cache[cid]
	var path := String(PROFILE_PATHS[cid])
	if not ResourceLoader.exists(path):
		return null
	var loaded := ResourceLoader.load(path) as WeaponFeelProfile
	if loaded == null:
		return null
	_cache[cid] = loaded
	return loaded


static func profile_for(weapon_id: String) -> WeaponFeelProfile:
	if not is_new():
		return null
	return raw_profile_for(weapon_id)


static func reload_all() -> void:
	_cache.clear()
	for cid: String in PROFILE_PATHS:
		var path := String(PROFILE_PATHS[cid])
		if ResourceLoader.exists(path):
			var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as WeaponFeelProfile
			if loaded != null:
				_cache[cid] = loaded
	_mode_rev += 1
