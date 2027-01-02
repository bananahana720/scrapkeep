extends RefCounted

# A timed shot marks the machine it hits. The next ram on it, or on one close by, sets the mark off: lightning leaps
# to three machines around it, and each takes the same blow. So good timing with the gun is paid by rolling in, never by standing off.
# This holds the marks and draws them. Combat says when a shot hits, when a ram lands and what the lightning does.
const DamageDoor := preload("res://src/combat/damage_door.gd")
const Palette := preload("res://src/core/palette.gd")

const SECONDS := 3.0
# A timed shot has this long to land.
const SHOT_S := 1.0
# A ram this near sets a mark off as well, so nobody has to turn back for it.
const REACH_M := 11.0
const TIMED_JUMPS := 3
# A full charge asks for patience, not for timing.
const CHARGED_JUMPS := 1
# The ring snaps on from far out, then closes in until the mark is over.
const SNAP_S := 0.14
const SNAP_FROM := 3.2
const WIDE := 1.9
const TIGHT := 1.15
# Above it and at both sides, in degrees. One below would stand in the ground.
const ARROWS: Array[float] = [90.0, -8.0, 188.0]
# Further off than this the arrows grow with the distance, so that they stay as large on the screen.
const NEAR_M := 14.0

# Called with the place and whether the mark was set off (true) or only set.
var tell := Callable()
# Called with a place and the machines to leave out. Gives the nearest standing one, or null.
var next_machine := Callable()
# Where the rings hang.
var home: Node

var _marks := {}
var _clock := 0.0
var _loaded := 0
var _loaded_until := -INF
var _spare: Array[MeshInstance3D] = []


class Mark:
	var jumps := 0
	var until := 0.0
	var born := 0.0
	var wide := 1.0
	var ring: MeshInstance3D


func load_shot(jumps: int) -> void:
	_loaded = jumps
	_loaded_until = _clock + SHOT_S


func shot_hit(enemy: Node3D, wide: float) -> bool:
	if _loaded_until < _clock:
		return false
	_loaded_until = -INF
	_put(enemy, _loaded, _clock + SECONDS, wide)
	tell.call(enemy.global_position, false)
	return true


func left(enemy: Node3D) -> float:
	var mark: Mark = _marks.get(enemy.get_instance_id())
	return maxf(0.0, mark.until - _clock) if mark != null else 0.0


# The jumps a ram on this machine sets free, 0 without a mark in reach.
func take(enemy: Node3D) -> int:
	if _marks.is_empty():
		return 0
	var at := enemy.global_position
	var best := 0
	var best_m := INF
	for id: int in _marks:
		var held := instance_from_id(id) as Node3D
		if held == null or held != enemy and DamageDoor.dead(held):
			continue
		var far := 0.0 if held == enemy else held.global_position.distance_to(at)
		if far < best_m and far < REACH_M:
			best_m = far
			best = id
	if best == 0:
		return 0
	var mark: Mark = _marks[best]
	_drop(best)
	tell.call(at, true)
	return mark.jumps


# A machine that dies hands its mark to the nearest one still standing.
func fell(enemy: Node3D, at: Vector3, wide_of: Callable) -> void:
	var mark: Mark = _marks.get(enemy.get_instance_id())
	if mark == null:
		return
	_drop(enemy.get_instance_id())
	var heir: Node3D = next_machine.call(at, [enemy])
	if heir != null:
		_put(heir, mark.jumps, mark.until, float(wide_of.call(heir)))


func step(delta: float) -> void:
	_clock += delta
	for id: int in _marks.keys():
		var mark: Mark = _marks[id]
		var held := instance_from_id(id) as Node3D
		if held == null or not held.is_inside_tree() or mark.until <= _clock:
			_drop(id)
			continue
		_draw(mark, held)


func clear() -> void:
	for id: int in _marks.keys():
		_drop(id)
	_loaded_until = -INF


func _put(enemy: Node3D, jumps: int, until: float, wide: float) -> void:
	var id := enemy.get_instance_id()
	var mark: Mark = _marks.get(id)
	if mark == null:
		mark = Mark.new()
		mark.ring = _spare.pop_back() if not _spare.is_empty() else view()
		if mark.ring.get_parent() == null:
			home.add_child(mark.ring)
		_marks[id] = mark
	mark.jumps = jumps
	mark.until = until
	mark.born = _clock
	mark.wide = wide
	_draw(mark, enemy)
	mark.ring.visible = true


func _draw(mark: Mark, held: Node3D) -> void:
	var age := _clock - mark.born
	var wide := lerpf(TIGHT, WIDE, clampf((mark.until - _clock) / SECONDS, 0.0, 1.0))
	if age < SNAP_S:
		wide = lerpf(SNAP_FROM, wide, age / SNAP_S)
	var at := held.global_position
	var eye := home.get_viewport().get_camera_3d()
	var facing := eye.global_basis.orthonormalized() if eye != null else Basis.IDENTITY
	var size := mark.wide * (maxf(1.0, eye.global_position.distance_to(at) / NEAR_M) if eye != null else 1.0)
	mark.ring.global_transform = Transform3D(facing.scaled(Vector3.ONE * size * wide), at)


func _drop(id: int) -> void:
	var mark: Mark = _marks[id]
	var _was := _marks.erase(id)
	if is_instance_valid(mark.ring):
		mark.ring.visible = false
		_spare.append(mark.ring)


# A sign in the air takes no light, so its colours stay what they mean.
const SIGN := "shader_type spatial; render_mode unshaded, cull_disabled, shadows_disabled; void fragment(){ ALBEDO = COLOR.rgb; }"

static var _mesh: ArrayMesh


static func reset_for_tests() -> void:
	_mesh = null


# Cream is "hit here". Three long arrows point at the machine, with a dark rim that holds on pale ground.
static func view() -> MeshInstance3D:
	if _mesh == null:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for degrees: float in ARROWS:
			var way := Vector2.RIGHT.rotated(deg_to_rad(degrees))
			_arrow(surface, way, 0.72, 1.58, 0.28, 0.0, Palette.STEEL_PLATE)
			_arrow(surface, way, 0.86, 1.5, 0.18, 0.02, Palette.LEDGER_CREAM)
		_mesh = surface.commit()
		var material := ShaderMaterial.new()
		material.shader = Shader.new()
		material.shader.code = SIGN
		_mesh.surface_set_material(0, material)
	var ring := MeshInstance3D.new()
	ring.name = "RamMark"
	ring.mesh = _mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


static func _arrow(surface: SurfaceTool, way: Vector2, tip: float, back: float, half: float, front: float, paint: Color) -> void:
	var side := way.orthogonal() * half
	surface.set_color(paint.srgb_to_linear())
	# Notched at the back, so that nobody takes the wrong corner for its tip.
	var notch := way * lerpf(back, tip, 0.25)
	for p: Vector2 in [way * tip, way * back + side, notch, way * tip, notch, way * back - side]:
		surface.add_vertex(Vector3(p.x, p.y, front))
