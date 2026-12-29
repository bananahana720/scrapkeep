# smoke: solo fixed-fps=90 timeout=360s
extends SceneTree

# A part falls off the Dam's Warden only to a ball with speed of its own or to a jump into the open eye. A ball that drifts
# or lies where the drum comes down is seen coming: the eye shuts its slats before the touch, the drum backs off, stays before
# it with its eye shut, and nothing touches the ball. If it then finds the speed, the part falls. The arrowheads over the gate show only while the eye is open, a helper's
# shell wears no ring in this fight.
# Plants, each must turn this red: --plant-any-speed, --plant-mark-stays, --plant-shell-ring,
# --plant-no-answer, --plant-jump-too-slow, --plant-eye-leaves, --plant-stays-slow, --plant-deaf-lid, --plant-flickers.

const Game := preload("res://src/game.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# What fell off to the last players' hits, in m/s, and the one that only drifted.
const GOOD := [18.0, 24.0]
const DRIFTS := 8.0
# So long the struck eye has to hang before a slow ball, shut and in its picture, and so soon it is open for a fast one.
const EYE_SEEN_S := 0.5
const OPENS_S := 0.15

var t := T.new("dam_own_speed_test")
var game
var w
var d
var view
var hz := 90


func _initialize() -> void:
	_run.call_deferred()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


# The middle gate stands open for a long time and the ball lies far from it.
func _open(_pilot := 1) -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	view = w.get_node_or_null("GateWinch")
	if view == null:
		view = Winch.new()
		w.add_child(view)
		d.bind_winch(view)
		view.build(w)
	_aside()
	game.ctx.spawner.strike(w, "ram", 1.0)
	await _ticks(3)
	d.count = Count.new()
	d.count.time = Count.COUNT
	d.count.duration = 60.0
	await _ticks(hz)


func _aside() -> void:
	game.player.source.hold = {}
	game.player.reset_to(game.ctx.terrain.drop_point(0, 500, 1.05))
	game.camera.snap(Vector3.BACK)


# Keeps the ball at this speed along the ground until it is past the drum or a part falls. What it sees on the way:
# parts lost, whether the ball met the drum, how far the eye was shut at the touch, how long it was seen shut before it after that,
# and the largest step in the ball's speed.
func _roll(speed: float) -> Dictionary:
	var parts: int = w.chunks_left()
	var at: Vector3 = d.crest(w) + Vector3.FORWARD * 14.0
	var out := {"lost": false, "met": false, "lid": -1.0, "jerk": 0.0, "speed": 0.0, "eye": 0.0}
	game.player.reset_to(at, Vector3.BACK * speed)
	game.camera.snap(Vector3.BACK)
	await physics_frame
	for i in int(24.0 / speed * hz):
		var v: Vector3 = game.player.body().linear_velocity
		game.player.body().linear_velocity = Vector3(0.0, 0.0, speed)
		if T.plant_active("--plant-any-speed") and speed < Dam.HITS_AT:
			game.events.jumped.emit(false)
		var met: bool = d.touches(w, game.player.shown_position())
		await physics_frame
		out.met = out.met or met
		if met and out.lid < 0.0:
			out.lid = 0.0 if T.plant_active("--plant-no-answer") else view.lid()
		var drum: Vector3 = w.family_point_at()
		if out.met and view.lid() > 0.9 and _sees(drum) and drum.z - game.player.shown_position().z > Dam.CORE_RADIUS:
			out.eye += 1.0 / hz
		if met:
			out.jerk = maxf(out.jerk, (game.player.body().linear_velocity - Vector3(0.0, 0.0, speed)).length())
			out.speed = maxf(out.speed, v.length())
		if w.chunks_left() < parts:
			out.lost = true
			break
	return out


func _sees(at: Vector3) -> bool:
	return game.camera.get_viewport().get_camera_3d().is_position_in_frustum(at) and not T.plant_active("--plant-eye-leaves")


# A ball that touches the eye just too slowly and only keeps its way held. It gets its part as soon as it has the speed,
# from the yard and from the gates: the drum does not swing away over it.
func _keeps_the_way() -> void:
	for side: float in [1.0, -1.0]:
		for start: float in [6.0, 8.0, 10.0, 11.0]:
			await _open()
			var told := 0
			var fast := 0
			game.camera.snap(Vector3.BACK * side)
			var at: Vector3 = d.crest(w) + Vector3.FORWARD * side * (Dam.CORE_RADIUS + 3.0)
			at = game.ctx.terrain.drop_point(at.x, at.z, 1.05)
			# The eye has turned to the ball, as it has to one that rolls up by itself.
			for i in hz:
				game.player.reset_to(at + Vector3.FORWARD * side * 6.0)
				await physics_frame
			game.player.reset_to(at, Vector3.BACK * side * start)
			game.player.source.hold = {"move": Vector2.DOWN}
			for i in hz * 6:
				await physics_frame
				told += int(told > 0 or d.blinks())
				if told > 0 and game.player.body().linear_velocity.length() >= Dam.HITS_AT:
					fast += 1
				if w.chunks_left() < 3:
					break
			game.player.source.hold = {}
			t.check("%d Hz: from %s at %.0f m/s with only the way held a part falls within a second of having the speed" % [hz, "the yard" if side > 0.0 else "the gates", start],
				w.chunks_left() == 2 and fast <= hz, "parts %d, told %.2f s, fast %.2f s, at %s" % [w.chunks_left(), float(told) / hz, float(fast) / hz, game.player.shown_position() - d.crest(w)])


# Told to come faster, it does, from right there.
func _finds_speed(speed: float) -> void:
	await _open()
	var parts: int = w.chunks_left()
	var told := false
	var after := 0
	var fast_for := 0
	var opened := INF
	game.player.reset_to(d.crest(w) + Vector3.FORWARD * 14.0, Vector3.BACK * DRIFTS)
	for i in hz * 4:
		after += int(told)
		var fast: bool = after > int(hz / 3.0) and not T.plant_active("--plant-stays-slow")
		game.player.body().linear_velocity = Vector3(0.0, 0.0, speed if fast else DRIFTS)
		await physics_frame
		if fast and opened == INF:
			fast_for += 1
			if view.lid() < 0.1:
				opened = float(fast_for) / hz
		told = told or d.blinks() and d.touches(w, game.player.shown_position())
		if w.chunks_left() < parts:
			break
	t.check("%d Hz: the eye is open at once for a ball that has found %.1f m/s" % [hz, speed], opened <= OPENS_S, "%.2f s" % opened)
	t.check("%d Hz: a ball that was told and then comes at %.1f m/s takes the part off within a second and a half" % [hz, speed],
		told and w.chunks_left() == parts - 1 and after < hz * 1.5, "told %s parts %d after %.2f s" % [told, w.chunks_left(), float(after) / hz])


func _speeds() -> void:
	var says := "%d Hz: " % hz
	for speed: float in GOOD + [Dam.HITS_AT + 1.0]:
		await _open()
		var seen := await _roll(speed)
		t.check(says + "a ball at %.0f m/s takes a part off" % speed, seen.lost and seen.lid < 0.1, str(seen))
	for speed: float in [DRIFTS, Dam.HITS_AT - 1.5, Dam.HITS_AT - 0.4]:
		await _open()
		var seen := await _roll(speed)
		t.check(says + "a ball at %.1f m/s takes nothing" % speed, seen.met and not seen.lost, str(seen))
		t.check(says + "for the eye has shut before it", seen.lid > 0.9, str(seen))
		t.check(says + "then the eye hangs shut before it", seen.eye >= EYE_SEEN_S, str(seen))
		# One step of weight, water and grip, no throw.
		t.check(says + "and is not thrown", seen.jerk < 90.0 / hz * 1.5, str(seen))


# How far the slats are shut for a ball that has this speed so far before the drum.
func _lid_for(speed: float, far: float) -> float:
	var at: Vector3 = d.crest(w) + Vector3.FORWARD * far
	at = game.ctx.terrain.drop_point(at.x, at.z, 1.05)
	for i in int(hz * 0.5):
		game.player.reset_to(at, Vector3.BACK * speed)
		await physics_frame
	return 0.0 if T.plant_active("--plant-deaf-lid") else view.lid()


# Long before the touch the slats answer the ball's speed and nothing else.
func _follows() -> void:
	var says := "%d Hz, from afar: " % hz
	await _open()
	var lids := []
	for speed: float in [0.0, 4.0, 8.0, Dam.HITS_AT - 0.5]:
		var far := await _lid_for(speed, 45.0)
		var nearer := await _lid_for(speed, 22.0)
		t.check(says + "at %.1f m/s they are as far shut at 45 m as at 22 m" % speed, absf(far - nearer) < 0.03, "%.2f and %.2f" % [far, nearer])
		lids.append(nearer)
	t.check(says + "the faster the ball, the wider they stand", lids[0] > lids[1] + 0.05 and lids[1] > lids[2] + 0.05 and lids[2] > lids[3] + 0.05 and lids[3] > 0.3, str(lids))
	t.check(says + "a first push of 2 m/s already moves them", lids[0] - await _lid_for(2.0, 30.0) > 0.15, str(lids))
	t.check(says + "the eye still shines for a ball that lies still", lids[0] < 0.95, str(lids))
	t.eq(says + "with the speed for a blow they are gone", await _lid_for(Dam.HITS_AT + 0.5, 45.0), 0.0)
	# A speed that swings round the limit.
	var swings := 2.5 if T.plant_active("--plant-flickers") else 0.4
	var at: Vector3 = d.crest(w) + Vector3.FORWARD * 30.0
	at = game.ctx.terrain.drop_point(at.x, at.z, 1.05)
	var turns := 0
	var was: float = view.lid()
	for i in hz * 3:
		game.player.reset_to(at, Vector3.BACK * (Dam.HITS_AT + swings * sin(TAU * 3.0 * i / hz)))
		await physics_frame
		turns += int((view.lid() > 0.05) != (was > 0.05))
		was = view.lid()
	t.check(says + "they do not flicker at the limit", turns <= 1, str(turns))


# On the water the rule is the same.
func _on_the_water() -> void:
	var says := "%d Hz, on the water: " % hz
	await _open()
	var foot: Vector3 = d.foot(w)
	game.player.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z + 1.0, 1.05), Vector3.BACK * DRIFTS)
	var rode := false
	var met := false
	for i in hz * 8:
		var v: Vector3 = game.player.body().linear_velocity
		var flat := Vector3(v.x, 0.0, v.z)
		if flat.length() > DRIFTS:
			flat = flat.normalized() * DRIFTS
			game.player.body().linear_velocity = Vector3(flat.x, clampf(v.y, -DRIFTS * 0.5, DRIFTS * 0.5), flat.z)
		await physics_frame
		rode = rode or d.riding
		met = met or d.touches(w, game.player.shown_position())
		if w.chunks_left() < 3 or met and not d.riding:
			break
	t.check(says + "a ball that drifts up with it takes nothing", rode and met and w.chunks_left() == 3, "rode %s met %s parts %d" % [rode, met, w.chunks_left()])


# The drum comes down on a ball that only waits there. It stays off it, and speed from that very place still counts.
func _waits() -> void:
	var says := "%d Hz, a ball that waits: " % hz
	await _open()
	d.count.time = -0.5
	await _ticks(hz * 2)
	var at: Vector3 = d.crest(w) + Vector3(0.0, 0.0, -4.0)
	at = game.ctx.terrain.drop_point(at.x, at.z, 1.05)
	d.count.time = Count.COUNT - 0.2
	var under := 0
	for i in hz * 3:
		game.player.reset_to(at)
		await physics_frame
		under += int(i > hz and d.touches(w, game.player.shown_position()))
	t.check(says + "takes nothing", d.sheet_live() and w.chunks_left() == 3)
	t.eq(says + "and the drum hangs clear of it", under, 0)
	game.player.reset_to(at + Vector3.FORWARD * 4.0, Vector3.BACK * 20.0)
	for i in hz:
		await physics_frame
		if w.chunks_left() < 3:
			break
	t.eq(says + "with speed from right there a part falls", w.chunks_left(), 2)


# From so slow a roll only the jump makes the difference.
func _jumps() -> void:
	for jumps in [true, false]:
		await _open()
		var at: Vector3 = w.family_point_at() + Vector3(0.0, -1.0, -8.0)
		game.player.reset_to(at, Vector3.BACK * 5.0)
		if jumps and not T.plant_active("--plant-jump-too-slow"):
			game.events.jumped.emit(false)
		for i in hz * 2:
			game.player.body().linear_velocity = Vector3(0.0, 0.3, 5.0)
			await physics_frame
			if w.chunks_left() < 3:
				break
		t.eq("%d Hz: at 5 m/s in the air %s" % [hz, "a jump into the eye takes a part off" if jumps else "a ball that did not jump takes none"],
			w.chunks_left(), 2 if jumps else 3)


# The arrowheads in the picture, with the gate before the player.
func _marks() -> void:
	var says := "%d Hz: " % hz
	await _open()
	var foot: Vector3 = d.foot(w)
	var stand: Vector3 = game.ctx.terrain.drop_point(foot.x, foot.z - 24.0, 1.05)
	var seen := {}
	for time: float in [-2.0, 1.5, Count.COUNT + 0.5]:
		var shown := 0
		for i in int(hz * 0.5):
			game.player.reset_to(stand)
			game.camera.snap(Vector3.BACK)
			d.count.time = time
			await physics_frame
			await process_frame
			shown = game.hud.edge_markers.shown().filter(func(mark) -> bool: return mark.has("box")).size()
		seen[time] = maxi(shown, int(T.plant_active("--plant-mark-stays")))
	t.eq(says + "arrowheads call to the gate only while the eye is open", seen.values(), [0, 0, 1])


# A helper throws at a ball that comes in fast below the shell.
func _shells() -> void:
	await _open()
	var at: Vector3 = game.ctx.terrain.drop_point(0, 505, 1.05)
	var hp: float = w.hp
	var rings := []
	for fights in [true, false]:
		d.count.time = -0.5
		await _ticks(hz)
		w.hp = hp if fights else 0.0
		var helper = game.ctx.spawner.spawn_enemy("lobber", at + Vector3(0.0, 2.0, 24.0))
		var before: Array = get_nodes_in_group("enemy_shot")
		helper.fired.emit(at + Vector3(0.0, 2.0, 24.0), at, 1.9)
		var shell = get_nodes_in_group("enemy_shot").filter(func(shot) -> bool: return not before.has(shot))[0]
		var ring := false
		var could := false
		game.player.reset_to(at + Vector3.FORWARD * 6.0, Vector3.BACK * 40.0)
		for i in int(hz * 1.5):
			if not is_instance_valid(shell):
				break
			if game.player.shown_position().distance_to(at) > 8.0:
				game.player.reset_to(at + Vector3.FORWARD * 6.0, Vector3.BACK * 40.0)
			await physics_frame
			if is_instance_valid(shell):
				could = could or shell.ball_can_reach()
				ring = ring or shell.rim_visible() or (could and T.plant_active("--plant-shell-ring"))
		rings.append([could, ring])
	w.hp = hp
	t.eq("%d Hz: a helper's shell that can be sent back wears no ring in this fight, and has it once the Warden is down" % hz, rings, [[true, false], [true, true]])


# The slowest pilot, from a standstill where a run-up begins, with nothing but the way held.
func _cannon() -> void:
	game.player.source.hold = {}
	await _open()
	var at: Vector3 = d.run_up(w)
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.z, 1.05))
	game.camera.snap(Vector3.BACK)
	game.player.source.hold = {"move": Vector2.DOWN}
	var speed := 0.0
	for i in hz * 8:
		speed = maxf(speed, game.player.body().linear_velocity.length())
		await physics_frame
		if w.chunks_left() < 3:
			break
	print("PILOT %s %d Hz: %.1f m/s, parts %d" % [game.run.class_id(), hz, speed, w.chunks_left()])
	t.check("%d Hz: %s from a standstill, without a boost, takes a part off" % [hz, game.run.class_id()], w.chunks_left() < 3, "%.1f m/s" % speed)
	game.player.source.hold = {}


func _begin(pilot: String) -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.launch_from_title(ClassDef.by_id(pilot))
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	await physics_frame


func _run() -> void:
	await _begin("runner_gunner")
	for rate: int in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _speeds()
		for speed: float in [12.5, 13.0, 14.0, 20.0]:
			await _finds_speed(speed)
		await _keeps_the_way()
		await _follows()
		await _on_the_water()
		await _waits()
		await _jumps()
		await _marks()
		await _shells()
		await _cannon()
	game.free()
	hz = 90
	Engine.physics_ticks_per_second = hz
	await _begin("remembered_cannon")
	await _cannon()
	game.free()
	quit(t.verdict())
