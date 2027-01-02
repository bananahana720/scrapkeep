# smoke: timeout=300s (builds every park)
# guards: src/world/contraptions.gd _make_bite_body bite_points
extends SceneTree

# No body in any park carries a shape the physics engine has to refuse: too few corners for a hull, a corner that is no
# number, or a size of nothing. Such a body is there to the eye and the line flies through it.
# A Mac once built the grip at the start of a cable as a single point: its shape was read back from the graphics card.
# Evidence limit: without a card that reading never fails, so the grips are also checked not to be read back at all.

const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Terrain := preload("res://src/world/terrain.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("park_solid_shapes_test")


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	_plant()
	_grip()
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	var flow: Flow = game.flow
	var terrain: Terrain = game.ctx.terrain
	flow.press_start()
	flow.choose_class(0)
	var parks := 0
	for i: int in terrain.maps.size():
		if not "park" in terrain.maps[i]:
			continue
		flow.enter_stage(i + 1, Vector3.ZERO, false)
		for k in 3000:
			await physics_frame
			if game.run.stage == i + 1 and terrain.is_ready(i + 1):
				break
		for k in 60:
			await physics_frame
		parks += 1
		var seen := 0
		var broken: Array[String] = []
		for node: CollisionShape3D in root.find_children("*", "CollisionShape3D", true, false):
			seen += 1
			var why := fault(node.shape)
			if why != "":
				broken.append("%s: %s" % [node.get_parent().name, why])
		_check("stage %d: every shape can be built" % (i + 1), seen > 100 and broken.is_empty(), "%d shapes, broken: %s" % [seen, broken])
	_check("the parks were built", parks >= 5, "%d" % parks)
	quit(_t.verdict())


func _check(what: String, good: bool, note := "") -> void:
	var _passed := _t.check(what, good, note)


func _plant() -> void:
	var point := ConvexPolygonShape3D.new()
	point.points = PackedVector3Array([Vector3.ONE])
	var unknown := ConvexPolygonShape3D.new()
	unknown.points = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3(0.0, NAN, 1.0)])
	var flat := SphereShape3D.new()
	flat.radius = 0.0
	_check("planted: a hull of one point, one with a corner that is no number and a ball of no size are found",
		fault(point) != "" and fault(unknown) != "" and fault(flat) != "")


func _grip() -> void:
	var code := FileAccess.get_file_as_string("res://src/world/contraptions.gd")
	_check("no grip's shape is read back from the graphics card", not ".create_convex_shape(" in code)
	var points: PackedVector3Array = Contraptions.bite_points(2.2)
	var round_all := true
	for p in points:
		round_all = round_all and absf(p.length() - 2.2) < 0.001
	_check("a grip keeps its 26 corners, all at its radius", points.size() == 26 and round_all, "%d" % points.size())


static func fault(shape: Shape3D) -> String:
	if shape == null:
		return "no shape"
	if shape is ConvexPolygonShape3D:
		var points := (shape as ConvexPolygonShape3D).points
		if points.size() < 4:
			return "%d points" % points.size()
		for p in points:
			if not p.is_finite():
				return "a corner is no number"
		return ""
	var sizes := []
	if shape is BoxShape3D:
		var s := (shape as BoxShape3D).size
		sizes = [s.x, s.y, s.z]
	elif shape is SphereShape3D:
		sizes = [(shape as SphereShape3D).radius]
	elif shape is CylinderShape3D:
		sizes = [(shape as CylinderShape3D).radius, (shape as CylinderShape3D).height]
	elif shape is CapsuleShape3D:
		sizes = [(shape as CapsuleShape3D).radius, (shape as CapsuleShape3D).height]
	for size: float in sizes:
		if not is_finite(size) or size <= 0.0:
			return "a side of %s" % size
	return ""
