extends RefCounted
## The cloud of a blast: a jet from each row of holes, a wave that rolls out from the foot, smoke out of the
## breaks between the slabs, and a curtain in front of the falling rock. All of it is planned before the first
## shot and drawn in one piece. In play only a clock is moved on.

const SHADER := preload("res://assets/shaders/blast_dust.gdshader")
const LOW_SHADER := preload("res://assets/shaders/low_dust.gdshader")

## The cloud is gone this long after the first shot.
const GONE_S := 5.8
const JETS := 14
const FOOT := 70
const CURTAIN := 34
const SEAM := 14
const JET := Color(0.66, 0.6, 0.54)
const SMOKE := Color(0.5, 0.44, 0.38)
const LOW_TINT := Color(0.6, 0.54, 0.47)
const GRIT := Color(0.2, 0.16, 0.13)
const SPRAY := Color(0.7, 0.79, 0.77)
## Water that stands on the ground lies about this high.
const WATER_M := 0.2
const LATTICE := 64
const EVERYWHERE_M := 5000.0
## Puffs, and as many bits of grit, to each step of a line, and how long the puffs last.
const LOW := 2
const LOW_S := 1.3
const STEAM := Color(0.74, 0.81, 0.90)
const CLAY := Color(0.62, 0.56, 0.54)
const EMBER := Color(1.0, 0.5, 0.16)
## Steam climbs in so many heads beside each other.
const HEADS := 5

var _view: MultiMeshInstance3D
var _paint: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _puffs: Array[Dictionary] = []
var _seen_in: AABB
var _paint_with := SHADER
var _splashes := false
var _flooded := false


## `place` and `size` are the block's (x across, y above its top, z forward). `cuts` holds shots, shot_gap_s
## and slide_at_s, `waits` how long after the slide each slab starts, back to front.
func build(parent: Node3D, place: Transform3D, size: Vector3, waits: PackedFloat32Array, cuts: Dictionary, key: int) -> void:
	_rng.seed = key
	var slide: float = cuts.slide_at_s
	var half := size.z * 0.5
	for k in int(cuts.shots):
		var y := -size.y * (1.0 - (k + 0.5) / int(cuts.shots))
		for i in JETS:
			_puff(Vector3(_rng.randf_range(-half, half) * 0.95, y, size.x + 0.5), Vector3(_some(3.0), _rng.randf_range(0.0, 3.0), _rng.randf_range(9.0, 17.0)),
				Vector3(1.0, 6.0, 0.6), k * float(cuts.shot_gap_s), 1.9, 0.9, JET)
	for i in FOOT:
		var x := _rng.randf_range(-half - 2.0, half + 2.0)
		_puff(Vector3(x, _rng.randf_range(-size.y, -size.y + 5.0), size.x + _rng.randf_range(-1.0, 7.0)),
			Vector3(x / half * 5.0 + _some(3.0), 0.0, _rng.randf_range(5.0, 21.0)),
			Vector3(4.0, _rng.randf_range(8.0, 13.0), _rng.randf_range(0.8, 2.6)), slide - 0.15 + _rng.randf() * 0.85, _rng.randf_range(3.0, 3.9), 0.95, SMOKE)
	for i in CURTAIN:
		_puff(Vector3(_rng.randf_range(-half, half), _rng.randf_range(-17.0, -3.0), size.x + _rng.randf_range(-9.0, 5.0)),
			Vector3(_some(3.0), 0.0, _rng.randf_range(1.0, 7.0)), Vector3(4.5, 11.5, -1.0), slide + 0.05 + _rng.randf() * 0.8, 3.3, 0.7, SMOKE)
	for k in range(1, waits.size()):
		for i in SEAM:
			_puff(Vector3(_rng.randf_range(-half, half), -2.0, size.x * k / waits.size() + _some(2.0)), Vector3(_some(3.0), 0.0, _some(3.0)),
				Vector3(2.0, 7.5, 1.6), slide + waits[k] + _rng.randf() * 0.4, 2.6, 0.85, SMOKE)
	var box := place * AABB(Vector3(-size.z * 0.5, -size.y, 0.0), Vector3(size.z, size.y, size.x))
	_draw(parent, place, box.grow(35.0))


## A low puff to both sides of `line` on the ground, gone after LOW_S.
func build_along(parent: Node3D, line: PackedVector3Array, key: int, tint := LOW_TINT) -> void:
	_along(parent, line, key, func(at: Vector3, out: Vector3) -> void:
		_puff(at + Vector3(_some(0.4), 0.2, _some(0.4)), out * _rng.randf_range(1.0, 5.0), Vector3(0.7, _rng.randf_range(1.4, 2.2), 0.3),
			_rng.randf() * 0.05, _rng.randf_range(0.7, LOW_S - 0.05), 0.92, tint, at.y)
		_puff(at + Vector3(_some(0.5), 0.1, _some(0.5)), out * _rng.randf_range(2.0, 7.0), Vector3(0.05, _rng.randf_range(0.08, 0.16), _rng.randf_range(1.5, 5.0)),
			_rng.randf() * 0.05, _rng.randf_range(0.25, 0.45), 1.0, GRIT, at.y))


## The same where water stands on the ground: a white splash with drops, that thins out towards the water.
func build_splash_along(parent: Node3D, line: PackedVector3Array, key: int) -> void:
	_splashes = true
	_along(parent, line, key, func(at: Vector3, out: Vector3) -> void:
		var top := at.y + WATER_M
		_puff(at + Vector3(_some(0.4), 0.5, _some(0.4)), out * _rng.randf_range(0.5, 3.0), Vector3(0.6, _rng.randf_range(1.0, 1.6), 0.5),
			_rng.randf() * 0.08, _rng.randf_range(0.5, 0.85), 0.75, SPRAY, top)
		_puff(at + Vector3(_some(0.5), 0.4, _some(0.5)), out * _rng.randf_range(1.0, 5.0), Vector3(0.05, _rng.randf_range(0.08, 0.15), _rng.randf_range(2.0, 4.5)),
			_rng.randf() * 0.05, _rng.randf_range(0.25, 0.4), 1.0, SPRAY, top))


## Water thrown on something hot, about the parent's own place: wisps, then a sheet along the ground, and only then does it
## climb, in several heads, while the drops it threw up come down again. The parent may be moved and made larger, not turned.
func build_steam(parent: Node3D, key: int) -> void:
	_rng.seed = key
	_paint_with = LOW_SHADER
	for i in 8:
		var out := _round(i / 8.0)
		_puff(out, out * 3.0, Vector3(0.3, 1.2, 1.0), _rng.randf() * 0.05, 0.6, 0.6, STEAM, 0.0)
	for i in 34:
		var out := _round(i / 34.0)
		_puff(out + Vector3.UP * 0.3, out * _rng.randf_range(12.0, 27.0), Vector3(0.7, _rng.randf_range(1.9, 2.9), 0.5), 0.04 + _rng.randf() * 0.1, _rng.randf_range(1.1, 1.6), 0.7, STEAM, 0.0)
	for head in HEADS:
		var foot := _round(head / float(HEADS)) * 1.8
		var high := _rng.randf_range(0.7, 1.2)
		for i in 7:
			_puff(foot + Vector3(_some(0.5), 0.5, _some(0.5)), foot * _rng.randf_range(0.4, 1.4), Vector3(0.9, _rng.randf_range(2.2, 3.6), _rng.randf_range(5.0, 11.0) * high),
				0.16 + head * 0.05 + i * 0.05, _rng.randf_range(1.3, 1.9), 0.6, STEAM, 0.0)
	for i in 30:
		_puff(Vector3.UP * 0.5, _round(i / 30.0) * _rng.randf_range(2.0, 9.0) + Vector3.UP * _rng.randf_range(14.0, 24.0), Vector3(0.09, 0.05, _rng.randf_range(-11.0, -8.0)),
			0.05 + _rng.randf() * 0.1, _rng.randf_range(0.9, 1.4), 1.0, STEAM, 0.0)
	_draw(parent, Transform3D.IDENTITY, AABB(Vector3(-22.0, -2.0, -22.0), Vector3(44.0, 30.0, 44.0)))


## A round wall that bursts, about its middle on the ground: dust out of the break `high` up that hides the moment it goes, a
## ring that rolls off from the foot, embers from within, and a puff where each slab in `lands` (x, z, seconds) comes down.
func build_burst(parent: Node3D, radius: float, high: float, lands: PackedVector3Array, key: int) -> void:
	_rng.seed = key
	_paint_with = LOW_SHADER
	for i in 26:
		var out := _round(i / 26.0)
		_puff(out * radius * 0.8 + Vector3.UP * high * _rng.randf_range(0.9, 2.2), out * _rng.randf_range(4.0, 11.0), Vector3(3.2, _rng.randf_range(5.0, 8.0), _rng.randf_range(0.5, 4.0)),
			_rng.randf() * 0.04 - 0.14, _rng.randf_range(1.2, 2.2), 0.85, CLAY, 0.0)
	for i in 40:
		var out := _round(i / 40.0)
		_puff(out * radius + Vector3.UP * 0.6, out * _rng.randf_range(8.0, 20.0), Vector3(1.6, _rng.randf_range(3.2, 5.2), 0.5), 0.08 + _rng.randf() * 0.2, _rng.randf_range(1.6, 2.6), 0.75, CLAY, 0.0)
	for i in 40:
		_puff(Vector3.UP * high, _round(i / 40.0) * _rng.randf_range(3.0, 16.0) + Vector3.UP * _rng.randf_range(16.0, 34.0), Vector3(0.16, 0.06, _rng.randf_range(-13.0, -9.0)),
			_rng.randf() * 0.12, _rng.randf_range(1.2, 2.2), 1.0, EMBER, 0.0)
	for at in lands:
		for i in 4:
			var out := _round(i / 4.0)
			_puff(Vector3(at.x, 0.5, at.y) + out, out * _rng.randf_range(3.0, 8.0), Vector3(0.9, _rng.randf_range(2.0, 3.2), 0.6), at.z + _rng.randf() * 0.05, _rng.randf_range(1.0, 1.5), 0.85, CLAY, 0.0)
	_draw(parent, Transform3D.IDENTITY, AABB(Vector3(-40.0, -3.0, -40.0), Vector3(80.0, 50.0, 80.0)))


func _round(part: float) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, TAU * part + _some(0.2))


func _along(parent: Node3D, line: PackedVector3Array, key: int, throw: Callable) -> void:
	_rng.seed = key
	_paint_with = LOW_SHADER
	var box := AABB(line[0], Vector3.ZERO)
	for i in line.size():
		box = box.expand(line[i])
		var out := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).cross(Vector3.UP).normalized()
		for k in LOW:
			throw.call(line[i], out if k % 2 == 0 else -out)
	_draw(parent, Transform3D.IDENTITY, box.grow(6.0))


## For a cloud along a line: at this point of it the bed can flood.
func mark_bed(point: int) -> void:
	for i in range(point * 2 * LOW, (point + 1) * 2 * LOW):
		_puffs[i].base.z = 1.0
		_view.multimesh.set_instance_transform(i, _stance(_puffs[i], Transform3D.IDENTITY))


## Whether the bed is under water. Then the splash is seen there, and the dust only beside it.
func flood(under_water: bool) -> void:
	_flooded = under_water
	_paint.set_shader_parameter("flooded", float(under_water))


## How many puffs there are to see.
func count() -> int:
	return _puffs.filter(func(puff: Dictionary) -> bool: return (_flooded and puff.base.z > 0.0) == _splashes).size()


## Draws it with nothing to see, wherever the lens looks, so that the graphics card has all it needs before the first puff.
func rehearse(on: bool) -> void:
	pose(-1.0)
	_view.visible = on
	_view.custom_aabb = _seen_in.grow(EVERYWHERE_M) if on else _seen_in


## The clouds that go with their parent stand on ground this high.
func stand_on(foot_y: float) -> void:
	_paint.set_shader_parameter("foot_y", foot_y)


func pose(t: float) -> void:
	_view.visible = t >= 0.0 and t < GONE_S
	_paint.set_shader_parameter("clock", t)


## The last moment at which any puff is still there, in seconds after the first shot.
func ends_at() -> float:
	return _puffs.reduce(func(latest: float, puff: Dictionary) -> float: return maxf(latest, puff.start + puff.life), 0.0)


## The highest the edge of any puff gets.
func top_y() -> float:
	return _puffs.reduce(func(top: float, puff: Dictionary) -> float: return maxf(top, puff.at.y + puff.grow.y + puff.grow.z * puff.life), -INF)


func _some(most: float) -> float:
	return _rng.randf_range(-most, most)


func _puff(at: Vector3, fly: Vector3, grow: Vector3, start: float, life: float, thick: float, tint: Color, stands_on_y := NAN) -> void:
	_puffs.append({"at": at, "fly": fly, "grow": grow, "start": start, "life": life, "thick": thick,
		"tint": tint.srgb_to_linear() * _rng.randf_range(0.8, 1.2), "seed": _rng.randf(), "base": Vector3.ZERO if is_nan(stands_on_y) else Vector3(stands_on_y, 1.0, 0.0)})


static func _stance(puff: Dictionary, place: Transform3D) -> Transform3D:
	return Transform3D(Basis(place.basis * puff.fly, puff.grow, puff.base), place * puff.at)


func _lattice() -> ImageTexture:
	var bytes := PackedByteArray()
	bytes.resize(LATTICE * LATTICE)
	for i in bytes.size():
		bytes[i] = _rng.randi() & 255
	return ImageTexture.create_from_image(Image.create_from_data(LATTICE, LATTICE, false, Image.FORMAT_R8, bytes))


func _draw(parent: Node3D, place: Transform3D, seen_in: AABB) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_paint = ShaderMaterial.new()
	_paint.shader = _paint_with
	_paint.set_shader_parameter("lattice", _lattice())
	_paint.set_shader_parameter("splashes", float(_splashes))
	quad.material = _paint
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = quad
	multi.instance_count = _puffs.size()
	for i in _puffs.size():
		var puff := _puffs[i]
		multi.set_instance_transform(i, _stance(puff, place))
		multi.set_instance_color(i, puff.tint)
		multi.set_instance_custom_data(i, Color(puff.start, puff.life, puff.seed, puff.thick))
	_view = MultiMeshInstance3D.new()
	_view.name = "BlastDust"
	_view.multimesh = multi
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seen_in = seen_in
	_view.custom_aabb = seen_in
	parent.add_child(_view)
	pose(-1.0)
