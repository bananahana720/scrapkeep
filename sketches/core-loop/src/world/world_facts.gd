extends RefCounted
## Pure-leaf typed runtime payloads shared by Contraptions and World.

const RideRail := preload("res://src/world/ride_rail.gd")


class BallForces extends RefCounted:
	var water_accel := Vector3.ZERO
	var thermal_accel := Vector3.ZERO
	var carry_accel := Vector3.ZERO
	var has_water := false
	var has_thermal := false
	var has_carry := false
	var steered := false
	var off_water := false

	func total_accel(calm: bool) -> Vector3:
		return water_accel + carry_accel + (Vector3.ZERO if calm else thermal_accel)


@abstract
class ContraptionEffect extends RefCounted:
	@abstract func to_dict() -> Dictionary


class RideEffect extends ContraptionEffect:
	var ride: RideRail

	func _init(p_ride: RideRail) -> void:
		ride = p_ride

	func to_dict() -> Dictionary:
		return {"kind": "ride", "ride": ride}


class WorldFactEffect extends ContraptionEffect:
	var fact := ""
	var at := Vector3.ZERO
	var loud := -1.0

	func _init(p_fact: String, p_at: Vector3, p_loud := -1.0) -> void:
		fact = p_fact
		at = p_at
		loud = p_loud

	func to_dict() -> Dictionary:
		var out := {"kind": "fact", "fact": fact, "at": at}
		if loud >= 0.0:
			out["loud"] = loud
		return out


class CodexEffect extends ContraptionEffect:
	var id := ""
	var at := Vector3.ZERO

	func _init(p_id: String, p_at: Vector3) -> void:
		id = p_id
		at = p_at

	func to_dict() -> Dictionary:
		return {"kind": "codex", "id": id, "at": at}


class FindEffect extends ContraptionEffect:
	var id := ""
	var at := Vector3.ZERO
	var rarities: Array = []

	func _init(p_id: String, p_at: Vector3, p_rarities: Array) -> void:
		id = p_id
		at = p_at
		rarities = p_rarities

	func to_dict() -> Dictionary:
		return {"kind": "find", "id": id, "at": at, "rarities": rarities}


class LensRoomEffect extends ContraptionEffect:
	var room: Node3D

	func _init(p_room: Node3D) -> void:
		room = p_room

	func to_dict() -> Dictionary:
		return {"kind": "lens_room", "room": room}


class ContraptionFrame extends RefCounted:
	var forces := BallForces.new()
	var effects: Array[ContraptionEffect] = []

	func add_ride(ride: RideRail) -> void:
		effects.append(RideEffect.new(ride))

	func add_fact(fact_name: String, at: Vector3, loud := -1.0) -> void:
		effects.append(WorldFactEffect.new(fact_name, at, loud))

	func add_codex(id: String, at: Vector3) -> void:
		effects.append(CodexEffect.new(id, at))

	func add_find(id: String, at: Vector3, rarities: Array) -> void:
		effects.append(FindEffect.new(id, at, rarities))

	func set_lens_room(room: Node3D) -> void:
		effects.append(LensRoomEffect.new(room))

	func add_carry(accel: Vector3) -> void:
		forces.carry_accel += accel
		forces.has_carry = true

	func add_thermal(accel: Vector3) -> void:
		forces.thermal_accel += accel
		forces.has_thermal = true

	func add_water(accel: Vector3) -> void:
		forces.water_accel += accel
		forces.has_water = true

	func mark_steered() -> void:
		forces.steered = true

	func mark_off_water() -> void:
		forces.off_water = true

	func to_dicts() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		if forces.has_carry:
			out.append({"kind": "carry", "accel": forces.carry_accel})
		if forces.has_thermal:
			out.append({"kind": "accel", "accel": forces.thermal_accel})
		if forces.off_water:
			out.append({"kind": "off_water"})
		if forces.has_water:
			out.append({"kind": "water", "accel": forces.water_accel})
		if forces.steered:
			out.append({"kind": "steered"})
		for eff: ContraptionEffect in effects:
			out.append(eff.to_dict())
		return out


@abstract
class WorldEventFact extends RefCounted:
	static func from_dict(raw: Dictionary) -> WorldEventFact:
		match String(raw.get("kind", "")):
			"announced":
				return EventAnnounced.new(
					String(raw.get("id", "")),
					float(raw.get("seconds", 0.0)),
					raw.get("at"),
					raw.has("at"),
					String(raw.get("family", "")) == "weather"
				)
			"started":
				return EventStarted.new(String(raw.get("id", "")))
			"ended":
				return EventEnded.new(String(raw.get("id", "")), String(raw.get("outcome", "")))
			"milestone":
				var m_at: Vector2 = raw["at"]
				return EventMilestone.new(String(raw.get("id", "")), m_at)
			"scrap":
				var s_at: Vector3 = raw["at"]
				return EventScrap.new(int(raw.get("amount", 0)), s_at)
			"progress":
				return EventProgress.new(String(raw.get("id", "")), float(raw.get("fraction", 0.0)))
			"miniboss":
				var mb_at: Vector2 = raw["at"]
				return EventMiniboss.new(mb_at)
			"gate":
				var g_at: Vector2 = raw["at"]
				return EventGate.new(String(raw.get("id", "")), g_at)
			"terrain_swap":
				return EventTerrainSwap.new(String(raw.get("id", "")))
			"world":
				var w_at: Vector3 = raw["at"]
				return EventWorldFact.new(
					String(raw.get("fact", "")),
					w_at,
					String(raw.get("phase", ""))
				)
		return null


class EventAnnounced extends WorldEventFact:
	var id := ""
	var seconds := 0.0
	var raw_at: Variant = null
	var has_at := false
	var is_weather := false

	func _init(p_id: String, p_seconds: float, p_raw_at: Variant, p_has_at: bool, p_is_weather: bool) -> void:
		id = p_id
		seconds = p_seconds
		raw_at = p_raw_at
		has_at = p_has_at
		is_weather = p_is_weather


class EventStarted extends WorldEventFact:
	var id := ""

	func _init(p_id: String) -> void:
		id = p_id


class EventEnded extends WorldEventFact:
	var id := ""
	var outcome := ""

	func _init(p_id: String, p_outcome: String) -> void:
		id = p_id
		outcome = p_outcome


class EventMilestone extends WorldEventFact:
	var id := ""
	var at := Vector2.ZERO

	func _init(p_id: String, p_at: Vector2) -> void:
		id = p_id
		at = p_at


class EventScrap extends WorldEventFact:
	var amount := 0
	var at := Vector3.ZERO

	func _init(p_amount: int, p_at: Vector3) -> void:
		amount = p_amount
		at = p_at


class EventProgress extends WorldEventFact:
	var id := ""
	var fraction := 0.0

	func _init(p_id: String, p_fraction: float) -> void:
		id = p_id
		fraction = p_fraction


class EventMiniboss extends WorldEventFact:
	var at := Vector2.ZERO

	func _init(p_at: Vector2) -> void:
		at = p_at


class EventGate extends WorldEventFact:
	var id := ""
	var at := Vector2.ZERO

	func _init(p_id: String, p_at: Vector2) -> void:
		id = p_id
		at = p_at


class EventTerrainSwap extends WorldEventFact:
	var id := ""

	func _init(p_id: String) -> void:
		id = p_id


class EventWorldFact extends WorldEventFact:
	var fact := ""
	var at := Vector3.ZERO
	var phase := ""

	func _init(p_fact: String, p_at: Vector3, p_phase: String) -> void:
		fact = p_fact
		at = p_at
		phase = p_phase
