extends SceneTree

# Is everything that was sent to the graphics card there, when the card is late? Each round gives the card work for
# `LATE_S`, and sends meshes in the same picture: new ones from loader threads, and new points for old ones from the main
# thread. When the card is at rest again, every point is read back and compared.
const LATE_S := 1.6
const ROUNDS := 6
const MESHES := 120
const POINTS := 8000
const LateCard := preload("res://late_card.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var late := LATE_S
	# --spoil changes one mesh at the end, to see that the comparison finds it.
	var spoil := "--spoil" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--late="):
			late = arg.trim_prefix("--late=").to_float()
	var card := LateCard.new()
	card.setup(late)
	var old: Array[ArrayMesh] = []
	for i in MESHES:
		old.append(_mesh(0, i))
	for i in 10:
		await process_frame
	var fresh: Array[ArrayMesh] = []
	var began := Time.get_ticks_msec()
	for turn in range(1, ROUNDS + 1):
		card.keep_busy()
		var made: Array[ArrayMesh] = []
		made.resize(MESHES)
		var group := WorkerThreadPool.add_group_task(func(i: int) -> void: made[i] = _mesh(turn, i), MESHES)
		for i in MESHES:
			RenderingServer.mesh_surface_update_vertex_region(old[i].get_rid(), 0, 0, _points(turn + 100, i).to_byte_array())
		WorkerThreadPool.wait_for_group_task_completion(group)
		fresh.append_array(made)
		await process_frame
	var took := Time.get_ticks_msec() - began
	if spoil:
		RenderingServer.mesh_surface_update_vertex_region(old[7].get_rid(), 0, 12, PackedByteArray([1, 2, 3, 4]))
	# A stock engine gives up on a late card here too, so the card gets time to finish before it is asked.
	OS.delay_msec(int(late * ROUNDS * 1000.0) + 2000)
	for i in 10:
		await process_frame
	var lost_old := 0
	for i in MESHES:
		lost_old += int(_sent(old[i]) != _points(ROUNDS + 100, i).to_byte_array())
	var lost_fresh := 0
	for i in fresh.size():
		lost_fresh += int(_sent(fresh[i]) != _points(1 + i / MESHES, i % MESHES).to_byte_array())
	print("PROOF lost: %d of %d meshes from loader threads, %d of %d from the main thread. late=%.1f rounds_ms=%d driver=%s" % [
		lost_fresh, fresh.size(), lost_old, MESHES, late, took, RenderingServer.get_current_rendering_driver_name()])
	card.free_all()
	quit(1 if lost_old + lost_fresh > 0 else 0)


func _points(turn: int, at: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var _sized := out.resize(POINTS + POINTS % 3)
	out.fill(Vector3(turn, at, turn * 1000 + at))
	return out


func _mesh(turn: int, at: int) -> ArrayMesh:
	var arrays: Array = []
	var _sized := arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points(turn, at)
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	return out


func _sent(mesh: ArrayMesh) -> PackedByteArray:
	return RenderingServer.mesh_get_surface(mesh.get_rid(), 0)["vertex_data"]
