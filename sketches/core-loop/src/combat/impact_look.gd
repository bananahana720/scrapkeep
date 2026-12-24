extends RefCounted

const Tuning := preload("res://src/movement/tuning.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")

# One row per strength of hit. `hold` is seconds of sampled artwork held on the struck pose,
# independent of the combat stop timer. The rest shapes the ring round the machine (hit_ring.gd):
# `rank` decides which of two hits takes it, `width` is in machine widths, `band` is how much of
# the ring's radius is painted. A gun round or a blocked blow gets a small ring `at_contact`: it
# says where it landed and leaves the machine to be seen.
const CONTACT := {
	"none": {"hold": 0.0, "rank": 0, "width": 0.6, "band": 0.14, "at_contact": true},
	"hit": {"hold": 0.062, "rank": 1, "width": 1.35, "band": 0.12},
	"heavy": {"hold": 0.082, "rank": 2, "width": 1.5, "band": 0.18},
	"wreck": {"hold": 0.082, "rank": 3, "width": 2.0, "band": 0.18},
}

const KIND_TYPES := {
	"arc": "arc", "electric": "arc", "electrify": "arc", "spark": "arc",
	"frost": "frost", "ice": "frost", "chill": "frost", "hoar": "frost",
	"heat": "heat", "slag": "heat", "burn": "heat", "thermal": "heat", "torch": "heat", "cinder": "heat",
}

# The shader cuts each family from the same pooled cards. The rim, the
# report and the path of the fragments all come from the same strike.
# SPLINTER and RUBBLE are what wood and rock break into. No machine is made of them, so no strike has them.
enum Form { STEEL, SPARK, ICE, SLAG, SLAM, BREAK, SPLINTER, RUBBLE }
const FINISH := {
	"kinetic": {"form": Form.STEEL, "color": Palette.COPPER, "sound": "", "peel": 1.0, "lift": 1.0},
	"arc": {"form": Form.SPARK, "color": Palette.ARC, "sound": "zap_hum", "peel": 1.18, "lift": 0.92},
	"frost": {"form": Form.ICE, "color": Palette.ICE, "sound": "shatter", "peel": 1.24, "lift": 0.68},
	"heat": {"form": Form.SLAG, "color": Palette.SODIUM, "sound": "slag_sizzle", "peel": 0.94, "lift": 1.25},
	"slam": {"form": Form.SLAM, "color": Palette.AMBER, "sound": "slam_boom", "peel": 1.34, "lift": 0.82},
	"break": {"form": Form.BREAK, "color": Palette.BRASS, "sound": "armor_crack", "peel": 1.13, "lift": 1.24},
}

# Only the shell and elite flag affect a wreck's weight. Simultaneous
# deaths share this immutable record, never a target's contact or damage.
static var _wrecks := {false: {}, true: {}}


static func reset_for_tests() -> void:
	_wrecks = {false: {}, true: {}}


static func type_of_kind(kind: String) -> String:
	return KIND_TYPES.get(kind, "kinetic")


static func is_crit(result: Dictionary, body_plating: float) -> bool:
	var dealt := float(result.get("base_dealt", result.get("dealt", 0.0)))
	var weak := String(result.get("part", "")) != "" and float(result.get("plating", 0.0)) < body_plating
	return weak or dealt > float(result.get("punch", dealt)) * 1.01


static func contact_point(enemy: Node3D, origin: Vector3, source_radius := Tuning.RADIUS) -> Vector3:
	if not enemy.is_inside_tree():
		return origin
	var drawn: Vector3 = enemy.struck_point(origin) if enemy.has_method("struck_point") else Vector3.INF
	if drawn.is_finite():
		return drawn
	# The enemy origin is the middle of its capsule. Find the nearest point
	# on the spine, then the seam between the two surfaces, even in overlap.
	var centre := enemy.global_position
	var radius = enemy.get("radius")
	if radius == null or radius <= 0.0:
		return centre
	var height = enemy.get("half_height")
	var segment := maxf(0.0, float(height) - float(radius)) if height != null else 0.0
	centre.y += clampf(origin.y - centre.y, -segment, segment)
	var axis := origin - centre
	return centre + axis * (float(radius) / maxf(axis.length(), float(radius) + source_radius))


static func family(enemy: Node3D, kind: String, hot := false) -> String:
	var element := type_of_kind(kind)
	if element != "kinetic":
		return element
	if hot:
		return "heat"
	if enemy.has_method("diegetic_status_active"):
		if enemy.diegetic_status_active("frost"):
			return "frost"
		if enemy.diegetic_status_active("slag"):
			return "heat"
		if enemy.diegetic_status_active("arc"):
			return "arc"
	return "kinetic"


static func strike(enemy: Node3D, hit: Dictionary, player, plating: float, hot: bool) -> Dictionary:
	var result: Dictionary = hit.result
	var kind := String(hit.kind)
	var key := String(hit.impact) if hit.impact != "" else kind
	var point: Vector3 = hit.get("contact", Vector3.INF)
	var part := String(result.get("part", ""))
	if not point.is_finite() and part != "" and enemy.has_method("weak_points"):
		for weak in enemy.weak_points():
			if weak.id == part:
				point = weak.at
				break
	if not point.is_finite():
		var ball: Vector3 = player.shown_position() if player != null and player.has_method("shown_position") else enemy.global_position
		point = contact_point(enemy, ball)
	var through := bool(result.get("full", true)) and not bool(result.get("absorbed", false))
	var crit := through and is_crit(result, plating)
	var split: bool = crit or (through and (result.get("crack", false) or result.get("shatter", false)))
	var element := String(hit.get("element", ""))
	if not FINISH.has(element):
		element = family(enemy, kind, hot)
	var finish := element
	if not through:
		finish = "kinetic"
	elif element == "kinetic":
		if split:
			finish = "break"
		elif key in ["slam", "stomp"]:
			finish = "slam"
	var impact := EventKinds.impact(key)
	var beat: Dictionary = CONTACT[impact.stop if through else "none"]
	var weight := EventKinds.weigh("enemy_struck", {"kind": key, "damage": float(result.get("dealt", hit.force)),
		"crit": crit, "strength": 1.0}) if impact.stop == "heavy" else {}
	return {"kind": kind, "at": point, "impact": impact, "beat": beat, "weight": weight, "plating": plating, "crit": crit, "split": split,
		"element": element, "finish": FINISH[finish], "through": through}


# Health runs after the strike signal. Upgrade only the killing contact,
# once the victim has really died, before the presentation flush.
static func death(kind: String, elite: bool, contact: Dictionary = {}) -> Dictionary:
	var bucket: Dictionary = _wrecks[elite]
	if not bucket.has(kind):
		var record := EventKinds.weigh("enemy_killed", {"kind": kind, "elite": elite})
		record.make_read_only()
		bucket[kind] = record
	var weight: Dictionary = bucket[kind]
	if not contact.is_empty():
		contact["wreck"] = weight
		if weight.body != "" and weight.fx_scale > float(contact.weight.get("fx_scale", 0.0)):
			contact.weight = weight
	return weight


static func current(enemy: Node3D) -> Dictionary:
	return enemy.impact_look() if enemy.has_method("impact_look") else {}
