class_name FightPhases
extends RefCounted

const Palette := preload("res://src/core/palette.gd")

const BOSS_MAX := 3
const MINI_MAX := 2
const CUE_LEAD := 0.5
const CUED_WARN := ChallengeDials.TELL_FLOOR
const CUED_TOTAL := CUE_LEAD + CUED_WARN
const TRANSITION_SECONDS := 2.0
const MINI_TURN := 0.5
const BOSS_PREVIEWS := {
	"brindle": {
		2: {"id": "preview_slag", "shape": "annulus", "form": "radial", "r_in": 10.0, "r_out": 22.0},
		3: {"id": "preview_charge", "shape": "lane", "form": "lane", "behind": 4.0, "half": 3.5},
	},
	"waking": {
		2: {"id": "preview_repair", "shape": "annulus", "form": "radial", "r_in": 0.0, "r_out": 4.0},
		3: {"id": "preview_broom", "shape": "annulus", "form": "radial", "r_in": 9.0, "r_out": 27.0},
	},
	"mind": {
		2: {"id": "preview_split_lane", "shape": "lane", "form": "lane", "behind": 0.0, "half": 1.6},
		3: {"id": "preview_rush", "shape": "annulus", "form": "radial", "r_in": 8.0, "r_out": 16.0},
	},
}

var fight_id := ""
var phases := 1
var phase := 0
var _dial_key := ""
var _events
var _clock := 0.0
var _began := 0.0


func _init(id: String, count: int, dial_key: String, events = null) -> void:
	fight_id = id
	phases = count
	_dial_key = dial_key
	_events = events


static func boss(id: String, events = null, count := BOSS_MAX) -> FightPhases:
	return FightPhases.new(id, clampi(count, 1, BOSS_MAX), id, events)


static func mini(id: String, dial_key: String, events = null) -> FightPhases:
	return FightPhases.new(id, MINI_MAX, dial_key, events)


func enter(next: int, now := 0.0) -> void:
	phase = clampi(next, 1, phases)
	_began = now
	_clock = now
	if _events != null and _events.has_signal("fight_phase_changed"):
		_events.fight_phase_changed.emit(fight_id, phase, phases)


func by_health(share: float, now := 0.0) -> bool:
	_clock = now
	if phase < 1:
		enter(1, now)
	if phase == 1 and phases >= 2 and share <= MINI_TURN:
		enter(2, now)
		return true
	return false


func tick(now: float) -> void:
	_clock = now


func transition() -> float:
	var key := _dial_key + ".transition_mult"
	return TRANSITION_SECONDS * (ChallengeDials.f(key) if ChallengeDials.DEFAULTS.has(key) else 1.0)


func in_transition() -> bool:
	return phase > 1 and _clock - _began < transition()


func follow_ups() -> int:
	if phase < 1 or in_transition():
		return 0
	return maxi(0, int(round(_list(".follow_ups_by_phase", 0.0))))


func tempo() -> float:
	return _list(".tempo_by_phase", 1.0)


func speed() -> float:
	return _list(".speed_by_phase", 1.0)


func ratcheted() -> bool:
	return phase > 1


func cue(attack_id: String) -> void:
	if _events != null and _events.has_signal("attack_cued"):
		_events.attack_cued.emit(fight_id, attack_id, CUED_TOTAL)


func _list(suffix: String, fallback: float) -> float:
	var key := _dial_key + suffix
	if not ChallengeDials.DEFAULTS.has(key) or phase < 1:
		return fallback
	return ChallengeDials.by_phase(key, phase)


static func preview_row(id: String, phase_num: int) -> Dictionary:
	return (BOSS_PREVIEWS.get(id, {}) as Dictionary).get(phase_num, {})


static func preview_descriptor(id: String, phase_num: int, center: Vector3, dir := Vector3.FORWARD, radius := 36.0) -> Dictionary:
	var row := preview_row(id, phase_num)
	if row.is_empty():
		return {}
	var desc := {
		"id": String(row["id"]),
		"shape": String(row["shape"]),
		"form": String(row["form"]),
		"tone": Palette.SAND,
	}
	if desc["shape"] == "annulus":
		desc["at"] = center
		desc["band"] = Vector2(float(row["r_in"]), minf(float(row["r_out"]), radius))
	else:
		var flat := Vector3(dir.x, 0.0, dir.z)
		desc["from"] = center
		desc["dir"] = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
		desc["behind"] = float(row.get("behind", 0.0))
		desc["ahead"] = radius
		desc["half"] = float(row.get("half", 1.6))
	return desc
