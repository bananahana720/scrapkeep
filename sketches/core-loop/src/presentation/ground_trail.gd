extends Node
# What the ball leaves on the ground for a while. A square of texels 128 m across that
# wraps round the world: 8 by 8 tiles of 64 texels, 25 cm each, and only the tiles the
# ball touches are sent to the graphics card. Read by assets/shaders/ground_trail.gdshaderinc,
# which holds the same numbers.
# A texel is: how hard it was pressed, when, which 128 m square of the world (never 0)
# and whether the ground there is rock, and how wet.

const RollResponse := preload("res://src/presentation/roll_response.gd")

const TEXEL_M := 0.25
const SIDE := 64
const TILES := 8
const WRAP := SIDE * TILES  # Texels before the square repeats.
const LIFE := 20.0
const TICK := 4.0  # Time stamps to a second.
const CYCLE := 256  # Stamps before the byte comes round again.
const PRESS_M := 0.46  # Half the width of the pressed strip, under a ball 2 m across.
const EDGE_M := 0.38
const HALO_M := 0.95  # Texels this near carry the time, so the filtered edge has one.
const WET_S := 3.0  # A wet ball goes on leaving water this long.
const STALE := 40.0  # An untouched tile is wiped before its stamps come round.

const TILE_BYTES := SIDE * SIDE * 4

var _data := PackedByteArray()  # Every tile, one after another.
var _touched := PackedFloat32Array()
var _texture := Texture2DArray.new()
var _image := Image.new()
var _dirty := {}
var _time := 0.0
var _last := Vector2.INF
var _wet_left := 0.0
var _sweep := 0


func _init() -> void:
	name = "GroundTrail"
	_data.resize(TILES * TILES * TILE_BYTES)
	var blank := PackedByteArray()
	blank.resize(TILE_BYTES)
	var images: Array[Image] = []
	for layer in TILES * TILES:
		images.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, blank))
	_texture.create_from_images(images)
	_touched.resize(TILES * TILES)


func _enter_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"ground_trail", _texture)
	RenderingServer.global_shader_parameter_set(&"ground_trail_now", _now())


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"ground_trail_now", -1.0)
	RenderingServer.global_shader_parameter_set(&"ground_trail", null)


func clear() -> void:
	_time = 0.0
	_last = Vector2.INF
	_wet_left = 0.0
	for layer in TILES * TILES:
		if _touched[layer] > 0.0:
			_wipe(layer)
	_send()


func step(delta: float, roll: RollResponse) -> void:
	if delta <= 0.0:
		return
	_time += delta
	_wet_left = maxf(0.0, _wet_left - delta)
	if roll.kind == RollResponse.WATER and roll.contact:
		_wet_left = WET_S
	var at := Vector2(roll.point.x, roll.point.z)
	# Nothing marks water, cloud, or a wall too steep for the map to tell its sides apart.
	# Concrete takes no track of its own, only the water a wet ball leaves on it.
	var wet_concrete := roll.contact and roll.kind == RollResponse.METAL and _wet_left > 0.0
	if wet_concrete or (roll.imprint and roll.kind != RollResponse.WATER and roll.kind != RollResponse.CLOUD):
		var hard := roll.kind in [RollResponse.BASALT, RollResponse.METAL]
		var from := at if _last == Vector2.INF or _last.distance_to(at) > 2.5 else _last
		var hops := maxi(1, ceili(from.distance_to(at) / 0.25))
		for i in hops:
			_stamp(from.lerp(at, float(i + 1) / hops), hard)
		_last = at
	else:
		_last = Vector2.INF
	# One tile a step is looked over, so each is seen several times before it grows stale.
	_sweep = (_sweep + 1) % (TILES * TILES)
	if _touched[_sweep] > 0.0 and _time - _touched[_sweep] > STALE:
		_wipe(_sweep)
	_send()
	RenderingServer.global_shader_parameter_set(&"ground_trail_now", _now())


# How hard the ground at this spot is pressed now, 0 to 1, as the shader would read its texel.
func pressed_at(spot: Vector2) -> float:
	if not tracked_at(spot):
		return 0.0
	var i := _offset(Vector2i((spot / TEXEL_M).floor()))
	return _data[i] / 255.0 * (1.0 - smoothstep(LIFE * 0.5, LIFE, _age(_data[i + 1])))


# Whether a track passed near this spot lately. The shader does its costlier work only there.
func tracked_at(spot: Vector2) -> bool:
	var cell := Vector2i((spot / TEXEL_M).floor())
	var i := _offset(cell)
	return _data[i + 2] & 127 == _square(cell) and _age(_data[i + 1]) <= LIFE


func _now() -> float:
	return fposmod(_time * TICK, CYCLE)


func _age(stamp: int) -> float:
	return fposmod(_now() - stamp, CYCLE) / TICK


func _layer(cell: Vector2i) -> int:
	return posmod(floori(float(cell.x) / SIDE), TILES) + posmod(floori(float(cell.y) / SIDE), TILES) * TILES


func _offset(cell: Vector2i) -> int:
	return _layer(cell) * TILE_BYTES + (posmod(cell.y, SIDE) * SIDE + posmod(cell.x, SIDE)) * 4


# Which repeat of the texel square this is, 1 to 64. A blank texel's 0 belongs to none.
func _square(cell: Vector2i) -> int:
	return posmod(floori(float(cell.x) / WRAP), 8) * 8 + posmod(floori(float(cell.y) / WRAP), 8) + 1


func _stamp(spot: Vector2, hard: bool) -> void:
	var stamp := int(_now())
	var wet := roundi(255.0 * _wet_left / WET_S)
	var low := Vector2i(((spot - Vector2.ONE * HALO_M) / TEXEL_M).floor())
	var high := Vector2i(((spot + Vector2.ONE * HALO_M) / TEXEL_M).floor())
	var centre := spot / TEXEL_M - Vector2.ONE * 0.5
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, y)
			var far := Vector2(cell).distance_to(centre) * TEXEL_M
			if far > HALO_M:
				continue
			var press := roundi(255.0 * clampf((PRESS_M + EDGE_M * 0.5 - far) / EDGE_M, 0.0, 1.0))
			var i := _offset(cell)
			var square := _square(cell)
			var live := _data[i + 2] & 127 == square and _age(_data[i + 1]) <= LIFE
			if not live:
				_data[i] = 0
				_data[i + 3] = 0
			if press > 0 or not live:
				_data[i + 1] = stamp
				_data[i + 2] = square | (128 if hard else 0)
			if press > 0:
				_data[i] = maxi(_data[i], press)
				_data[i + 3] = wet
			var layer := i / TILE_BYTES
			_touched[layer] = _time
			_dirty[layer] = true


func _wipe(layer: int) -> void:
	for i in range(layer * TILE_BYTES, (layer + 1) * TILE_BYTES):
		_data[i] = 0
	_touched[layer] = 0.0
	_dirty[layer] = true


func _send() -> void:
	for layer: int in _dirty:
		_image.set_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, _data.slice(layer * TILE_BYTES, (layer + 1) * TILE_BYTES))
		_texture.update_layer(_image, layer)
	_dirty.clear()
