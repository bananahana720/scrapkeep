# smoke: fixed-fps=60 (every wait is counted in frames, so the springs always get the same time)
extends SceneTree
# MOTION-SPEC rows 204 and 205 (DECISIONS "Fixed outline", 2026-10-22): the cockpit stays out
# of the juice transform, so the pod's global scale is 1.0 through a hard hit and at class V, and
# the juice shell targets 1.0 at every heft class. The shell is steel: after the hardest hit at
# full speed, on the ground or against a wall, shell, painted ring, gimbal, weapon ring and pilot
# keep the shape they have at rest and the ball's middle stays their middle.

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

var _game
var _frames := 0
var _failures := 0
var _pod: Node3D
var _rest := {}
var _worst_shape := 0.0
var _worst_shift := 0.0
var _worst_part := ""
var _peak_load := 0.0
var _peak_speed := 0.0


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _initialize() -> void:
	if T.new("pod_scale_test").refused:
		return
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _scale_err(n: Node3D) -> float:
	var b := n.global_basis
	return maxf(absf(b.x.length() - 1.0), maxf(absf(b.y.length() - 1.0), absf(b.z.length() - 1.0)))


# How much longer one axis is than another, 0 for a round thing at any size.
static func uneven(b: Basis) -> float:
	var sides := [b.x.length(), b.y.length(), b.z.length()]
	return sides.max() / sides.min() - 1.0


# A pickup swells the shell for a moment, and scrap lies where the ball starts. Class V is about
# the size the shell comes to rest at, so the pickups stay out of it.
func _mute_pickups(juice) -> void:
	for pickup in ["scrap_collected", "scrap_lost", "part_gained", "core_gained", "quick_break"]:
		for link in _game.events.get_signal_connection_list(pickup):
			if link["callable"].get_object() == juice:
				_game.events.disconnect(pickup, link["callable"])


func _shell_parts(player) -> Array[Node3D]:
	var core: Node3D = _game.presentation.hero_assets.shell_of(player).get("core")
	var parts: Array[Node3D] = [player.juice_node(), player.roll_node(), core, _pod]
	for view in core.find_children("*", "MeshInstance3D", true, false):
		parts.append(view)
	for part_name in ["Gyro", "GyroInner", "WeaponRing", "AnimatedPilot"]:
		var part := _pod.find_child(part_name, true, false) as Node3D
		if part != null:
			parts.append(part)
	return parts


func _watch_shell(juice, player) -> void:
	for part in _shell_parts(player):
		var now := uneven(part.global_basis)
		if not _rest.has(part):
			_rest[part] = now
		var off := absf(now - _rest[part])
		if off > _worst_shape:
			_worst_shape = off
			_worst_part = String(part.name)
	for middle in [player.juice_node(), player.pod_mount()]:
		_worst_shift = maxf(_worst_shift, middle.position.length() - absf(juice.shell - 1.0))
	_peak_load = maxf(_peak_load, absf(juice.squash_amount()))
	_peak_speed = maxf(_peak_speed, player.planar_velocity().length())


func _process(_delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	_frames += 1
	var juice = _game.presentation.juice
	var player = _game.player
	if _frames == 1:
		_game.ctx.calm = true
		_game.flow.press_start()
		_game.flow.choose_class(0)
		return false
	if _frames < 40:
		return false
	if _frames == 40:
		_pod = player.find_child("HeroPod", true, false) as Node3D
		_check("pod mounted", _pod != null and _pod.get_parent() == player.pod_mount() and player.pod_mount().get_parent() == player.juice_node().get_parent(), "HeroPod hangs off the level pod mount beside Juice, not under it")
		if _pod == null:
			return _finish()
		_mute_pickups(juice)
		juice._heft_class = 5
		return false
	if _frames == 120:
		_check("class V target", is_equal_approx(juice.shell_target(), 1.0), "shell target %.2f at class V" % juice.shell_target())
		_check("class V shell", absf(juice.shell - 1.0) < 0.02, "shell %.3f at class V" % juice.shell)
		_check("pod scale at class V", _scale_err(_pod) < 0.001, "pod global scale error %.5f" % _scale_err(_pod))
		_watch_shell(juice, player)
		for part_name in ["Gyro", "GyroInner", "WeaponRing", "AnimatedPilot"]:
			_check("watches " + part_name, _rest.keys().any(func(part): return part.name == part_name), "%s is among the %d watched parts" % [part_name, _rest.size()])
		player.state.velocity = Vector3(30.0, 0.0, 0.0)
		_game.events.landed.emit(60.0)
	if _frames == 140:
		player.state.velocity = Vector3(30.0, 0.0, 0.0)
		juice.squash(1.0, Vector3.RIGHT)
	if _frames >= 120:
		_watch_shell(juice, player)
	if _frames == 122:
		_check("pod scale in a hard hit", _scale_err(_pod) < 0.001, "pod global scale error %.5f" % _scale_err(_pod))
		var offset: Vector3 = _pod.global_position - player.juice_node().global_position
		_check("pod follows offset", offset.length() < 0.01, "pod origin matches the juice origin to %.4f m" % offset.length())
	if _frames == 160:
		_check("the hit was a hard one", _peak_load >= 0.44 and _peak_speed > 15.0, "springs loaded to %.2f at %.0f m/s" % [_peak_load, _peak_speed])
		_check("the shell stays round", _worst_shape < 0.001, "side lengths change by at most %.4f against rest, worst part '%s'" % [_worst_shape, _worst_part])
		_check("the shell stays in place", _worst_shift < 0.001, "drawn at most %.4f m off the ball" % _worst_shift)
		return _finish()
	return false


func _finish() -> bool:
	print("pod_scale_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(0 if _failures == 0 else 1)
	return true
