extends RefCounted


const GRACE_S := 1.5
const GLOW_FROM_S := 0.6
const BURN_HP_PER_S := 4.0
const TICK_S := 0.5
const FLOOR_HP := 1.0
const SOURCE := "cinder_floor"
const GLOW_FACT := "cinder_glow"
const BURN_FACT := "cinder_burn"
const COOL_FACT := "cinder_cooled"
const SLAG_RADIUS_M := 4.0

var dwell := 0.0
var burned := 0.0
var _pulse := 0.0
var _glowing := false
var _field = null
var _active_pos := Vector3.ZERO
var _on_cinder := false
var _registered := false
var _owner_key := ""


static func reset_for_tests() -> void:
	pass


func _field_owner_key(field) -> String:
	if _owner_key == "":
		_owner_key = String(field.next_owner_key("cinder_heat")) if field != null and field.has_method("next_owner_key") else "cinder_heat"
	return _owner_key


func bind_field(field) -> void:
	if _field == field and _registered:
		return
	unbind_field()
	_field = field
	if _field != null and _field.has_method("register_dynamic_material"):
		_owner_key = String(_field.next_owner_key("cinder_heat")) if _field.has_method("next_owner_key") else "cinder_heat"
		_field.register_dynamic_material("slag", _owner_key, Callable(self, "material_at"))
		_registered = true


func unbind_field() -> void:
	if _field != null and _registered and _field.has_method("unregister_material"):
		_field.unregister_material("slag", _field_owner_key(_field))
	_registered = false
	_field = null


func material_at(point: Vector3) -> Dictionary:
	if not _on_cinder:
		return {}
	if Vector2(point.x - _active_pos.x, point.z - _active_pos.z).length() <= SLAG_RADIUS_M:
		return {"material": "slag", "surface_y": _active_pos.y}
	return {}


func step_at(delta: float, on_cinder: bool, hp: float, at: Vector3, field = null) -> Dictionary:
	if field != null and field != _field:
		bind_field(field)
	_on_cinder = on_cinder
	_active_pos = at
	var out := step(delta, on_cinder, hp)
	if _field != null and _field.has_method("apply"):
		if String(out["fact"]) == BURN_FACT or float(out["damage"]) > 0.0:
			_field.apply("heat", at, SOURCE)
	return out


func reset() -> void:
	dwell = 0.0
	_pulse = 0.0
	_glowing = false
	_on_cinder = false


func struck() -> void:
	reset()


func step(delta: float, on_cinder: bool, hp: float) -> Dictionary:
	var out := {"glow": 0.0, "damage": 0.0, "fact": ""}
	if not on_cinder:
		if _glowing:
			out["fact"] = COOL_FACT
		reset()
		return out
	dwell += delta
	out["glow"] = clampf((dwell - GLOW_FROM_S) / maxf(GRACE_S - GLOW_FROM_S, 0.001), 0.0, 1.0)
	if dwell >= GLOW_FROM_S and not _glowing:
		_glowing = true
		out["fact"] = GLOW_FACT
	if dwell < GRACE_S:
		return out
	if _pulse == 0.0:
		out["fact"] = BURN_FACT
	_pulse += delta
	if _pulse >= TICK_S:
		_pulse -= TICK_S
		var amount := minf(BURN_HP_PER_S * TICK_S, maxf(0.0, hp - FLOOR_HP) / ChallengeDials.blow_size())
		out["damage"] = amount
		burned += amount
	return out


func visual_state() -> String:
	if dwell >= GRACE_S:
		return "active"
	if _glowing or dwell >= GLOW_FROM_S:
		return "armed"
	return "cooling"
