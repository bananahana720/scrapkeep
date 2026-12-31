extends SceneTree

# Rule: on a first start the covered park may be drawn only when no worker thread still compiles
# something that was asked for before the mark. A long pool task stands in for the driver here.

const T := preload("res://tests/support/t.gd")
const FirstDraws := preload("res://src/presentation/first_draws.gd")
const OwnJobs := preload("res://src/core/own_jobs.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const CodeMaterials := preload("res://tools/code_materials.gd")

var t := T.new("first_draws_test")


class Host extends Node3D:
	var first_draws
	var launch_take


class Warmer extends BakeWarm:
	func stand(holder: Node3D) -> void:
		add_child(holder)
		_show_holder(holder, true, 0)

	func pass_frame(frame: int) -> void:
		_advance_shown(true, frame)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _asks_for_the_first_meshes()
	await _waits_for_the_driver()
	await _leaves_a_pause_alone()
	await _parks_views_until_drawn()
	await _knows_a_busy_driver()
	_keeps_the_pilot_dark()
	quit(t.verdict())


# The yard is built while physics rests, and building looks for the ground with rays.
func _asks_for_the_first_meshes() -> void:
	var first: Resource = load(FirstDraws.MESHES_PATH)
	t.check("the file has a material for each mesh", first.surfaces.size() > 0 and first.surfaces.size() == first.materials.size())
	var kinds := {}
	for i in first.surfaces.size():
		kinds["%s %x" % [CodeMaterials.kind_of(first.materials[i]), first.surfaces[i].format]] = true
	t.check("no kind of mesh is in it twice", kinds.size() == first.surfaces.size())
	var stone := RigidBody3D.new()
	root.add_child(stone)
	var draws := FirstDraws.new()
	root.add_child(draws)
	draws.ask_meshes(first)
	t.check("physics rests from the first mesh asked for", not await _falls(stone))
	for i in 60:
		await process_frame
	t.check("every kind is asked for within a second", not draws.asking())
	t.check("physics still rests while the yard is built", not await _falls(stone))
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	ground.add_child(shape)
	ground.position = Vector3(50, 7, 0)
	root.add_child(ground)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(50, 20, 0), Vector3(50, 0, 0))
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	t.check("a ray finds ground that was just laid", not hit.is_empty() and is_equal_approx(hit.position.y, 7.5))
	ground.position.y = 3.0
	await physics_frame
	hit = root.world_3d.direct_space_state.intersect_ray(ray)
	t.check("and ground that was moved since", not hit.is_empty() and is_equal_approx(hit.position.y, 3.5))
	ground.free()
	draws.finish()
	for i in 200:
		await process_frame
		if not is_instance_valid(draws):
			break
	t.check("it leaves by itself after the meshes too", not is_instance_valid(draws) and await _falls(stone))
	stone.queue_free()


func _knows_a_busy_driver() -> void:
	var draws := FirstDraws.new()
	root.add_child(draws)
	var driver := Semaphore.new()
	var compiles: Array[int] = []
	for i in OS.get_processor_count():
		compiles.append(WorkerThreadPool.add_task(driver.wait, true))
	t.check("compiles that hold every worker are noticed", await _becomes(draws.holds_workers))
	for i in compiles.size():
		driver.post()
	for id in compiles:
		WorkerThreadPool.wait_for_task_completion(id)
	t.check("free workers too", await _becomes(func(): return not draws.holds_workers()))
	draws.free()


func _becomes(answer: Callable) -> bool:
	for i in 2000:
		if answer.call():
			return true
		await process_frame
	return false


func _waits_for_the_driver() -> void:
	var draws := FirstDraws.new()
	root.add_child(draws)
	var view := draws.get_child(0) as SubViewport
	t.check("nothing is asked for while the yard is still being built", view.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	var stone := RigidBody3D.new()
	root.add_child(stone)
	var driver := Semaphore.new()
	var compile := WorkerThreadPool.add_task(driver.wait, true)
	draws.mark()
	t.check("the mark asks for everything", view.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	t.check("nothing is settled before the marked frame is drawn", not draws.settled())
	RenderingServer.frame_post_draw.emit()
	t.check("the cover stays while one compile still runs", not await _settles(draws, 120))
	t.check("physics rests meanwhile", not await _falls(stone))
	driver.post()
	t.check("it lifts once that compile is done", await _settles(draws, 600))
	t.check("physics runs again then", await _falls(stone))
	draws.mark()
	RenderingServer.frame_post_draw.emit()
	for i in 200:
		await process_frame
	t.check("physics comes back even when nobody asks", await _falls(stone))
	WorkerThreadPool.wait_for_task_completion(compile)
	var bell := Semaphore.new()
	var music := WorkerThreadPool.add_task(OwnJobs.run.bind(bell.wait))
	while OwnJobs.threads().is_empty():
		await process_frame
	draws.mark()
	RenderingServer.frame_post_draw.emit()
	t.check("a long job of the game's own does not hold the cover", await _settles(draws, 600))
	compile = WorkerThreadPool.add_task(driver.wait, true)
	draws.mark()
	RenderingServer.frame_post_draw.emit()
	t.check("a compile beside it still does", not await _settles(draws, 120))
	driver.post()
	t.check("until it is done", await _settles(draws, 600))
	WorkerThreadPool.wait_for_task_completion(compile)
	bell.post()
	WorkerThreadPool.wait_for_task_completion(music)
	t.check("a job that is over is forgotten", OwnJobs.threads().is_empty())
	draws.mark()
	t.check("a new mark starts the wait again", not draws.settled())
	var room := view.find_children("*", "ReflectionProbe", false, false)[0] as ReflectionProbe
	t.check("no room is asked for where none stands", not room.visible)
	draws.mark(true)
	t.check("a room in the park is asked for", room.visible)
	t.check("its light draws nothing, so no picture waits for the queue", room.cull_mask == 0)
	RenderingServer.frame_post_draw.emit()
	RenderingServer.frame_post_draw.emit()
	t.check("its light is drawn a frame later, so the wait goes on", not _settles_undrawn(draws))
	RenderingServer.frame_post_draw.emit()
	t.check("and then it settles", _settles_undrawn(draws))
	draws.finish()
	for i in 200:
		await process_frame
		if not is_instance_valid(draws):
			break
	t.check("it leaves by itself", not is_instance_valid(draws))
	t.check("physics runs after a wait that was cut short", await _falls(stone))
	stone.queue_free()


# A card can hold the game while the park behind it is still being drawn for the first time.
func _leaves_a_pause_alone() -> void:
	var stone := RigidBody3D.new()
	root.add_child(stone)
	stone.linear_velocity = Vector3(11, 0, 0)
	var draws := FirstDraws.new()
	root.add_child(draws)
	paused = true
	draws.mark()
	RenderingServer.frame_post_draw.emit()
	t.check("a marked park settles under a card", await _settles(draws, 600))
	t.check("the card still holds the ball then", not await _falls(stone))
	draws.finish()
	t.check("and when the views leave", not await _falls(stone))
	for i in 200:
		await process_frame
		if not is_instance_valid(draws):
			break
	t.check("and when they are gone", not is_instance_valid(draws) and not await _falls(stone))
	t.check("it keeps its speed", is_equal_approx(stone.linear_velocity.x, 11.0))
	paused = false
	t.check("it falls once the card closes", await _falls(stone))
	t.check("with the speed it had", stone.linear_velocity.x > 10.5)
	draws = FirstDraws.new()
	root.add_child(draws)
	paused = true
	draws.mark()
	RenderingServer.frame_post_draw.emit()
	paused = false
	t.check("a card that closes before the park has settled lets it settle", await _settles(draws, 600))
	t.check("and the ball rolls", await _falls(stone))
	draws.mark()
	RenderingServer.frame_post_draw.emit()
	paused = true
	t.check("a card that opens after the mark lets it settle too", await _settles(draws, 600))
	t.check("and holds the ball", not await _falls(stone))
	draws.mark()
	RenderingServer.frame_post_draw.emit()
	draws.free()
	t.check("views freed under a card leave it held", not await _falls(stone))
	paused = false
	t.check("and it rolls after that card as well", await _falls(stone))
	stone.queue_free()


func _falls(stone: RigidBody3D) -> bool:
	var from := stone.global_position.y
	for i in 5:
		await physics_frame
	return stone.global_position.y < from


# Without a frame between, since each frame counts as drawn.
func _settles_undrawn(draws: FirstDraws) -> bool:
	for i in 1000:
		if draws.settled():
			return true
		WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(func(): pass))
	return false


func _settles(draws: FirstDraws, frames: int) -> bool:
	for i in frames:
		if draws.settled():
			return true
		await process_frame
	return false


class Driver extends Node:
	var title_open := false
	var marks := 0
	var done := false
	func mark() -> void:
		marks += 1
	func settled() -> bool:
		return done


# A drawn pilot waits for the driver, and the picture with it. Its card has a portrait to show meanwhile.
func _keeps_the_pilot_dark() -> void:
	var preview = load("res://src/ui/class_preview.gd").new(load("res://src/core/class_def.gd").all()[0], Vector2(300, 200), false, true)
	root.add_child(preview)
	var view: SubViewport = preview.get_child(0)
	var driver := Driver.new()
	for i in 60:
		preview.prepare_next(driver)
	t.check("the pilot stands but asks for nothing before the title opens", view.get_child_count() > 1 and driver.marks == 0)
	driver.title_open = true
	for i in 5:
		preview.prepare_next(driver)
	t.check("it is asked for once and stays dark", driver.marks == 1 and not preview.prepared() and view.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	driver.done = true
	preview.prepare_next(driver)
	t.check("it is drawn once the driver is done", preview.prepared() and view.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	driver.free()
	preview.free()


func _parks_views_until_drawn() -> void:
	var host := Host.new()
	root.add_child(host)
	host.first_draws = Node.new()
	var warmer := Warmer.new()
	warmer.ctx = preload("res://src/core/context.gd").new()
	warmer.ctx.root = host
	host.add_child(warmer)
	warmer.set_process(false)
	var covered := root.disable_3d
	root.disable_3d = true
	var view := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	body.mesh.material = StandardMaterial3D.new()
	var paint: WeakRef = weakref(body.mesh.material)
	view.add_child(body)
	body = null
	warmer.stand(view)
	warmer.pass_frame(1)
	t.check("a covered view is asked for after one frame and kept", warmer.is_asked()
		and not warmer.is_warmed()
		and not view.is_queued_for_deletion())
	host.first_draws.free()
	host.first_draws = null
	root.disable_3d = false
	warmer._process(0.0)
	t.check("the uncovered park owes it no draw", view.is_queued_for_deletion() and warmer.is_warmed())
	await process_frame
	t.check("its material outlives it, so the compiled pipelines do too", not is_instance_valid(view) and paint.get_ref() != null)
	root.disable_3d = covered
	host.queue_free()
	await process_frame
