extends "res://tools/pace_log.gd"

# A computer player's run with the beat written down: when each machine starts, strikes, and how far that is from the
# beat of the music. Takes every option of pace_log.gd. Writes beat-<seed>.ndjson; "off" is seconds from the nearest beat.

const MusicBeat := preload("res://src/core/music_beat.gd")

var _beat_out: FileAccess


func _physics_process(delta: float) -> bool:
	var over := super(delta)
	if _game != null and _game.events != null and _beat_out == null and _driver != null:
		_beat_out = FileAccess.open(_out.path_join("beat-%d.ndjson" % _seeds[_index]), FileAccess.WRITE)
		var bus: Object = _game.events
		var _linked := bus.connect("enemy_spawned", func(enemy: Node3D, _kind: String) -> void:
			if enemy.has_signal("attack_phase") and not enemy.is_connected("attack_phase", _note_blow):
				var _joined := enemy.connect("attack_phase", _note_blow))
	return over


func _note_blow(facts: Dictionary) -> void:
	var beat := MusicBeat.now()
	var off := fposmod(beat.x + beat.y * 0.5, beat.y) - beat.y * 0.5 if beat != Vector2.ZERO else -1.0
	var _stored := _beat_out.store_line(JSON.stringify({"t": snappedf(float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second, 0.001),
		"who": facts["owner"], "row": facts["row"], "phase": facts["phase"], "off": snappedf(off, 0.001), "beat": snappedf(beat.y, 0.001)}))
	_beat_out.flush()
