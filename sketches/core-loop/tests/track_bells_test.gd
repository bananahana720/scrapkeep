extends SceneTree

# PLANT --plant-dumb -> [each bell rings once, in the order they hang]
# PLANT --plant-dark -> [the lamps of the bells burn whose siding is set, and no others]
# PLANT --plant-wall -> [the ball rolls through all nine and keeps its speed]

# The bells of the great track: a ball that rolls through their gates rings each once and is not slowed. Lamps burn on the bells of the siding that is set.
# guards: src/world/track_bells.gd src/presentation/bell_view.gd src/presentation/groove_view.gd src/presentation/great_stone.gd

const GreatRows := preload("res://src/world/great_rows.gd")
const TrackBells := preload("res://src/world/track_bells.gd")
const BellView := preload("res://src/presentation/bell_view.gd")
const GrooveView := preload("res://src/presentation/groove_view.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const MPS := 32.0
var step := 1.0 / Engine.physics_ticks_per_second
var t := T.new("track_bells_test")


class Ball:
	extends "res://src/movement/player_ball.gd"
	var at := Vector3.ZERO

	func ball_position() -> Vector3:
		return at


func _initialize() -> void:
	_run.call_deferred()


func _flat(_x: float, _z: float) -> float:
	return 0.0


func _run() -> void:
	var all: Array = GreatRows.of("park_track").bells
	# The stair. The others hang one by one beside the sidings.
	var rows := all.slice(0, 9)
	var ball := Ball.new()
	var bells := TrackBells.new()
	root.add_child(bells)
	bells.hang(ball, rows, _flat)
	bells.set_physics_process(false)
	var heard: Array[float] = []
	var view := BellView.new()
	view.show_bells(bells, func(_at: Vector3, _db: float, pitch: float, _sound: String) -> void: heard.append(pitch))
	var order: Array[int] = []
	var _r := bells.rung.connect(func(which: int, _hard: float, _way: Vector3) -> void: order.append(which))
	if T.plant_active("--plant-dumb"):
		bells.bells[4].rest = INF
	await physics_frame
	await physics_frame

	var space := root.world_3d.direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = Tuning.RADIUS
	var free := true
	if T.plant_active("--plant-wall"):
		bells.bells[3].size = 1.0
		bells.stand_leg(bells.bells[3], 0.0)
		await physics_frame
		await physics_frame
	for i in bells.bells.size() - 1:
		var from: Vector3 = bells.bells[i].at + Vector3.UP * 1.1
		var to: Vector3 = bells.bells[i + 1].at + Vector3.UP * 1.1
		var way := from.direction_to(to)
		ball.state.velocity = way * MPS
		var ticks := ceili(from.distance_to(to) / (MPS / 90.0))
		for k in ticks:
			ball.at = from.lerp(to, float(k) / ticks)
			bells.step(step)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform.origin = from
		query.motion = to - from
		free = free and space.cast_motion(query)[0] == 1.0
	ball.at = bells.bells[-1].at + Vector3.UP * 1.1
	bells.step(step)
	var _order := t.check("each bell rings once, in the order they hang", order == [0, 1, 2, 3, 4, 5, 6, 7, 8], str(order))
	var falls := range(1, heard.size()).all(func(i: int) -> bool: return heard[i] < heard[i - 1])
	var _note := t.check("every one a note lower than the one before", heard.size() == rows.size() and falls, str(heard))
	var _free := t.check("the ball rolls through all nine and keeps its speed", free)
	var dark := bells.bells.all(func(bell: Dictionary) -> bool: return not bell.lit)
	if not T.plant_active("--plant-dark"):
		bells.light("water")
	var burning := bells.bells.filter(func(bell: Dictionary) -> bool: return bell.lit).map(func(bell: Dictionary) -> String: return bell.sets)
	var _lit := t.check("the lamps of the bells burn whose siding is set, and no others", dark and burning == ["water", "water", "water"], str(burning))
	bells.light("")
	var _out := t.check("and go out with it", bells.bells.all(func(bell: Dictionary) -> bool: return not bell.lit))
	for id: String in ["wind", "water", "hoist"]:
		var _sets := t.check("each siding has bells on the stair and one in its yard", rows.filter(func(row: Dictionary) -> bool: return row.sets == id).size() == 3
			and all.slice(9).filter(func(row: Dictionary) -> bool: return row.sets == id).size() == 1, id)
	var _laid := t.check("a ball that is put down beside a bell does not ring it", _put_down(bells, ball) == 0)

	var stone := GreatStone.make()
	GreatStone.show(stone, 2, 0.0, 0.0)
	var held := GreatStone.BANDS.filter(func(id: String) -> bool: return (stone.get_node(id) as Node3D).visible)
	var _bands := t.check("the great ball shows as many bands as still hold it", held == ["Band1", "Band2"], str(held))
	stone.free()

	var path := GreatPath.new()
	path.setup([[0, 0, 0, 20], [200, 0, 0, 20], [200, 0, 200, 20], [0, 0, 200, 20], [0, 0, 0, 20]])
	var groove := GrooveView.new()
	root.add_child(groove)
	groove.lay(path, func(x: float, _z: float) -> float: return x * 0.1)
	var lies := true
	for piece: MeshInstance3D in groove.get_children():
		for point: Vector3 in piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			lies = lies and absf(point.y - point.x * 0.1 - GrooveView.OVER_M) < 0.01
	var _groove := t.check("the groove's bed lies on the ground all the way round", lies and groove.get_child_count() > 6)
	groove.free()
	bells.free()
	ball.free()
	quit(t.verdict())


func _put_down(bells: TrackBells, ball: Ball) -> int:
	var rang: Array[int] = []
	var note := func(which: int, _hard: float, _way: Vector3) -> void: rang.append(which)
	var _r := bells.rung.connect(note)
	ball.at = bells.bells[0].at + Vector3(0, 1.1, -8)
	bells.step(1.0)
	ball.at = bells.bells[0].at + Vector3(0, 1.1, 8)
	bells.step(step)
	bells.rung.disconnect(note)
	return rang.size()
