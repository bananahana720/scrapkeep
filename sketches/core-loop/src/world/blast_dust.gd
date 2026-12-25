extends RefCounted
## The cloud of a blast: a jet from each row of holes, a wave that rolls out from the foot, smoke out of the
## breaks between the slabs, and a curtain in front of the falling rock. All of it is planned before the first
## shot and drawn in one piece. In play only a clock is moved on.

const SHADER := preload("res://assets/shaders/blast_dust.gdshader")

## The cloud is gone this long after the first shot.
const GONE_S := 5.8
const JETS := 14
const FOOT := 70
const CURTAIN := 34
const SEAM := 14
const JET := Color(0.66, 0.6, 0.54)
const SMOKE := Color(0.5, 0.44, 0.38)
const LATTICE := 64

var _view: MultiMeshInstance3D
var _paint: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _puffs: Array[Dictionary] = []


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
	_draw(parent, place, size)


func pose(t: float) -> void:
	_view.visible = t >= 0.0 and t < GONE_S
	_paint.set_shader_parameter("clock", t)


## The last moment at which any puff is still there, in seconds after the first shot.
func ends_at() -> float:
	return _puffs.reduce(func(latest: float, puff: Dictionary) -> float: return maxf(latest, puff.start + puff.life), 0.0)


func _some(most: float) -> float:
	return _rng.randf_range(-most, most)


func _puff(at: Vector3, fly: Vector3, grow: Vector3, start: float, life: float, thick: float, tint: Color) -> void:
	_puffs.append({"at": at, "fly": fly, "grow": grow, "start": start, "life": life, "thick": thick,
		"tint": tint.srgb_to_linear() * _rng.randf_range(0.8, 1.2), "seed": _rng.randf()})


func _lattice() -> ImageTexture:
	var bytes := PackedByteArray()
	bytes.resize(LATTICE * LATTICE)
	for i in bytes.size():
		bytes[i] = _rng.randi() & 255
	return ImageTexture.create_from_image(Image.create_from_data(LATTICE, LATTICE, false, Image.FORMAT_R8, bytes))


func _draw(parent: Node3D, place: Transform3D, size: Vector3) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_paint = ShaderMaterial.new()
	_paint.shader = SHADER
	_paint.set_shader_parameter("lattice", _lattice())
	quad.material = _paint
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = quad
	multi.instance_count = _puffs.size()
	for i in _puffs.size():
		var puff := _puffs[i]
		multi.set_instance_transform(i, Transform3D(Basis(place.basis * puff.fly, puff.grow, Vector3.ZERO), place * puff.at))
		multi.set_instance_color(i, puff.tint)
		multi.set_instance_custom_data(i, Color(puff.start, puff.life, puff.seed, puff.thick))
	_view = MultiMeshInstance3D.new()
	_view.name = "BlastDust"
	_view.multimesh = multi
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := place * AABB(Vector3(-size.z * 0.5, -size.y, 0.0), Vector3(size.z, size.y, size.x))
	_view.custom_aabb = box.grow(35.0)
	parent.add_child(_view)
	pose(-1.0)
