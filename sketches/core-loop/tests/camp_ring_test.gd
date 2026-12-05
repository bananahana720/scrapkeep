extends SceneTree

const Game := preload("res://src/game.gd")
const Profile := preload("res://src/core/profile.gd")
const Records := preload("res://src/core/camp_records.gd")
const SurvivalCount := preload("res://src/world/survival_count.gd")
const CampRing := preload("res://src/world/camp_ring.gd")
const Sandbox := preload("res://src/world/camp_sandbox.gd")
const MetRecord := preload("res://src/core/met_record.gd")
const T := preload("res://tests/support/t.gd")
const Frames := preload("res://tests/support/frames.gd")

var _t := T.new("camp_ring_test")
var _kills := 0
var _deaths := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_records()
	await _ring()
	quit(_t.verdict())


func _records() -> void:
	var records := Records.new(null)
	_t.eq("no best before a count is cleared", records.ring_best("pylon_engineer"), 0)
	_t.check("a first count is a best", records.submit_ring("pylon_engineer", 3), "3")
	_t.check("a lower or equal count is not", not records.submit_ring("pylon_engineer", 3) and not records.submit_ring("pylon_engineer", 2), "3 again, 2")
	_t.check("each pilot keeps their own best", records.ring_best("pylon_engineer") == 3 and records.ring_best("someone_else") == 0, "per pilot")
	_t.check("a count of 0 is never a best", not records.submit_ring("someone_else", 0), "0")
	var merged: Dictionary = Profile._merge_camp({"ring": {"a": 4, "b": 2}, "skee_best": 90}, {"ring": {"a": 3, "b": 6, "c": 1}})
	_t.eq("two saves merge to the higher count per pilot", merged.get("ring"), {"a": 4, "b": 6, "c": 1})
	_t.eq("a merge keeps the other records", merged.get("skee_best"), 90)
	var doc := {"camp": {"ring": {"a": "many"}, "skee_best": 90}}
	Profile._sanitize_records(doc)
	_t.check("a malformed ring record is dropped, the rest kept", not doc["camp"].has("ring") and doc["camp"].get("skee_best") == 90, str(doc))


func _ring() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	await process_frame
	await physics_frame
	var hub = game.camp_hub
	hub.ensure_built()
	var sandbox: Node = hub.root.get_node("CampSandbox")
	var ring: Node = hub.root.get_node_or_null("CampRing")
	_t.check("the ring is a feature of the camp", ring != null, "CampRing")
	if ring == null:
		return
	ring.records = Records.new(null)
	var yard: Vector3 = hub.piece("camp_sandbox_yard").global_position
	var box: Vector3 = hub.socket("camp_call_box", "interact").origin
	var post: Vector3 = ring.board.global_position
	_t.check("the post stands inside the fence, away from the call box", Vector2(post.x - yard.x, post.z - yard.z).length() < 21.0 and Vector2(post.x - box.x, post.z - box.z).length() > 8.0, str(post))
	var foot: Node3D = hub.root.get_node("RingPost")
	var model: Array = foot.find_children("*", "MeshInstance3D", true, false).filter(func(view): return view.mesh is ArrayMesh)
	_t.check("the post wears the camp tally post's model, facing the yard's centre", not model.is_empty() and model[0].material_override.vertex_color_use_as_albedo
		and Vector2(foot.global_transform.basis.x.x, foot.global_transform.basis.x.z).dot(Vector2(yard.x - post.x, yard.z - post.z).normalized()) > 0.99, "%d views" % model.size())
	var tall: float = (foot.global_transform * model[0].get_aabb()).size.y if not model.is_empty() else 0.0
	_t.check("the post stands about 4 m tall with its lamp on top", absf(tall - CampRing.POST_MODEL_HEIGHT * CampRing.POST_MODEL_SCALE) < 0.4
		and absf(ring._lamp.global_position.y - foot.global_position.y - tall) < 0.6
		and ring.board.global_position.y - foot.global_position.y > tall + 0.5, "%.1f m, lamp at %.1f m, board at %.1f m" % [tall, ring._lamp.global_position.y - foot.global_position.y, ring.board.global_position.y - foot.global_position.y])
	_t.eq("a quiet board with no best shows nothing", ring.board.text, "")
	game.events.enemy_killed.connect(func(_k, _a, _s): _kills += 1)
	game.events.player_died.connect(func(): _deaths += 1)

	ring.begin()
	_t.check("nothing starts off the walk", not ring.running(), "title")
	game.screens.toggle_camp()
	await physics_frame
	ring.begin()
	_t.check("nothing starts outside the yard", not ring.running(), "plaza")
	await _put(game, yard + Vector3.UP * 1.5)
	sandbox.met_override = []
	var met_before: Array = MetRecord.met_kinds(game.ctx.profile, Sandbox.kinds())
	ring.begin()
	var short: Dictionary = SurvivalCount.RULE.duplicate(true)
	short["gate_s"] = 0.05
	ring.count.rule = short
	_t.check("the post starts count 1", ring.running() and ring.count.count == 1 and ring.board.text == "1", ring.board.text)
	var first: Array = SurvivalCount.new(1, "ring").pack(1)
	await Frames.wait(physics_frame, int(ceil(first.size() * 0.4 * 60.0)) + 20)
	_t.eq("count 1's machines climb in, met or not", sandbox.live_count(), first.size())
	_t.eq("standing a machine in the ring is not meeting it", MetRecord.met_kinds(game.ctx.profile, Sandbox.kinds()), met_before)
	var fenced := true
	for enemy in sandbox.live:
		fenced = fenced and Vector2(enemy.global_position.x - yard.x, enemy.global_position.z - yard.z).length() < 21.5
	_t.check("each climbed in inside the fence", fenced, "20 m")
	ring.begin()
	_t.eq("the post does nothing mid-count", ring.count.count, 1)

	for enemy in sandbox.live.duplicate():
		enemy.queue_free()
	await Frames.wait(physics_frame, 4)
	_t.check("an empty floor clears the count", ring.count.cleared == 1 and ring.count.gate_open, "cleared %d" % ring.count.cleared)
	await Frames.wait(physics_frame, 8)
	_t.check("the lamp on the post is lit", ring.get("_lamp") != null and ring._lamp.is_visible_in_tree(), "lamp")
	_t.check("the next count climbs in on its own", ring.count.count == 2 and ring.board.text == "2" and (sandbox.live_count() > 0 or not ring._owed.is_empty()), ring.board.text)

	sandbox.hurt(1000.0)
	await Frames.wait(physics_frame, 3)
	_t.check("a wreck ends the ring", not ring.running(), "wreck")
	_t.eq("the last count cleared is the pilot's best", ring.best(), 1)
	_t.eq("the quiet board shows it", ring.board.text, "BEST 1")
	_t.check("the yard is empty and the hull whole", sandbox.live_count() == 0 and sandbox.hull == sandbox.HULL, "%d up" % sandbox.live_count())

	await _put(game, yard + Vector3.UP * 1.5)
	ring.begin()
	sandbox.open_picker()
	await Frames.wait(physics_frame, 3)
	_t.check("opening the call box ends the ring", sandbox.page_open and not ring.running(), "page")
	sandbox._close_page()
	await Frames.wait(physics_frame, 2)
	_t.eq("and no count is cleared by it", ring.best(), 1)

	ring.begin()
	await Frames.wait(physics_frame, 40)
	sandbox.clear()
	await Frames.wait(physics_frame, 3)
	_t.check("a yard emptied without kills ends the ring", not ring.running(), "clear()")
	_t.eq("and that clears no count either", ring.best(), 1)

	var plain: Node3D = sandbox.stand("mag_trapper", yard + Vector3(6.0, 0.0, 0.0))
	var strong: Node3D = sandbox.stand("mag_trapper", yard + Vector3(-6.0, 0.0, 0.0), 2.0)
	_t.check("a stronger machine has more health", strong.max_hp > plain.max_hp * 1.9, "%.0f against %.0f" % [strong.max_hp, plain.max_hp])
	sandbox.clear()
	await Frames.wait(physics_frame, 2)

	await _put(game, yard + Vector3.UP * 1.5)
	ring.begin()
	_t.check("the post starts it again", ring.running(), "again")
	await _put(game, yard + Vector3(60.0, 1.5, 0.0))
	await Frames.wait(physics_frame, 3)
	_t.check("leaving the yard ends the ring", not ring.running() and sandbox.live_count() == 0, "left")
	_t.eq("no count cleared leaves the best alone", ring.best(), 1)
	_t.check("the ring is no run: no kill, no death", _kills == 0 and _deaths == 0, "%d kills %d deaths" % [_kills, _deaths])
	game.screens.toggle_camp()
	await physics_frame
	game.queue_free()
	await process_frame


func _put(game, at: Vector3) -> void:
	game.player.reset_to(at)
	game.player.body().global_position = at
	await physics_frame
	await physics_frame
