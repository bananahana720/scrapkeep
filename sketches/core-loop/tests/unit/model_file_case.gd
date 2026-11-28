extends RefCounted

const ModelFile := preload("res://src/core/model_file.gd")
const BODY := "res://assets/models/world_one/enemy_chaser.glb"
const ABSENT := "res://assets/models/no_such_model.glb"


func run(t) -> void:
	ModelFile.reset_for_tests()
	var packed := ModelFile.scene(BODY)
	t.check("scene reads a model file", packed != null)
	t.eq("scene of a missing file is null", ModelFile.scene(ABSENT), null)
	t.eq("scene of a missing file with a tag is null", ModelFile.scene(ABSENT, "model_file_case"), null)
	t.check("a missing file with a tag is warned once, by its path", ModelFile._warned.has(ABSENT))
	t.check("kept holds the scene it read", ModelFile.kept(BODY) == packed and ModelFile._held.has("#" + BODY))
	t.eq("kept of a missing file is null", ModelFile.kept(ABSENT), null)

	var builds := [0]
	var build := func(root: Node) -> Array:
		builds[0] += 1
		return root.find_children("*", "MeshInstance3D", true, false).map(func(n: Node) -> String: return String(n.name))
	var names: Array = ModelFile.held(BODY, "case", build, [])
	t.check("held builds from the model's scene", not names.is_empty(), str(names))
	t.eq("held returns what it built before, without building again", [ModelFile.held(BODY, "case", build, []), builds[0]], [names, 1])
	ModelFile.held(BODY, "other", build, [])
	t.eq("held keeps one entry for each tag and file", builds[0], 2)
	t.eq("held of a missing file returns the stand-in it was given and builds nothing", [ModelFile.held(ABSENT, "case", build, {"stand": true}), builds[0]], [{"stand": true}, 2])
	t.eq("held of a missing file with no stand-in returns null", ModelFile.held(ABSENT, "case", build), null)
	var empty_builds := [0]
	var nothing := func(_root: Node) -> Array:
		empty_builds[0] += 1
		return []
	ModelFile.held(BODY, "empty", nothing, [])
	ModelFile.held(BODY, "empty", nothing, [])
	t.eq("held does not keep an empty result, so it builds again", empty_builds[0], 2)

	t.eq("slot names a material by its resource name", ModelFile.slot(_named("fleet_paint"), "case"), "fleet_paint")
	t.eq("slot of a missing material is blank", ModelFile.slot(null, "case"), "")
	t.check("slot warns once for a tag whose surface has no material", ModelFile._warned.has("case"))

	var top := Node3D.new()
	var mid := Node3D.new()
	var leaf := Node3D.new()
	top.add_child(mid)
	mid.add_child(leaf)
	top.position = Vector3(100, 0, 0)
	mid.position = Vector3(1, 2, 3)
	mid.rotation = Vector3(0, PI / 2.0, 0)
	leaf.position = Vector3(0, 0, 1)
	t.check("relative is the node's place in the top node, without the top's own transform",
		ModelFile.relative(leaf, top).is_equal_approx(mid.transform * leaf.transform), str(ModelFile.relative(leaf, top)))
	t.eq("relative of the top node is the identity", ModelFile.relative(top, top), Transform3D.IDENTITY)
	top.free()

	var lock := ModelFile._lock
	ModelFile.reset_for_tests()
	t.check("reset_for_tests clears every held entry and every warning", ModelFile._held.is_empty() and ModelFile._warned.is_empty())
	t.check("reset_for_tests keeps the one lock", ModelFile._lock == lock)

	var held := Semaphore.new()
	var release := Semaphore.new()
	var holder := Thread.new()
	holder.start(func() -> void:
		ModelFile._lock.lock()
		held.post()
		release.wait()
		ModelFile._held["#late"] = true
		ModelFile._lock.unlock())
	held.wait()
	var resetter := Thread.new()
	resetter.start(ModelFile.reset_for_tests)
	var spins := 0
	while resetter.is_alive() and spins < 200000:
		spins += 1
	var waited := resetter.is_alive()
	release.post()
	holder.wait_to_finish()
	resetter.wait_to_finish()
	t.check("reset_for_tests waits while another thread holds the lock", waited, "%d spins" % spins)
	t.check("reset_for_tests clears what that thread wrote once it lets go", ModelFile._held.is_empty(), str(ModelFile._held.keys()))


static func _named(name: String) -> Material:
	var material := StandardMaterial3D.new()
	material.resource_name = name
	return material
