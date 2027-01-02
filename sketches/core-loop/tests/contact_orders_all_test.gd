# smoke: timeout=360s fixed-fps=90 (one picture for each step of the game, so that the camera, and with it the hook's aim, stands in the same place in every run; every order needs a fresh game in the real park, about 8 s each, so the 62 orders are shared out over three tests: this one, contact_orders_hit_test and contact_orders_hazard_test)
extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RigidBall := preload("res://src/movement/rigid_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")

# Contacts met in one physics tick end in one game state whatever order they arrive in.
# contact_order_test tries 3 of the 6 orders of a pair or trio on real physics; this one
# builds up to four contacts, runs EVERY order (2, 6 or 24; 62 in all) on a fresh game and
# compares each snapshot with the first.
#
# Contacts are of two sorts:
# - A touch (an enemy the ball meets): listed to the real RigidBall._note_enemies through a fake
#   physics state in arrival order, then told through the real _on_body_entered, so the game's
#   own sort (Contact.meets_first) is what is under test. The server step and the first
#   body_entered are delivered at the first touch's place in the order.
# - A direct fact (an enemy's hit on the hull, a pickup, a hazard): applied through the public
#   door the game uses for it, at its place in the arrival order.
# Why that covers every order the engine can produce (MG-14, closed by this argument): the first
# _on_body_entered of a tick tells every enemy met that tick (src/movement/rigid_ball.gd:353-362),
# so no direct fact can land between two touches taking effect; a later body_entered of the same
# tick finds its enemy told and does nothing. _note_enemies (rigid_ball.gd:333-346) writes only
# the ball's own contact lists, so a fact landing between it and the first body_entered meets the
# same game state as a fact placed before the touches, which these orders already try.
# Events are compared as a multiset: the game promises no order between independent facts, and
# the touches' own order is already pinned by the state they leave. Whether the raw event lists
# also agree is printed as a note.
# Planted control: the same sets with the sort bypassed (touches told in arrival order) must
# show an order-dependent state, or the comparison proves nothing. CONTACT_PLANT=nosort (a test-only
# switch; the game is untouched) runs the control sets through the "same state" checks with the sort
# bypassed, so the test itself must fail: scripts/gate/contact-orders-receipt.mjs requires that.
# A machine's hit against the ball's touches is the one pair whose order counts: speed is armour
# (combat.gd _on_player_hit), and a crash takes speed. A hit told before the crash slides off, one told
# after it costs plating. The game always tells the crash first: touches arrive before any node's
# physics step, and machines strike from inside theirs. _crash_comes_first() proves that on real
# physics. So the orders are compared on either side of that line, and the line itself is checked.
# Not claimed: a pickup with any damage in one tick (KNOWN_PAIR tries a hazard; run_state.gd
# damage and _damage_armored, 721-770, armour every source, W1-120) ends in a state that depends on
# which lands first. Whether a same-tick pickup always lands first is a design call waiting on Andrew.
# What is faked: the physics server, for one tick, with every contact new (_touching reset); the
# state is read before the next tick; ctx.calm is on, so a hit skips its knock (combat.gd, the
# return before crowd_control). Every fresh game gets the same run seed, SEED.

# Places the contacts (_place) and is the seed of every run.
const SEED := 4301
# 2 + 6 + 6 here, 24 in each of the other two tests, 62 in all: a fixed count, so the check cannot agree with itself.
const ORDERS_EXPECTED := 14

# Each set is a list of contact kinds. Touches: heavy (rebounds the ball), kill (a ram that
# kills), soft (a ram that does not kill), stomp (a drop onto an enemy below). Direct: hit,
# pickup, hazard.
const SETS := [
	["heavy", "heavy"],
	["heavy", "kill", "pickup"],
	["heavy", "heavy", "stomp"],
]
# The set of contact_orders_hit_test, and here the one for the determinism check.
const HIT_SET := ["heavy", "heavy", "kill", "hit"]
# Control sets: two rebounds off bodies at different angles leave the ball going the way the
# LAST one pushed it, so the sort must matter here, and the unsorted run must show it.
const CONTROL_SETS := [["heavy", "heavy"], ["heavy", "heavy", "stomp"]]
# Two fresh games run through the SAME order must agree in every field. No field is left out: at one picture for each step
# the camera is the same too.
# A pickup before any damage (a hazard here) lets the scrap absorb part of it (run_state.gd _damage_armored); the
# game orders them by process order, not by a physics server list, so this pair is not part of
# the "same state" claim. The test pins that the comparison can see it.
const KNOWN_PAIR := ["pickup", "hazard"]
const TOUCHES := ["heavy", "kill", "soft", "stomp"]


# A physics state that lists the given enemies as contacts, in the given order.
class FakeState extends PhysicsDirectBodyState3DExtension:
	var listed: Array = []
	var origin := Vector3.ZERO

	func _get_contact_count() -> int:
		return listed.size()

	func _get_contact_collider_object(index: int) -> Object:
		return listed[index]

	func _get_contact_collider_shape(_index: int) -> int:
		return 0

	# From the machine's middle to the ball, as two round hulls touch.
	func _get_contact_local_normal(index: int) -> Vector3:
		var body: Node3D = listed[index]
		return (origin - body.global_position).normalized()

	func _get_transform() -> Transform3D:
		return Transform3D(Basis.IDENTITY, origin)


var _failures := 0
var _runs := 0
var _tags := {}
# What a test that extends this one sets before _run(): its name, its sets and how many orders they hold.
var _suite := "contact_orders_all_test"
var _sets: Array = SETS
var _orders := ORDERS_EXPECTED
# The determinism check, the crash's place in the step and the control sets run once, in this test.
var _groundwork := true
var _plant := OS.get_environment("CONTACT_PLANT") == "nosort"


func _check(label: String, ok: bool, detail: String) -> void:
	print("[%s] %s -> %s" % [label, detail, "ok" if ok else "FAIL"])
	if not ok:
		_failures += 1


func _initialize() -> void:
	if T.new("contact_orders_all_test").refused:
		return
	_run()


func _permutations(items: Array) -> Array:
	if items.size() <= 1:
		return [items.duplicate()]
	var out := []
	for i in items.size():
		var rest := items.duplicate()
		var head = rest.pop_at(i)
		for tail in _permutations(rest):
			out.append([head] + tail)
	return out


func _never() -> bool:
	return false


func _boot() -> Node:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	# One run seed for every game: the side rooms and the trade offers are drawn from it.
	game.run.run_seed_override = SEED
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 20:
		await physics_frame
	game.run.set_max_hp(100.0)
	game.run.hp = 100.0
	game.ctx.spawner.heft_override = 1.0
	var def: Resource = ClassDef.by_id("pylon_engineer")
	game.run.class_def = def
	game.player.fit_class(def)
	for enemy in get_nodes_in_group("enemy"):
		if not enemy.get("kind") in ["warden", "vault"]:
			enemy.queue_free()
	for i in 8:
		await physics_frame
	return game


func _place(game: Node, set: Array, rng_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var combat = game.ctx.spawner
	var player = game.player
	var ball: Vector3 = player.ball_position()
	var made := []
	_tags.clear()
	var slot := -1
	for kind in set:
		slot += 1
		var at := ball
		var enemy: Node3D
		match kind:
			"stomp":
				at = ball + Vector3(rng.randf_range(-0.2, 0.2), -1.4 - 0.1 * slot, rng.randf_range(-0.2, 0.2))
			"hit":
				at = ball + Vector3(-9.0, 0.0, 3.0 * slot)
			"pickup", "hazard":
				made.append(null)
				continue
			_:
				# Distinct distances ahead of the ball, so nearest-first is never a tie.
				at = ball + Vector3(1.4 + 0.45 * slot + rng.randf_range(0.0, 0.1), 0.0, rng.randf_range(-0.5, 0.5) + 0.25 * slot)
		enemy = combat.spawn_enemy("chaser", at)
		enemy.live = Callable(self, "_never")
		match kind:
			"heavy":
				enemy.weight = 3.0
				enemy.hp = 1000000.0
				enemy.max_hp = 1000000.0
			"kill":
				enemy.weight = 0.5
				enemy.hp = 1.0
				enemy.max_hp = 1.0
			"soft", "stomp", "hit":
				enemy.weight = 0.5
				enemy.hp = 1000000.0
				enemy.max_hp = 1000000.0
		_tags[enemy.get_instance_id()] = "%s#%d" % [kind, slot]
		made.append(enemy)
	return made


func _label(value) -> String:
	if value is Object and is_instance_valid(value):
		return String(_tags.get(value.get_instance_id(), value.get_class()))
	return "freed"


# A machine used as a key, or known by its number as in run._wound_by, goes by its name in the set: its number and address are new in every game.
func _key(key: Variant) -> Variant:
	if typeof(key) == TYPE_INT:
		return _tags.get(key, key)
	return _label(key) if typeof(key) == TYPE_OBJECT else key


func _plain(value):
	match typeof(value):
		TYPE_INT:
			return _tags.get(value, value)
		TYPE_FLOAT:
			return snappedf(value, 0.0001)
		TYPE_VECTOR3:
			return "(%.3f, %.3f, %.3f)" % [value.x, value.y, value.z]
		TYPE_VECTOR2:
			return "(%.3f, %.3f)" % [value.x, value.y]
		TYPE_OBJECT:
			return _label(value)
		TYPE_ARRAY:
			return value.map(func(item): return _plain(item))
		TYPE_DICTIONARY:
			var out := {}
			var keys: Array = value.keys()
			keys.sort_custom(func(a, b): return str(_key(a)) < str(_key(b)))
			for key in keys:
				var shown = _key(key)
				# A blow names the global tick it fell on (c7d58f44ac); fresh games start on different ones.
				out[str(shown)] = Engine.get_physics_frames() - int(value[key]) if str(key) == "frame" else _plain(value[key])
			return out
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return null
		_:
			return value


# Every script variable of `object`, as plain values keyed "<prefix>.<name>".
func _dump(prefix: String, object: Object, into: Dictionary) -> void:
	if object == null or not is_instance_valid(object):
		into[prefix] = "freed"
		return
	for info in object.get_property_list():
		if not (info["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var name: String = info["name"]
		var value = object.get(name)
		# Fresh games start on different global ticks. Compare how many ticks ago each action ran.
		if name in ["_placed_at", "_spin_set_tick", "_rolled_on_step", "shown_tick", "seen_tick"] and int(value) > 0:
			value = Engine.get_physics_frames() - int(value)
		if value is Object and not (value is Node3D):
			continue
		into["%s.%s" % [prefix, name]] = _plain(value)


func _record_signals(source: Object, prefix: String, log: Array) -> void:
	for info in source.get_signal_list():
		var name: String = info["name"]
		if ClassDB.class_has_signal(source.get_class(), name):
			continue
		var arity: int = info["args"].size()
		var tag := "%s.%s" % [prefix, name]
		var note := func(args: Array): log.append([tag, _plain(args)])
		match arity:
			0: source.connect(name, func(): note.call([]))
			1: source.connect(name, func(a): note.call([a]))
			2: source.connect(name, func(a, b): note.call([a, b]))
			3: source.connect(name, func(a, b, c): note.call([a, b, c]))
			4: source.connect(name, func(a, b, c, d): note.call([a, b, c, d]))
			_: source.connect(name, func(a, b, c, d, e): note.call([a, b, c, d, e]))


func _snapshot(game: Node, made: Array, log: Array) -> Dictionary:
	var out := {}
	var player = game.player
	_dump("run", game.run, out)
	_dump("player", player, out)
	_dump("state", player.state, out)
	_dump("kit", player.kit, out)
	_dump("chain", player.chain, out)
	_dump("redline", player.redline, out)
	_dump("rigid", player.body(), out)
	out["ball.pending_velocity"] = _plain(player.body().get("_pending_velocity"))
	out["ball.pending_position"] = _plain(player.body().get("_pending_position"))
	out["ball.velocity"] = _plain(player.body().linear_velocity)
	for enemy in made:
		if enemy != null:
			_dump("enemy " + _label(enemy), enemy, out)
			out["enemy %s.valid" % _label(enemy)] = is_instance_valid(enemy)
			if is_instance_valid(enemy):
				out["enemy %s.is_dead" % _label(enemy)] = enemy.is_dead()
				out["enemy %s.position" % _label(enemy)] = _plain(enemy.global_position)
	# The multiset of events, as sorted lines.
	var lines := log.map(func(row): return "%s %s" % [row[0], JSON.stringify(row[1])])
	var sorted := lines.duplicate()
	sorted.sort()
	out["events (multiset)"] = sorted
	return {"state": out, "events_in_order": lines}


# One fresh game, one arrival order. mode is "block" (see the top) or "bypass", the planted
# control: touches told in arrival order with no sort.
func _order(set: Array, order: Array, mode: String) -> Dictionary:
	var bypass := mode == "bypass"
	var game := await _boot()
	var made := _place(game, set, SEED)
	var player = game.player
	var ball: Node = player.body()
	var log := []
	_record_signals(game.events, "events", log)
	_record_signals(player, "player", log)
	for enemy in made:
		if enemy != null:
			_record_signals(enemy, "enemy", log)
	# One diagonal approach can meet both a hull ahead and a body underfoot.
	player.set_velocity_now(Vector3(30.0, -20.0 if "stomp" in set else -1.0, 0.0))
	var touches := order.filter(func(slot): return set[slot] in TOUCHES)
	var fake := FakeState.new()
	fake.origin = ball.global_position
	if not bypass:
		for slot in touches:
			fake.listed.append(made[slot])
		ball.set("_touching", {})
	# The ball's own signal, one per enemy it reports: proof the sorted path ran (review, 16 Nov).
	var reported := [0]
	if not bypass:
		ball.enemy_touched.connect(func(_enemy, _normal): reported[0] += 1)
	var told := false
	for slot in order:
		match set[slot]:
			"heavy", "kill", "soft", "stomp":
				if bypass:
					player.touch_body(made[slot])
				elif not told:
					told = true
					ball.call("_note_enemies", fake)
					ball.call("_on_body_entered", made[touches[0]])
			"hit":
				made[slot].hit_player.emit(40.0, Vector3(-2.0, 0.0, 0.0))
			"pickup":
				game.run.add_scrap(7, ball.global_position)
				game.run.add_cogs(2)
			"hazard":
				game.run.damage(35.0, "hazard")
	var snap := _snapshot(game, made, log)
	snap["reported"] = reported[0]
	snap["touches"] = touches.size()
	game.queue_free()
	await physics_frame
	return snap


func _diff(a: Dictionary, b: Dictionary) -> Array:
	var out := []
	var keys := {}
	for key in a:
		keys[key] = true
	for key in b:
		keys[key] = true
	for key in keys:
		if not a.has(key) or not b.has(key) or str(a[key]) != str(b[key]):
			var one = a.get(key, "<absent>")
			var other = b.get(key, "<absent>")
			if one is Array and other is Array:
				# Only the lines that one of the two lacks.
				var shared: Array = one.filter(func(line): return line in other)
				one = one.filter(func(line): return not line in shared)
				other = other.filter(func(line): return not line in shared)
			out.append("%s: %s vs %s" % [key, str(one).left(240), str(other).left(240)])
	out.sort()
	return out


# Does a machine's hit land while the ball still has the speed its touches will take?
func _hit_first(kinds: Array, order: Array) -> bool:
	for slot: int in order:
		if kinds[slot] in TOUCHES:
			return false
		if kinds[slot] == "hit":
			return true
	return false


# Runs ahead of every other node's physics step and notes the step it ran in.
class FirstInStep extends Node:
	var ran_in := -1

	func _init() -> void:
		process_physics_priority = -1000000

	func _physics_process(_delta: float) -> void:
		ran_in = Engine.get_physics_frames()


# Real physics, nothing faked: when the ball meets a machine, no node has had its physics step yet.
func _crash_comes_first() -> void:
	var game := await _boot()
	var first := FirstInStep.new()
	root.add_child(first)
	var made := _place(game, ["heavy"], SEED)
	var rows := []
	var ball: PlayerBall = game.get("player")
	var rigid: RigidBall = ball.body()
	var _met := rigid.enemy_touched.connect(func(enemy: Node3D, _normal: Vector3) -> void:
		if enemy == made[0]:
			rows.append([Engine.get_physics_frames(), first.ran_in]))
	await physics_frame
	ball.set_velocity_now(Vector3(30.0, 0.0, 0.0))
	for i in 30:
		await physics_frame
	var late := rows.filter(func(row: Array) -> bool: return int(row[1]) != int(row[0]) - 1)
	_check("a crash is told before any machine's step", not rows.is_empty() and late.is_empty(), "%d touches, [step, last step a node ran]: %s" % [rows.size(), str(rows.slice(0, 4))])
	first.queue_free()
	game.queue_free()
	await physics_frame


# Every order of `set` against the first on its side of the hit's line; returns how many ran and the findings.
func _all_orders(set: Array, mode: String) -> Dictionary:
	var bypass := mode == "bypass"
	var indexes := []
	for i in set.size():
		indexes.append(i)
	var orders := _permutations(indexes)
	var firsts := {}
	var findings := []
	var list_differs := 0
	var ran := 0
	for order in orders:
		var snap := await _order(set, order, mode)
		ran += 1
		_runs += 1
		if not bypass and snap["reported"] != snap["touches"]:
			findings.append([order, ["the ball reported %d of %d touches" % [snap["reported"], snap["touches"]]]])
		var side := _hit_first(set, order)
		if not firsts.has(side):
			firsts[side] = snap
			continue
		var first: Dictionary = firsts[side]
		var diff := _diff(first["state"], snap["state"])
		if str(first["events_in_order"]) != str(snap["events_in_order"]):
			list_differs += 1
		if not diff.is_empty():
			findings.append([order, diff])
	return {"ran": ran, "expected": orders.size(), "findings": findings, "list_differs": list_differs, "firsts": firsts}


# Two games run through the SAME order first: what differs there would say nothing about the order.
func _same_order_twice() -> void:
	var probe_order := [0, 1, 2, 3]
	var a := await _order(HIT_SET, probe_order, "block")
	var b := await _order(HIT_SET, probe_order, "block")
	var differ_alone := _diff(a["state"], b["state"])
	_check("determinism: same order twice, every field agrees", a["state"].size() > 100 and differ_alone.is_empty(), "%d keys, %d differ: %s" % [a["state"].size(), differ_alone.size(), str(differ_alone)])


func _controls() -> int:
	# Planted control: no sort. At least one set must show an order-dependent state.
	var control_hits := 0
	var control_ran := 0
	for set in CONTROL_SETS:
		var result := await _all_orders(set, "bypass")
		control_ran += result["ran"]
		control_hits += result["findings"].size()
		print("control (no sort) %s: %d of %d orders differ; e.g. %s" % ["+".join(set), result["findings"].size(), result["ran"], str(result["findings"][0] if not result["findings"].is_empty() else [])])
	_check("planted control fails the comparison", control_ran > 0 and control_hits > 0, "%d of %d unsorted orders differ" % [control_hits, control_ran])

	# A real, documented dependence the comparison must be able to see.
	var known := await _all_orders(KNOWN_PAIR, "block")
	var named: String = known["findings"][0][1][0] if not known["findings"].is_empty() else "none"
	_check("known dependence seen: pickup then hazard", known["ran"] == 2 and not known["findings"].is_empty() and str(known["findings"][0][1]).contains("run.hp"), "differs in %s" % named.left(80))
	return control_hits


func _run() -> void:
	if _groundwork:
		await _same_order_twice()

	if _plant:
		# The planted fault: the sort bypassed on the checks that carry the claim. They must fail.
		var planted_differ := 0
		for set in CONTROL_SETS:
			var result := await _all_orders(set, "bypass")
			planted_differ += result["findings"].size()
			_same_state_check("planted no sort", set, result)
		print("PLANT %s" % JSON.stringify({"switch": "CONTACT_PLANT=nosort", "sets": CONTROL_SETS.size(), "orders_differ": planted_differ}))
		print("%s: %s" % [_suite, "PASS" if _failures == 0 else "FAIL (%d)" % _failures])
		quit(1 if _failures > 0 else 0)
		return

	if _groundwork:
		await _crash_comes_first()
	var total_expected := 0
	var total_ran := 0
	var differ := 0
	for set in _sets:
		var result := await _all_orders(set, "block")
		total_expected += result["expected"]
		total_ran += result["ran"]
		differ += result["findings"].size()
		_same_state_check("block", set, result)
		if "hit" in set:
			var crash: Dictionary = result["firsts"][false]["state"]
			var hit: Dictionary = result["firsts"][true]["state"]
			_check("speed is armour until the crash takes it", crash["run.hp"] < hit["run.hp"], "hull %s with the crash first, %s with the hit first" % [crash["run.hp"], hit["run.hp"]])
		print("note: %s event lists in raw order differ in %d of %d orders" % ["+".join(set), result["list_differs"], result["ran"]])
	_check("orders ran", total_ran == _orders and total_expected == _orders, "%d orders of %d expected" % [total_ran, _orders])

	var control_hits := 0
	if _groundwork:
		control_hits = await _controls()

	print("SUMMARY %s" % JSON.stringify({"orders": total_ran, "pinned": _orders, "sets": _sets.size(), "differ": differ, "control_differ": control_hits, "excluded": "a pickup with any damage in the same tick"}))
	print("%s: %s" % [_suite, "PASS" if _failures == 0 else "FAIL (%d)" % _failures])
	quit(1 if _failures > 0 else 0)


func _same_state_check(mode: String, set: Array, result: Dictionary) -> void:
	var detail := "%d orders ran, %d differ from the first" % [result["ran"], result["findings"].size()]
	if not result["findings"].is_empty():
		var worst: Array = result["findings"][0]
		detail += "; first differing order %s, fields: %s" % [str(worst[0]), str(worst[1].slice(0, 6))]
	_check("same state %s: %s" % [mode, "+".join(set)], result["findings"].is_empty() and result["ran"] == result["expected"], detail)
