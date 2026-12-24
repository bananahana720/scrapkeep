extends RefCounted

# Rolls a ball at machines on the yard's flat ground and writes down every blow: did it find the ball, and if not,
# how far off it fell, how early or late, and on which side. tools/hit_table.gd prints it, hits_a_ball_test judges it.
#
# Several stations stand along the ball's way, each a pack of its own that wakes as the ball comes near.
# The ball keeps its speed and its line or circle, whatever pushes it. With an answer it reads the first warning it
# sees and presses a player's keys, and the ball's own rules do the rest. Once that blow has fallen it is set back on
# its line, and nothing the blow leaves behind counts any more.

const PackMuster := preload("res://src/combat/pack_muster.gd")
const PackMind := preload("res://src/combat/pack_mind.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const SideStep := preload("res://src/combat/side_step.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Redline := preload("res://src/combat/redline.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Intent := preload("res://src/movement/intent.gd")
const Chaser := preload("res://src/combat/chaser.gd")

# "beside": metres between the ball's way and the machine when it rolls past. "body": the speed at which the blow
# runs along its lane, 0 where the whole mark strikes at once.
# "ramp": a ball that rolls rides up it unharmed, and only what throws the ball counts as a hit.
# "won_by": this counter of the machine goes up when a rolling ball meets its blow and takes the machine or its pile
# along. That is no hit either. Only a slow ball is hurt by it.
const KINDS := {
	"chaser": {"pack": ["chaser", "chaser", "chaser"], "beside": 5.0, "body": 32.35},
	"lobber": {"pack": ["lobber"], "beside": 8.0, "body": 0.0},
	"ramp_flipper": {"pack": ["ramp_flipper"], "beside": 9.0, "body": 0.0, "ramp": true},
	"plated_brute": {"pack": ["plated_brute"], "beside": 4.0, "body": 24.0},
	"hooker": {"pack": ["hooker"], "beside": 9.0, "body": 0.0, "won_by": "towed"},
	"mag_trapper": {"pack": ["mag_trapper"], "beside": 9.0, "body": 0.0, "won_by": "piles_taken"},
}
const LINE_Z := -85.0
const FROM_X := -140.0
const STATIONS := 4
const FIRST_M := 62.0
const EVERY_M := 55.0
const ALONG_M := 45.0
# A slow ball passes fewer stations, so that no roll takes much longer than this.
const ROLL_S := 14.0
const PACK_SPREAD := 6.0
const WAKE_M := 60.0
const LEFT_BEHIND_M := 45.0
# Where the ball waits while the machines arrive: out of everybody's reach.
const AWAY := Vector2(150.0, -150.0)
const ARRIVE_S := 2.2
# A steady turn: this many radians a second.
const TURN := 0.6
# A ball steered by hand: it turns to a new heading, at most this far off its way, rolls straight for a while and turns again.
const HAND_DEG := 40.0
const HAND_TURN := 1.0
const HAND_EASE_S := 0.15
const HAND_STRAIGHT_S := Vector2(0.4, 1.6)
# A player sees the mark, then holds the keys until the blow has fallen: to one side, back with the brake, or one press
# of boost or jump. The jump is timed: this long before the blow falls, so that the ball is at its highest then.
const SEES_S := 0.2
const JUMPS_BEFORE_S := 0.5
const ANSWERS := ["turns", "brakes", "boosts", "jumps"]
const SIDE_META := "hit_rig_side"
# From this part of an ordinary hit of the stage on, a blow counts as a lot and is heard as one.
const LOT_FROM := 0.45
const OVER_S := 0.4
const SHORT_S := 0.7
const LANE_STEP := 0.5
# A ball that crawls meets one pack, near and for a while. It starts this far before the first station.
const CRAWL_FROM_M := 24.0
const CRAWL_S := 20.0
# A ball that stands is this far from the pack's place instead.
const STANDS_M := 12.0
# After a blow has landed the ball is let go for this long, to see where it throws it.
const THROWN_S := 1.0
# Health at the start of a roll: no pack takes it all, and a tenth of it, which the ball's own heat costs, is no scripted kill.
const HEALTH := 9000.0

# Planted faults for the test: nobody sees the ball turn, a mark that has appeared goes on aiming at the ball, a
# lunge takes no notice of a ball that has sped up, it lets every fast ball off, its mark stays when it is called off, or
# the magnet's disc lands only as far ahead of the ball as it rolls in SHORT_S.
var blind_to_turns := false
var marks_follow := false
var blind_to_speed := false
var lets_fast_off := false
var marks_stay := false
var magnet_aims_short := false
# One of the crew instead of a leader, which is bigger and draws a bigger mark.
var crew := false
# Which stage's rules the machines and the hits follow.
var stage := 1
# What all rolls since the last clear() of it came to: packs met, seconds rolled, blows that cost something, health
# lost, how many ordinary blows on a ball at speed took no health, little or a lot, and `refused`: ticks in which the
# run let no blow count, which makes the health worthless.
var took := {}
# Lets the ball fly after each blow that lands and writes down where it went. Only for a ball that rolls straight.
var lets_fly := false
var throws: Array[Dictionary] = []
var game
var _hz := 90
var _tick := 0
var _tries := 0
var _track: Array[Vector3] = []
var _ways: Array[Vector3] = []
var _blows: Array[Dictionary] = []
var _open := {}
var _hurt := 0.0
var _hand := {}
var _flying := {}
var _rng := RandomNumberGenerator.new()


func _init(game_ref) -> void:
	game = game_ref
	game.player.source = Intent.Scripted.new()
	# The ball's own shell cooks off when it is held at a high speed. That is no machine's blow.
	game.events.player_hit.connect(func(amount, source): _hurt += 0.0 if source == Redline.COOK_OFF_SOURCE else amount)
	game.events.enemy_struck.connect(func(enemy, kind, _force): _rammed(enemy, kind))
	game.events.player_blow.connect(func(blow): _pays(blow))
	game.events.blow_glanced.connect(func(_from): _notes("nothing"))


# Every blow of one roll. `path` is past, at, turn, hand or crawl. `answer` is empty or one of ANSWERS.
func roll(kind: String, path: String, pace: float, answer := "") -> Array:
	var spec: Dictionary = KINDS[kind]
	var tree: SceneTree = game.get_tree()
	_hz = Engine.physics_ticks_per_second
	_tries += 1
	_tick = 0
	_hurt = 0.0
	_track.clear()
	_ways.clear()
	_blows = []
	_open = {}
	_flying = {}
	_hand = {"yaw": 0.0, "turn": 0.0, "to": 0.0, "rest": 0.0}
	_rng.seed = hash([_tries, "hand"])
	await _clear(tree)
	var spin := 1.0 if _tries % 2 == 0 else -1.0
	var ring := pace / TURN
	var way := func(s: float) -> Array:
		if path != "turn":
			return [Vector3(FROM_X + s, 0.0, LINE_Z), Vector3.RIGHT]
		var a := s / ring * spin
		return [Vector3(cos(a), 0.0, sin(a)) * ring + Vector3(0.0, 0.0, LINE_Z), Vector3(-sin(a), 0.0, cos(a)) * spin]
	var stations := clampi(int((ROLL_S * pace - FIRST_M) / EVERY_M) + 1, 2, STATIONS) if path != "turn" else clampi(int(TAU * ring / EVERY_M), 1, STATIONS)
	if path == "crawl":
		stations = 1
	var beside: float = 0.0 if path == "at" else float(spec.beside)
	var units := await _stand(tree, spec, stations, way, beside, path, TAU * ring)
	game.run.stage = stage
	_bare_ball_in_an_unfinished_stage()
	PackPressure.reset_for_tests()
	PackMind.begin_stage(7, 1, _tries)
	SideStep.begin_stage(7, 1, _tries)
	AttackBudget.reset_tree(tree)
	var player = game.player
	var start: Array = way.call(FIRST_M - (CRAWL_FROM_M if pace > 0.0 else STANDS_M) if path == "crawl" else 0.0)
	player.reset_to(game.ctx.terrain.drop_point(start[0].x, start[0].z, 1.0), start[1] * pace)
	var heading: Vector3 = start[1]
	var speed := pace
	var answering := {}
	var answers := 0
	var steps := roundi(CRAWL_S * _hz) if path == "crawl" else roundi(((FIRST_M + (stations - 1) * EVERY_M + ALONG_M) / pace if path != "turn" else ROLL_S) * _hz)
	while _tick < steps or (_open.size() > 0 and _tick < steps + 3 * _hz):
		var ball: Vector3 = player.ball_position()
		var s := ball.x - FROM_X if path != "turn" else speed * _tick / _hz
		if answering.is_empty():
			var back := _back_on_the_way(ball, path, ring, spin)
			heading = back
			speed = pace
			if path == "hand":
				heading = _steer_by_hand()
		else:
			if _is_over(answering.blow):
				answering.blow.closed = true
				answering = {}
				player.source.hold = {}
				player.reset_to(game.ctx.terrain.drop_point(ball.x, LINE_Z, 1.0), Vector3.RIGHT * pace)
				PackPressure.reset_for_tests()
				for id in _open:
					_open[id].mixed = true
				heading = Vector3.RIGHT
				speed = pace
		if not _flying.is_empty():
			_fly(pace)
		elif answering.is_empty() or _tick < int(answering.from):
			player.set_velocity_now(heading * speed + Vector3.UP * player.state.velocity.y)
		else:
			_press(answer, answering)
			heading = player.planar_velocity().normalized()
			speed = player.planar_velocity().length()
		if blind_to_turns:
			PackPressure.reset_for_tests()
		if blind_to_speed or lets_fast_off:
			for unit in units:
				if is_instance_valid(unit.body) and unit.body.get("read_pace") != null:
					unit.body.read_pace = INF if blind_to_speed else 0.0
		if marks_follow:
			_slide_marks(units, heading * speed)
		_track.append(player.ball_position())
		_ways.append(heading)
		for unit in units:
			if is_instance_valid(unit.body) and path != "turn":
				unit.body.set_physics_process(float(unit.s) - s < _wakes_at(kind))
				if s - float(unit.s) > LEFT_BEHIND_M and kind != "lobber" and unit.body.telegraph() == null:
					unit.body.queue_free()
		await tree.physics_frame
		_tick += 1
		if game.run.shielded():
			took.refused = int(took.get("refused", 0)) + 1
		for unit in units:
			_watch(unit, spec, spin if path == "turn" else 0.0, pace)
			_watch_red(unit)
		if lets_fly and _flying.is_empty():
			for blow in _blows:
				if (blow.landed or blow.rode) and not blow.thrown and not blow.mixed:
					blow.thrown = true
					_flying = {"until": _tick + roundi(THROWN_S * _hz), "from": player.ball_position(), "way": heading, "pace": pace, "up": 0.0}
					break
		if answer != "" and answering.is_empty():
			for blow in _open.values():
				if not blow.mixed and blow.marked >= _tick - 1:
					answers += 1
					blow.toward = (answers + _tries) % 2 == 0
					answering = {"blow": blow, "from": _tick + roundi(SEES_S * _hz), "way": Vector3.BACK * float(blow.side) * (1.0 if blow.toward else -1.0),
						"pressed": false}
					blow.answered = true
					break
	player.source.hold = {}
	took.packs = int(took.get("packs", 0)) + stations
	took.seconds = float(took.get("seconds", 0.0)) + _tick / float(_hz)
	for blow in _blows:
		_measure(blow, spec)
	if not _blows.is_empty():
		_blows[0].hurt = _hurt
	return _blows.filter(func(blow): return blow.answered) if answer != "" else _blows


# A chaser's mark and whether it tells the truth. `called_off`: lunges that a ball which sped up has escaped for certain.
# `red_after_s`: the longest that its red, the machine's outline before the lens or the red wedge beside the ball that
# points at it was still to be seen after that.
# `unseen`: ticks in which a lunge could hit and showed nothing.
func _watch_red(unit: Dictionary) -> void:
	if not is_instance_valid(unit.body) or not unit.body is Chaser or unit.body.is_vaulting() or unit.body.telegraph() == null:
		return
	var mark: Node3D = unit.body.telegraph()
	var pace: float = game.player.planar_velocity().length()
	if unit.get("mark", 0) != mark.get_instance_id():
		unit.merge({"mark": mark.get_instance_id(), "read": pace, "most": pace, "off": false, "red": 0}, true)
	unit.most = maxf(unit.most, pace)
	if not unit.off and pace >= unit.read + Chaser.QUICKER:
		unit.off = true
		took.called_off = int(took.get("called_off", 0)) + 1
	if marks_stay and unit.off:
		mark.visible = true
	if unit.most < unit.read + Chaser.QUICKER - 0.5:
		took.unseen = int(took.get("unseen", 0)) + int(not mark.shows())
	elif unit.off and (mark.shows() or game.combat.near_lens.kept(unit.body).y > 0.0 or game.combat.near_miss.escape().get("source", Vector3.INF) == mark.center):
		unit.red += 1
		took.red_after_s = maxf(took.get("red_after_s", 0.0), unit.red / float(_hz))


# Scrap from beaten machines would pay half of the later blows. AWAY is where the yard's beacon stands: a ball that waits
# there between the rolls charges it, and once the gates are open no blow costs anything.
func _bare_ball_in_an_unfinished_stage() -> void:
	game.flow.beacon.duration = INF
	game.run.armor_mode = false
	game.run.set_max_hp(HEALTH)
	game.run.hp = HEALTH


# Nobody steers. How far it is then from where it would have rolled, how high it went and what speed it has left.
func _fly(pace: float) -> void:
	var ball: Vector3 = game.player.ball_position()
	_flying.up = maxf(_flying.up, ball.y - _flying.from.y)
	if _tick < int(_flying.until):
		return
	var off: Vector3 = ball - (_flying.from + _flying.way * pace * THROWN_S)
	throws.append({"side": absf(off.dot(_flying.way.cross(Vector3.UP))), "ahead": off.dot(_flying.way), "up": _flying.up,
		"speed": game.player.planar_velocity().length() - pace})
	_flying = {}
	game.player.reset_to(game.ctx.terrain.drop_point(ball.x, LINE_Z, 1.0), Vector3.RIGHT * pace)
	PackPressure.reset_for_tests()
	for id in _open:
		_open[id].mixed = true


func _pays(blow: Dictionary) -> void:
	if blow.source == Redline.COOK_OFF_SOURCE or blow.lost <= 0.0:
		return
	took.paid = int(took.get("paid", 0)) + 1
	took.health = float(took.get("health", 0.0)) + blow.hull
	# Speed is armour: this one met a ball fast enough to pay only a part.
	if not blow.marked and game.player.planar_velocity().length() >= DamageRule.ARMOUR_FROM * game.ctx.tuning.f("cruise"):
		var lot: float = LOT_FROM * DamageRule.ordinary(LandingBook.hit_share(game.run.stage))
		_notes("nothing" if blow.hull <= 0.0 else ("lot" if blow.hull >= lot else "little"))


func _notes(step: String) -> void:
	took[step] = int(took.get(step, 0)) + 1


static func count(blows: Array) -> Dictionary:
	var out := {"marks": blows.size(), "broken": 0, "back": 0, "landed": 0, "rode": 0, "fell": 0, "early": 0, "late": 0, "inner": 0, "outer": 0,
		"outside": 0.0, "seconds": 0.0, "share": 0.0, "hurt": 0.0}
	var off := []
	var late := []
	for blow in blows:
		out.hurt += blow.hurt
		if blow.rode and not blow.landed:
			out.rode += 1
			out.fell += 1
			continue
		if blow.landed:
			out.landed += 1
		elif blow.back:
			out.back += 1
		elif blow.struck < 0 or blow.rammed:
			out.broken += 1
			continue
		else:
			off.append(blow.outside)
			late.append(blow.seconds)
			out["early" if blow.seconds > 0.0 else "late"] += 1
			out["inner" if blow.inside > 0.0 else "outer"] += 1
		out.fell += 1
	out.share = 100.0 * out.landed / maxf(1.0, out.fell)
	out.outside = median(off)
	out.seconds = median(late)
	return out


static func line(blow: Dictionary) -> String:
	var what := "landed" if blow.landed else "rode it" if blow.rode else ("sent back" if blow.back else ("broken" if blow.struck < 0 or blow.rammed else "missed"))
	if blow.answered:
		what += " (%s it)" % ("towards" if blow.toward else "away from")
	return "%s, warned %.2f s, %.1f m outside, %+.2f s, ahead %+.1f m, inside %+.1f m, aim %.1f m from the ball" % [what, blow.warned, blow.outside,
		blow.seconds, blow.ahead, blow.inside, blow.aim]


static func median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	values.sort()
	return values[values.size() / 2]


static func _wakes_at(kind: String) -> float:
	return 90.0 if kind == "lobber" else WAKE_M


func _clear(tree: SceneTree) -> void:
	for group in ["enemy", "enemy_shot"]:
		for node in tree.get_nodes_in_group(group):
			node.queue_free()
	game.player.reset_to(game.ctx.terrain.drop_point(AWAY.x, AWAY.y, 1.0))
	await tree.physics_frame
	await tree.physics_frame


# Lets everybody arrive and rest, then puts them back on their spots.
func _stand(tree: SceneTree, spec: Dictionary, stations: int, way: Callable, beside: float, path: String, round_m: float) -> Array:
	var units := []
	for i in stations:
		var s: float = FIRST_M + i * EVERY_M if path != "turn" else (i + 0.5) * round_m / stations
		var at: Array = way.call(s)
		var along: Vector3 = at[1]
		# Every other station stands on the other side of the way.
		var spot: Vector3 = at[0] + along.cross(Vector3.UP) * beside * (1.0 if i % 2 == 0 else -1.0)
		var ranks: Array = [PackMuster.recruit(spec.pack[0])] if crew else PackMuster.ranks(spec.pack)
		for n in ranks.size():
			var to := spot + along * (n - (ranks.size() - 1) * 0.5) * PACK_SPREAD
			var point: Vector3 = game.ctx.terrain.drop_point(to.x, to.z, 2.4)
			var body: Node3D = PackMuster.send(game.ctx.spawner, ranks[n], point)
			body.set_meta(AttackBudget.PACK_META, i + 1)
			body.set_meta(SIDE_META, 1.0 if i % 2 == 0 else -1.0)
			var unit := {"body": body, "s": s, "spot": to, "was": ""}
			units.append(unit)
			body.hit_player.connect(func(_amount, _shove): _found(body))
			body.attack_phase.connect(func(facts): _strikes(body, facts, spec))
			if body.has_signal("fired"):
				body.fired.connect(func(_origin, landing, flight): _fires(body, landing, flight, path, spec))
	for i in roundi(ARRIVE_S * _hz):
		game.player.set_velocity_now(Vector3(0.0, game.player.state.velocity.y, 0.0))
		await tree.physics_frame
	# One can lose its life on arrival.
	units = units.filter(func(unit): return is_instance_valid(unit.body) and not unit.body.is_dead())
	if units.is_empty():
		push_error("hit_rig: nobody is left standing for %s" % path)
	for unit in units:
		unit.body.global_position = Vector3(unit.spot.x, unit.body.global_position.y, unit.spot.z)
	return units


func _back_on_the_way(ball: Vector3, path: String, ring: float, spin: float) -> Vector3:
	if path != "turn":
		return Vector3(1.0, 0.0, clampf((LINE_Z - ball.z) * 0.1, -0.2, 0.2)).normalized()
	var out := Vector3(ball.x, 0.0, ball.z - LINE_Z)
	var r := out.normalized()
	return (Vector3(-r.z, 0.0, r.x) * spin + r * clampf((ring - out.length()) * 0.1, -0.2, 0.2)).normalized()


# A mark that goes on aiming until the blow falls: it takes every change of the ball's way and pace along.
func _slide_marks(units: Array, motion: Vector3) -> void:
	for unit in units:
		if not is_instance_valid(unit.body) or not unit.has("blow") or unit.body.telegraph() == null:
			continue
		var tele: Node3D = unit.body.telegraph()
		# A lunge is steered to its end, a ring lies still once the blow has fallen.
		if unit.blow.struck >= 0 and tele.shape != Telegraph.Shape.LANE:
			continue
		var there: Vector3 = game.player.ball_position() + motion * (unit.body.strikes_in() if unit.body.has_method("strikes_in") else 0.0)
		if tele.shape == Telegraph.Shape.LANE:
			tele.dir = Vector3(there.x - tele.center.x, 0.0, there.z - tele.center.z).normalized()
		else:
			tele.center = Vector3(there.x, tele.center.y, there.z)


# The keys count from the camera, so the way is turned into its terms, wherever it looks.
func _press(answer: String, answering: Dictionary) -> void:
	var source = game.player.source
	if answer == "jumps" and not answering.pressed and _falls_in(answering.blow) > JUMPS_BEFORE_S:
		return
	var way: Vector3 = {"turns": answering.way, "brakes": Vector3.LEFT}.get(answer, Vector3.RIGHT)
	var basis: Basis = game.player.drive_basis
	source.hold = {"move": Vector2(way.dot(basis.x), -way.dot(basis.z)).limit_length(1.0), "brake_held": answer == "brakes",
		"jump_held": answer == "jumps", "shift_held": answer == "boosts"}
	if not answering.pressed:
		answering.pressed = true
		source.press = {"jump_pressed": answer == "jumps", "shift_pressed": answer == "boosts"}


func _falls_in(blow: Dictionary) -> float:
	if blow.struck >= 0:
		return (int(blow.struck) - _tick) / float(_hz)
	return blow.body.strikes_in() if is_instance_valid(blow.body) and blow.body.has_method("strikes_in") else 0.0


func _steer_by_hand() -> Vector3:
	var off: float = _hand.to - _hand.yaw
	var wants := signf(off) * HAND_TURN if absf(off) > 0.05 else 0.0
	_hand.turn = lerpf(_hand.turn, wants, 1.0 - exp(-1.0 / (HAND_EASE_S * _hz)))
	_hand.yaw += _hand.turn / _hz
	if wants == 0.0:
		_hand.rest -= 1.0 / _hz
		if _hand.rest <= 0.0:
			# To the other side of the way each time, so it does not leave the machines behind.
			_hand.to = deg_to_rad(HAND_DEG) * _rng.randf_range(0.3, 1.0) * (-1.0 if _hand.yaw > 0.0 else 1.0)
			_hand.rest = _rng.randf_range(HAND_STRAIGHT_S.x, HAND_STRAIGHT_S.y)
	return Vector3.RIGHT.rotated(Vector3.UP, _hand.yaw)


func _new_blow(body: Node3D, inside: float) -> Dictionary:
	var blow := {"body": body, "kind": body.kind, "marked": _tick, "struck": -1, "landed": false, "back": false, "answered": false, "mixed": false,
		"rammed": false, "rode": false, "closed": false, "thrown": false, "toward": false, "side": float(body.get_meta(SIDE_META, 1.0)),
		"inside_sign": inside, "outside": 0.0, "seconds": 0.0, "ahead": 0.0, "inside": 0.0, "warned": 0.0, "hurt": 0.0, "aim": 0.0,
		"over": false, "points": [], "reach": 0.0, "lane": false}
	_blows.append(blow)
	return blow


# What a machine with a mark of its own does: the mark appears, the blow falls or is broken off.
func _watch(unit: Dictionary, spec: Dictionary, turn: float, _pace: float) -> void:
	var body = unit.body
	if not is_instance_valid(body) or body.is_dead():
		if unit.has("blow"):
			unit.blow.over = true
			_open.erase(unit.id)
			unit.erase("blow")
		return
	var id: int = body.get_instance_id()
	unit.id = id
	var state: String = body.state_name() if body.has_method("state_name") else ""
	var warns := state in ["windup", "warn"]
	if warns and not unit.was in ["windup", "warn"] and body.telegraph() != null:
		var tele: Node3D = body.telegraph()
		if magnet_aims_short and body.kind == "mag_trapper":
			var short: Vector3 = game.player.ball_position() + game.player.planar_velocity() * SHORT_S
			tele.center = Vector3(short.x, tele.center.y, short.z)
		var blow := _new_blow(body, turn)
		blow.lane = tele.shape == Telegraph.Shape.LANE
		blow.reach = tele.width * 0.5 if blow.lane else tele.radius
		blow.points = [tele.center] if not blow.lane else range(0, int(tele.length / LANE_STEP) + 1).map(func(i): return tele.center + tele.dir * i * LANE_STEP)
		blow.aim = _flat_to(tele.center + tele.dir * tele.length * (0.5 if blow.lane else 0.0)).length()
		unit.blow = blow
		unit.won = body.get(spec.won_by) if spec.has("won_by") else 0
		_open[id] = blow
	if unit.has("blow"):
		if spec.has("won_by") and int(body.get(spec.won_by)) > int(unit.won):
			unit.blow.rode = true
		if state in ["lunge", "live"]:
			if unit.blow.struck < 0:
				unit.blow.struck = _tick - 1
		elif not warns:
			unit.blow.over = true
			unit.erase("blow")
			_open.erase(id)
	unit.was = state


# In the very tick the blow falls, before it can push the ball.
func _strikes(body: Node3D, facts: Dictionary, spec: Dictionary) -> void:
	if facts.phase != "strike" or not _open.has(body.get_instance_id()) or float(spec.body) > 0.0 or body.kind == "lobber" or spec.has("won_by"):
		return
	var tele: Node3D = body.telegraph()
	if tele != null and tele.contains(game.player.ball_position()):
		_open[body.get_instance_id()]["rode" if spec.get("ramp", false) else "landed"] = true


func _found(body: Node3D) -> void:
	var blow: Dictionary = _open.get(body.get_instance_id(), {})
	if not blow.is_empty() and not blow.closed and not blow.rammed:
		blow.landed = true


# A machine whose rush the ball rams down has not missed: the ball won.
func _rammed(enemy: Node3D, kind: String) -> void:
	var blow: Dictionary = _open.get(enemy.get_instance_id(), {})
	if kind == "ram" and not blow.is_empty() and blow.lane and not blow.landed:
		blow.rammed = true


func _fires(body: Node3D, landing: Vector3, flight: float, path: String, _spec: Dictionary) -> void:
	var blow := _new_blow(body, (1.0 if _tries % 2 == 0 else -1.0) if path == "turn" else 0.0)
	blow.struck = _tick + roundi(flight * _hz)
	blow.points = [landing]
	blow.aim = _flat_to(landing).length()
	var key := "%d_%d" % [body.get_instance_id(), _tick]
	_open[key] = blow
	for shell in game.get_tree().get_nodes_in_group("enemy_shot"):
		if shell.lobber == body and shell.landing.is_equal_approx(landing) and not shell.returned:
			blow.reach = shell.BLAST_RADIUS
			shell.exploded.connect(func(_at, _radius, hit):
				blow.landed = hit
				blow.back = shell.returned
				blow.over = true
				_open.erase(key))


func _flat_to(point: Vector3) -> Vector3:
	var off: Vector3 = point - game.player.ball_position()
	return Vector3(off.x, 0.0, off.z)


func _is_over(blow: Dictionary) -> bool:
	return blow.over or (blow.struck >= 0 and _tick > int(blow.struck) + roundi(OVER_S * _hz))


# Where ball and blow came nearest, and how that place lay to the ball then.
func _measure(blow: Dictionary, spec: Dictionary) -> void:
	if blow.struck < 0 or _track.is_empty():
		return
	blow.warned = (int(blow.struck) - int(blow.marked)) / float(_hz)
	var best := INF
	for i in blow.points.size():
		var runs: float = i * LANE_STEP / float(spec.body) if blow.lane and float(spec.body) > 0.0 else 0.0
		var tick: int = clampi(int(blow.struck) + roundi(runs * _hz), 0, _track.size() - 1)
		var off: Vector3 = blow.points[i] - _track[tick]
		off.y = 0.0
		if off.length() >= best:
			continue
		best = off.length()
		var heading: Vector3 = _ways[tick]
		var before: Vector3 = _track[maxi(0, tick - 1)]
		var speed := maxf(1.0, Vector2(_track[tick].x - before.x, _track[tick].z - before.z).length() * _hz)
		blow.ahead = off.dot(heading)
		blow.seconds = blow.ahead / speed
		blow.inside = off.dot(heading.cross(Vector3.UP)) * (float(blow.inside_sign) if blow.inside_sign != 0.0 else 1.0)
	blow.outside = maxf(0.0, best - float(blow.reach))
