extends SceneTree
# smoke: solo timeout=180s fixed-fps=60
# Near the lens it is all or nothing: a machine within 4.5 m is gone, with its flash, and of several in line before the ball
# only the last one is drawn. One that is about to strike keeps its outline. Drawn, two moments of a real fight are
# measured: six machines round the ball seen from below, and a hit on a machine right before the lens. The line
# round what is gone has a test of its own, lens_line_test.gd.
# PLANT --plant=edge -> [60 Hz: trembling at the edge changes it once]: one threshold instead of two
# PLANT --plant=strike -> [three about to strike: only the first two show their outline]: a warning does not count
# PLANT --plant=laid -> [a plate right before the lens does not take its machine away]: a laid down plate counts as its machine
# PLANT --plant=dies -> [it dies while it is gone: its body is given back whole]: it does not die in that check
# PLANT --plant=itself -> [asked, what was hidden is there in the next picture]: nobody asks to be left alone in that check
# PLANT --plant=net -> [its net is drawn whole]: the net of the net machine goes with it
# PLANT --plant=own -> [a part with a rule of its own stays while the rest goes]: the mark of a part with a rule of its own is not set
# PLANT --plant=patch -> [plated_brute: gone at the lens, it leaves no dark patch on the ground]: the patch does not hear of it
# PLANT --plant=pops -> [plated_brute: its patch shrinks and grows as it fades]: the patch hears only that it is gone
# PLANT --plant=off -> [60 Hz: at 4 m it is gone within an eighth of a second]: nothing goes

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const SalvageCast := preload("res://src/combat/salvage_cast.gd")
const Sockets := preload("res://src/presentation/grapple_sockets.gd")
const Augments := preload("res://src/movement/augments.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const BIG := "miniboss"

var _t := T.new("near_lens_test")
var _game: Game
var _view: Camera3D
var _body: Enemy
var _ball := Vector3(0.0, 300.0, 0.0)
var _shots := 0
# One step of the rule where the rate does not matter. _rule() goes through all rates.
var _step_s := 1.0 / Engine.physics_ticks_per_second


# Warns when it is told to.
class Striker:
	extends "res://src/combat/miniboss.gd"
	var strikes := false
	var laid: Node3D

	func winding_up() -> bool:
		return strikes and not T.plant_active("--plant=strike")

	func part_apart() -> Node3D:
		return laid if not T.plant_active("--plant=laid") else null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.world.director.paused = true
	for i in 30:
		await physics_frame
	await _in_the_fight()
	await _net_stays()
	await _patch_goes("plated_brute")
	# From here on the rule is stepped by hand, high over the park.
	_game.combat.set_process(false)
	_game.combat.near_lens.clear()
	_view = Camera3D.new()
	root.add_child(_view)
	_body = Striker.new()
	_game.add_child(_body)
	_body.setup(_game.player, null, _game, func() -> bool: return false, 1.0, {"kind": BIG})
	_body.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 4:
		await process_frame
	for hz: int in [60, 90, 120]:
		_rule(hz)
	_own_rule()
	_left_to_itself()
	_laid_down()
	_dies_hidden()
	_in_line()
	_outlines()
	_things()
	if AppShell.headless():
		print("headless: nothing is drawn, the dots are not counted")
	else:
		await _ring()
		await _hit()
	_body.free()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


# Puts its nearest part this far from the lens, on the line to a ball 20 m away, or that far beside it.
func _stand(near: float, beside := 0.0) -> void:
	_view.look_at_from_position(_ball + Vector3(0.0, 2.0, 20.0), _ball)
	_body.global_position = _ball + Vector3(beside, 0.0, 0.0)
	var box := _box()
	_body.global_position.z += _view.global_position.z - near - box.end.z
	_body.global_position.y += _view.global_position.lerp(_ball, 0.3).y - box.get_center().y
	_body.force_update_transform()


func _box() -> AABB:
	var box := AABB()
	for part: Variant in _body.hull_parts():
		if is_instance_valid(part) and part.is_visible_in_tree() and not part.top_level:
			var own: AABB = part.global_transform * part.get_aabb()
			box = own if box.size == Vector3.ZERO else box.merge(own)
	return box


func _off(part: GeometryInstance3D) -> float:
	var box: AABB = part.global_transform * part.get_aabb()
	return _view.global_position.clamp(box.position, box.end).distance_to(_view.global_position)


func _hold(near: NearLens, dt: float, seconds := 0.6) -> Vector2:
	for i in ceili(seconds / dt):
		near.step([_body], _view, _ball, dt)
	return near.kept(_body)


func _rule(hz: int) -> void:
	var dt := 1.0 / hz
	_body.strikes = false
	var near := NearLens.new()
	if T.plant_active("--plant=off"):
		near.near_at = Vector2.ZERO
	_stand(4.0)
	_hold(near, dt, 0.12)
	_t.check("%d Hz: at 4 m it is gone within an eighth of a second" % hz, near.gone(_body), str(near.kept(_body)))
	_stand(5.0)
	_hold(near, dt)
	_t.check("%d Hz: gone, it does not come back at once" % hz, near.gone(_body), str(near.kept(_body)))
	_stand(6.0)
	_t.near("%d Hz: at 6 m it is whole" % hz, _hold(near, dt).x, 1.0, 0.001)
	# Its side is 3 m from the lens, and it stands clear of the line to the ball.
	_stand(1.0, _box().size.x * 0.5 + 3.0)
	_hold(near, dt)
	_t.check("%d Hz: this near it is gone beside the line too" % hz, near.gone(_body))
	# It trembles at the edge of the rule.
	near.clear()
	if T.plant_active("--plant=edge"):
		near.near_at = Vector2.ONE * NearLens.NEAR.x
		near.hold_s = 0.001
	var turns := 0
	var was := false
	for i in ceili(2.0 / dt):
		_stand(NearLens.NEAR.x + 0.4 * sin(TAU * i * dt))
		near.step([_body], _view, _ball, dt)
		turns += int(near.gone(_body) != was)
		was = near.gone(_body)
	_t.check("%d Hz: trembling at the edge changes it once" % hz, turns == 1, "%d changes" % turns)
	near.clear()
	_stand(3.0)
	_hold(near, dt)
	_body.strikes = true
	var kept := _hold(near, dt, 0.1)
	_t.check("%d Hz: about to strike, it shows its outline within a tenth of a second" % hz, kept.x < 0.001 and kept.y > 0.99, str(kept))
	_body.strikes = false
	_t.near("%d Hz: afterwards the outline goes again" % hz, _hold(near, dt).y, 0.0, 0.001)
	near.clear()
	_t.check("%d Hz: let go, it is whole and nothing is kept in mind" % hz, near.kept(_body) == Vector2(1.0, 0.0) and not near.thins(_body))


# What the player has to hit on a Warden follows its own rule: it stays while the rest goes.
func _own_rule() -> void:
	var near := NearLens.new()
	_body.strikes = false
	var parts: Array = _body.hull_parts().filter(func(part) -> bool: return part.is_visible_in_tree() and not part.top_level)
	var own: GeometryInstance3D = parts.pop_back()
	if not T.plant_active("--plant=own"):
		own.set_meta(NearLens.OWN_RULE, true)
	_stand(3.0)
	_hold(near, _step_s)
	var left := parts.filter(func(part) -> bool: return not near.hides(part)).size()
	_t.check("a part with a rule of its own stays while the rest goes", near.gone(_body) and left == 0 and not near.hides(own),
		"%d of the other %d parts left, the marked one is %s" % [left, parts.size(), "hidden" if near.hides(own) else "there"])
	near.clear()
	own.remove_meta(NearLens.OWN_RULE)


# A Warden can ask that its shell is left alone: it is neither hidden nor painted over, also when it asks while it is hidden.
func _left_to_itself() -> void:
	var near := NearLens.new()
	var cover := Cover.new()
	var parts: Array = _body.hull_parts().filter(func(part) -> bool: return part.is_visible_in_tree() and not part.top_level)
	_stand(8.0)
	cover.present([], _view.global_position, _ball, 1.05, parts)
	var painted := parts.filter(func(part) -> bool: return cover.covers(part))
	_t.check("unasked, parts before the ball are painted over", not painted.is_empty(), "%d of %d" % [painted.size(), parts.size()])
	_stand(3.0)
	_hold(near, _step_s)
	_t.check("unasked, it is hidden at the lens", near.gone(_body))
	for part: GeometryInstance3D in parts:
		NearLens.leave_to_itself(part, not T.plant_active("--plant=itself"))
	near.step([_body], _view, _ball, _step_s)
	var hidden := parts.filter(func(part) -> bool: return near.hides(part) or part.get_instance_shader_parameter(NearLens.VALUE) != Vector2(1.0, 0.0))
	_t.check("asked, what was hidden is there in the next picture", hidden.is_empty(), "%d of %d parts are not" % [hidden.size(), parts.size()])
	_hold(near, _step_s)
	_t.check("asked, it stays", near.kept(_body) == Vector2(1.0, 0.0), str(near.kept(_body)))
	# The part farthest from the lens asks and takes it back again and again, while the nearest keeps the machine hidden.
	parts.sort_custom(func(a, b) -> bool: return _off(a) > _off(b))
	for part: GeometryInstance3D in parts.slice(1):
		NearLens.leave_to_itself(part, false)
	var one: GeometryInstance3D = parts[0]
	var wrong := 0
	for i in 6:
		var asked := i % 2 == 1
		NearLens.leave_to_itself(one, asked and not T.plant_active("--plant=itself"))
		_hold(near, _step_s)
		wrong += int(near.hides(one) == asked or not near.hides(parts.back()) or asked and one.get_instance_shader_parameter(NearLens.VALUE) != Vector2(1.0, 0.0))
	_t.check("asked and taken back three times, it is there and hidden each time", wrong == 0, "%d of 6 wrong" % wrong)
	for part: GeometryInstance3D in parts:
		NearLens.leave_to_itself(part, not T.plant_active("--plant=itself"))
	_stand(8.0)
	cover.present([], _view.global_position, _ball, 1.05, parts)
	_t.check("asked, nothing is painted over", not parts.any(func(part) -> bool: return cover.covers(part)))
	for part: GeometryInstance3D in parts:
		NearLens.leave_to_itself(part, false)
	cover.present([], _view.global_position, _ball, 1.05, parts)
	_t.check("the wish taken back, they are painted over again", painted.all(func(part) -> bool: return cover.covers(part)))
	cover.clear()
	near.clear()


# A ramp plate or a jaw it lays down at the ball stays when the machine goes, and does not take the machine with it.
func _laid_down() -> void:
	var near := NearLens.new()
	var parts: Array = _body.hull_parts().filter(func(part) -> bool: return part.is_visible_in_tree() and not part.top_level)
	var plate: GeometryInstance3D = parts.back()
	var home := plate.transform
	_stand(3.0)
	_hold(near, _step_s)
	_t.check("carried, the plate goes with its machine", near.gone(_body) and near.hides(plate))
	_body.laid = plate
	_hold(near, _step_s)
	var paint: Variant = plate.get_instance_shader_parameter(NearLens.VALUE)
	_t.check("laid down, the plate is there and its machine is not", near.gone(_body) and not near.hides(plate) and paint == Vector2(1.0, 0.0), str(paint))
	_stand(8.0)
	plate.global_position = _view.global_position.move_toward(_ball, 2.0)
	_hold(near, _step_s)
	_t.check("a plate right before the lens does not take its machine away", near.kept(_body) == Vector2(1.0, 0.0), str(near.kept(_body)))
	near.clear()
	_body.laid = null
	plate.transform = home


# Its body goes back to the pool and comes again as another machine: nothing of it may stay hidden.
func _dies_hidden() -> void:
	var near := NearLens.new()
	var body := _machine("chaser", _ball)
	var toward := (_view.global_position - _ball).normalized()
	body.global_position = _view.global_position - toward * 3.0
	body.force_update_transform()
	for i in 40:
		near.step([body], _view, _ball, _step_s)
	var was := near.gone(body) and body.gone_at_lens
	if not T.plant_active("--plant=dies"):
		body.withdraw()
	near.step([body], _view, _ball, _step_s)
	var hidden := body.whole_body().filter(func(part) -> bool: return near.hides(part)).size()
	var kept: Variant = body.machine.skin.get_instance_shader_parameter(NearLens.VALUE)
	_t.check("it dies while it is gone: its body is given back whole", was and not body.gone_at_lens and hidden == 0 and kept == Vector2(1.0, 0.0),
		"gone before: %s, now: %s, %d parts hidden, paint %s" % [was, body.gone_at_lens, hidden, kept])
	near.clear()
	body.free()


# Three stand one behind the other on the way from the ball to the lens.
func _in_line() -> void:
	var near := NearLens.new()
	_view.look_at_from_position(_ball + Vector3(0.0, 1.5, 24.0), _ball)
	var bodies: Array = []
	for at in [4.0, 9.0, 14.0]:
		bodies.append(_machine("chaser", _ball + Vector3(0.0, 0.0, at)))
	for i in 40:
		near.step(bodies, _view, _ball, _step_s)
	_t.check("of three in line only the last one before the ball is drawn", near.kept(bodies[0]).x == 1.0 and near.gone(bodies[1]) and near.gone(bodies[2]),
		str(bodies.map(func(body): return near.kept(body))))
	# Two that push past each other at the ball must not take turns.
	bodies[1].global_position = _ball + Vector3(0.3, 0.0, 4.0)
	var turns := 0
	var was: Enemy = bodies[0]
	for i in 120:
		bodies[1].global_position.z = _ball.z + 4.0 + 0.3 * sin(TAU * i / 40.0)
		bodies[1].force_update_transform()
		near.step(bodies, _view, _ball, _step_s)
		for body in bodies.slice(0, 2):
			if near.gone(body) and body == was:
				was = bodies[1] if body == bodies[0] else bodies[0]
				turns += 1
	_t.check("two that push past each other do not take turns", turns == 0, "%d changes" % turns)
	near.clear()
	for body: Node in bodies:
		body.free()


# A post and a wagon between the lens and the ball, and ground that only looks like one.
func _things() -> void:
	var near := NearLens.new()
	_view.look_at_from_position(_ball + Vector3(0.0, 2.0, 12.0), _ball)
	var post := _block(Vector3(0.4, 6.0, 0.4))
	var wagon := _block(Vector3(3.0, 2.4, 4.0))
	for case: Array in [["a post 2 m before the lens is gone", post, Vector3(0.0, 1.0, 10.0), true], ["8 m before it, it is whole", post, Vector3(0.0, 1.0, 4.0), false],
			["3 m from the lens but beside the line, it is whole", post, Vector3(3.0, 1.0, 11.0), false], ["behind the lens it is whole", post, Vector3(0.0, 1.0, 16.0), false],
			["a wagon that rolls in between is gone", wagon, Vector3(0.0, 0.0, 8.0), true]]:
		case[1].global_position = _ball + case[2]
		case[1].force_update_transform()
		for i in 20:
			near.step([], _view, _ball, _step_s, [post, wagon])
		_t.check(case[0], near.gone(case[1]) == case[3], str(near.kept(case[1])))
	wagon.global_position = _ball + Vector3(0.0, -2.3, 0.0)
	_view.look_at_from_position(_ball + Vector3(0.0, 1.0, 4.0), _ball)
	for i in 20:
		near.step([], _view, _ball, _step_s, [post, wagon])
	_t.check("a wagon the ball rides on is ground and stays", not near.gone(wagon))
	# It rolls out at walking pace while the lens trembles: gone once, back once.
	_view.look_at_from_position(_ball + Vector3(0.0, 2.0, 12.0), _ball)
	var turns := 0
	var was := false
	for i in 300:
		wagon.global_position = _ball + Vector3(i * 0.03 + 0.1 * sin(i * 0.9), 0.0, 8.0)
		near.step([], _view, _ball, _step_s, [post, wagon])
		turns += int(near.gone(wagon) != was)
		was = near.gone(wagon)
	_t.check("a wagon that rolls out comes back once", turns == 2 and not was, "%d changes" % turns)
	near.clear()
	post.free()
	wagon.free()
	# In the parks they are known by their group.
	_t.check("the park's own standing things are known", not get_nodes_in_group(NearLens.STANDS).is_empty(), "%d" % get_nodes_in_group(NearLens.STANDS).size())


func _block(size: Vector3) -> Node3D:
	var host := Node3D.new()
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	(part.mesh as BoxMesh).size = size
	host.add_child(part)
	_game.add_child(host)
	return host


# Three stand at the lens and warn one after the other.
func _outlines() -> void:
	var near := NearLens.new()
	_view.look_at_from_position(_ball + Vector3(0.0, 2.0, 20.0), _ball)
	var bodies: Array = []
	for i in 3:
		var body := Striker.new()
		_game.add_child(body)
		body.setup(_game.player, null, _game, func() -> bool: return false, 1.0, {"kind": BIG})
		body.process_mode = Node.PROCESS_MODE_DISABLED
		body.global_position = _view.global_position + Vector3(i - 1.0, 0.0, 0.0)
		body.force_update_transform()
		bodies.append(body)
	for striker: Striker in [null, bodies[2], bodies[0], bodies[1]]:
		if striker != null:
			striker.strikes = true
		for i in 20:
			near.step(bodies, _view, _ball, _step_s)
	var edges := bodies.map(func(body): return near.kept(body).y)
	_t.check("three about to strike: only the first two show their outline", edges == [1.0, 0.0, 1.0], str(edges))
	bodies[2].strikes = false
	for i in 30:
		near.step(bodies, _view, _ball, _step_s)
	edges = bodies.map(func(body): return near.kept(body).y)
	_t.check("the first has struck: the third follows", edges == [1.0, 1.0, 0.0], str(edges))
	near.clear()
	for body: Node in bodies:
		body.free()


func _machine(kind: String, at: Vector3) -> Enemy:
	# Not through the crowd: that would swap it for a far silhouette.
	var body: Enemy = BakeWarm.kit_of(kind).new()
	_game.add_child(body)
	body.setup(_game.player, null, _game, func() -> bool: return false, 1.0, {"kind": kind})
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.global_position = at
	body.force_update_transform()
	return body


# The game's own camera and loop: a big machine is set before the lens and taken away again.
func _in_the_fight() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	var lens: Camera3D = _game.ctx.camera.cam
	var ball: Vector3 = _game.player.shown_position()
	var machine: Enemy = _game.combat.spawn_enemy(BIG, ball + Vector3(0.0, 40.0, 0.0))
	machine.process_mode = Node.PROCESS_MODE_DISABLED
	var least := 1.0
	for i in 40:
		machine.global_position = lens.global_position.lerp(_game.player.shown_position(), 0.3)
		await process_frame
		least = minf(least, _game.combat.near_lens.kept(machine).x)
	var given: Variant = machine.drawn_parts()[0].get_instance_shader_parameter(NearLens.VALUE)
	_t.check("in the running game a big machine before the lens goes", least == 0.0 and given is Vector2 and given.x == 0.0, "%.2f left, %s given" % [least, given])
	# The ring of the hook must not hang in the air, but the blow still counts.
	var sockets: Sockets = _game.find_children("*", "Node3D", true, false).filter(func(node): return node is Sockets)[0]
	var aim := {"state": Augments.AIM_BODY, "body": machine}
	var state := {"shown_position": ball, "hooked": false, "on_body": false, "anchor_body": null, "aim": aim}
	sockets.step(0.1, state, 30.0, Vector3.INF, true)
	var ring := sockets.find_child("MachineRing", true, false)
	_t.check("no ring of the hook hangs on a machine that is not drawn", machine.gone_at_lens and (ring == null or not ring.visible))
	var hp := machine.hp
	_game.combat.strike(machine, "ram", 40.0)
	_t.check("it is hit as ever", machine.hp < hp or machine.is_dead(), "%.1f, %.1f before" % [machine.hp, hp])
	_t.check("it can be hooked and touched as ever", machine.collision_layer != 0 and machine.visible)
	for i in 40:
		machine.global_position = lens.global_position + lens.global_basis.x * 40.0
		await process_frame
	sockets.step(0.1, state, 30.0, Vector3.INF, true)
	ring = sockets.find_child("MachineRing", true, false)
	_t.check("drawn again, it has its ring", not machine.gone_at_lens and ring != null and ring.visible)
	_t.near("out of the way it is whole again", _game.combat.near_lens.kept(machine).x, 1.0, 0.001)
	machine.queue_free()
	await physics_frame


# The net is the blow: with its machine right at the lens it is still drawn whole.
func _net_stays() -> void:
	var lens: Camera3D = _game.ctx.camera.cam
	var machine: Enemy = _game.combat.spawn_enemy("gap_net", _game.player.shown_position() + Vector3(6.0, 1.0, 0.0))
	for i in 120:
		await physics_frame
		if not machine.nets.is_empty():
			break
	machine.process_mode = Node.PROCESS_MODE_DISABLED
	var pieces: Array = machine.nets[0].mesh.get_children() if not machine.nets.is_empty() else []
	for piece: Node in pieces:
		if T.plant_active("--plant=net"):
			piece.remove_meta(NearLens.WHOLE)
	for i in 40:
		machine.global_position = lens.global_position.lerp(_game.player.shown_position(), 0.3)
		if not pieces.is_empty():
			machine.nets[0].mesh.global_position = machine.global_position
		await process_frame
	var near: NearLens = _game.combat.near_lens
	var whole := pieces.filter(func(piece) -> bool:
		return piece.is_visible_in_tree() and not near.hides(piece) and not _game.combat.view_cover.covers(piece) and piece.get_instance_shader_parameter(NearLens.VALUE) in [null, Vector2(1.0, 0.0)])
	_t.check("the net machine at the lens goes", near.kept(machine).x == 0.0, str(near.kept(machine)))
	_t.check("its net is drawn whole", pieces.size() > 1 and whole.size() == pieces.size(), "%d of %d pieces" % [whole.size(), pieces.size()])
	machine.queue_free()
	await physics_frame


@warning_ignore_start("unsafe_method_access")
# The patches under the feet hang on the picture, not on the machine: they are given out and taken back.
func _patch_goes(kind: String) -> void:
	var lens: Camera3D = _game.ctx.camera.cam
	var machine: Enemy = _game.combat.spawn_enemy(kind, _game.player.shown_position() + Vector3(6.0, 1.0, 0.0))
	machine.process_mode = Node.PROCESS_MODE_DISABLED
	var patch: SalvageCast.Contacts = machine.get_node("TreadContacts")
	# Behind eight others the crowd's own step finds this one in the air, where it has no patch.
	_game.combat.set_physics_process(false)
	if T.plant_active("--plant=patch") or T.plant_active("--plant=pops"):
		for link: Dictionary in machine.get_signal_connection_list("lens_left"):
			machine.disconnect("lens_left", link.callable)
			if T.plant_active("--plant=pops"):
				var _late := machine.connect("lens_left", func(share: float) -> void: link.callable.call(ceilf(share)))
	var seen: Array[bool] = []
	# It follows its machine in every picture, going and coming back.
	var off := 0.0
	var between := 0
	var full := 0.0
	for before: bool in [false, true, false]:
		for i in 40:
			machine.global_position = lens.global_position.lerp(_game.player.shown_position(), 0.3) if before else lens.global_position + lens.global_basis.x * 40.0
			patch.project(Transform3D.IDENTITY, Vector3.UP, Vector3.LEFT, Vector3.RIGHT)
			await process_frame
			var share: float = _game.combat.near_lens.kept(machine).x
			full = maxf(full, patch.patch_pose(0).basis.x.length())
			var wide := patch.patch_pose(0).basis.x.length() / full
			off = maxf(off, absf(wide - share) if patch.multimesh != null else share)
			between += int(wide > 0.05 and wide < 0.95)
		seen.append(patch.multimesh != null)
	var _left := _t.check("%s: gone at the lens, it leaves no dark patch on the ground" % kind, not seen[1])
	var _with := _t.check("%s: its patch shrinks and grows as it fades" % kind, off < 0.01 and between >= 4, "%.2f apart at most, %d pictures on the way" % [off, between])
	var _kept := _t.check("%s: drawn, it has its patch" % kind, seen[0] and seen[2], str(seen))
	_game.combat.set_physics_process(true)
	machine.queue_free()
	await physics_frame
@warning_ignore_restore("unsafe_method_access")


# Six stand round the ball, 5 m from it and then in a ring 5 m across. The lens is low, 5 m behind the ball, and looks
# 35 degrees up. One time a machine stands in the line to the ball, one time it passes between two.
func _ring() -> void:
	_view.make_current()
	_view.fov = 75.0
	_view.rotation = Vector3(deg_to_rad(35.0), 0.0, 0.0)
	_body.visible = false
	ModelKit.set_ball_silhouette(_ball, 1.05, true)
	var most := [0.0, 0.0, 0.0]
	# How far they stand from the ball, and the lens behind it. In the last the nearest ones are half thinned by their paint.
	for scene: Vector2 in [Vector2(5.0, 5.0), Vector2(2.5, 5.0), Vector2(2.5, 6.3)]:
		var away := scene.x
		_view.position = _ball + Vector3(0.0, -0.4, scene.y)
		for turn: float in [0.0, 0.5]:
			var bodies: Array = []
			for i in 6:
				var way := Vector3.BACK.rotated(Vector3.UP, TAU * (i + turn) / 6.0)
				bodies.append(_machine("chaser", _ball + way * away + Vector3.UP * 0.6))
				bodies[i].look_at(_ball + Vector3.UP * 0.6)
			var near := NearLens.new()
			if T.plant_active("--plant=off"):
				near.near_at = Vector2.ZERO
				near.beside = Vector2.ONE * -9.0
			# The rule comes last: what it has hidden stays hidden until it lets go.
			var bare := _fog(await _shot())
			var before := _fog(await _present(bodies, null))
			var fog := [_fog(await _present(bodies, near)), before, bare]
			print("ring: %.1f m, lens %.1f m, turned %.1f: %.1f %% of the picture is dots, %.1f %% before, %.1f %% with no opening at all" % [away, scene.y, turn, fog[0] * 100.0, fog[1] * 100.0, fog[2] * 100.0])
			for i in 3:
				most[i] = maxf(most[i], fog[i])
			near.clear()
			for body: Node in bodies:
				body.free()
	_t.check("six round the ball, seen from below: less than a twentieth of the picture is dots", most[0] < 0.05 and most[1] > 0.05, str(most))


# A machine 3 m before the lens shows the red light of its strike, then it is hit and flashes.
func _hit() -> void:
	ModelKit.set_ball_silhouette(_ball, 1.05, true)
	_body.visible = true
	_body.strikes = false
	_stand(3.0)
	_body.visible = false
	var without := await _shot()
	_body.visible = true
	var near := NearLens.new()
	if T.plant_active("--plant=off"):
		near.near_at = Vector2.ZERO
		near.beside = Vector2.ONE * -9.0
	var most := {}
	for rule: NearLens in [null, near]:
		most[rule != null] = 0.0
		await _present([_body], rule)
		for i in 6:
			if i == 0:
				_body.hold_strike_light(9.0)
			elif i == 3:
				_body.flash()
			most[rule != null] = maxf(most[rule != null], _other(await _present([_body], rule, 1), without))
	var said := "at most %.1f %% of the picture, %.1f %% before" % [most[true] * 100.0, most[false] * 100.0]
	print("hit: " + said)
	_t.check("a hit on a machine right before the lens lights up nothing", most[true] < 0.01 and most[false] > 0.1, said)
	near.clear()


func _present(bodies: Array, near: NearLens, pictures := 24) -> Image:
	var cover := Cover.new()
	for i in pictures:
		if near != null:
			near.step(bodies, _view, _ball, _step_s)
		cover.present(bodies, _view.global_position, _ball, 1.05, [], near)
		await process_frame
	var shot := await _shot()
	cover.clear()
	return shot


# The share of the picture that is neither clear nor solid: a tile counts when many of its dots stand out from both
# neighbours to the same side.
func _fog(shot: Image) -> float:
	var tiles := 0
	var foggy := 0
	for top in range(0, shot.get_height() - 9, 8):
		for left in range(0, shot.get_width() - 9, 8):
			var dots := 0
			for y in range(top + 1, top + 9):
				for x in range(left + 1, left + 9):
					var here := shot.get_pixel(x, y).get_luminance()
					var side := minf(here - shot.get_pixel(x - 1, y).get_luminance(), here - shot.get_pixel(x + 1, y).get_luminance())
					var other := maxf(here - shot.get_pixel(x - 1, y).get_luminance(), here - shot.get_pixel(x + 1, y).get_luminance())
					dots += int(side > 0.05 or other < -0.05)
			tiles += 1
			foggy += int(dots >= 10)
	return float(foggy) / tiles


func _other(shot: Image, without: Image) -> float:
	var other := 0
	for y in range(0, shot.get_height(), 2):
		for x in range(0, shot.get_width(), 2):
			other += int(_apart(shot.get_pixel(x, y), without.get_pixel(x, y)) > 0.06)
	return other * 4.0 / (shot.get_width() * shot.get_height())


func _apart(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))


func _shot() -> Image:
	# A caption may turn up at any time, and it is not the machine.
	root.canvas_cull_mask = 0
	for i in 3:
		await process_frame
	var shot := root.get_texture().get_image()
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			_shots += 1
			shot.save_png(word.trim_prefix("--out=").path_join("n%02d.png" % _shots))
	return shot
