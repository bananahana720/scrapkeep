extends Node

# Tells the things that change their look near the lens when it comes near and when it has gone, so that none of them has
# to look by itself in every picture. One node for all of them: a member is a line with a reach round it, and it hears
# `near_lens(near)`. A member that hides the ball too is near as long as it can lie between the lens and the ball.
# What a member puts on when it is near stands ready from the start (`ready_paint`), or the first change would wait for
# the renderer to compile it.

# It is far again only this much farther out, so that a trembling lens does not wake and rest it.
const SLACK_M := 1.0
# The lens gets its place only at the end of a picture (Presentation, 90). Until then the camera stands where its arm holds
# it, up to ten metres off beside a rise, and a hoop right before the lens would take itself for far away. So whoever thins
# before the lens looks from here on.
const AFTER_LENS := 100

static var _the_one: Node
static var _ball := Vector3.INF

var _rows: Array[Dictionary] = []
# How far the lens and the ball have gone since the last row came or went, and how far they must have gone before the
# first row can change: none changes before they have covered the way to its limit.
var _gone := 0.0
var _due := 0.0
var _eye := Vector3.INF
var _to_ball := 0.0
var _ready_paints := {}


static func reset_for_tests() -> void:
	if is_instance_valid(_the_one):
		_the_one.free()
	_the_one = null
	_ball = Vector3.INF


# INF where there is no ball.
static func set_ball(at: Vector3) -> void:
	_ball = at


# From `a` to `b` in the world, in the tree and standing still.
static func join(member: Node, a: Vector3, b: Vector3, reach_m: float, hides_ball: bool) -> void:
	var watch := _in(member)
	watch.set(&"_eye", Vector3.INF)
	watch._rows.append({"member": member, "a": a, "b": b, "reach": reach_m, "hides": hides_ball, "near": false})


static func leave(member: Node) -> void:
	if not is_instance_valid(_the_one):
		return
	for row: Dictionary in _the_one._rows:
		if row.member == member and row.near:
			member.near_lens(false)
	_the_one._rows = _the_one._rows.filter(func(row: Dictionary) -> bool: return row.member != member)


# This mesh will wear this paint, or have it over its own. It stands in the world undrawn, and that compiles it now.
# Once is enough for all paints of one `kind` on meshes that are built alike.
static func ready_paint(member: Node, mesh: Mesh, paint: Material, kind: Object, over := false) -> void:
	var watch := _in(member)
	var key := [kind, over]
	for i in mesh.get_surface_count():
		key.append((mesh as ArrayMesh).surface_get_format(i))
	if watch._ready_paints.has(key):
		return
	watch._ready_paints[key] = true
	var view := MeshInstance3D.new()
	view.mesh = mesh
	if over:
		view.material_overlay = paint
	else:
		view.material_override = paint
	view.visible = false
	watch.add_child(view)


# [how many are near, how many there are]
static func count() -> Vector2i:
	if not is_instance_valid(_the_one):
		return Vector2i.ZERO
	return Vector2i(_the_one._rows.filter(func(row: Dictionary) -> bool: return row.near).size(), _the_one._rows.size())


static func _in(member: Node) -> Node:
	if not is_instance_valid(_the_one):
		_the_one = new()
		_the_one.name = "LensWatch"
		# After the lens has got its place, and after what it wakes has had its turn: that looks at once when it is woken.
		_the_one.process_priority = AFTER_LENS + 1
		member.get_tree().root.add_child.call_deferred(_the_one)
	return _the_one


func _process(_delta: float) -> void:
	var lens := get_viewport().get_camera_3d()
	if lens == null:
		return
	var eye := lens.global_position
	var to_ball := eye.distance_to(_ball) if _ball.is_finite() else 0.0
	if _eye.is_finite():
		_gone += eye.distance_to(_eye) + absf(to_ball - _to_ball)
	else:
		_gone = 0.0
		_due = 0.0
	_eye = eye
	_to_ball = to_ball
	if _gone < _due:
		return
	_due = INF
	for row in _rows:
		var off := eye.distance_to(Geometry3D.get_closest_point_to_segment(eye, row.a, row.b))
		var reach: float = row.reach + (to_ball if row.hides else 0.0)
		var near: bool = off < reach + (SLACK_M if row.near else 0.0)
		if near != row.near:
			row.near = near
			row.member.near_lens(near)
		_due = minf(_due, _gone + absf(off - reach - (SLACK_M if near else 0.0)))
