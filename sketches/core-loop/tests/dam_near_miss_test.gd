# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# A fast ball that only just misses the drum of the Dam's Warden sets it ringing and swinging away from the ball, once
# per pass and at every tick rate. It costs nobody anything. A ball far off, a slow one, one that rolls by below and
# one that hits get no such answer.
# Planted fault, must turn this red: BRUSH 7.0 and PASS_ENDS 10.0 in warden_dam.gd (a miss at 6 m rings).

const Game := preload("res://src/game.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const TOUCH := Dam.CORE_RADIUS + Tuning.RADIUS
# Half the length of a pass, m.
const HALF := 18.0
var _t
var _game
var _w
var _d
var _view
var _audio
var _hz := 90


func _initialize() -> void:
	_t = T.new("dam_near_miss_test")
	if _t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	await _boot()
	for rate in [60, 90, 120]:
		_hz = rate
		Engine.physics_ticks_per_second = rate
		await _start()
		await _passes()
	_audio.allow_spatial_without_live_output = false
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.run.set_max_hp(99999.0)
	_game.run.heal(99999.0)
	await physics_frame
	await physics_frame
	_audio = _game.presentation.audio
	_audio.sound_ready = true
	_audio.allow_spatial_without_live_output = true


func _start() -> void:
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	_w = _game.flow.warden
	_d = _w.mount_driver
	_game.player.reset_to(_game.ctx.terrain.drop_point(0, 500, 1.05))
	_game.ctx.spawner.strike(_w, "ram", 1.0)
	await physics_frame
	await physics_frame
	_view = _w.get_node_or_null("GateWinch")


func _passes() -> void:
	if not _t.check("%d Hz: the fight runs and is drawn" % _hz, _view != null and _game.flow.engaged()):
		return
	var pieces: int = _w.chunks_left()
	var hp: float = _w.hp
	var yard := Vector3.FORWARD
	var near := await _pass(Vector3.RIGHT, yard * (TOUCH + 2.0), 20.0)
	_t.eq("%d Hz: a miss of 2 m rings once" % _hz, near.rings, 1)
	_t.check("%d Hz: and the drum swings away from the ball" % _hz, near.swing > 1.5, str(near))
	var under := await _pass(Vector3.BACK, Vector3(TOUCH + 2.0, 0.0, 0.0), 20.0, true)
	_t.eq("%d Hz: so does a miss of one that the water carries" % _hz, under.rings, 1)
	var far := await _pass(Vector3.RIGHT, yard * (TOUCH + 6.0), 20.0)
	_t.eq("%d Hz: a miss of 6 m does not ring" % _hz, far.rings, 0)
	_t.check("%d Hz: nor does the drum swing" % _hz, far.swing < 0.3, str(far))
	var slow := await _pass(Vector3.RIGHT, yard * (TOUCH + 2.0), 6.0)
	_t.eq("%d Hz: a slow ball does not ring it" % _hz, slow.rings, 0)
	var below := await _pass(Vector3.RIGHT, Vector3.ZERO, 20.0, false, true, true)
	_t.eq("%d Hz: a ball that rolls by below does not ring it" % _hz, below.rings, 0)
	_t.check("%d Hz: none of them cost it anything" % _hz, _w.chunks_left() == pieces and _w.hp == hp)
	# With the face shut, so that it shrugs: open, the hit would take a part.
	var hit := await _pass(Vector3.RIGHT, yard * (TOUCH - 1.0), 20.0, false, false, true)
	_t.check("%d Hz: a hit is heard" % _hz, hit.blows > 0, str(hit))
	_t.eq("%d Hz: and gets no ring on top" % _hz, hit.rings, 0)
	_t.check("%d Hz: the ring is clearly weaker than the blow" % _hz, near.db <= hit.db - 6.0, str([near.db, hit.db]))


# The ball flies past the drum on a straight line, with the water running, so that no gate answers it.
func _pass(way: Vector3, off: Vector3, speed: float, carried := false, on_ground := false, shut := false) -> Dictionary:
	_d.riding = false
	_game.player.reset_to(_game.ctx.terrain.drop_point(0, 500, 1.05))
	for tick in _hz * 2:
		await physics_frame
	_d.count = Count.new()
	_d.count.time = -Count.RESET if shut else Count.COUNT
	_d.count.duration = 60.0
	_heard()
	var out := {"rings": 0, "blows": 0, "db": -INF, "swing": 0.0, "nearest": INF}
	var away := -Vector3(off.x, 0.0, off.z).normalized()
	var ticks := ceili(2.0 * HALF / speed * _hz)
	for tick in ticks + _hz / 2:
		var going := tick <= ticks
		if going:
			var at: Vector3 = _w.family_point_at() + off + way * (speed * tick / _hz - HALF)
			if on_ground:
				at.y = _game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS
			_d.riding = carried
			_game.player.reset_to(at, way * speed)
		await physics_frame
		if going:
			out.nearest = minf(out.nearest, _game.player.shown_position().distance_to(_w.family_point_at()))
		for one in _heard():
			out.db = maxf(out.db, one.db)
			out["rings" if one.pitch > 0.6 else "blows"] += 1
		out.swing = maxf(out.swing, (_view.wreck_at() - _w.family_point_at()).dot(away))
	print("PASS %d Hz off %s at %.0f m/s: %s" % [_hz, off, speed, out])
	return out


# Every blow of iron since the last look.
func _heard() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in _audio.spatial_slots():
		if slot["playing"] and slot["sound"] == "clank":
			var player: AudioStreamPlayer3D = slot["player"]
			out.append({"pitch": player.pitch_scale, "db": player.volume_db})
			player.stop()
			slot["playing"] = false
	return out
