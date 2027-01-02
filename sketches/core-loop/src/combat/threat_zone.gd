@abstract
class_name ThreatZone
extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const WarningBound := preload("res://src/combat/warning_bound.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Reach := preload("res://src/combat/reach.gd")

signal went_live

var type: int = Threat.UNSET
var age: float = 0.0
var warn_seconds: float = 0.0
var length: float = 0.0
# The blow really goes up, so it is not cut off on walls (reach.gd).
var tall: bool = false
# danger: floor threat warning marking an incoming hostile attack zone
var color: Color = Palette.HAZARD
var owner_voice: String = ""
var mechanic_tag: String = ""
var struck_by: String = "":
	set(kind):
		struck_by = kind
		_on_struck_by_changed(kind)

var _reach: Reach = Reach.new()
var _painter: Threat.Painter
var _light: GroundLight
var _driven: bool = false
var _bound: AABB = AABB()
var _bound_stale: bool = false
var bound_merges: int = 0


@abstract func descriptor() -> Dictionary


@abstract func contains(point: Vector3) -> bool


@abstract func step(delta: float) -> void


@abstract func warn_fraction() -> float


@abstract func threat_at() -> Vector3


@abstract func threat_reach() -> float


@abstract func seconds_until_hit(heard_s: float) -> float


@abstract func land() -> void


func threat_kind() -> String:
	return Threat.kind(type)


func is_hostile() -> bool:
	return Threat.stance(color) == "hostile"


func painter() -> Threat.Painter:
	return _painter


func light() -> GroundLight:
	return _light


func screen_bound_box() -> AABB:
	if _painter == null or not _can_read_bound():
		return AABB()
	if _bound_stale and _should_merge_bound():
		_bound_stale = false
		bound_merges += 1
		_bound = _bound.merge(WarningBound.mesh_box(self))
	return _bound


func _on_struck_by_changed(_kind: String) -> void:
	pass


func _can_read_bound() -> bool:
	return true


func _should_merge_bound() -> bool:
	return true


func _can_cut_bound() -> bool:
	return true


func _cut_bound() -> void:
	if _painter == null or not is_hostile() or not _can_cut_bound():
		return
	_bound = WarningBound.box(descriptor(), WarningBound.mesh_box(self))


func _emit_went_live() -> void:
	went_live.emit()


func _create_painter(origin: Vector3, heading_vec: Vector3, lift_m: float, d: Dictionary) -> void:
	_driven = Threat.can_drive(d)
	_painter = Threat.Painter.new()
	_painter.floor_y = origin.y
	_painter.lift = lift_m
	_painter.driven = _driven
	_painter.centre = origin
	_painter.heading = Vector2(heading_vec.x, heading_vec.z)
	_painter.motion_class = str({Threat.Type.WAVE: "swept", Threat.Type.LANE: "run"}.get(type, "fill"))
	_painter.area_class = "reach" if type == Threat.Type.PROJECTILE else "area"


func _mount_ground_light() -> void:
	_light = GroundLight.new()
	_light.share_floor(_reach)
	add_child(_light)


func _flash_landing(d: Dictionary, floor_y: float, default_lift: float, same_ground: bool = false,
		prepared: Array = []) -> Node3D:
	var has_floor: bool = _painter != null
	return Threat.flash(get_parent(), d, floor_y, _painter.lift if has_floor else default_lift,
		_painter.ground if has_floor else Callable(), _painter.ground_many if has_floor else Callable(),
		has_floor and same_ground, prepared)
