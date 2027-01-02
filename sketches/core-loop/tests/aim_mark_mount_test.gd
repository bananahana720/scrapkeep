extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Indicator := preload("res://src/movement/indicator.gd")

# In the air beside a steep face a kick is on offer, but the ball draws no arrow for it: fresh viewers read that arrow as
# "go this way". On a mount the slingshot's mark is the one aim mark. Each mark the ball
# draws is an aim mark that starts clear of the ball.

const FLAT_SHELF := Vector3(-45.0, 15.0, 6.0)
const WALL_X := -52.0

var _failures := 0
var _game
var _player
var _source := Intent.Scripted.new()
var _wall_body: StaticBody3D


func _check(label: String, ok: bool, detail: String) -> void:
	print("[%s] %s -> %s" % [label, detail, "ok" if ok else "FAIL"])
	if not ok:
		_failures += 1


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _wall() -> void:
	_wall_body = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 30.0, 80.0)
	shape.shape = box
	_wall_body.add_child(shape)
	_game.add_child(_wall_body)
	_wall_body.global_position = Vector3(WALL_X - 1.0, 15.0, FLAT_SHELF.z)


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _sim(0.6)
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var def: Resource = ClassDef.by_id("pylon_engineer")
	_game.run.class_def = def
	_player.fit_class(def)
	_player.abilities.refill()
	_wall()
	await _sim(0.3)
	await _marks()
	await _one_line()
	_wall_body.free()
	print("aim_mark_mount_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(1 if _failures > 0 else 0)


func _marks() -> void:
	var kit = _player.kit
	var shapes: Dictionary = _player.indicator.shapes
	# Dropped from well above the shelf, 1.8 m off the face: in the air for the next half second.
	_player.reset_to(_game.ctx.terrain.drop_point(WALL_X + 1.8, FLAT_SHELF.z, 8.0))
	await _sim(0.2)
	_check("in the air beside a face a kick is on offer and no arrow is drawn", not kit.vault_aim.is_empty() and not shapes.values().any(Indicator.is_aim) and not kit.mounted,
		"aim %s, drawn %s, mounted %s" % [not kit.vault_aim.is_empty(), shapes.keys(), kit.mounted])
	_source.press = {"mount_pressed": true}
	await _sim(0.1)
	_source.press = {}
	await _sim(0.3)
	_check("on a mount the kick is not on offer and only the slingshot may draw an arrow", kit.mounted and kit.vault_aim.is_empty() and shapes.keys().all(func(key: String) -> bool: return key == "slingshot" or not Indicator.is_aim(shapes[key])),
		"mounted %s, aim %s, drawn %s" % [kit.mounted, not kit.vault_aim.is_empty(), shapes.keys()])
	_source.press = {"jump_pressed": true}
	_source.hold = {"jump_held": true}
	await _sim(0.3)
	_source.press = {}
	var sling: Dictionary = shapes.get("slingshot", {})
	_check("the slingshot's mark is the one aim mark while it charges", kit.mounted and Indicator.is_aim(sling) and float(sling.get("clear", 0.0)) > 1.0 and shapes.values().filter(Indicator.is_aim).size() == 1,
		"mounted %s, slingshot %s, clear %.2f m, drawn %s" % [kit.mounted, not sling.is_empty(), float(sling.get("clear", 0.0)), shapes.keys()])
	_source.hold = {}
	await _sim(1.0)


# The mark itself: one unbroken line from its start to the tip, with a dark edge.
func _one_line() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.look_at_from_position(Vector3(5.0, 20.0, 0.0), Vector3(5.0, 0.0, 0.0), Vector3.FORWARD)
	camera.make_current()
	var mark := Indicator.new()
	root.add_child(mark)
	mark.set_shape("bank", {"kind": "cone", "aim": true, "apex": Vector3.ZERO, "dir": Vector3.RIGHT, "length": 9.0, "half_angle": 0.2, "clear": Indicator.TOOLS})
	await process_frame
	await process_frame
	var arrays: Array = (mark.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var spans: Array[Vector2] = []
	for i in range(0, points.size(), 3):
		var low := minf(points[i].x, minf(points[i + 1].x, points[i + 2].x))
		var high := maxf(points[i].x, maxf(points[i + 1].x, points[i + 2].x))
		spans.append(Vector2(low, high))
	spans.sort()
	var reach := Indicator.TOOLS
	for span in spans:
		if span.x <= reach + 0.01:
			reach = maxf(reach, span.y)
	_check("the aim mark's line has no gap up to the tip", reach >= 9.0, "unbroken to %.2f of 9.00 m" % reach)
	var tones := {}
	for tone: Color in arrays[Mesh.ARRAY_COLOR]:
		tones[tone.to_html(false)] = true
	_check("the aim mark has its colour and a dark edge", tones.size() == 2, "%d colours" % tones.size())
	# The ball between the lens and the head: an aim you hold stays, a push that only shows for a moment is left out.
	mark.ball_at = func() -> Vector3: return Vector3(9.0, 3.0, 0.0)
	for brief: bool in [false, true]:
		mark.set_shape("bank", {"kind": "cone", "aim": true, "brief": brief, "apex": Vector3.ZERO, "dir": Vector3.RIGHT, "length": 9.0, "half_angle": 0.2, "clear": Indicator.TOOLS})
		await process_frame
		await process_frame
		var surfaces := (mark.get_child(0) as MeshInstance3D).mesh.get_surface_count()
		_check("behind the ball %s" % ("a push is left out" if brief else "an aim you hold is still drawn"), (surfaces == 0) == brief, "%d surfaces" % surfaces)
	mark.free()
	camera.free()
