extends SceneTree

# How often do the two blows of the Islands' Warden meet a ball that does nothing, one that weaves, and one that
# brakes, jumps, boosts or turns away? Real balls on the real bowl, the fight's own marks.
#   godot --headless --audio-driver Dummy --fixed-fps 90 --path sketches/core-loop --script res://tools/isle_attack_dodges.gd
# DODGE lines: hit / tried for each blow, speed and answer, and how far the ball was from where the blow was aimed. BLOW lines (alone with -- --blows): what a
# blow does to a rolling ball. With -- --from=<log> the ropes a bot met (its ROPE_AT lines), each with nothing done,
# with a boost and with a jump so many seconds after the warning began.
# With -- --standing the same for twelve balls that stand still.
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Islands := preload("res://src/combat/warden_islands.gd")

const HZ := 90
const POOL := 48
const SPEEDS := [14.0, 24.0, 30.0]
const ANSWERS := ["nothing", "weave", "brake", "jump", "boost", "boost_at_once", "turn"]
const PLACES := 12
# A pilot who sees the rope late, or presses at once: from when until when does a jump clear it?
const JUMPS_AT := [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8]
const RING_M := 90.0
const CENTRE := Vector3(0, 0, 520)
# The ball rolls so long before the blow is aimed, and its pilot needs so long to answer.
const RUN_UP_S := 0.6
const REACT_S := 0.3
const WEAVE_DEG := 15.0
const WEAVE_S := 1.7

class Park:
	var DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]

var terrain
var jobs: Array[Dictionary] = []
var tally := {}
var _world: Node3D


func _initialize() -> void:
	Engine.physics_ticks_per_second = HZ
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	terrain = Terrain.new(Park.new())
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	terrain.build(_world)
	terrain.use(1)
	while not terrain.is_ready(1) or not terrain.rows_ready(1):
		await physics_frame
	terrain.finish_scatter(1)
	await _blows()
	if "--blows" in OS.get_cmdline_user_args():
		quit()
		return
	var thrown := _thrown()
	for blow in ["whip1", "whip2", "whip3", "ballast"] if thrown == "" else []:
		for speed: float in SPEEDS:
			for answer: String in ANSWERS:
				tally[_key({"blow": blow, "speed": speed, "answer": answer})] = [0, 0, 0.0, 0]
				for k in PLACES:
					jobs.append({"blow": blow, "speed": speed, "answer": answer, "k": k})
	var trials: Array[Dictionary] = []
	for i in mini(POOL, jobs.size()):
		var player := PlayerBall.new()
		var events := GameEvents.new()
		_world.add_child(events)
		_world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(Tuning.new(), events, terrain.spawn_point(1))
		player.set_process(false)
		trials.append(_start(player))
	while not trials.is_empty():
		await physics_frame
		for i in range(trials.size() - 1, -1, -1):
			if not _step(trials[i]):
				continue
			var player = trials[i].player
			if jobs.is_empty():
				player.set_frozen(true)
				trials.remove_at(i)
			else:
				trials[i] = _start(player)
	var sums := {}
	for key: String in tally:
		var answer := key.get_slice(", ", 1)
		var sum: Array = sums.get_or_add(answer, [0, 0])
		sum[0] += tally[key][0]
		sum[1] += tally[key][1]
		print("DODGE %s: %d / %d, %.1f m from the spot, %d boosts" % [key, tally[key][0], tally[key][1], tally[key][2] / tally[key][1], tally[key][3]])
	if thrown != "":
		for answer: String in sums:
			print("THROWN %s: %d of %d ropes hit" % [answer, sums[answer][0], sums[answer][1]])
	quit()


# What a blow does to a ball that rolls: the same roll with and without it, half a second later. Once with W held, once
# in a hard turn. "limit" is what may be lost: 5 % of the ground speed, 3 degrees.
func _blows() -> void:
	var player := PlayerBall.new()
	var events := GameEvents.new()
	_world.add_child(events)
	_world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(Tuning.new(), events, terrain.spawn_point(1))
	player.set_process(false)
	for turning: bool in [false, true]:
		for speed: float in SPEEDS:
			var free := await _roll(player, speed, turning, -1.0)
			var again := await _roll(player, speed, turning, -1.0)
			_tell("%s at %d, no blow twice" % ["turn" if turning else "straight", speed], free, again)
			# The fight's own blow has no lift. The others show what a hop would cost.
			for lift: float in [0.0, 1.0, 2.0, 3.0, 4.0]:
				_tell("%s at %d, lift %.0f" % ["turn" if turning else "straight", speed, lift], free, await _roll(player, speed, turning, lift))
			# With speed still banked from a landing, which every blow takes away.
			free = await _roll(player, speed, turning, -1.0, true)
			_tell("%s at %d with a bank, lift 0" % ["turn" if turning else "straight", speed], free, await _roll(player, speed, turning, 0.0, true))
	player.set_frozen(true)


# Ground speed and place 0.5 s after the blow. A lift under 0 is no blow.
func _roll(player, speed: float, turning: bool, lift: float, banked := false) -> Dictionary:
	var from := CENTRE + Vector3.FORWARD * RING_M
	from.y = terrain.height(from.x, from.z) + Tuning.RADIUS * 1.05
	player.source.hold = {"move": Vector2(0, 1)}
	player.drive_basis = Basis.looking_at(Vector3.BACK)
	player.reset_to(from, Vector3.BACK * speed)
	var air := 0
	for tick in 30 + HZ / 2:
		var flat: Vector3 = player.state.velocity.slide(Vector3.UP)
		# The turn is well under way when the blow comes, and goes on after it.
		if turning and tick >= 12 and flat.length() > 1.0:
			player.drive_basis = Basis.looking_at(flat.normalized().rotated(Vector3.UP, PI * 0.5))
		if tick == 29 and banked:
			player.speed_bank = {"row": Tuning.bank_row(""), "t": 0.0, "bonus0": 4.0, "bonus": 4.0}
		if tick == 30 and lift >= 0.0:
			player.crowd_control("knock", DamageRule.shove(player.state.velocity, Vector3.UP * lift) * HZ)
		await physics_frame
		air += int(tick >= 30 and not player.state.grounded)
	return {"flat": player.state.velocity.slide(Vector3.UP), "at": player.shown_position(), "air": air}


func _tell(what: String, free: Dictionary, hit: Dictionary) -> void:
	var kept: float = hit.flat.length() / free.flat.length()
	var turned := rad_to_deg(free.flat.angle_to(hit.flat))
	print("BLOW %s: %.1f of %.1f m/s = %.0f %%, %.1f degrees off, %.2f m beside, %.2f s in the air, %s" % [what, hit.flat.length(),
		free.flat.length(), kept * 100.0, turned, free.at.distance_to(hit.at), float(hit.air) / HZ, "ok" if kept >= 0.95 and turned < 3.0 else "OVER THE LIMIT"])


# Twelve places round the bowl, each ball a little to the side of the middle and so on another line past every rope's foot.
func _start(player) -> Dictionary:
	var job: Dictionary = jobs.pop_back()
	var turn: float = TAU * job.k / PLACES
	var from := CENTRE + Vector3.BACK.rotated(Vector3.UP, turn) * RING_M
	from.y = terrain.height(from.x, from.z) + Tuning.RADIUS * 1.05
	var way := Vector3.FORWARD.rotated(Vector3.UP, turn + 0.35)
	var waited := 0
	if job.has("at"):
		# The rope is aimed at once, from the very place and speed the bot had.
		from = Vector3(job.at.x, maxf(job.at.y, terrain.height(job.at.x, job.at.z) + Tuning.RADIUS * 1.05), job.at.z)
		way = job.v.slide(Vector3.UP).normalized() if float(job.speed) > 0.1 else way
		waited = ceili(RUN_UP_S * HZ) - 1
	# A ball that stands has no key held.
	player.source.hold = {"move": Vector2(0, 1)} if float(job.speed) > 1.0 else {}
	player.drive_basis = Basis.looking_at(way)
	player.reset_to(from, way * float(job.speed))
	return {"player": player, "job": job, "way": way, "tick": waited, "mark": null, "aimed": 0, "warn": 0.0}


func _key(job: Dictionary) -> String:
	return "%s, %s" % [job.from, job.answer] if job.has("from") else "%s at %d, %s" % [job.blow, job.speed, job.answer]


# The ropes a bot met, from its log, or twelve standing balls. Returns where they are from, "" if neither is asked for.
func _thrown() -> String:
	var path := ""
	var lines := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="):
			path = arg.trim_prefix("--from=")
	if "--standing" in OS.get_cmdline_user_args():
		path = "standing"
		for k in PLACES:
			var at := CENTRE + Vector3.BACK.rotated(Vector3.UP, TAU * k / PLACES) * RING_M
			lines.append("ROPE_AT standing %d 0.0 %d %.2f 0.00 %.2f 0.00 0.00 0.05" % [k, k % 3 + 1, at.x, at.z])
	elif path != "":
		lines = FileAccess.get_file_as_string(path).split("\n")
	for line in lines:
		if not line.begins_with("ROPE_AT "):
			continue
		var word := line.split(" ", false)
		var at := Vector3(word[5].to_float(), word[6].to_float(), word[7].to_float())
		var v := Vector3(word[8].to_float(), word[9].to_float(), word[10].to_float())
		for answer: String in ["nothing", "boost_at_once"] + JUMPS_AT.map(func(s: float) -> String: return "jump_%.1f" % s):
			var job := {"blow": "whip" + word[4], "speed": v.slide(Vector3.UP).length(), "answer": answer, "k": 0,
					"from": "%s %s t=%s rope %s" % [word[1], word[2], word[3], word[4]], "at": at, "v": v}
			tally[_key(job)] = [0, 0, 0.0, 0]
			jobs.append(job)
	return path


func _note_boost(_dir: Vector3, key: String) -> void:
	tally[key][3] += 1


func _step(trial: Dictionary) -> bool:
	trial.tick += 1
	var player = trial.player
	var job: Dictionary = trial.job
	var now := float(trial.tick) / HZ
	var v: Vector3 = player.state.velocity
	var flat := v.slide(Vector3.UP)
	if job.answer == "weave":
		var swing := deg_to_rad(WEAVE_DEG) * sin(TAU * (now / WEAVE_S + float(job.k) * 0.618))
		var heading: Vector3 = trial.way.rotated(Vector3.UP, swing)
		player.state.velocity = heading * flat.length() + Vector3.UP * v.y
		player.drive_basis = Basis.looking_at(heading)
	if trial.mark == null:
		# It keeps the speed that is asked about until the blow is aimed.
		player.state.velocity = player.state.velocity.slide(Vector3.UP).normalized() * float(job.speed) + Vector3.UP * v.y
		if now < RUN_UP_S:
			return false
		var at: Vector3 = player.shown_position()
		v = player.state.velocity
		var ballast: bool = job.blow == "ballast"
		trial.mark = Islands.ballast_mark(_world, terrain, at, v) if ballast else Islands.whip_mark(_world, terrain, String(job.blow).right(1).to_int() - 1, at, v)
		trial.warn = Islands.BALLAST_WARN if ballast else Islands.PLUCK_WARN
		trial.aimed = trial.tick
		trial.spot = at + v.slide(Vector3.UP) * trial.warn
		player.events.boosted.connect(_note_boost.bind(_key(job)), CONNECT_ONE_SHOT)
		return false
	var since := float(trial.tick - trial.aimed) / HZ
	if job.answer == "boost_at_once" and trial.tick == trial.aimed + 1:
		player.source.press = {"boost_pressed": true}
	# "jump_0.5" is a jump half a second after the warning began.
	var verb: String = job.answer
	var answer_s := REACT_S
	if verb.begins_with("jump_"):
		answer_s = verb.trim_prefix("jump_").to_float()
		verb = "jump"
	if since >= answer_s and since - answer_s < 1.5 / HZ:
		match verb:
			"brake":
				player.source.hold = {"brake_held": true}
			"jump":
				player.source.press = {"jump_pressed": true}
				player.source.hold = player.source.hold.merged({"jump_held": true})
			"boost":
				player.source.press = {"boost_pressed": true}
			"turn":
				player.drive_basis = Basis.looking_at(trial.way.rotated(Vector3.UP, PI * 0.5))
	if since < trial.warn:
		return false
	var row: Array = tally[_key(job)]
	row[0] += int(trial.mark.contains(player.shown_position()))
	row[1] += 1
	row[2] += (player.shown_position() - trial.spot).slide(Vector3.UP).length()
	for wired: Dictionary in player.events.boosted.get_connections():
		if wired.callable.get_method() == &"_note_boost":
			player.events.boosted.disconnect(wired.callable)
	trial.mark.queue_free()
	return true
