extends "res://tools/capture_rig.gd"

const Threat := preload("res://src/combat/threat_grammar.gd")

const WARN := 1.0
const AFTER := [0.0, 0.15, 0.35]
const RING_AT := 9.0
const RING_RADIUS := 5.0

var records := []


func _tool_tag() -> String:
	return "landing_capture"


func _initialize() -> void:
	_parse_out_arg()
	if not _require_out_dir():
		return
	_run.call_deferred()


func _run() -> void:
	if not await _boot_park():
		return
	var ground = game.ctx.spawner.ground
	var spot: Vector3 = game.player.ball_position()
	var ahead := _flat(game.flow.beacon.global_position - spot) if is_instance_valid(game.flow.beacon) else Vector3.BACK
	await _place(spot, ahead)
	await _ticks(600)

	var mid := _on(ground, spot + ahead * RING_AT)
	var ring: Node3D = Telegraph.ring(game.ctx.root, ground, Threat.Type.INSTANT, mid, RING_RADIUS)
	await _staged("ring", ring, true)
	var side := Vector3.UP.cross(ahead).normalized()
	var from := _on(ground, spot + ahead * 4.0 + side * 6.0)
	var lane: Node3D = Telegraph.lane(game.ctx.root, ground, Threat.Type.LANE, from, ahead, 14.0, 3.0)
	await _staged("lane", lane, false)
	if failed == "":
		await _crew(ground, spot, ahead)
	if failed != "":
		return
	var size := root.get_visible_rect().size
	if not _write_json(out.path_join("frames.json"), {"tool": "landing_capture.gd", "size": [size.x, size.y], "table": game.table,
		"adapter": RenderingServer.get_video_adapter_name(), "frames": records,
		"limits": "The ring and lane are staged through the game's builders on their own clock with no fight running; the crew scene is a real chaser's lunge. Size, place and read only on a software renderer."}):
		return
	quit(0)


func _staged(id: String, mark: Node3D, free_on_land: bool) -> void:
	var ticks := roundi(WARN * Engine.physics_ticks_per_second)
	for i in ticks:
		mark.set_progress(float(i) / ticks)
		if i == roundi(ticks * 0.9):
			await _shot(id, "before", {"progress": mark.progress})
		await physics_frame
	var before: int = game.ctx.root.get_child_count()
	mark.set_progress(1.0)
	var flash: Node = game.ctx.root.get_child(game.ctx.root.get_child_count() - 1) if game.ctx.root.get_child_count() > before else null
	if flash == null:
		return _fail("%s left no landing" % id)
	if free_on_land:
		mark.free()
	await _after(id, flash, null)
	if is_instance_valid(mark):
		mark.free()
	await _ticks(30)


func _crew(ground, spot: Vector3, ahead: Vector3) -> void:
	var side := Vector3.UP.cross(ahead).normalized()
	var crew: Node3D = game.ctx.spawner.spawn_enemy("chaser", _on(ground, spot + ahead * 7.0 + side * 2.0) + Vector3.UP)
	var struck := [false]
	crew.attack_phase.connect(func(facts: Dictionary) -> void:
		if String(facts.get("phase", "")) == "strike":
			struck[0] = true)
	for i in WAIT_TICKS:
		if struck[0]:
			break
		var tele = crew.telegraph() if is_instance_valid(crew) else null
		if tele != null and tele.progress >= 0.9 and not records.any(func(r): return r["id"] == "crew" and r["at"] == "before"):
			await _shot("crew", "before", {"progress": tele.progress})
		await physics_frame
	if not struck[0]:
		return _fail("the chaser never struck")
	await _after("crew", null, crew)
	if is_instance_valid(crew):
		crew.queue_free()


func _after(id: String, flash, crew) -> void:
	var elapsed := 0.0
	for k in AFTER.size():
		var target: float = AFTER[k]
		while elapsed < target:
			await physics_frame
			elapsed += 1.0 / Engine.physics_ticks_per_second
		if k == 0:
			await _ticks(1)
			elapsed += 1.0 / Engine.physics_ticks_per_second
		var note := {"seconds": snappedf(elapsed, 0.01)}
		if flash != null:
			note["landing_alive"] = is_instance_valid(flash)
		if crew != null and is_instance_valid(crew):
			note["body_strike_flash"] = crew.strike_flashing()
		await _shot(id, str(k), note)


func _shot(id: String, at: String, note: Dictionary) -> void:
	if failed != "":
		return
	paused = true
	await _frames(3)
	await RenderingServer.frame_post_draw
	var path := out.path_join("%s-%s.png" % [id, at])
	if root.get_texture().get_image().save_png(path) != OK:
		paused = false
		return _fail("could not save %s" % path)
	var row := {"id": id, "at": at, "sha256": FileAccess.get_sha256(path)}
	row.merge(note)
	records.append(row)
	paused = false
