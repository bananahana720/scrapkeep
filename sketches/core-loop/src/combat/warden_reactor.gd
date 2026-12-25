extends RefCounted

const WeaponDriver := preload("res://src/combat/weapon_driver.gd")

const POUR_OFFSET := Vector3(0.0, 0.0, -6.0)
const Weapons := preload("res://src/combat/weapons.gd")


func mount_offset(_warden, _clock: float) -> Vector3:
	return Vector3.ZERO


func pour_point(warden) -> Vector3:
	var offset := POUR_OFFSET
	var named = warden.spec.get("pour_offset") if "spec" in warden else null
	if named is Array and named.size() == 3:
		offset = Vector3(float(named[0]), float(named[1]), float(named[2]))
	elif named is Vector3:
		offset = named
	return warden.home + offset


func lane_origin(warden) -> Vector3:
	return pour_point(warden)


static func base_dps(weapon: String) -> float:
	var row: Dictionary = Weapons.BASE[weapon]
	if preload("res://src/core/ability_state.gd").ABILITIES.get(weapon, {}).has("pressure"):
		return float(row["damage"]) / Weapons.PRESSURE_ROLL_S
	return WeaponDriver.base_dps(Weapons.base(weapon))
