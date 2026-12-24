# smoke: solo timeout=90s
extends SceneTree

const Game := preload("res://src/game.gd")
const Mind := preload("res://src/combat/warden_mind.gd")
const Contact := preload("res://src/movement/contact.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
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
	var hz := Engine.physics_ticks_per_second
	game.run.class_def = ClassDef.by_id("demolitions_caster")
	for rate in [90, 60, 120]:
		Engine.physics_ticks_per_second = rate
		await process_frame
		await _blink_contact(game, false, rate)
		await _blink_contact(game, true, rate)
		await _blink_contact(game, false, rate, true)
		await _blink_contact(game, true, rate, true)
	Engine.physics_ticks_per_second = hz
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
	if approach > 0.0:
		t.check(label + " earns guard damage on approach", expected.gain > 0.0)
	else:
		t.near(label + " earns no guard damage on a tangent", expected.gain, 0.0, 0.001)
	player.touch_body(w, normal)
	t.check(label + " keeps the outgoing velocity", player.state.velocity.is_equal_approx(outgoing), str(player.state.velocity))
	t.near(label + " credits approach only", w.posture(), expected.gain, 0.001)
	checked += 1


# Start rolling away. On the far side of a blink, that old velocity points into the hull. The ball is
# on its way out there, so it rams nothing: no guard damage, no crack, and it leaves at its own speed.
func _blink_contact(game, near_side: bool, hz: int, open_core := false) -> void:
	game.flow.enter_stage(5, Vector3.ZERO, false)
	var w = game.flow.warden
	w.set_harpoon_anchor(true)
	w.set_mount_driver(Mind.new())
	var p = game.player
	var input := Intent.Scripted.new()
	p.fit_class(game.run.class_def)
	p.source = input
	p.drive_basis = Basis.IDENTITY
	game.camera.snap(Vector3.FORWARD)
	game.camera.pitch = 0.0
	p.reset_to(w.home + Vector3.BACK * (10.15 if near_side else 4.15), Vector3.BACK * 9.0)
	var blink := {}
	var hit := {}
	var moved := func(start: Vector3, end: Vector3):
		blink.from = start.z - w.home.z
		blink.to = end.z - w.home.z
		blink.step = Engine.get_physics_frames()
	var scored := func(enemy: Node3D, kind: String, _force: float):
		if enemy == w and kind == "ram" and hit.is_empty():
			hit.step = Engine.get_physics_frames()
			hit.body = p.body().linear_velocity
			hit.exit = p.state.velocity
			hit.gain = game.combat.pending_strike_result(w).gain
	game.events.blink_used.connect(moved)
	game.events.enemy_struck.connect(scored)
	for i in 5:
		await physics_frame
	var label := "%s side at %d Hz" % ["near" if near_side else "far", hz]
	t.near(label + " used that physics step", p.get_physics_process_delta_time(), 1.0 / hz, 0.00001)
	t.check(label + " started in reverse", p.state.velocity.z > 5.0)
	if open_core:
		label += " at the open core"
		w.apply_posture_hit({"gain": 100.0})
		t.check(label + " starts open and intact", w.staggered() and not w.chunk_cracked())
	var guard: float = w.posture()
	var touched := {}
	input.press = {"movement_pressed": true}
	for i in 9:
		await physics_frame
		if touched.is_empty() and not blink.is_empty() and p.touches(w):
			touched.step = Engine.get_physics_frames()
			touched.exit = p.state.velocity
		if not hit.is_empty():
			break
	game.events.blink_used.disconnect(moved)
	game.events.enemy_struck.disconnect(scored)
	var landed: bool = not blink.is_empty() and blink.from > 0.0 and (blink.to > 0.0 if near_side else blink.to < 0.0)
	var met: Dictionary = hit if near_side else touched
	t.check(label + " landed at the hull", landed and not met.is_empty(), str(blink, met))
	if met.is_empty() or not landed:
		return
	t.check(label + " contacted within two ticks", met.step >= blink.step and met.step <= blink.step + 2)
	if not near_side:
		t.check(label + " rams nothing on the way out", hit.is_empty(), str(hit))
		t.check(label + " kept the exit speed", touched.exit.z < -15.0, str(touched))
	if open_core:
		t.eq(label + " only the inward ram cracks the core", w.chunk_cracked(), near_side)
		t.eq(label + " no chunk lost on a first ordinary ram", w.chunks_left(), 4)
	elif near_side:
		t.check(label + " struck and rebounded", hit.exit.z > 0.0, str(hit))
		t.near(label + " opened the guard", hit.gain, 100.0, 0.001)
	else:
		t.check(label + " cannot earn guard damage on the way out", w.posture() <= guard + 0.001, "%.2f to %.2f" % [guard, w.posture()])
	var reset_velocity := Vector3.RIGHT * 4.0
	p.reset_to(w.home + Vector3.UP * 12.0, reset_velocity)
	t.check(label + " reset starts a fresh approach", p.pre_contact_velocity(Vector3.FORWARD).is_equal_approx(reset_velocity))
