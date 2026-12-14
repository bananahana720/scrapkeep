extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Fall := preload("res://src/presentation/brindle_fall.gd")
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
	var wreck := fall.stage(null, start, flight, audio)
	var lights: MultiMesh = fall.get_node("VictoryLights").multimesh
	var peak := start.y
	var landed := -1.0
	var dry := true
	var tick := 1.0 / hz
	for frame in 2 * hz:
		fall.advance(tick)
		peak = maxf(peak, wreck.global_position.y)
		if audio.hits.is_empty():
			dry = dry and lights.visible_instance_count == 0
		elif landed < 0.0:
			landed = (frame + 1) * tick
	var end := wreck.global_position
	var stamp: Dictionary = Rows.pieces("brindle_rout", short)[0]
	var tag := "%d Hz %s" % [hz, "short" if short else "full"]
	_report(tag + " the recoil is low and the crash calls the stamp", dry and peak - start.y > 0.5 and peak - start.y < 2.5
		and absf(landed - stamp.at) <= tick + 0.0001 and audio.hits.size() == 2 and strikes == [audio.hits[0]], "rise %.2f, hit %.3f" % [peak - start.y, landed])
	_report(tag + " the wreck skids downhill onto its side and the lights stay on", wreck.is_visible_in_tree() and not fall.is_processing()
		and absf(wreck.global_basis.y.y) < 0.01 and absf(end.y - boss.arena.ground(end) - 0.98) < 0.01
		and boss.arena.radius_of(start) - boss.arena.radius_of(end) > 14.0 and lights.visible_instance_count == lights.instance_count
		and lights.instance_count > 0, str(end))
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
	for hz in [60, 90, 120]:
		for short in [false, true]:
			_check_fall(boss, hz, short)
	var seen := {"visible": false}
	var model: Node = boss.scooter.get_node_or_null("ScooterModel")
	_game.events.boss_defeated.connect(func(): seen["visible"] = boss.scooter.visible)
	var fx = _game.presentation.machine_fx
	var player_fx = _game.presentation.player_fx
	var whams: int = player_fx.spawned.get("word_wham", 0)
	var beats: int = player_fx.spawned.get("word_beat", 0)
	var machine_words: int = fx.moments.filter(func(entry): return entry[1] == "word").size()
	_report("a live scooter still gets ordinary hit words", not PlayerFx.rout_owns_hit(boss.scooter), "before contact")
	Harness.put_ball(_game, caught_at, Vector3.FORWARD * 55.0)
	_game.events.enemy_struck.emit(boss.scooter, "ram", 55.0)
	var wreck = boss.arena.get_node_or_null("RoutScooter")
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
