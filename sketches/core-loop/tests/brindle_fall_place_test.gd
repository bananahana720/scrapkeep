extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Fall := preload("res://src/presentation/brindle_fall.gd")
const Ceremony := preload("res://src/presentation/reward_ceremony.gd")
const Shower := preload("res://src/presentation/brindle_shower.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Rows := preload("res://src/presentation/flourish_rows.gd")
const Cues := preload("res://src/presentation/flourish_cues.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")

# FX-04: Brindle's fall plays where the scooter was caught, not at the empty ship. boss.gd
# _defeat keeps the scooter in sight through boss_defeated, so machine_fx's fall (its
# _brindle_at reads a visible scooter before the ship) is placed at the catch; the scooter
# is hidden once the event is out.

class CrashAudio:
	var hits: Array[Vector3] = []

	func play_at(_kind: String, at: Vector3, _db: float, _pitch: float, _bus: String, _sound: String) -> void:
		hits.append(at)

var _game
var _failures := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _check_fall(boss, hz: int, short: bool) -> void:
	var fall := Fall.new()
	var audio := CrashAudio.new()
	var strikes: Array[Vector3] = []
	fall.landed.connect(func(at: Vector3, _direction: Vector3): strikes.append(at))
	boss.arena.add_child(fall)
	var flight: float = Cues.world_beats("brindle_rout", short)[0].seconds
	var start: Vector3 = boss.scooter.global_position
	var gate := {"held": false}
	var wreck := fall.stage(null, start, flight, audio, func() -> bool: return gate.held)
	var camera := Camera3D.new()
	boss.arena.add_child(camera)
	camera.rotation.y = PI - boss.arena.angle_of(start)
	camera.global_position = start + camera.global_basis.z * 18.0
	camera.h_offset = 0.32
	camera.v_offset = -0.14
	camera.make_current()
	var aim := camera.global_transform
	var mark := fall.frame_rout(func() -> Vector3: return start)
	var cap: Node3D = fall.get_node("Admiral/Head")
	var arm: Node3D = fall.get_node("Admiral/Port")
	var lids: Node3D = cap.get_node("Lids")
	var jaw: Node3D = cap.get_node("Jaw")
	var tag := "%d Hz %s" % [hz, "short" if short else "full"]
	var dressed := true
	for mesh in fall.get_node("Admiral").find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			dressed = dressed and mesh.get_active_material(surface).vertex_color_use_as_albedo
	_report(tag + " the Admiral and trim keep their vertex colours", dressed, "all surfaces")
	var scrap: MultiMeshInstance3D = fall.get_node("ThrownPlating")
	var wheel: MeshInstance3D = fall.get_node("FrontWheel")
	var intact := true
	var airborne := false
	var turning := false
	var previous := Basis.IDENTITY
	var flinched := false
	var shared_frame := false
	var spreading := false
	var shower := fall.get_node("BrindleShower") as Shower
	var lights: MultiMesh = fall.get_node("VictoryLights").multimesh
	var floods: MultiMeshInstance3D = fall.get_node("VictoryLights/Floodlights")
	var warm := Fall.bank_lights(0.0)
	var warm_floods: MultiMeshInstance3D = warm.get_node("Floodlights")
	warm_floods.set_instance_shader_parameter("wave", 0.25)
	var waking := false
	var wave := 0.0
	var ordered := true
	var peak := start.y
	var moved := -1.0
	var landed := -1.0
	var dry := true
	var tick := 1.0 / hz
	for frame in 2 * hz:
		fall.advance(tick)
		var elapsed := (frame + 1) * tick
		if elapsed < flight * 0.5:
			intact = intact and not wheel.visible and wreck.get_child(0).visible
		elif elapsed < flight and wheel.visible and not wreck.get_child(0).visible:
			airborne = true
		if elapsed > flight + 0.24 and elapsed < flight + 0.4:
			turning = turning or (floods.visible and wheel.global_position.y > boss.arena.ground(wheel.global_position) + 1.0
				and not wheel.global_basis.is_equal_approx(previous))
		previous = wheel.global_basis
		if elapsed < flight:
			flinched = flinched or (arm.basis.y.y < -0.4 and jaw.rotation.x < -0.23 and cap.global_position.y > start.y + 2.0)
		if elapsed > flight and elapsed < flight + 0.2:
			shared_frame = shared_frame or (camera.h_offset > 2.0 and camera.global_transform == aim and mark.global_position.y > cap.global_position.y + 0.5)
			spreading = spreading or (scrap.visible and scrap.multimesh.visible_instance_count > 0 and scrap.multimesh.visible_instance_count < scrap.multimesh.instance_count)
		if moved < 0.0 and not wreck.global_position.is_equal_approx(start):
			moved = (frame + 1) * tick
		peak = maxf(peak, wreck.global_position.y)
		if audio.hits.is_empty():
			dry = dry and lights.visible_instance_count == 0 and not floods.visible and not scrap.visible
		elif landed < 0.0:
			landed = (frame + 1) * tick
		if floods.visible:
			var phase: float = floods.get_instance_shader_parameter("wave")
			ordered = ordered and phase >= wave
			wave = phase
			waking = waking or (lights.visible_instance_count == 0 and wave > 0.0)
	var end := wreck.global_position
	var stamp: Dictionary = Rows.pieces("brindle_rout", short)[0]
	_report(tag + " wheels separate in flight and spin through the wave", intact and airborne and turning, str(wheel.global_position))
	var scattered := true
	var parked: Array[Vector3] = []
	for label in ["FrontWheel", "RearWheel", "MotorHousing", "Deck", "Handlebars"]:
		var part: MeshInstance3D = fall.get_node(label)
		var point := part.global_position
		var bottom := point.y + part.get_aabb().position.y
		scattered = scattered and part.is_visible_in_tree() and absf(bottom - boss.arena.ground(point)) < 0.02
		for other in parked:
			scattered = scattered and point.distance_to(other) > 1.4
		parked.append(point)
	_report(tag + " five distinct scooter parts rest on the floor", scattered, str(parked))
	var badge: Marker3D = cap.get_node("AnchorBadge")
	var origin := camera.unproject_position(badge.global_position)
	var screen := Vector2(1280, 720)
	var linked := badge.is_in_group("brindle_anchor_badge")
	for strand in 3:
		linked = linked and Ceremony.ember_at(origin, screen, 0.0, strand).is_equal_approx(origin) and Ceremony.ember_at(origin, screen, 1.0, strand).is_equal_approx(screen * 0.5)
		linked = linked and Ceremony.ember_at(origin, screen, 0.5, strand).y < origin.lerp(screen * 0.5, 0.5).y - 50.0
	_report(tag + " sparks lift from the badge and meet at the crest", linked, str(origin))
	_report(tag + " Brindle throws up his paws then goes limp", flinched and lids.rotation.x < -0.55 and absf(cap.global_basis.y.y) < 0.2, str(cap.global_basis.y))
	_report(tag + " the pair share the shot without changing aim and the lens releases", shared_frame and is_equal_approx(camera.h_offset, 0.32)
		and is_equal_approx(camera.v_offset, -0.14) and camera.global_transform == aim, str(camera.h_offset))
	_report(tag + " the landing kicks up plating from near to far", spreading and scrap.multimesh.visible_instance_count == scrap.multimesh.instance_count, str(scrap.multimesh.visible_instance_count))
	_report(tag + " the banks reuse the warmed material with their own ignition", floods.material_override == warm_floods.material_override
		and warm_floods.get_instance_shader_parameter("wave") == 0.25, "independent waves")
	warm.free()
	_report(tag + " the floodlights lead the wings and stay lit", ordered and waking and wave == 1.0
		and floods.multimesh.instance_count == lights.instance_count, "wave %.2f" % wave)
	_report(tag + " the wreck holds at contact for 80 ms", moved >= 0.08 and moved <= 0.08 + tick + 0.0001, "moved %.3f" % moved)
	_report(tag + " the recoil is low and the stamp waits through the skid", dry and peak - start.y > 0.5 and peak - start.y < 2.5
		and absf(landed + Fall.SKID_TIME - stamp.at) <= tick + 0.0001 and audio.hits.size() == 2 and strikes == [audio.hits[0]], "rise %.2f, hit %.3f" % [peak - start.y, landed])
	_report(tag + " the wreck skids downhill onto its side and the lights stay on", wreck.is_visible_in_tree() and not fall.is_processing()
		and absf(wreck.global_basis.y.y) < 0.01 and absf(end.y - boss.arena.ground(end) - 0.98) < 0.01
		and boss.arena.radius_of(start) - boss.arena.radius_of(end) > 14.0 and lights.visible_instance_count == lights.instance_count
		and lights.instance_count > 0, str(end))
	var last: Dictionary = Rows.pieces("brindle_rout", short)[-1]
	var book: Node3D = fall.get_node("Ledger")
	var page := book.global_basis.y.normalized()
	var toward := (camera.global_position - book.global_position).normalized()
	var apart := INF
	for point in parked + [fall.get_node("Admiral").global_position]:
		apart = minf(apart, (point - book.global_position).slide(Vector3.UP).length())
	var near := page.dot(toward)
	var lies: bool = camera.is_position_in_frustum(book.global_position) and book.global_position.y - boss.arena.ground(book.global_position) < 1.0
	_report(tag + " the ledger lies open in the shot and faces the winner", book.visible and lies and near > 0.45 and apart > 1.5,
		"facing %.2f, nearest thing %.1f m, in the shot and down %s" % [near, apart, lies])
	if not short:
		_report(tag + " its line waits for the stamp and the book lies still by then", last.kind == "caption" and last.at >= stamp.at + stamp["for"]
			and last.at >= flight + Fall.LEDGER_FLIGHT and last["for"] >= 2.0, "%.2f to %.2f s" % [last.at, last.at + last["for"]])
	# The full form rests on the open book, so the last sparks go out under its line.
	var open_at: float = minf(last.at + last["for"] + 0.48, flight + Shower.COOL_TIME - 0.5)
	for frame in ceili(open_at * hz):
		shower.advance(tick)
	var was_paused := paused
	paused = true
	shower.advance(4.0)
	gate.held = true
	shower.advance(0.2)
	var rains_into_crest := not shower.is_queued_for_deletion()
	shower.advance(1.0)
	paused = was_paused
	_report(tag + " rain pauses with play but burns out during the crest", rains_into_crest and shower.is_queued_for_deletion(), "opens %.3f" % open_at)
	fall.free()
	camera.free()


# With reduced motion nobody falls, but what lies there afterwards is the same.
func _check_still(boss) -> void:
	var fall := Fall.new()
	boss.arena.add_child(fall)
	var wreck := fall.stage(null, boss.scooter.global_position, Rows.LAND, null)
	fall.settle()
	var book: Node3D = fall.get_node("Ledger")
	var at := wreck.global_position
	var page := book.global_position
	fall.advance(0.5)
	_report("without the fall the wreck and the open ledger lie at rest", book.visible and not fall.falling()
		and at.is_equal_approx(wreck.global_position) and page.is_equal_approx(book.global_position)
		and page.y - boss.arena.ground(page) < 1.0, str(page))
	fall.free()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	var boss = _game.boss
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	boss.jump_to_phase(4)
	for _i in 400:
		boss.advance(1.0 / 90.0)
		if boss.scooter_landed():
			break
	var caught_at: Vector3 = boss.scooter.global_position
	var ship_at: Vector3 = boss.ship.global_position
	var guarded := FlashGuard.on
	FlashGuard.on = false
	var peak := Shower.flash_strength(0.0)
	var after := Shower.flash_strength(0.17)
	FlashGuard.on = true
	var dim := Shower.flash_strength(0.0)
	FlashGuard.on = guarded
	_report("a single brief flash respects reduced flashes", peak == 1.0 and after == 0.0 and dim <= FlashGuard.ALPHA_SHARE, "peak %.2f, guarded %.2f" % [peak, dim])
	for hz in [60, 90, 120]:
		for short in [false, true]:
			_check_fall(boss, hz, short)
	_check_still(boss)
	var seen := {"visible": false}
	var model: Node = boss.scooter.get_node_or_null("ScooterModel")
	var admiral: Node = boss.scooter.get_node_or_null("Admiral")
	_game.events.boss_defeated.connect(func(): seen["visible"] = boss.scooter.visible)
	var fx = _game.presentation.machine_fx
	var player_fx = _game.presentation.player_fx
	var whams: int = player_fx.spawned.get("word_wham", 0)
	var beats: int = player_fx.spawned.get("word_beat", 0)
	var machine_words: int = fx.moments.filter(func(entry): return entry[1] == "word").size()
	_report("a live scooter still gets ordinary hit words", not PlayerFx.rout_owns_hit(boss.scooter), "before contact")
	Harness.put_ball(_game, caught_at, Vector3.FORWARD * 55.0)
	_game.player.touch_body(boss.scooter, Vector3.BACK)
	var wreck = boss.arena.get_node_or_null("RoutScooter")
	_report("the chase rider keeps his peaked cap through the catch", admiral != null and wreck != null and wreck.get_node_or_null("Admiral") == admiral
		and admiral.has_node("Head/Hat"), "one admiral")
	_report("the caught model tumbles without a second build", model != null and wreck != null and wreck.is_ancestor_of(model), "at the catch")
	player_fx.on_beat_hit(boss.scooter, "ram")
	_report("a finishing ram leaves the accent to the rout", PlayerFx.rout_owns_hit(boss.scooter)
		and player_fx.spawned.get("word_wham", 0) == whams and fx.moments.filter(func(entry): return entry[1] == "word").size() == machine_words,
		"after contact")
	await physics_frame
	_report("the deferred beat cannot add a second accent", player_fx.spawned.get("word_beat", 0) == beats, "after beat")
	var falls: Array = fx.moments.filter(func(m): return m[1] == "boss_fall")
	var fall_at: Vector3 = falls[-1][3] if not falls.is_empty() else Vector3.INF
	_report("the scooter is in sight when the fall is announced", seen["visible"] and not boss.scooter.visible,
		"visible at boss_defeated %s; hidden after %s" % [seen["visible"], not boss.scooter.visible])
	_report("the fall plays at the catch, not the ship", fall_at.distance_to(caught_at) < 0.01 and caught_at.distance_to(ship_at) > 5.0,
		"fall at %s; scooter caught at %s; ship at %s" % [fall_at, caught_at, ship_at])
	print("brindle_fall_place_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
