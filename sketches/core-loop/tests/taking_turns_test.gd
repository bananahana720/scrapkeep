# smoke: solo timeout=600s fixed-fps=360
extends SceneTree

# A pack takes turns. One goes down on its haunches, its mark appears where the ball will be and stays there,
# and the others wait until the ball has answered it. So a pack never has more than two marks on the ground.
# Whoever rams the one that is about to strike stops its blow, the others jolt, and nobody starts another until
# that has been felt. A ball that turns out of a mark rolls by before anybody starts again. The order comes from the run's seed and differs from one try to the next.
# A ball that rolls round the pack is not left alone: one of them cuts the corner.
# --only=60, 90, 120, ram, round, answer or order runs one part, --row=run_down, shield_wall or trio one pack,
# --turn=0 to 5 one roll of the answer part.
# Whoever means to jump out of a fast ball's way never opens, so a pack does not wait for a blow that will not come.
# PLANT --plant-nobody-waits -> [60 Hz, trio: never more than two marks at once]
# PLANT --plant-moving-mark -> [60 Hz, run_down: a mark stays where it appeared]
# PLANT --plant-no-crouch -> [60 Hz, run_down: a chaser is down for 0.3 s before its mark]
# PLANT --plant-no-pause -> [a stopped blow buys 0.4 s without another]
# PLANT --plant-forgets-the-answer -> [trio: whoever turns out of a mark gets by without another]
# PLANT --plant-by-heart -> [another try gets another order]
# PLANT --plant-nobody-cuts -> [a ball that rolls round the pack is run at within 6 s]
# PLANT --plant-dodger-opens -> [run_down: somebody runs at a ball that rolls through its middle]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const PackMind := preload("res://src/combat/pack_mind.gd")
const SideStep := preload("res://src/combat/side_step.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

# Out of everybody's reach: nearer, whoever reaches furthest starts at a ball that was never seen coming.
const RUN_UP := 78.0
const PACE := 20.0
# A player sees the mark, then turns this far.
const SEES_S := 0.3
const TURN_DEG := 25.0
# Until then the turn has not carried the ball far enough to tell.
const NOTICES_S := 0.1
const WARNS := ["windup", "warn"]
# Of five balls through the middle, this many meet more than a shell.
const MET := 4
# A ball that rolls round the pack: how far from its middle, how fast, for how long, and when somebody has to be there.
const ROUND_M := 16.0
const ROUND_MPS := 14.0
const ROUND_S := 20.0
const ROUND_GAP_S := 6.0


# Jumps aside as ever, but does not tell the pack beforehand.
class NeverSays extends SideStep:
	var _watching := false

	func means_to(unit: Node3D, target, radius: float) -> bool:
		return _watching and super(unit, target, radius)

	func watches(unit: Node3D, target, radius: float) -> bool:
		_watching = true
		var does := super(unit, target, radius)
		_watching = false
		return does


var _t := T.new("taking_turns_test")
var _game
var _yard
# Parts begun and not ended: a script error ends one in the middle, and nothing else would tell.
var _begun := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var hz_before := Engine.physics_ticks_per_second
	for row in ["run_down", "shield_wall", "trio"]:
		if not _asked(row, "--row="):
			continue
		await _open(row)
		for hz in [60, 90, 120]:
			if _asked(str(hz)):
				Engine.physics_ticks_per_second = hz
				_begun += 1
				await _rolls(row, hz)
		Engine.physics_ticks_per_second = hz_before
		if _asked("order"):
			_begun += 1
			await _order(row)
		if _asked("answer"):
			_begun += 1
			await _answer(row)
		if row == "run_down" and _asked("ram"):
			_begun += 1
			await _ram()
		if row == "run_down" and _asked("round"):
			_begun += 1
			await _round()
		_game.free()
		await process_frame
	_t.eq("every part ran to its end", _begun, 0)
	quit(_t.verdict())


# A lobber has no name for what it does.
static func _state(enemy: Node3D) -> String:
	return enemy.state_name() if enemy.has_method("state_name") else ""


func _asked(part: String, flag := "--only=") -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return arg.trim_prefix(flag) == part
	return true


func _open(row: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.YARD_TABLE
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	_yard = Yard.hook(_game, row)
	_game.player.source = Intent.Scripted.new()


func _again(retries: int) -> Array:
	_yard.pack.clear()
	_game.flow.retry_stage()
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(9999.0)
	# Everybody rests a moment after arriving. The ball waits out of reach until then: a stage starts it rolling.
	_game.player.reset_to(_game.ctx.terrain.drop_point(YardMap.MIDDLE.x, YardMap.MIDDLE.y - RUN_UP, 1.0))
	for i in roundi(1.6 * Engine.physics_ticks_per_second):
		_game.player.set_velocity_now(Vector3(0.0, _game.player.state.velocity.y, 0.0))
		await physics_frame
	PackMind.begin_stage(7, 1, retries)
	SideStep.begin_stage(7, 1, retries)
	return _yard.pack.duplicate()


# Straight through the middle of the pack at one pace. Hands back who warned when, and what the marks did.
func _roll(retries: int, side := 0.0) -> Dictionary:
	var pack := await _again(retries)
	if T.plant_active("--plant-nobody-waits"):
		for i in pack.size():
			pack[i].set_meta(AttackBudget.PACK_META, 100 + i)
	if T.plant_active("--plant-dodger-opens"):
		for enemy in pack.filter(func(who): return "aside" in who):
			enemy.aside = NeverSays.new()
	var out := {"most": 0, "moved": 0.0, "low": INF, "order": []}
	var hz := Engine.physics_ticks_per_second
	_game.player.reset_to(_game.ctx.terrain.drop_point(YardMap.MIDDLE.x + side, YardMap.MIDDLE.y - RUN_UP, 1.0), Vector3.BACK * PACE)
	var marks := {}
	var low := {}
	var warned := {}
	for enemy in pack:
		if enemy.has_signal("fired"):
			enemy.fired.connect(func(_origin, _landing, _flight): out.order.append("%s %d" % [enemy.kind, pack.find(enemy)]))
	for i in roundi(6.5 * hz):
		if _game.player.ball_position().z < YardMap.MIDDLE.y + 20.0:
			_game.player.set_velocity_now(Vector3(0.0, _game.player.state.velocity.y, PACE))
		await physics_frame
		var down := 0
		for enemy in pack:
			if not is_instance_valid(enemy) or enemy.is_dead():
				continue
			var id: int = enemy.get_instance_id()
			var state := _state(enemy)
			if T.plant_active("--plant-no-crouch") and "aside" in enemy:
				enemy.aside.gather = 0.0
			if state == "gather":
				low[id] = int(low.get(id, 0)) + 1
			var starts: bool = state in WARNS
			if starts and not warned.get(id, false):
				out.order.append("%s %d" % [enemy.kind, pack.find(enemy)])
				if enemy.kind == "chaser":
					out.low = minf(out.low, int(low.get(id, 0)) / float(hz))
				low.erase(id)
			warned[id] = starts
			var mark: Node3D = enemy.telegraph()
			if mark == null:
				marks.erase(id)
				continue
			down += 1
			if T.plant_active("--plant-moving-mark"):
				mark.center += Vector3.RIGHT * 0.05
			if starts:
				var was: Vector3 = marks.get_or_add(id, mark.center)
				out.moved = maxf(out.moved, was.distance_to(mark.center))
		out.most = maxi(out.most, down)
	return out


func _rolls(row: String, hz: int) -> void:
	var most := 0
	var moved := 0.0
	var low := INF
	var blows := 0
	for i in 3:
		var did := await _roll(i, (i - 1) * 4.0)
		print("taking_turns %s, %d Hz: %s, marks %d, moved %.2f m, down for %.2f s" % [row, hz, did.order, did.most, did.moved, did.low])
		most = maxi(most, did.most)
		moved = maxf(moved, did.moved)
		low = minf(low, did.low)
		blows += did.order.size()
	var label := "%d Hz, %s: " % [hz, row]
	_t.check(label + "somebody strikes at a ball that rolls through", blows >= 3, "%d blows" % blows)
	_t.check(label + "never more than two marks at once", most <= AttackBudget.MARKS_OF_A_PACK, "%d" % most)
	_t.check(label + "a mark stays where it appeared", moved < 0.01, "%.2f m" % moved)
	if row != "trio":
		_t.check(label + "a chaser is down for 0.3 s before its mark", low > 0.28, "%.2f s" % low)
	_begun -= 1


func _order(row: String) -> void:
	var orders := []
	for retries in [0, 0, 1, 2, 3]:
		orders.append((await _roll(0 if T.plant_active("--plant-by-heart") else retries)).order)
	print("taking_turns %s orders: %s" % [row, orders])
	var met := orders.filter(func(order): return order.any(func(who): return not who.begins_with("lobber"))).size()
	_t.check(row + ": somebody runs at a ball that rolls through its middle", met >= MET, "in %d of %d rolls" % [met, orders.size()])
	_t.eq(row + ": the same try gets the same order", orders[0], orders[1])
	_t.check(row + ": another try gets another order", orders.slice(2).any(func(order): return order != orders[0]), str(orders))
	if row == "run_down":
		var openers := orders.slice(1).map(func(order): return order.filter(func(who): return not who.begins_with("lobber")).slice(0, 1))
		_t.check(row + ": no try begins with the opener of the one before", range(1, openers.size()).all(func(i): return openers[i] != openers[i - 1]), str(openers))
	_begun -= 1


# The ball turns away from the first mark. Whoever started before the turn may finish, nobody else starts until it is past them all.
func _answer(row: String) -> void:
	var answered := 0
	var more: Array[String] = []
	var turns := range(6).filter(func(turn): return _asked(str(turn), "--turn="))
	for turn in turns:
		var pack := await _again(turn)
		var hz := Engine.physics_ticks_per_second
		_game.player.reset_to(_game.ctx.terrain.drop_point(YardMap.MIDDLE.x + (turn % 3 - 1) * 4.0, YardMap.MIDDLE.y - RUN_UP, 1.0), Vector3.BACK * PACE)
		var way := Vector3.BACK
		var turned := way
		var seen := {}
		var turns_at := -1
		# A shell on its way is a mark as well.
		var shells := [0]
		for enemy in pack:
			if enemy.has_signal("fired"):
				enemy.fired.connect(func(_origin, _landing, _flight): shells[0] += 1)
		for i in 8 * hz:
			var ball: Vector3 = _game.player.ball_position()
			var living := pack.filter(func(enemy): return is_instance_valid(enemy) and not enemy.is_dead())
			if turns_at >= 0 and i > turns_at and not living.any(func(enemy): return way.dot(enemy.global_position - ball) > 0.0):
				break
			if i == turns_at:
				answered += 1
				way = turned
				# Once: a pack that forgets every step never gets as far as a bid.
				if T.plant_active("--plant-forgets-the-answer"):
					PackMind.forget_all()
			_game.player.set_velocity_now(way * PACE + Vector3.UP * _game.player.state.velocity.y)
			await physics_frame
			for enemy in living:
				if not is_instance_valid(enemy):
					continue
				if turns_at < 0 and shells[0] > 0 and enemy.has_signal("fired"):
					turns_at = i + roundi(SEES_S * hz)
					turned = way.rotated(Vector3.UP, signf(way.cross(Vector3.UP).dot(enemy.global_position - ball) + 0.001) * deg_to_rad(TURN_DEG))
				if not _state(enemy) in WARNS + ["gather"]:
					continue
				var starts := not seen.has(enemy)
				seen[enemy] = true
				if turns_at < 0 and _state(enemy) in WARNS:
					turns_at = i + roundi(SEES_S * hz)
					var right := way.cross(Vector3.UP)
					turned = way.rotated(Vector3.UP, signf(right.dot(enemy.global_position - ball) + 0.001) * deg_to_rad(TURN_DEG))
				elif starts and turns_at >= 0 and i > turns_at + roundi(NOTICES_S * hz):
					more.append("%s %.2f s after the turn" % [enemy.kind, (i - turns_at) / float(hz)])
	print("taking_turns %s, answered %d: %s" % [row, answered, more])
	_t.eq(row + ": every roll had a mark to answer", answered, turns.size())
	_t.check(row + ": whoever turns out of a mark gets by without another", more.is_empty(), str(more))
	_begun -= 1


func _round() -> void:
	PackMind.sends_one = not T.plant_active("--plant-nobody-cuts")
	var hz := Engine.physics_ticks_per_second
	var longest := 0.0
	for turn in 2:
		var pack := await _again(turn)
		_game.player.reset_to(_game.ctx.terrain.drop_point(YardMap.MIDDLE.x, YardMap.MIDDLE.y - ROUND_M, 1.0))
		var runs := []
		var was := {}
		var last := 0.0
		for i in roundi(ROUND_S * hz):
			var ball: Vector3 = _game.player.ball_position()
			var out := Vector3(ball.x - YardMap.MIDDLE.x, 0.0, ball.z - YardMap.MIDDLE.y)
			# Back to the ring when something has pushed it off.
			var way := out.normalized().cross(Vector3.UP) + out.normalized() * clampf((ROUND_M - out.length()) * 0.3, -1.0, 1.0)
			_game.player.set_velocity_now(way.normalized() * ROUND_MPS + Vector3.UP * _game.player.state.velocity.y)
			await physics_frame
			for enemy in pack:
				if not is_instance_valid(enemy) or enemy.is_dead():
					continue
				var starts: bool = _state(enemy) in WARNS
				if starts and not was.get(enemy.get_instance_id(), false):
					longest = maxf(longest, i / float(hz) - last)
					last = i / float(hz)
					runs.append("%.1f %s" % [last, enemy.kind])
				was[enemy.get_instance_id()] = starts
		longest = maxf(longest, ROUND_S - last)
		print("taking_turns round the pack, try %d: %s" % [turn, runs])
	PackMind.sends_one = true
	_t.check("a ball that rolls round the pack is run at within 6 s", longest <= ROUND_GAP_S, "longest wait %.1f s" % longest)
	_begun -= 1


# A slow ball drives into the chaser that has just gone down.
func _ram() -> void:
	var stopped := 0
	var soonest := INF
	var jolted := {}
	for turn in 4:
		var pack := await _again(turn)
		var hz := Engine.physics_ticks_per_second
		_game.player.reset_to(_game.ctx.terrain.drop_point(YardMap.MIDDLE.x, YardMap.MIDDLE.y - 9.0, 1.0), Vector3.BACK * 6.0)
		var hit: Node3D = null
		var at := 0
		var struck_back := false
		for i in 8 * hz:
			await physics_frame
			if hit == null:
				for enemy in pack:
					if is_instance_valid(enemy) and not enemy.is_dead() and _state(enemy) == "gather":
						hit = enemy
				if hit != null:
					_game.combat.strike(hit, "ram", 6.0)
					at = i
					if T.plant_active("--plant-no-pause"):
						PackMind.forget_all()
				continue
			for enemy in pack:
				if is_instance_valid(enemy) and enemy != hit and enemy.reaction_pivot != null and enemy.reaction_pivot.basis.get_euler().length() > deg_to_rad(8.0):
					jolted[enemy.get_instance_id()] = true
			struck_back = struck_back or (i < at + hz and is_instance_valid(hit) and not hit.is_dead() and hit.telegraph() != null)
			var next := pack.any(func(enemy): return is_instance_valid(enemy) and not enemy.is_dead() and enemy != hit and _state(enemy) in WARNS + ["gather"])
			if next:
				soonest = minf(soonest, (i - at) / float(hz))
				break
		stopped += int(hit != null and not struck_back)
	_t.check("a ram on the one that is down takes its blow away", stopped == 4, "%d of 4" % stopped)
	_t.check("a stopped blow buys 0.4 s without another", soonest >= PackMind.FELT_S - 0.02 and soonest < 3.0, "%.2f s" % soonest)
	_t.check("and the others jolt", jolted.size() >= 4, "%d" % jolted.size())
	_begun -= 1
