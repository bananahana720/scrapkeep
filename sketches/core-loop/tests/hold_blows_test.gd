# smoke: timeout=300s
extends SceneTree

# A fight can ask for a moment in which nobody strikes at the pilot: no new blow starts, what is marked goes out, and
# nothing lands. It ends by itself when the one who was asked says no, or is gone.
# PLANT --plant-deaf -> [no mark stands while the pilot has peace] [nothing costs the pilot health meanwhile]
# PLANT --plant-shell -> [a shell in the air bursts there]
# PLANT --plant-stays -> [then the crew fights again]
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const T := preload("res://tests/support/t.gd")

const CREW := ["chaser", "chaser", "lobber", "line_cutter"]
const WAKES_S := 25.0
const PEACE_S := 6.0
const TOUGH_HP := 100000.0
# A crew that is told to stop may take so long to put its marks away.
const PUTS_AWAY_S := 0.3
const SHELL_FLIES_S := 2.0

class Asked extends Node:
	var peace := true

	func still() -> bool:
		return peace

var t := T.new("hold_blows_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _pass(0.5)
	_game.run.set_max_hp(100000.0)
	_send_crew()
	t.check("a crew strikes at a ball that stands", await _strikes(WAKES_S), "%d marks" % _marks())
	var shell := _fires()
	t.check("a shell is in the air", is_instance_valid(shell) and shell.is_in_group("enemy_shot"))
	if T.plant_active("--plant-shell"):
		shell.remove_from_group("enemy_shot")
	var asked := Asked.new()
	root.add_child(asked)
	if not T.plant_active("--plant-deaf"):
		_game.ctx.spawner.hold_blows_while(asked.still)
	await _pass(PUTS_AWAY_S)
	t.check("a shell in the air bursts there", not is_instance_valid(shell))
	var most := 0
	var hp: float = _game.run.hp
	for i in _ticks(PEACE_S):
		await physics_frame
		most = maxi(most, _marks())
	t.eq("no mark stands while the pilot has peace", most, 0)
	t.check("nothing costs the pilot health meanwhile", _game.run.hp >= hp, "%.1f to %.1f" % [hp, _game.run.hp])
	if T.plant_active("--plant-stays"):
		_game.ctx.spawner.hold_blows_while(func() -> bool: return true)
	asked.free()
	# The first crew may be far off by now.
	_send_crew()
	t.check("then the crew fights again", await _strikes(WAKES_S), "%d marks" % _marks())
	_game.free()
	quit(t.verdict())


func _send_crew() -> void:
	var ball: Vector3 = _game.player.ball_position()
	for i in CREW.size():
		var at := ball + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / CREW.size()) * 9.0
		var one: Node3D = _game.ctx.spawner.spawn_enemy(CREW[i], _game.ctx.terrain.drop_point(at.x, at.z, 1.4))
		# The pilot's own gun must not empty the yard before a blow comes.
		one.hp = TOUGH_HP


# A lobber of the crew fires at the ball. The shell flies longer than the crew needs to put its marks away.
func _fires() -> Node3D:
	var lobbers := get_nodes_in_group("enemy").filter(func(enemy: Node) -> bool: return enemy.kind == "lobber")
	lobbers.back().fired.emit(lobbers.back().muzzle_point(), _game.player.ball_position(), SHELL_FLIES_S)
	return root.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is Projectile).back()


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame


# The marks the crews themselves hold up, and their shells in the air. The park's own machines go on with their beat.
func _marks() -> int:
	var crew := get_nodes_in_group("enemy").filter(func(enemy: Node) -> bool: return enemy.kind != "warden" and enemy.telegraph() != null)
	return crew.size() + get_nodes_in_group("enemy_shot").size()


func _strikes(within_s: float) -> bool:
	for i in _ticks(within_s):
		await physics_frame
		if _marks() > 0:
			return true
	return false
