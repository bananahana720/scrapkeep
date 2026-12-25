extends SceneTree

# Which ground a Warden's fight keeps free of blows (combat/fight_room.gd): from the ball to the place the Warden names
# with where_lane(), and from there on by the row's "lane_on". One without that word has the way end at where_now(), as
# wide and as long. While the ball is carried through, the last place counts, and it is gone when the opening ends.
# Plant, must turn this red: --plant-word-ignored (the Warden's where_lane is not heard).

const FightRoom := preload("res://src/combat/fight_room.gd")
const FreeGround := preload("res://src/combat/free_ground.gd")
const T := preload("res://tests/support/t.gd")

const ROW := {"attackers": 1, "still_extra": 0, "lane": true, "lane_on": [0, 34, 9]}
const BALL := Vector3(-22.0, 1.0, 518.0)
const FOOT := Vector3(-22.0, 0.0, 544.0)
const GATE := Vector3(-22.0, 8.0, 609.0)

var _t := T.new("fight_room_way_test")
var _striker := Striker.new()


# It would strike right where it stands.
class Striker extends Node3D:
	var kind := "lobber"


class Plain:
	var mark: Variant = GATE
	var clears := true

	func where_now():
		return mark

	func where_clears() -> bool:
		return clears


class Named extends Plain:
	var lane: Variant = FOOT

	func where_lane():
		return lane


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_striker)
	var named: Plain = Plain.new() if T.plant_active("--plant-word-ignored") else Named.new()
	_same("a Warden that names the foot: free up to it, and on from it up the ramp", named, _way(FOOT))
	_same("a Warden without the word: as before, to its mark and on from there", Plain.new(), _way(GATE))
	var silent := Named.new()
	silent.lane = null
	_same("one that has the word but names nothing: the same", silent, _way(GATE))

	FightRoom.watch(BALL, null, {})
	FightRoom.watch(BALL, named, ROW)
	named.mark = null
	named.set("lane", null)
	_same("carried through, no place is named: the last one, the foot, still counts", named, _way(FOOT))
	named.clears = false
	_same("the opening is over: nothing is kept", named, [])
	named.clears = true
	_same("and the old place does not come back", named, [])
	FightRoom.watch(BALL, null, {})
	_striker.free()
	quit(_t.verdict())


# The strips from the ball to `goal` and past it. A blow within AT_BALL_M of the ball closes nothing.
func _way(goal: Vector3) -> Array:
	var from := BALL + Vector3.BACK * FightRoom.AT_BALL_M
	return [{"points": [from, goal], "half": 5.0}, {"points": [goal, goal + Vector3(0.0, 0.0, 34.0)], "half": 9.0}]


# Blows all over the yard, half a metre off the round numbers so that none falls on a border.
func _same(what: String, warden, shapes: Array) -> void:
	FightRoom.watch(BALL, warden, ROW)
	var wrong := []
	var held := 0
	for x in range(-36, -8):
		for z in range(500, 660):
			var at := Vector3(x + 0.5, 0.0, z + 0.5)
			_striker.global_position = at
			var closes := FightRoom.closes_way(_striker, 0.5)
			held += int(closes)
			if closes != shapes.any(func(shape: Dictionary) -> bool: return FreeGround.crossed(shape, at, at)):
				wrong.append(at)
	_t.check(what, wrong.is_empty() and (held > 0) == not shapes.is_empty(), "%d places held, %d wrong, first %s" % [held, wrong.size(), wrong.slice(0, 2)])
