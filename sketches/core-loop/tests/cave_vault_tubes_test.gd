extends SceneTree

# The cave's roof is drawn over every water tube and never through one. Inside a tube it would be a sheet of rock across
# the ride, and a tube that comes out over its own mouth would end in the rock.
# Planted: a roof without the high places over the Warden's tubes cuts through a tube that rises 40 m.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")
const WaterTube := preload("res://src/world/water_tube.gd")

const PARK := "park_sinkhole"
const SKIN_M := 0.3
# The way of the tall tube that the planted roof has to miss: the middle line of the Warden's first tube.
const TALL := [Vector2(-57, 360), Vector2(-140, 375)]
const TALL_M := 42.0

var _t := T.new("cave_vault_tubes_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	var terrain := Terrain.new({"DEFS": Parks.DEFS.filter(func(row: Dictionary) -> bool: return row["map"] == PARK)})
	terrain.build(world)
	terrain.use(1)
	var row: Dictionary = CaveVault.PARKS[PARK]
	var vault := _built(row, terrain)
	var tubes := 0
	for spec: Dictionary in terrain.map().park["contraption_rows"]:
		if spec["kind"] != WaterTube.KIND:
			continue
		tubes += 1
		var course := WaterTube.Course.new(spec)
		var least := INF
		var where := Vector3.ZERO
		for s in WaterTube.Course.stations(-course.mouth_m, course.total):
			for at in course.ring(s, SKIN_M):
				var room := vault.ceiling(at.x, at.z) - at.y
				if room < least:
					least = room
					where = at.round()
		_t.check("%s stays under the roof" % spec["id"], least > 0.0, "%.1f m at %s" % [least, where])
	_t.check("there are water tubes", tubes > 0, str(tubes))
	_t.check("a tube of %.0f m has room at the Warden's first tube" % TALL_M, _room(vault, terrain) > 0.0, "%.1f m" % _room(vault, terrain))
	var low := row.duplicate(true)
	low.erase("tubes")
	var planted := _room(_built(low, terrain), terrain)
	_t.check("PLANTED: without the high places the roof cuts through it", planted < 0.0, "%.1f m" % planted)
	quit(_t.verdict())


# On the bare ground, as the game builds it (DigScenery): Terrain.height() also counts the rock laid over a tube.
func _built(row: Dictionary, terrain: Terrain) -> CaveVault:
	var ground := terrain.ground_callable(1)
	var vault := CaveVault.new(row, terrain.map().park["park_rows"], func(at: Vector2) -> float: return (ground.call(at.x, at.y, 0.0) as Vector3).y)
	vault.start()
	var parent := Node3D.new()
	while vault.build_next(parent):
		pass
	parent.free()
	return vault


func _room(vault: CaveVault, terrain: Terrain) -> float:
	var least := INF
	for k in 21:
		var at: Vector2 = TALL[0].lerp(TALL[1], k / 20.0)
		least = minf(least, vault.ceiling(at.x, at.y) - terrain.height(at.x, at.y) - TALL_M)
	return least
