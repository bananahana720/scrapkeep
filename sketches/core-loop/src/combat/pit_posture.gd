extends "res://src/combat/boss_posture.gd"

# Only his machine opens this Warden. A blow on him while he is shut costs him nothing and does not look or sound as if
# it did: no ring, no light, no number, a little grey dust and the dull sound of every blow that changes nothing.

# The blow that took a piece still touches him for a moment.
const STILL_THAT_BLOW := 0.1

var mounted_warden: WeakRef


func judge(hit: Dictionary) -> Dictionary:
	var result := super.judge(hit)
	if feels_nothing() and not result["shatter"] and not result["crack"] and result["dealt"] <= 0.0:
		result.merge({"gain": 0.0, "absorbed": true, "futile": true}, true)
	return result


func feels_nothing() -> bool:
	return not staggered and Engine.get_physics_frames() - shatter_frame > STILL_THAT_BLOW * Engine.physics_ticks_per_second
