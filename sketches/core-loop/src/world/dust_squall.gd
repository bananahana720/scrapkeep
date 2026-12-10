extends RefCounted


const RAMP := 3.0
const WIND := 5.0
const FOG_MAX := 0.006

var id := "dust_squall"
var wind := Vector2(1.0, 0.0)
var active_seconds := 16.0
var elapsed := 0.0
var live := false
var _field = null
var _registered := false
var _owner_key := ""


static func reset_for_tests() -> void:
	pass


func _init(direction: Vector2) -> void:
	wind = direction.normalized()


func _field_owner_key(field) -> String:
	if _owner_key == "":
		_owner_key = String(field.next_owner_key("dust_squall")) if field != null and field.has_method("next_owner_key") else "dust_squall"
	return _owner_key


func bind_field(field) -> void:
	if _field == field and _registered:
		return
	unbind_field()
	_field = field
	if _field != null and _field.has_method("register_dynamic_material"):
		_owner_key = String(_field.next_owner_key("dust_squall")) if _field.has_method("next_owner_key") else "dust_squall"
		_field.register_dynamic_material("wind", _owner_key, Callable(self, "material_at"))
		_registered = true


func unbind_field() -> void:
	if _field != null and _registered and _field.has_method("unregister_material"):
		_field.unregister_material("wind", _field_owner_key(_field))
	_registered = false
	_field = null


func material_at(point: Vector3) -> Dictionary:
	if not live or intensity() <= 0.05:
		return {}
	return {"material": "wind", "surface_y": point.y, "wind": wind, "intensity": intensity()}


func begin(seconds: float) -> void:
	active_seconds = seconds
	elapsed = 0.0
	live = true


func step_field(delta: float, _at: Vector3 = Vector3.ZERO, field = null) -> bool:
	if field != null and field != _field:
		bind_field(field)
	var ended := step(delta)
	if ended:
		unbind_field()
	return ended


func step(delta: float) -> bool:
	if not live:
		return false
	elapsed += delta
	if elapsed >= active_seconds:
		live = false
		return true
	return false


func intensity() -> float:
	if not live:
		return 0.0
	return clampf(minf(elapsed / RAMP, (active_seconds - elapsed) / RAMP), 0.0, 1.0)


func fog_density(base: float) -> float:
	return lerpf(base, FOG_MAX, intensity())


func accel() -> Vector3:
	return Vector3(wind.x, 0.0, wind.y) * WIND * intensity()


func gust_factor() -> float:
	if not live:
		return 0.0
	var base := intensity()
	return clampf(base * (0.82 + 0.18 * sin(elapsed * 2.1)), 0.0, 1.0)


func visual_state() -> String:
	if not live:
		return "cooling"
	var level := intensity()
	if level >= 0.65:
		return "active"
	return "armed" if elapsed < active_seconds * 0.5 else "cooling"
