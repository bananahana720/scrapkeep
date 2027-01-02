extends "res://tools/pace_log.gd"

# A computer player's run with the beat written down: when each machine starts, strikes, and how far that is from the
# beat of the music. Takes every option of pace_log.gd. Writes beat-<seed>.ndjson; "off" is seconds from the nearest beat.

# --answers=beat|off|random|load also answers each ram with a fresh press: on the next beat, between two, anywhere, or on
# the last beat there is unless it carries three already (a "load" row tells of each one more). Without
# it only the player's own presses throw. --rams=1 steers it into the nearest light machine, and looks at the next one
# while a machine rings: the usual players shoot and hardly ever ram. "thrown" and "pinned" rows say what came of it.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded")
const Intent := preload("res://src/movement/intent.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")

var _beat_out: FileAccess


# The player's own hand, and one more press after a ram.
class Answers:
	extends Intent.Source

	var hand: RefCounted
	var game: Node
	var how := ""
	var rams := false
	var _ringing: Variant = null
	var _wait := 0.0
	var _luck := RandomNumberGenerator.new()

	func poll(out: Variant) -> void:
		hand.call("poll", out)
		if rams:
			_hunt(out)
		var held: Object = game.get("combat").machine_throw.ringing
		if held == null:
			_ringing = null
			return
		if not is_same(held, _ringing):
			_ringing = held
			_wait = _luck.randf_range(0.05, 1.2) if how == "random" else 0.25
		_wait -= 1.0 / Engine.physics_ticks_per_second
		var beat := MusicBeat.now()
		var far := absf(fposmod(beat.x + beat.y * 0.5, beat.y) - beat.y * 0.5)
		if how == "load" and far < 0.03 and held.left > beat.y + 0.1 and game.get("combat").machine_throw.carried(2) == null:
			return
		if _wait <= 0.0 and (how == "random" or (how in ["beat", "load"] and far < 0.03) or (how == "off" and far > beat.y * 0.4)):
			_wait = INF
			out.set("fire_pressed", true)


	func _hunt(out: Variant) -> void:
		var throws: Object = game.get("combat").machine_throw
		var player: Node3D = game.get("player")
		var ball: Vector3 = player.call("ball_position")
		var held: Object = throws.get("ringing")
		var ringing := held != null
		var best: Node3D = null
		var nearest := 30.0 if ringing else 60.0
		for enemy: Node3D in game.get_tree().get_nodes_in_group("enemy"):
			if not enemy.has_method("lets_through") or not enemy.call("lets_through") or enemy.call("is_dead"):
				continue
			var far := enemy.global_position.distance_to(ball)
			if absf(enemy.global_position.y - ball.y) > 4.0 or far > nearest or (ringing and (far < 6.0 or enemy.get_instance_id() == held.get("id"))):
				continue
			# A machine behind a wall would have the robot push against that wall for good.
			var sight := PhysicsRayQueryParameters3D.create(ball, enemy.global_position + Vector3.UP, 1)
			if not player.get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
				continue
			nearest = far
			best = enemy
		if best == null:
			return
		game.get("camera").snap((best.global_position - ball).slide(Vector3.UP).normalized())
		out.set("move", Vector2(0.0, 1.0))
		out.set("brake_held", false)


func _physics_process(delta: float) -> bool:
	var over := super(delta)
	if _game != null and _game.events != null and _beat_out == null and _driver != null:
		_beat_out = FileAccess.open(_out.path_join("beat-%d.ndjson" % _seeds[_index]), FileAccess.WRITE)
		var bus: Object = _game.events
		var _linked := bus.connect("enemy_spawned", func(enemy: Node3D, _kind: String) -> void:
			if enemy.has_signal("attack_phase") and not enemy.is_connected("attack_phase", _note_blow):
				var _joined := enemy.connect("attack_phase", _note_blow)
			if enemy.has_method("lets_through") and not enemy.has_meta("beat_log"):
				enemy.set_meta("beat_log", true)
				var _ends := enemy.connect("died", func(_at: Vector3, _worth: int) -> void:
					var ball: Vector3 = _game.player.ball_position()
					var rolls: Vector3 = _game.player.state.velocity.slide(Vector3.UP)
					var to := (enemy.global_position - ball).slide(Vector3.UP)
					_told({"k": "died", "kind": enemy.get("kind"), "light": enemy.call("lets_through"), "far": snappedf(to.length(), 0.1),
						"ahead": snappedf(to.normalized().dot(rolls.normalized()), 0.01), "mps": snappedf(rolls.length(), 0.1)})))
		var _throws := bus.connect("machine_thrown", func(thrown: Node3D, from: Vector3, way: Vector3, on_beat: bool) -> void:
			_told({"k": "thrown", "on_beat": on_beat, "lives": thrown != null and not thrown.call("is_dead"), "before": _stand_before(thrown, from, way)}))
		var _loads := bus.connect("machine_loaded", func(_enemy: Node3D, count: int) -> void: _told({"k": "load", "count": count}))
		var _pins := bus.connect("enemy_pinned", func(_victim: Node3D, damage: float) -> void: _told({"k": "pinned", "damage": snappedf(damage, 0.1)}))
		var _strikes := bus.connect("enemy_struck", func(enemy: Node3D, kind: String, force: float) -> void:
			if kind in ["ram", "slam", "stomp"]:
				_told({"rings": enemy.has_method("lets_through") and enemy.call("lets_through"), "k": "strike", "kind": kind, "of": enemy.get("kind"), "swarm": enemy.get("swarm") != null, "force": snappedf(force, 0.1), "hp": enemy.get("hp"), "next": _in_reach(enemy)}))
		if _settings.has("answers") or _settings.has("rams"):
			var answers := Answers.new()
			answers.hand = _game.player.source
			answers.game = _game
			answers.how = _settings.get("answers", "")
			answers.rams = _settings.has("rams")
			_game.player.source = answers
	return over


# The machines a throw could have gone for: how far off, and how many degrees beside its way, nearest its way first.
func _stand_before(thrown: Node3D, from: Vector3, way: Vector3) -> Array:
	var stand: Array = []
	for enemy: Node3D in _game.get_tree().get_nodes_in_group("enemy"):
		var to := (enemy.global_position - from).slide(Vector3.UP)
		if enemy == thrown or to.length() > 60.0 or enemy.call("is_dead"):
			continue
		var beside := rad_to_deg(way.slide(Vector3.UP).angle_to(to))
		if beside < 60.0:
			stand.append([snappedf(beside, 1.0), snappedf(to.length(), 1.0), snappedf(enemy.global_position.y - from.y, 1.0), str(enemy.get("kind"))])
	stand.sort()
	return stand.slice(0, 3)


# The machines that a ball could carry next after this ram: how far off, and how many degrees beside the way it rolls.
func _in_reach(rammed: Node3D) -> Array:
	var stand: Array = []
	var ball: Vector3 = _game.player.ball_position()
	var rolls: Vector3 = _game.player.state.velocity.slide(Vector3.UP)
	for enemy: Node3D in _game.get_tree().get_nodes_in_group("enemy"):
		if enemy == rammed or not enemy.has_method("lets_through") or not enemy.call("lets_through") or enemy.call("is_dead"):
			continue
		var to := (enemy.global_position - ball).slide(Vector3.UP)
		if to.length() < 40.0:
			stand.append([snappedf(to.length(), 0.1), snappedf(rad_to_deg(rolls.angle_to(to)), 1.0)])
	stand.sort()
	return stand.slice(0, 6)


func _told(row: Dictionary) -> void:
	row["t"] = snappedf(float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second, 0.001)
	var _stored := _beat_out.store_line(JSON.stringify(row))
	_beat_out.flush()


func _note_blow(facts: Dictionary) -> void:
	var beat := MusicBeat.now()
	var off := fposmod(beat.x + beat.y * 0.5, beat.y) - beat.y * 0.5 if beat != Vector2.ZERO else -1.0
	var _stored := _beat_out.store_line(JSON.stringify({"t": snappedf(float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second, 0.001),
		"who": facts["owner"], "row": facts["row"], "phase": facts["phase"], "off": snappedf(off, 0.001), "beat": snappedf(beat.y, 0.001)}))
	_beat_out.flush()
