# smoke: solo timeout=90s
extends SceneTree

const Game := preload("res://src/game.gd")
const Mind := preload("res://src/combat/warden_mind.gd")
const Contact := preload("res://src/movement/contact.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("mind_approach_test")
var checked := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.grant_start_mass(990.0)
	var cruise: float = game.player.tuning.f("cruise")
	var side := Vector3(-0.6, 0.0, 0.8)
	_check(game, "ram", Vector3.RIGHT * cruise, Vector3.LEFT, cruise)
	_check(game, "ram", Vector3.RIGHT * cruise, side, cruise * 0.6)
	_check(game, "ram", Vector3.RIGHT * cruise, Vector3.FORWARD, 0.0)
	_check(game, "ram", Vector3.RIGHT * cruise * 0.7, Vector3.LEFT, cruise * 0.7)
	_check(game, "stomp", Vector3.DOWN * cruise * 2.0, Vector3.UP, cruise * 2.0)
	_check(game, "stomp", Vector3(12.0, -7.0, 0.0), Vector3.UP, 7.0)
	t.eq("all approaches were scored", checked, 6)
	game.free()
	quit(t.verdict())


func _check(game, kind: String, incoming: Vector3, normal: Vector3, approach: float) -> void:
	game.flow.enter_stage(5, Vector3.ZERO, false)
	var w = game.flow.warden
	w.set_harpoon_anchor(true)
	w.set_mount_driver(Mind.new())
	var player = game.player
	var at: Vector3 = w.global_position + normal * (w.RADIUS + player.Tuning.RADIUS)
	var force := -incoming.y if kind == "stomp" else Vector2(incoming.x, incoming.z).length()
	# Preview the same punch at the known approach speed, before the real contact.
	player.reset_to(at, Vector3.RIGHT * approach)
	var expected: Dictionary = game.combat.resolve(w, kind, force)
	player.reset_to(at, incoming)
	var label := "%s at %s against %s" % [kind, incoming, normal]
	var jump: float = player.tuning.f("jump_speed")
	var outgoing := Contact.rebound_velocity(incoming, normal, jump)
	if kind == "stomp":
		outgoing = Vector3(incoming.x, jump * 0.95, incoming.z)
	t.check(label + " earns guard damage on approach", expected.gain > 0.0)
	player.touch_body(w, normal)
	t.check(label + " keeps the outgoing velocity", player.state.velocity.is_equal_approx(outgoing), str(player.state.velocity))
	t.near(label + " credits approach only", w.posture(), expected.gain, 0.001)
	checked += 1
