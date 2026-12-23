extends SceneTree

# Rule: on a first start the covered park may be drawn only when no worker thread still compiles
# something that was asked for before the mark. A long pool task stands in for the driver here.

const T := preload("res://tests/support/t.gd")
const FirstDraws := preload("res://src/presentation/first_draws.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")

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
	await _waits_for_the_driver()
	await _parks_views_until_drawn()
	_keeps_the_pilot_dark()
	quit(t.verdict())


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
	draws.mark()
	t.check("a new mark starts the wait again", not draws.settled())
	draws.finish()
	for i in 200:
		await process_frame
		if not is_instance_valid(draws):
			break
	t.check("it leaves by itself", not is_instance_valid(draws))
	t.check("physics runs after a wait that was cut short", await _falls(stone))
	stone.queue_free()


func _falls(stone: RigidBody3D) -> bool:
	var from := stone.global_position.y
	for i in 5:
		await physics_frame
	return stone.global_position.y < from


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
