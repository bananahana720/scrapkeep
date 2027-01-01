# smoke: timeout=360s fixed-fps=90 (five riders on each kind of row)
extends "res://tests/twists_test.gd"

# The forked row (src/world/twists/forked_shots.gd) ridden on the same ground by five riders:
#   end      takes the best heap that is open and stays to the end, whatever hangs on the ball
#   reads    rides the same way, but reads the posts ahead and leaves once they hold less than cooling will cost
#   clumsy   slow, looks up late and swerves; to the end
#   careful  the clumsy one, but it leaves as soon as something worth keeping hangs on it
#   rash     fast, and goes for the rich side while its ground is still marked
# Where the rich posts stand late, staying is right. Where they stand early, reading them pays more. The middle
# of the way is never caught, and a fast ball finds the rich ground still shut.
# And the quick fuse: a beaten machine adds its stick and gives no time back.
# NOT FINISHED: at 60 and 120 Hz the falling row is red in park 4. Who leaves at the third step does not get off the row
# and loses the haul to the cooling. --plant-off-middle is not seen yet.
# PLANT --plant-no-cooling -> [falls: who reads the posts gets more than who stays to the end]
# PLANT --plant-stays -> [falls: who reads the posts gets more than who stays to the end]
# PLANT --plant-gives-time -> [the quick fuse gives no time back]

const Forked := preload("res://src/world/twists/forked_shots.gd")
const PARKS := [4]
const PACE_MPS := 11.0
const RIDERS := {
	"end": {"speed": 15.5, "paces": true, "late_s": 0.0, "rash": false, "leaves": ""},
	"reads": {"speed": 15.5, "paces": true, "late_s": 0.0, "rash": false, "leaves": "reads"},
	"clumsy": {"speed": 13.0, "paces": false, "late_s": 0.3, "rash": true, "leaves": ""},
	"careful": {"speed": 13.0, "paces": false, "late_s": 0.3, "rash": true, "leaves": "early"},
	"rash": {"speed": 21.0, "paces": false, "late_s": 0.0, "rash": true, "leaves": ""},
}


func _initialize() -> void:
	_t = T.new("forked_shots_test")
	super()


func _run() -> void:
	await _boot()
	var sums := {}
	var open := {}
	# Other parks than the one that every run plays, and another clock: --parks=2,3 --hz=60
	var parks: Array = PARKS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--parks="):
			parks = Array(arg.trim_prefix("--parks=").split(",")).map(func(n: String) -> int: return int(n))
		elif arg.begins_with("--hz="):
			_hz = int(arg.trim_prefix("--hz="))
			Engine.physics_ticks_per_second = _hz
	for stage in range(1, _last_stage() + 1):
		if stage > 1:
			await _stage(stage)
		var shots = _twists.forked
		var laid: Dictionary = await _call("forked_shots")
		if not _t.check("park %d has room for the forked row" % stage, laid.why == "" and shots.steps() >= Forked.LEAST, laid.why):
			continue
		await _clear_machines()
		var plan: Array[Dictionary] = shots.plan().duplicate()
		if stage in parks:
			var found: Dictionary = await _middle(stage, plan)
			for speed: float in found:
				open[speed] = open.get(speed, 0) + found[speed]
			for kind: String in Forked.ROWS:
				for rider: String in RIDERS:
					if rider == "rash" and kind != "rises":
						continue
					var rode: Dictionary = await _ridden(rider, kind, plan)
					print("forked park %d %s %s: %s" % [stage, kind, rider, rode])
					var sum: Array = sums.get_or_add(kind, {}).get_or_add(rider, [0, 0])
					sum[0] += rode.cogs
					sum[1] += rode.hits
	for kind: String in sums:
		print("forked %s: %s" % [kind, sums[kind]])
	var got := func(kind: String, rider: String) -> int: return sums[kind][rider][0]
	_t.check("rises: staying to the end is right", got.call("rises", "end") >= got.call("rises", "reads") * 0.9 and got.call("rises", "clumsy") > got.call("rises", "careful"), str(sums.rises))
	for kind: String in ["falls", "swells"]:
		_t.check(kind + ": who reads the posts gets more than who stays to the end", got.call(kind, "reads") > got.call(kind, "end") * 1.2, str(sums[kind]))
		_t.check(kind + ": and more than the clumsy ones", got.call(kind, "reads") > maxi(got.call(kind, "clumsy"), got.call(kind, "careful")), str(sums[kind]))
	for kind: String in sums:
		_t.eq(kind + ": who takes open heaps is never caught", sums[kind].end[1] + sums[kind].reads[1], 0)
	_t.check("who goes for marked ground is caught", sums.rises.rash[1] > 0, str(sums))
	await _stage(1)
	await _quick_fuse()
	quit(_t.verdict())


# Straight down the middle, slow and fast. Counts at how many steps the rich heap was open when the ball came to it.
func _middle(stage: int, plan: Array[Dictionary]) -> Dictionary:
	var shots = _twists.forked
	var open := {}
	var hits := 0
	for speed: float in [12.0, 24.0]:
		shots.lay(plan)
		_game.run.hp = _game.run.max_hp
		open[speed] = 0
		var seen := 0
		var row: Array = plan.slice(shots.need().lead)
		var off := 5.0 if T.plant_active("--plant-off-middle") else 0.0
		_game.player.reset_to(_on_floor(plan[0].at), plan[0].way * speed)
		var next := 1
		for i in _hz * 25:
			var ball := _ball()
			while next < plan.size() - 1 and (ball - plan[next].at).dot(plan[next].way) > -0.5:
				next += 1
			var aim: Vector3 = plan[next].at + plan[next].way.cross(Vector3.UP) * off
			var way := Vector3(aim.x - ball.x, 0.0, aim.z - ball.z).normalized()
			var going: Vector3 = _game.player.planar_velocity()
			_hold(way * (1.0 if going.dot(way) < speed else 0.0) - ((going - way * going.dot(way)) * 0.15).limit_length(0.8))
			await physics_frame
			if seen < row.size() and (ball - row[seen].at).dot(row[seen].way) > -1.0:
				open[speed] += 1 if shots.went(seen * 2 + 1) else 0
				seen += 1
			if shots.state not in ["set", "walking"]:
				break
		_game.player.source.hold = {}
		hits += shots.times_hit
	_t.eq("park %d: the middle of the way is never caught" % stage, hits, 0)
	return open


func _quick_fuse() -> void:
	var fuse = _twists.quick_fuse
	fuse.gives_time = T.plant_active("--plant-gives-time")
	var laid: Dictionary = await _call("quick_fuse")
	if not _t.check("the quick fuse finds open ground", laid.why == "", laid.why):
		return
	await _clear_machines()
	var plan: Dictionary = fuse.plan()
	await _roll(plan.at - plan.way * 12.0, plan.way, 16.0, 1.0)
	var sticks: int = fuse.sticks
	var before: float = fuse.seconds_left()
	var foe := _spawn(_ball() + plan.way * 9.0)
	await _ticks(2)
	_game.ctx.spawner.apply_kit_hit(foe, "sticky", 9999.0, plan.way, {"source": "weapon"})
	await _ticks(2)
	_t.eq("a beaten machine adds a stick to it", fuse.sticks, sticks + 1)
	_t.check("the quick fuse gives no time back", fuse.seconds_left() < before - 0.3, "%.1f s after %.1f s" % [fuse.seconds_left(), before])
	_twists.clear()


# What the pot would be worth at each later step for one who rides on, by the plates that can be read from here.
func _worth_going_on(shots, step: int, share: float) -> bool:
	var pot := float(shots.at_stake)
	var now := pot
	for later in range(step, shots.steps()):
		pot = pot * pow(1.0 - Forked.COOL_SHARE, 18.0 / 15.0 / Forked.COOL_S) + share * shots.LUMPS * shots.lump_worth(shots.plates(later * 2 + 1))
		if pot > now:
			return true
	return false


func _ridden(rider: String, kind: String, plan: Array[Dictionary]) -> Dictionary:
	var shots = _twists.forked
	var how: Dictionary = RIDERS[rider]
	shots.wants = kind
	if T.plant_active("--plant-no-cooling") and shots.cooled.get_connections().is_empty():
		shots.cooled.connect(func(gone: int): shots.at_stake += gone)
	shots.lay(plan)
	_game.run.hp = _game.run.max_hp
	var row: Array = plan.slice(1)
	var lead: int = shots.need().lead
	var speed: float = how.speed
	var leaving := Vector3.ZERO
	var left_at := -1
	var late: Array[Vector3] = []
	var wobble := 0.0
	_game.player.reset_to(_on_floor(plan[0].at), plan[0].way * speed)
	for i in _hz * 22:
		var ball := _ball()
		var next := 0
		while next < row.size() - 1 and (ball - row[next].at).dot(row[next].way) > -1.5:
			next += 1
		var step := next + 1 - lead
		var aim: Vector3 = row[next].at
		if step >= 0:
			var best := 0.0
			for charge: int in [step * 2, step * 2 + 1]:
				var worth: float = shots.lying(charge) * shots.plates(charge)
				if how.rash and shots.marked(charge):
					worth = shots.LUMPS * shots.plates(charge)
				if worth > best:
					best = worth
					aim = shots.spots()[charge].lerp(row[next].at, 0.35)
		if leaving == Vector3.ZERO and step >= 1 and shots.at_stake > 0:
			var goes := false
			if how.leaves == "reads":
				goes = not T.plant_active("--plant-stays") and not _worth_going_on(shots, step, 0.5)
			elif how.leaves == "early":
				goes = shots.at_stake >= 8 * shots.lump_worth(1)
			if goes:
				# Sideways over ground that has gone off already.
				var side: Vector3 = row[next].way.cross(Vector3.UP)
				leaving = (side * (1.0 if (ball - row[next].at).dot(side) >= 0.0 else -1.0) + row[next].way * 0.35).normalized()
				left_at = step
		# Who can, waits a little for ground that has not gone off yet, instead of rolling past it.
		var pace := speed
		if how.paces and step >= 0 and not shots.went(step * 2 + 1):
			pace = PACE_MPS
		var way := Vector3(aim.x - ball.x, 0.0, aim.z - ball.z).normalized()
		if next == row.size() - 1 and (ball - row[next].at).dot(row[next].way) > -1.5:
			way = row[next].way
		if leaving != Vector3.ZERO:
			way = leaving
		if how.late_s > 0.0:
			wobble += 1.0 / _hz
			late.append(way.rotated(Vector3.UP, 0.22 * sin(wobble * 2.3)))
			way = late[maxi(0, late.size() - 1 - int(how.late_s * _hz))]
		var going: Vector3 = _game.player.planar_velocity()
		var drift := going - way * going.dot(way)
		_hold(way * (1.0 if going.dot(way) < pace else 0.0) - (drift * 0.15).limit_length(0.8))
		await physics_frame
		if shots.state != "set" and shots.state != "walking" or leaving != Vector3.ZERO and shots.at_stake == 0:
			break
	_game.player.source.hold = {}
	return {"cogs": shots.cogs_paid, "hits": shots.times_hit, "lumps": shots.lumps_taken, "cooled": shots.cogs_cooled, "left_at": left_at}
