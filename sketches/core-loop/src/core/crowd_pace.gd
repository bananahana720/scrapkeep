extends RefCounted
# With more machines than this about, the screen, the sparks and the dressing go at a calmer pace (the root's meta
# "crowd_paced", set by combat.gd): a slow picture costs a fight more than they give it. What a blow does, and to how
# many, changes only with a horde ("horde_active").

const FROM := 8
const HORDE_FROM := 24


static func tell(holder: Node, about: int) -> void:
	holder.set_meta("crowd_paced", about > FROM)


static func forget(holder: Node) -> void:
	if holder.has_meta("crowd_paced"):
		holder.remove_meta("crowd_paced")
