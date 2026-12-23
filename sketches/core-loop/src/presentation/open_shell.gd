extends Node
## A bend carries the lens out over a channel's wall while the ball is still inside, and the wall's outside then hides the
## ball. That outside opens up for as long as this lasts. Each channel has its own, and it opens only for the ball that
## rides in it: a ball beside, under or behind the channel always meets a whole wall.
## Only the paint changes: what is solid stays, and so does the camera.

const Iron := preload("res://src/presentation/riveted_iron.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")

const FADE_S := 0.08
## It opens while the lens still has this far to go to the wall's outer side, and closes once it is this far in again.
## The outside is out of sight at both, so neither is ever seen to happen.
const OPENS_M := 1.5
const CLOSES_M := 2.5
## A ball gets in within this height over the plate, and stays in up to the greater one: it may hop.
const ENTERS_M := 2.5
const LEAVES_M := 8.0
## How far past the edge and how far under the plate a ball that was in still counts.
const EDGE_M := 0.5
## A ball that has left by the end keeps the channel open until the lens behind it is through as well.
const BEHIND_M := 14.0

## Whether the ball rides in it, whether it is to be open, and how far it is.
var ridden := false
var opens := false
var open := 0.0
var _path: Array[PipeSweep.Frame]
var _box: AABB
var _works: Node3D
var _paint: ShaderMaterial


## Watches over `part`, which draws `row`, while `works` knows the ball.
func watch(works: Node3D, row: Dictionary, part: Node3D) -> void:
	_works = works
	_path = PipeSweep.frames(row)
	_box = AABB(_path[0].at, Vector3.ZERO)
	var wide := 0.0
	for f in _path:
		_box = _box.expand(f.at)
		wide = maxf(wide, f.half)
	_box = _box.grow(wide + BEHIND_M)
	_paint = Iron.steel().duplicate() as ShaderMaterial
	for view: GeometryInstance3D in part.find_children("*", "GeometryInstance3D", true, false):
		if view.material_override == Iron.steel():
			view.material_override = _paint
	# After the camera has moved.
	process_priority = 100


func _process(delta: float) -> void:
	var rider: Node3D = _works.rider()
	var camera := get_viewport().get_camera_3d()
	if camera == null or rider == null or not is_instance_valid(rider):
		return
	look(camera.global_position, rider.shown_position(), delta)


func look(lens: Vector3, ball: Vector3, delta: float) -> void:
	var under := _nearest(ball) if _box.has_point(ball) else -1
	ridden = under >= 0 and _holds(under, ball)
	opens = ridden and outside(lens, under) > (-CLOSES_M if opens else -OPENS_M)
	var goal := 1.0 if opens else 0.0
	if open == goal:
		return
	open = move_toward(open, goal, delta / FADE_S)
	_paint.set_shader_parameter("shell_open", open)


## How far the lens is past the outer side of the wall, or under the plate, anywhere between itself and the ball's place.
## Less than nothing inside.
func outside(lens: Vector3, ball_at: int) -> float:
	var lens_at := _nearest(lens)
	var most := -INF
	for i in range(mini(lens_at, ball_at), maxi(lens_at, ball_at) + 1):
		var f := _path[i]
		var rel := lens - f.at
		var up := rel.dot(f.up)
		most = maxf(most, -up)
		for side: float in [-1.0, 1.0]:
			var tall := 0.0 if f.one_sided and side < 0.0 else PipeSweep.depth(f)
			var past := rel.dot(f.right) * side - f.half
			most = maxf(most, past * sin(PipeSweep.BANK) - (up - tall) * cos(PipeSweep.BANK))
	return most


func _nearest(p: Vector3) -> int:
	var best := 0
	for i in _path.size():
		if _path[i].at.distance_squared_to(p) < _path[best].at.distance_squared_to(p):
			best = i
	return best


func _holds(i: int, ball: Vector3) -> bool:
	var f := _path[i]
	var rel := ball - f.at
	var across := rel.dot(f.right)
	var high := rel.dot(f.up) - PipeSweep.rise(f, across)
	var along := rel.dot(f.forward)
	if ridden:
		return absf(across) <= f.half + EDGE_M and high >= -EDGE_M and high <= LEAVES_M \
			and along >= -PipeSweep.STEP_M * 2.0 and along <= BEHIND_M
	return absf(across) <= f.half and high >= 0.0 and high <= ENTERS_M and absf(along) <= PipeSweep.STEP_M * 2.0
