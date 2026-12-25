extends SceneTree

# The film of water round the Lamp Warden's plate (src/combat/caisson_pool.gd).
# (a) it lies on the ground, stands round the plate and draws back as its level falls; the shader has the same shore.
# (b) the ball leaves rings and dark drops in it, alike at 60, 90 and 120 Hz, and none under reduced motion.
# (c) nothing of it is solid, it rests while there are no rings, and its paint is on the park's warm list.
# PLANT --plant-full -> [at PLACE m the water has drawn back]: the water stays where it is as the level falls

const T := preload("res://tests/support/t.gd")
const Pool := preload("res://src/combat/caisson_pool.gd")
const PoolRings := preload("res://src/core/pool_rings.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ParkAssets := preload("res://src/presentation/park_assets.gd")
const SHADER := "res://assets/shaders/cave_pool.gdshader"
const PLATE := 8.7
const REACH := 30.0
const MIDDLE := Vector3(40.0, -7.0, -12.0)

var _t := T.new("caisson_pool_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_shore()
	for rate: int in [60, 90, 120]:
		_rings(rate)
	_calm()
	_t.check("its paint is on the park's warm list", SHADER in ParkAssets.paths("park_sinkhole"))
	quit(_t.verdict())


func _ground(x: float, z: float) -> float:
	return MIDDLE.y + 0.0025 * Vector2(x - MIDDLE.x, z - MIDDLE.z).length_squared()


func _pool() -> Pool:
	var pool := Pool.new()
	root.add_child(pool)
	pool.global_position = MIDDLE
	pool.lay(_ground, PLATE, REACH, 0.9)
	return pool


func _wet(pool: Pool) -> int:
	var count := 0
	for x in range(-40, 41, 2):
		for z in range(-40, 41, 2):
			count += int(pool.depth_at(Vector2(MIDDLE.x + x, MIDDLE.z + z)) > 0.0)
	return count


func _shore() -> void:
	var pool := _pool()
	var film: Mesh = pool.get_node("Film").mesh
	var points: PackedVector3Array = film.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = film.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var down := 0
	for i in range(0, order.size(), 3):
		# The engine draws the side from which the corners run clockwise.
		down += int((points[order[i + 2]] - points[order[i]]).cross(points[order[i + 1]] - points[order[i]]).y <= 0.0)
	_t.check("every face of it is seen from above", order.size() > 0 and down == 0, "%d faces look down" % down)
	var off := 0.0
	for p: Vector3 in points:
		off = maxf(off, absf(p.y - Pool.FILM_M - 0.0025 * (p.x * p.x + p.z * p.z)))
	_t.check("the film lies on the ground", off < 0.01, str(off))
	_t.check("the plate stays bare", pool.depth_at(Vector2(MIDDLE.x, MIDDLE.z)) < 0.0 and pool.depth_at(Vector2(MIDDLE.x + PLATE - 0.1, MIDDLE.z)) < 0.0)
	var shores := []
	for i in 24:
		var way := Vector2.from_angle(TAU * i / 24)
		var out := PLATE + 0.5
		for far in range(10, 40):
			if pool.depth_at(Vector2(MIDDLE.x, MIDDLE.z) + way * far) > 0.0:
				out = far
		shores.append(out)
	_t.check("the shore is no circle", shores.max() - shores.min() >= 4.0, str(shores))
	var before := _wet(pool)
	for metres: float in [0.6, 0.3, 0.0]:
		if not T.plant_active("--plant-full"):
			pool.stand(metres)
		var now := _wet(pool)
		_t.check("at %.1f m the water has drawn back" % metres, now < before, "%d then %d" % [before, now])
		before = now
	_t.check("without water there is no film", not pool.visible and not Pool.touch(MIDDLE + Vector3.RIGHT * 12.0, 20.0))
	var paint := FileAccess.get_file_as_string(SHADER)
	for line: String in ["0.90 * (world_patch(p.xz * 0.13 + 3.7) - 0.5)", "0.34 * (world_patch(p.xz * 0.47 + 8.1) - 0.5)", "0.10 * (world_patch(p.xz * 1.9) - 0.5)"]:
		_t.check("the shader has the same shore: %s" % line.left(30), paint.contains(line))
	_t.check("none of it is solid", pool.find_children("*", "CollisionObject3D", true, false).is_empty())
	pool.free()


func _alive(pool: Pool) -> int:
	return pool.rings().filter(func(ring: Vector4) -> bool: return ring.w > 0.0).size()


# Straight through the water beside the plate at 20 m/s, then a wait.
func _rings(rate: int) -> void:
	var pool := _pool()
	_t.check("the pool rests, at %d Hz" % rate, not pool.is_processing())
	for i in rate * 2:
		Pool.touch(MIDDLE + Vector3(i * 20.0 / rate - 20.0, 0.0, 11.0), 20.0)
		pool._process(1.0 / rate)
	_t.check("a crossing leaves rings, at %d Hz" % rate, _alive(pool) >= 2 and pool.is_processing(), str(pool.rings()))
	for i in rate * 3:
		pool._process(1.0 / rate)
	_t.check("they die away and the pool rests again, at %d Hz" % rate, _alive(pool) == 0 and not pool.is_processing())
	pool.free()
	_t.check("with the pool gone nothing is wet", not Pool.touch(MIDDLE + Vector3(0.0, 0.0, 11.0), 20.0))


func _calm() -> void:
	MotionPrefs.reduced_motion = true
	var pool := _pool()
	_t.check("reduced motion: wet, but no rings", Pool.touch(MIDDLE + Vector3(0.0, 0.0, 11.0), 20.0) and _alive(pool) == 0)
	pool.free()
	MotionPrefs.reduced_motion = false
