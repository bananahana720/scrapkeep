extends Node
## Deterministic world-space Baked Global Illumination map (128x128 RGBA8):
##   A   = 8-direction horizon-mapped Hemispherical Sky Visibility (0.35..1.0)
##   RGB = 2-bounce Indirect Terrain Radiosity from sunlit slopes into shaded basins and canyon walls
## Runs off the main thread on WorkerThreadPool when entering a park/camp, with a deterministic
## synchronous API bake_sync() for tests, safe 1x1 neutral fallback when inactive or on low preset,
## and mandatory WorkerThreadPool.wait_for_task_completion in _exit_tree() and reset_for_tests().

const NODE := "BakedGIField"
const PRESET_GROUP := &"graphics_preset_followers"
const PRESET_META := &"scrapkeep_air_preset"
const GRID_SIZE := 128
const SKY_VIS_MIN := 0.35
const SKY_VIS_MAX := 1.0
const DEFAULT_BOUNDS := Rect2(-800.0, -800.0, 1600.0, 1600.0)
const CAMP_BOUNDS := Rect2(-192.0, -192.0, 384.0, 384.0)
const BOUNCE_1_GAIN := 2.40
const BOUNCE_2_GAIN := 0.65

const DIRS_X := [1.0, 0.70710678, 0.0, -0.70710678, -1.0, -0.70710678, 0.0, 0.70710678]
const DIRS_Z := [0.0, 0.70710678, 1.0, 0.70710678, 0.0, -0.70710678, -1.0, -0.70710678]
const HORIZON_STEPS := [1, 2, 4, 7, 11, 16]
const BOUNCE1_STEPS := [2, 5, 9, 15]
const BOUNCE2_STEPS := [2, 5, 10]

static var _neutral_tex: ImageTexture
static var _pending_tasks: Array[int] = []
static var _active_owner: WeakRef = null

var _task_id := -1
var _job: Dictionary = {}
var _texture: ImageTexture
var _bounds_vec4 := Vector4.ZERO
var _air_enabled := true


static func neutral_texture() -> ImageTexture:
	if not is_instance_valid(_neutral_tex):
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color(0.0, 0.0, 0.0, 1.0))
		_neutral_tex = ImageTexture.create_from_image(img)
	return _neutral_tex


static func bind_neutral() -> void:
	RenderingServer.global_shader_parameter_set(&"gi_field", neutral_texture())
	RenderingServer.global_shader_parameter_set(&"gi_bounds", Vector4.ZERO)


static func active_task_count() -> int:
	return _pending_tasks.size()


static func settle_all() -> void:
	var ids := _pending_tasks.duplicate()
	_pending_tasks.clear()
	for id in ids:
		WorkerThreadPool.wait_for_task_completion(id)


static func reset_for_tests() -> void:
	settle_all()
	_pending_tasks.clear()
	_active_owner = null
	_neutral_tex = null
	RenderingServer.global_shader_parameter_set(&"gi_bounds", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"gi_field", null)


static func enter(host: Node, height_fn: Callable, bounds: Rect2, sun_way: Vector3, bounce_color: Color) -> Node:
	if not is_instance_valid(host):
		return null
	var existing := host.get_node_or_null(NODE)
	if existing != null:
		host.remove_child(existing)
		existing.queue_free()
	var node := new()
	node.name = NODE
	host.add_child(node)
	if height_fn.is_valid() and bounds.size.x > 0.0 and bounds.size.y > 0.0:
		node.start_bake(height_fn, bounds, sun_way, bounce_color)
	else:
		bind_neutral()
	return node


func _ready() -> void:
	add_to_group(PRESET_GROUP)
	var tree := get_tree()
	if tree != null and tree.root != null:
		_air_enabled = bool(tree.root.get_meta(PRESET_META, true))
	set_process(false)


func start_bake(height_fn: Callable, bounds: Rect2, sun_way: Vector3, bounce_color: Color, grid_size := GRID_SIZE) -> void:
	_settle_own_task()
	_active_owner = weakref(self)
	_bounds_vec4 = Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y)
	_texture = null
	bind_neutral()
	_job = {
		"height_fn": height_fn,
		"bounds": bounds,
		"sun_way": sun_way,
		"bounce_color": bounce_color,
		"grid_size": grid_size,
		"bytes": PackedByteArray(),
	}
	_task_id = WorkerThreadPool.add_task(_worker_run.bind(_job), false, "baked gi field")
	_pending_tasks.append(_task_id)
	set_process(true)


func is_baking() -> bool:
	return _task_id >= 0


func current_texture() -> ImageTexture:
	return _texture


func bounds_vector() -> Vector4:
	return _bounds_vec4


func sync_preset(air_enabled: bool) -> void:
	_air_enabled = air_enabled
	if _active_owner == null or _active_owner.get_ref() != self:
		return
	if not _air_enabled or not is_instance_valid(_texture):
		bind_neutral()
		return
	RenderingServer.global_shader_parameter_set(&"gi_field", _texture)
	RenderingServer.global_shader_parameter_set(&"gi_bounds", _bounds_vec4)


func _process(_delta: float) -> void:
	if _task_id < 0:
		set_process(false)
		return
	if not _pending_tasks.has(_task_id):
		_finish_task()
		return
	if not WorkerThreadPool.is_task_completed(_task_id):
		return
	_finish_task()


func _exit_tree() -> void:
	_settle_own_task()
	if _active_owner != null and _active_owner.get_ref() == self:
		_active_owner = null
		bind_neutral()


func _settle_own_task() -> void:
	if _task_id >= 0:
		var id := _task_id
		_task_id = -1
		if _pending_tasks.has(id):
			_pending_tasks.erase(id)
			WorkerThreadPool.wait_for_task_completion(id)
	_job.clear()
	set_process(false)


func _finish_task() -> void:
	var task := _task_id
	_task_id = -1
	if task >= 0 and _pending_tasks.has(task):
		_pending_tasks.erase(task)
		WorkerThreadPool.wait_for_task_completion(task)
	var bytes: PackedByteArray = _job.get("bytes", PackedByteArray())
	var side: int = int(_job.get("grid_size", GRID_SIZE))
	_job.clear()
	set_process(false)
	if bytes.size() != side * side * 4:
		return
	var img := Image.create_from_data(side, side, false, Image.FORMAT_RGBA8, bytes)
	_texture = ImageTexture.create_from_image(img)
	sync_preset(_air_enabled)


## Deterministic synchronous bake API for unit tests and offline tools.
static func bake_sync(height_fn: Callable, bounds: Rect2, sun_way: Vector3, bounce_color: Color, grid_size := GRID_SIZE) -> Image:
	var bytes := _bake_bytes(height_fn, bounds, sun_way, bounce_color, grid_size)
	return Image.create_from_data(grid_size, grid_size, false, Image.FORMAT_RGBA8, bytes)


## WorkerThreadPool entrypoint (L58 thread-safe: typed fields, no null compare, no int/int division).
static func _worker_run(job: Dictionary) -> void:
	var height_fn: Callable = job["height_fn"]
	var bounds: Rect2 = job["bounds"]
	var sun_way: Vector3 = job["sun_way"]
	var bounce_color: Color = job["bounce_color"]
	var grid_size: int = int(job["grid_size"])
	job["bytes"] = _bake_bytes(height_fn, bounds, sun_way, bounce_color, grid_size)


static func _bake_bytes(height_fn: Callable, bounds: Rect2, sun_way: Vector3, bounce_color: Color, grid_size: int) -> PackedByteArray:
	var n := maxi(4, grid_size)
	var total := n * n
	var inv_span := 1.0 / float(n - 1)
	var min_x := bounds.position.x
	var min_z := bounds.position.y
	var size_x := bounds.size.x
	var size_z := bounds.size.y
	var cell_x := size_x * inv_span
	var cell_z := size_z * inv_span

	# 1. Sample heightfield deterministically onto n x n grid.
	var heights := PackedFloat32Array()
	heights.resize(total)
	for iz in n:
		var wz := min_z + float(iz) * cell_z
		var row_off := iz * n
		for ix in n:
			var wx := min_x + float(ix) * cell_x
			heights[row_off + ix] = float(height_fn.call(wx, wz))

	# 2. Compute smooth central-difference terrain normals and direct sunlit irradiance.
	var toward_sun := -sun_way
	if toward_sun.length_squared() < 0.0001:
		toward_sun = Vector3(0.4, 0.7, 0.5)
	toward_sun = toward_sun.normalized()
	if toward_sun.y < 0.05:
		toward_sun = Vector3(toward_sun.x, 0.12, toward_sun.z).normalized()
	var sun_h_len := maxf(Vector2(toward_sun.x, toward_sun.z).length(), 0.001)
	var sun_dx := toward_sun.x / sun_h_len
	var sun_dz := toward_sun.z / sun_h_len
	var sun_slope := toward_sun.y / sun_h_len

	var nx_arr := PackedFloat32Array()
	var ny_arr := PackedFloat32Array()
	var nz_arr := PackedFloat32Array()
	var direct := PackedFloat32Array()
	nx_arr.resize(total)
	ny_arr.resize(total)
	nz_arr.resize(total)
	direct.resize(total)

	var two_cx := maxf(2.0 * cell_x, 0.001)
	var two_cz := maxf(2.0 * cell_z, 0.001)
	for iz in n:
		var zm := maxi(0, iz - 1)
		var zp := mini(n - 1, iz + 1)
		var row_off := iz * n
		for ix in n:
			var xm := maxi(0, ix - 1)
			var xp := mini(n - 1, ix + 1)
			var idx := row_off + ix
			var h0 := heights[idx]
			var dhd_x := (heights[row_off + xp] - heights[row_off + xm]) / two_cx
			var dhd_z := (heights[zp * n + ix] - heights[zm * n + ix]) / two_cz
			var nvec := Vector3(-dhd_x, 1.0, -dhd_z).normalized()
			nx_arr[idx] = nvec.x
			ny_arr[idx] = nvec.y
			nz_arr[idx] = nvec.z
			var ndotl := maxf(0.0, nvec.dot(toward_sun))
			var sun_vis := 1.0
			for step_i in HORIZON_STEPS:
				var sf := float(step_i)
				var sx := clampi(roundi(float(ix) + sun_dx * sf), 0, n - 1)
				var sz := clampi(roundi(float(iz) + sun_dz * sf), 0, n - 1)
				var dist_m := sqrt(pow(float(sx - ix) * cell_x, 2.0) + pow(float(sz - iz) * cell_z, 2.0))
				if dist_m > 0.01:
					var dh := heights[sz * n + sx] - h0
					var blocker := dh / dist_m - sun_slope
					if blocker > 0.0:
						sun_vis = minf(sun_vis, clampf(1.0 - blocker * 2.5, 0.0, 1.0))
			direct[idx] = ndotl * sun_vis

	# 3. 8-direction horizon-mapped Hemispherical Sky Visibility (A channel) + Bounce 1 radiosity.
	var sky_vis := PackedFloat32Array()
	var b1 := PackedFloat32Array()
	sky_vis.resize(total)
	b1.resize(total)
	var avg_cell := 0.5 * (cell_x + cell_z)
	var horizon_count := float(DIRS_X.size())

	for iz in n:
		var row_off := iz * n
		for ix in n:
			var idx := row_off + ix
			var h0 := heights[idx]
			var n0x := nx_arr[idx]
			var n0y := ny_arr[idx]
			var n0z := nz_arr[idx]
			var vis_sum := 0.0
			var bounce_sum := 0.0
			var weight_sum := 0.0
			for d in 8:
				var dx: float = DIRS_X[d]
				var dz: float = DIRS_Z[d]
				var max_sin := 0.0
				for step_i in HORIZON_STEPS:
					var sf := float(step_i)
					var sx := clampi(roundi(float(ix) + dx * sf), 0, n - 1)
					var sz := clampi(roundi(float(iz) + dz * sf), 0, n - 1)
					if sx == ix and sz == iz:
						continue
					var wx_off := float(sx - ix) * cell_x
					var wz_off := float(sz - iz) * cell_z
					var dist2 := wx_off * wx_off + wz_off * wz_off
					var dh := heights[sz * n + sx] - h0
					if dh > 0.0:
						var s_el := dh / sqrt(dh * dh + dist2)
						if s_el > max_sin:
							max_sin = s_el
				vis_sum += 1.0 - 0.55 * max_sin - 0.45 * max_sin * max_sin
				for bstep in BOUNCE1_STEPS:
					var bf := float(bstep)
					var bx := clampi(roundi(float(ix) + dx * bf), 0, n - 1)
					var bz := clampi(roundi(float(iz) + dz * bf), 0, n - 1)
					if bx == ix and bz == iz:
						continue
					var bidx := bz * n + bx
					var wx_off := float(bx - ix) * cell_x
					var wz_off := float(bz - iz) * cell_z
					var dh := heights[bidx] - h0
					var dist := sqrt(wx_off * wx_off + wz_off * wz_off + dh * dh)
					var inv_d := 1.0 / maxf(dist, 0.01)
					var to_bx := wx_off * inv_d
					var to_by := dh * inv_d
					var to_bz := wz_off * inv_d
					# Receiver facing neighbor and neighbor facing receiver (sunlit canyon walls bounce into shaded floors).
					var recv_face := clampf(n0x * to_bx + n0y * to_by + n0z * to_bz, 0.25, 1.0)
					var emit_face := clampf(-(nx_arr[bidx] * to_bx + ny_arr[bidx] * to_by + nz_arr[bidx] * to_bz), 0.35, 1.0)
					var wall_lift := clampf(0.45 + maxf(0.0, dh * inv_d) * 1.45, 0.35, 1.65)
					var atten := 1.0 / (1.0 + dist / maxf(avg_cell * 8.0, 1.0))
					var w := atten * wall_lift
					bounce_sum += direct[bidx] * recv_face * emit_face * w
					weight_sum += w
			var raw_vis := clampf(vis_sum / horizon_count, 0.0, 1.0)
			sky_vis[idx] = clampf(lerpf(SKY_VIS_MIN, SKY_VIS_MAX, raw_vis), SKY_VIS_MIN, SKY_VIS_MAX)
			b1[idx] = bounce_sum / maxf(weight_sum, 0.001)

	# 4. Second diffuse bounce pass (inter-reflection into deeply enclosed crevices) & pack RGBA8.
	var bounce_lin := bounce_color.srgb_to_linear()
	var br := clampf(bounce_lin.r, 0.0, 1.0)
	var bg := clampf(bounce_lin.g, 0.0, 1.0)
	var bb := clampf(bounce_lin.b, 0.0, 1.0)
	var bytes := PackedByteArray()
	bytes.resize(total * 4)

	for iz in n:
		var row_off := iz * n
		for ix in n:
			var idx := row_off + ix
			var b2_sum := 0.0
			var b2_w := 0.0
			for d in 8:
				var dx: float = DIRS_X[d]
				var dz: float = DIRS_Z[d]
				for bstep in BOUNCE2_STEPS:
					var bf := float(bstep)
					var bx := clampi(roundi(float(ix) + dx * bf), 0, n - 1)
					var bz := clampi(roundi(float(iz) + dz * bf), 0, n - 1)
					var w := 1.0 / (1.0 + bf * 0.45)
					b2_sum += b1[bz * n + bx] * w
					b2_w += w
			var b2 := b2_sum / maxf(b2_w, 0.001)
			var enclosure := 1.0 - sky_vis[idx] * 0.45
			var rad := b1[idx] * BOUNCE_1_GAIN + b2 * BOUNCE_2_GAIN * enclosure
			var rr := clampf((rad * br) / (1.0 + rad * br * 0.5), 0.0, 1.0)
			var gg := clampf((rad * bg) / (1.0 + rad * bg * 0.5), 0.0, 1.0)
			var bl := clampf((rad * bb) / (1.0 + rad * bb * 0.5), 0.0, 1.0)
			var byte_off := idx * 4
			bytes[byte_off] = clampi(roundi(rr * 255.0), 0, 255)
			bytes[byte_off + 1] = clampi(roundi(gg * 255.0), 0, 255)
			bytes[byte_off + 2] = clampi(roundi(bl * 255.0), 0, 255)
			bytes[byte_off + 3] = clampi(roundi(sky_vis[idx] * 255.0), 0, 255)

	return bytes
