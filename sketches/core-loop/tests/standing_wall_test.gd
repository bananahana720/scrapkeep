# smoke: timeout=60s
extends SceneTree

const StandingWall := preload("res://src/presentation/standing_wall.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's return wall (park_dam.json) stands on its side in the Warden's yard. While it parts the lens from the ball
# it fades out down to a strip along the ground, and it is whole again once both are clearly on one side.

const PARK := "res://src/world/park/park_dam.json"
const DT := 1.0 / 60.0
const YARD_LENS := Vector3(-22.0, 2.5, 598.0)
const DAM_LENS := Vector3(-22.0, 2.5, 614.0)
const POCKET := Vector3(-22.0, 1.0, 606.0)


## The ball, as the wall asks for it.
class Works extends Node3D:
	func rider() -> Node3D:
		return null


var _t := T.new("standing_wall_test")


func _initialize() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(PARK))["pipe_rows"]
	var standing := rows.filter(func(row: Dictionary) -> bool: return StandingWall.stands(row))
	_t.eq("only the return wall stands on its side", standing.map(func(row: Dictionary) -> String: return row["id"]), ["return_wall"])
	_sides(_wall(standing[0]))
	_fades(_wall(standing[0]))
	_border(standing[0])
	quit(_t.verdict())


func _wall(row: Dictionary) -> StandingWall:
	var works := Works.new()
	var wall := StandingWall.new()
	root.add_child(works)
	works.add_child(wall)
	wall.watch(works, row, works, func(_x: float, _z: float) -> float: return 0.0)
	return wall


func _sides(wall: StandingWall) -> void:
	_t.check("a lens in the yard and a ball in the pocket stand on two sides", wall.between(YARD_LENS, POCKET))
	_t.check("both in the pocket stand on one", not wall.between(DAM_LENS, POCKET))
	_t.check("both in the yard stand on one", not wall.between(Vector3(0.0, 3.0, 585.0), Vector3(-10.0, 1.0, 590.0)))
	_t.check("a line through both arms of the bend ends on the side it began",
		not wall.between(Vector3(-24.0, 1.5, 572.0), Vector3(-20.0, 1.5, 612.0)))
	_t.check("a lens over the top of the wall has a clear line", not wall.between(Vector3(-22.0, 25.0, 598.0), POCKET))


func _fades(wall: StandingWall) -> void:
	var seconds := 0.0
	while wall.away < 1.0 and seconds < 2.0:
		wall.look(YARD_LENS, POCKET, DT)
		seconds += DT
	_t.check("it is gone within a quarter of a second", seconds <= 0.25, "%.2f s" % seconds)
	_t.check("up to the ball's middle it stays", absf(wall.strip_y - POCKET.y) < 0.2, str(wall.strip_y))
	wall.look(YARD_LENS, POCKET + Vector3.UP * 6.0, DT)
	_t.check("a ball in the air does not raise the strip", wall.strip_y <= StandingWall.STRIP_M, str(wall.strip_y))
	for i in 15:
		wall.look(DAM_LENS, POCKET, DT)
	_t.eq("with both on one side it is whole again", wall.away, 0.0)


## A lens that sways a hand's breadth round the top edge of the wall must not make it blink.
func _border(row: Dictionary) -> void:
	var wall := _wall(row)
	var low := 2.5
	var high := 25.0
	for i in 40:
		var mid := (low + high) * 0.5
		if wall.between(Vector3(YARD_LENS.x, mid, YARD_LENS.z), POCKET):
			low = mid
		else:
			high = mid
	var turns := _turns(wall, low, 0.3)
	_t.check("a lens swaying round the wall's edge turns it at most once", turns <= 1, str(turns))
	turns = _turns(_wall(row), low, 3.0)
	_t.check("planted: a lens swaying far past the edge turns it each time", turns > 6, str(turns))


func _turns(wall: StandingWall, edge: float, sway: float) -> int:
	var turns := 0
	var was := false
	for i in 240:
		wall.look(Vector3(YARD_LENS.x, edge + sway * sin(i * TAU / 60.0), YARD_LENS.z), POCKET, DT)
		if wall.hides != was:
			turns += 1
		was = wall.hides
	return turns
