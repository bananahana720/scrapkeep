extends RefCounted

const AXES := ["range", "spread", "fuse", "cc", "air", "plating"]

const PILOT := {
	"pylon_engineer": ["plating"],
	"runner_gunner": ["spread"],
	"demolitions_caster": ["fuse"],
	"tarn": ["range"],
	"tally": ["cc", "plating"],
	"remembered_cannon": ["fuse"],
	"line_splicer": ["range", "cc"],
}

const KIND_AXES := {
	"plated_brute": ["plating"],
	"deflector": ["plating"],
	"swarm_remnant": ["spread", "fuse"],
	"lamp_swarm": ["spread"],
	"dispatcher": ["spread"],
	"chaser": ["fuse"],
	"burrower": ["fuse"],
	"kite_drone": ["fuse", "spread", "air"],
	"winch_drone": ["range"],
	"lobber": ["range"],
	"line_cutter": ["range"],
	"catch_trap": ["cc"],
	"mag_trapper": ["cc"],
	"anchor_crew": ["cc"],
	"netcaster": ["air", "cc"],
	"drill_crew": ["plating"],
	"prop_crew": ["plating"],
	"pit_jaw": ["cc"],
	"powder_car": ["fuse"],
	"tail_loader": ["range"],
	"pourer": ["range"],
	"ballast_heavy": ["plating"],
	"gap_net": ["air"],
	"toller": ["spread"],
}

# These come by the dozen: a sign on each would say nothing.
const CROWDS := ["chaser", "swarm_remnant"]

const PACK_WEIGHT := 1.5
const OFFER_WEIGHT := 1.5
const FROM_WORLD := 2


static func of(class_id: String) -> Array:
	return PILOT.get(class_id, [])


static func pack_presses(class_id: String, kinds: Array) -> bool:
	var axes := of(class_id)
	if axes.is_empty():
		return false
	for kind in kinds:
		for axis in KIND_AXES.get(String(kind), []):
			if axis in axes:
				return true
	return false


static func answers(class_id: String, tags: Array) -> bool:
	var axes := of(class_id)
	for tag in tags:
		if String(tag) in axes:
			return true
	return false


# Whether a machine of this kind wears the sign against this pilot (counter_sign.gd): it presses where that pilot is
# weakest.
static func wears_sign(class_id: String, kind: String, world: int) -> bool:
	var axes := of(class_id)
	var presses: Array = KIND_AXES.get(kind, [])
	return world >= FROM_WORLD and not kind in CROWDS and not axes.is_empty() and axes[0] in presses
