extends SceneTree
# guards: src/core/wedge_rescue.gd _tell step
# guards: src/world/contraptions.gd step_typed
# smoke: fixed-fps=60

# What the park tells the wedge rescue (core/wedge_rescue.gd) about a place in the running game: a tube and water carry
# whatever lies in them, wind pushes it, a marked blow harms it. The ball is never set down in any of these but wind.
# PLANT --plant-dry -> [water round the ball carries and pushes]
# PLANT --plant-no-wind -> [a dust squall pushes a ball and carries none]
# PLANT --plant-no-tubes -> [ring_tube_1 carries a ball inside it, and none high over it]

const Rig := preload("res://tests/support/wedge_rig.gd")
const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const DustSquall := preload("res://src/world/dust_squall.gd")

const DIG := "park_sinkhole"


class Level:
	var y := 0.0

	func height_at(_point: Vector3) -> float:
		return y


class Lake:
	var top := 0.0

	func water_surface(_point: Vector3) -> float:
		return top


var t := T.new("wedge_rescue_places_test")
var rig: Rig


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	rig = Rig.new(self)
	await rig.boot()
	_water()
	_wind()
	_blow()
	await _dig()
	rig.free_all()
	quit(t.verdict())


func _water() -> void:
	var world = rig.game.world
	var at := rig.pad + Rig.REST
	t.check("open ground carries nothing, pushes nothing and harms nobody", not world.carries_at(at) and not world.pushes_at(at) and not world.harms_at(at))
	var lake := Lake.new()
	if not T.plant_active("--plant-dry"):
		rig.ctx.terrain.add_water(lake)
	lake.top = rig.pad.y + 0.5
	t.check("water round the ball carries and pushes", world.carries_at(at) and world.pushes_at(at))
	lake.top = rig.pad.y - 0.5
	t.check("water below it does not", not world.carries_at(at))
	rig.ctx.terrain.remove_water(lake)


func _wind() -> void:
	var world = rig.game.world
	var at := rig.pad + Rig.REST
	var was = world.events.squall
	var squall := DustSquall.new(Vector2.RIGHT)
	squall.begin(16.0)
	squall.step(8.0)
	if not T.plant_active("--plant-no-wind"):
		world.events.squall = squall
	t.check("a dust squall pushes a ball and carries none", world.pushes_at(at) and not world.carries_at(at))
	world.events.squall = was


func _blow() -> void:
	var world = rig.game.world
	var level := Level.new()
	level.y = rig.pad.y
	var blow: Node3D = Telegraph.ring(rig.game, level, Threat.Type.INSTANT, rig.pad, 5.0)
	var at := rig.pad + Rig.REST
	t.check("a marked blow harms the place under it and close beside it", world.harms_at(at) and world.harms_at(at + Vector3.RIGHT * 6.5))
	t.check("and neither one further off nor one far below", not world.harms_at(at + Vector3.RIGHT * 9.0) and not world.harms_at(at + Vector3.DOWN * 20.0))
	blow.free()
	t.check("nor one it has passed", not world.harms_at(at))


# A park with tubes, some in the rock and some in the open.
func _dig() -> void:
	var stage := ParkDefs.DEFS.find_custom(func(row: Dictionary) -> bool: return row["map"] == DIG) + 1
	rig.game.flow.enter_stage(stage, Vector3.ZERO, false)
	await rig.wait(0.5)
	var world = rig.game.world
	if T.plant_active("--plant-no-tubes"):
		world.contraptions.clear()
	var tubes := 0
	for spec: Dictionary in rig.ctx.terrain.map().park["contraption_rows"]:
		if spec["kind"] == WaterTube.KIND:
			tubes += 1
			var course := WaterTube.Course.new(spec)
			var inside := Vector3.ZERO
			for at in course.ring(course.total * 0.5, 0.0):
				inside += at / course.ring(course.total * 0.5, 0.0).size()
			t.check("%s carries a ball inside it, and none high over it" % spec["id"], world.carries_at(inside) and not world.carries_at(inside + Vector3.UP * 30.0))
	t.check("there are tubes", tubes > 0, str(tubes))
