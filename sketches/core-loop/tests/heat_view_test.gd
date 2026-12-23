extends SceneTree

# What the player sees follows what the heat works do (presentation/heat_view.gd): glass that let go is gone and comes
# back, a gate opens, a burst kiln leaves its stump, a fuse turns black, and a kiln that is fired lights up.

const T := preload("res://tests/support/t.gd")
const Works := preload("res://src/world/heat_works.gd")
const View := preload("res://src/presentation/heat_view.gd")


class Ball extends RefCounted:
	var at := Vector3(0, 1, -40)
	var state := {"velocity": Vector3.ZERO}
	var kit = null

	func ball_position() -> Vector3:
		return at

	func shown_position() -> Vector3:
		return at


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("heat_view_test")
	var strays := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var ball := Ball.new()
	var works := Works.new()
	root.add_child(works)
	works.setup(ball, [{"kind": "melt", "id": "pane", "at": [0, 1, 0], "size": [8, 1, 8], "back_s": 1, "form": "glass"},
		{"kind": "fuse", "id": "fuse", "points": [[0, 1, -40], [0, 1, -60], [0, 1, -80]], "opens": "gate"},
		{"kind": "gate", "id": "gate", "at": [50, 1, 0], "size": [4, 4, 1]},
		{"kind": "bottle", "id": "bottle", "at": [100, 13, 0], "size": [22, 26, 22], "shots": 1},
		{"kind": "firing", "id": "firing", "of": [["bottle"]], "every_s": [300, 301], "rise_s": 1, "for_s": 1},
		{"kind": "bubble", "id": "bubble", "at": [0, 1.5, 300], "size": [2, 3, 2], "back_s": 9},
		{"kind": "eye", "id": "eye", "at": [200, 0, 0], "size": [30, 1, 30]}])
	works.set_physics_process(false)
	var view := View.new()
	root.add_child(view)
	view.show_works(ball, works)
	var pictures := works.get_child(works.get_child_count() - 1).get_children()
	var go := func(seconds: float) -> void:
		for i in int(seconds * 60.0):
			works.step(1.0 / 60.0)
		view._process(1.0 / 60.0)
	go.call(0.1)
	t.check("cold, all of it stands", pictures[0].visible and pictures[2].visible and pictures[3].get_child(0).visible)
	t.check("and the fuse is wax", View.burnt_bits(works.rows[1]) == 0)
	t.check("everything made for the picture is in it", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == strays)
	var wall: MeshInstance3D = pictures[3].get_child(0)
	var brick := wall.material_override
	t.check("a kiln's belts bar no door", not wall.get_child(0).visible and wall.get_child(View.FIRST_BELT).visible)
	ball.at = Vector3(100, 1, 0)
	go.call(0.1)
	t.check("whoever is inside a kiln sees out", wall.material_override != brick and not wall.get_child(View.FIRST_BELT).visible)
	ball.at = Vector3(0, 1, -40)
	go.call(0.1)
	t.check("and from outside it stands again", wall.material_override == brick and wall.get_child(View.FIRST_BELT).visible and not wall.get_child(0).visible)
	works.glow.value = 1.0
	go.call(0.1)
	t.check("a lit fuse is black behind the spark", View.burnt_bits(works.rows[1]) == 1)
	ball.at = Vector3(0, 2, 0)
	go.call(0.1)
	t.check("a hot ball makes the glass go", not pictures[0].visible)
	ball.at = Vector3(0, 1, 200)
	go.call(2.0)
	t.check("then it is back, and the gate is open", pictures[0].visible and not pictures[2].visible)
	var belt: MeshInstance3D = pictures[3].get_child(0).get_child(3)
	var cold := belt.material_override
	works.rows[4].due = 0.0
	go.call(1.5)
	t.check("a fired kiln glows", belt.material_override != cold and belt.material_override.emission_enabled)
	var dark: float = pictures[5].material_override.emission_energy_multiplier
	works.beat_struck(2)
	view._process(1.0 / 60.0)
	t.check("a beat lights the eye", pictures[5].material_override.emission_energy_multiplier > dark * 5.0)
	ball.at = Vector3(0, 1, 300)
	go.call(0.1)
	t.check("a burst bubble is gone", not pictures[4].visible)
	ball.at = Vector3(0, 1, 200)
	works.rows[3].wait = 0.05
	go.call(0.2)
	t.check("a burst kiln leaves its stump", not pictures[3].get_child(0).visible and pictures[3].get_child(1).visible)
	works.reset()
	go.call(0.1)
	t.check("a retry finds everything whole", pictures[0].visible and pictures[2].visible and pictures[3].get_child(0).visible and View.burnt_bits(works.rows[1]) == 0)
	view.queue_free()
	works.queue_free()
	for i in 3:
		await process_frame
	quit(t.verdict())
