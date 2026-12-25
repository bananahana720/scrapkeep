# smoke: solo timeout=300s
extends SceneTree

# A rogue on its way home cannot be hurt, and says so (rogue.gd hit_is_futile). At 60, 90 and 120 Hz: it locks down, and
# a hit on it gets the "no" of every hit that changes nothing: one dull clank and grey dust, no spray, no stop, no light.
# A ball that runs into it, from any side, throws it out of its line and in full view, never rolls through it, and rolls on with its speed, and earns nothing. What it meets of
# the machine is where the machine is drawn. Fighting on, it opens again and a hit counts as before. The hook lets go of it when it goes; from then on nothing marks it for the hook, and a hook thrown
# at it gets the same "no".
# PLANT --plant-stands-firm -> [60 Hz, rogue_skip going home: the ball that meets it from behind at 28 m/s rolls on]
# PLANT --plant-stays-in-line -> [60 Hz, rogue_skip going home: met from behind at 28 m/s it flies 3 m aside in a quarter of a second], [60 Hz, rogue_skip going home: met from behind at 28 m/s the ball never rolls through it]
# PLANT --plant-open -> [60 Hz, rogue_skip going home: it is locked down], [60 Hz, rogue_tender going home: it is locked down]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const KINDS := ["rogue_skip", "rogue_tender", "rogue_crane"]
const HITS := ["ram", "slam", "cannon"]
const BESIDE_M := 22.0
const FOLDED_S := 1.2
const RUN_UP_M := 14.0
const RAM_MPS := 30.0
# Nothing else to hook is near.
const OPEN_GROUND := Vector2(0.0, 450.0)
const THROWN_M := 14.0
const SIDES := {0.0: "from behind", 90.0: "from the side", 180.0: "from the front"}
const ROLLS_MPS := [8.0, 28.0]
const RUN_IN_M := 5.0
# The ball is that much deeper in the solids on the tick it hits than it rolls in one tick.
const TOUCHES_M := 0.1
# Far out on the tender's boom, from its pivot in the model: only the boom reaches there.
const BOOM_FAR := Vector3(0.0, 0.0, -4.2)

var t := T.new("rogue_locked_test")
var game
var stops := 0
var deflected := 0
var opens: bool = T.plant_active("--plant-open")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(1.0e6)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): stops += 1
	game.presentation.audio.sound_ready = true
	game.events.strike_deflected.connect(func(_e, _k, _p, _pl): deflected += 1)
	Engine.max_physics_steps_per_frame = 8
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		for kind in KINDS:
			await _enter()
			await _goes_home(hz, kind)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _enter() -> void:
	game.ctx.calm = true
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if i > 5 and game.ctx.terrain.rows_ready(1) and game.ctx.terrain.is_ready(1) and game.flow.in_play():
			break


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _goes_home(hz: int, kind: String) -> void:
	var says := "%d Hz, %s " % [hz, kind]
	game.world.rogue_plan.kind = kind
	var plan: Dictionary = game.world.rogue_plan
	game.player.reset_to(game.ctx.terrain.drop_point(plan.at.x + BESIDE_M, plan.at.y, Tuning.RADIUS + 0.05))
	game.ctx.calm = false
	for i in 30:
		await physics_frame
		if is_instance_valid(game.world.rogue):
			break
	game.ctx.calm = true
	var rogue: Node3D = game.world.rogue
	if not t.check(says + "is met", is_instance_valid(rogue)):
		return
	if rogue.has_method("begin_act"):
		rogue.begin_act(rogue.Act.OPEN)
	rogue.plating = 0.0
	await _wait(0.5)
	var counts := await _answers(rogue, "ram")
	t.check(says + "fighting: a ram counts", counts.lost > 0.0 and counts.deflected == 0 and counts.loud.has("spray")
		and "armor_holds" not in counts.heard, str(counts))
	t.check(says + "fighting: it is open", not _locked(rogue))
	game.player.reset_to(game.ctx.terrain.drop_point(rogue.global_position.x + BESIDE_M, rogue.global_position.z, Tuning.RADIUS + 0.05))
	await _wait(0.2)
	game.player.grapple_to(rogue.global_position, Vector3.UP, rogue)
	await physics_frame
	t.check(says + "fighting: the hook holds it", game.player.kit.hooked and game.player.kit.anchor_body == rogue, game.player.kit.line_end)
	game.flow.open_warden_fight()
	await _wait(0.1)
	t.check(says + "going home: it goes", rogue.leaving)
	t.check(says + "going home: the hook lets go of it", not game.player.kit.hooked)
	if opens:
		rogue.set_physics_process(false)
		rogue.leaving = false
	if kind == "rogue_crane":
		# It would leap away, and be out of sight before the last hit.
		rogue.set_physics_process(false)
	await _wait(FOLDED_S)
	if kind != "rogue_crane":
		t.check(says + "going home: it is locked down", _locked(rogue))
		t.check(says + "going home: the ball meets it where it is drawn", await _solid_where_drawn(rogue))
	for hit in HITS:
		var no := await _answers(rogue, hit)
		t.check(says + "going home: a %s takes no health" % hit, no.lost == 0.0, str(no.lost))
		t.check(says + "going home: a %s is one dull clank" % hit, no.deflected == 1 and no.heard == ["armor_holds"], str(no))
		t.check(says + "going home: a %s throws grey dust" % hit, no.dust > 0, str(no.dust))
		t.check(says + "going home: a %s shows nothing of a hit that counts" % hit, no.loud == [] and no.light == 0.0, str(no))
		t.check(says + "going home: a %s leaves the ball alone" % hit, no.pushed == 0.0, str(no.pushed))
	for side: float in SIDES:
		for speed: float in ROLLS_MPS:
			var over := await _rolled_over(rogue, side, speed)
			var from := "%s at %d m/s" % [SIDES[side], int(speed)]
			t.check(says + "going home: the ball that meets it %s rolls on" % from, over.kept >= 0.95, "%.2f of its speed" % over.kept)
			t.check(says + "going home: met %s it pays nothing" % from, over.chain == 0 and over.deflected <= 1, str(over))
			# It has time to step aside for a slow ball.
			if speed == ROLLS_MPS[-1]:
				t.check(says + "going home: met %s it is shoved aside with one dull clank" % from, over.shoved > 0.5 and over.deflected == 1, str(over))
				t.check(says + "going home: met %s it flies 3 m aside in a quarter of a second" % from, over.quarter >= 3.0, "%.1f m" % over.quarter)
				t.check(says + "going home: met %s it stays in the picture" % from, over.hidden == 0, "%d ticks" % over.hidden)
				t.check(says + "going home: met %s the ball never rolls through it" % from, over.nearest >= -TOUCHES_M - speed / hz, "%.2f m between them at the least" % over.nearest)
	var thrown := await _hook_thrown(rogue)
	t.check(says + "going home: nothing marks it for the hook", thrown.marked == 0, "%d ticks" % thrown.marked)
	t.check(says + "going home: a hook thrown at it is one dull clank", thrown.deflected == 1 and thrown.heard.has("armor_holds") and not thrown.hooked, str(thrown))
	if kind != "rogue_crane":
		var rolled := await _rammed(rogue)
		t.check(says + "going home: a ball that rolls into it hears it too", rolled.rams > 0 and rolled.deflected > 0
			and "armor_holds" in rolled.heard and rolled.lost == 0.0, str(rolled))
		t.check(says + "going home: and it does not bend", not rolled.bent)
	rogue.set_physics_process(not opens)
	if not opens:
		game.player.reset_to(game.ctx.terrain.drop_point(rogue.global_position.x + BESIDE_M, rogue.global_position.z, Tuning.RADIUS + 0.05))
		await _wait(0.8)
		rogue.knock(Vector3.LEFT, 2.0)
		t.check(says + "going home: a light hit from afar does not throw it aside", not rogue.is_flung())
	game.flow.unseal()
	if not is_instance_valid(rogue):
		return
	if not opens:
		game.player.reset_to(rogue.global_position + Vector3(BESIDE_M, 1.0, 0.0))
		for i in 10 * hz:
			await physics_frame
			if not rogue.leaving:
				break
		await _wait(FOLDED_S)
	t.check(says + "fighting on: it is open again", not rogue.leaving and not _locked(rogue))
	t.check(says + "fighting on: the ball meets it where it is drawn", await _solid_where_drawn(rogue))
	var again := await _answers(rogue, "ram")
	t.check(says + "fighting on: a ram counts again", again.lost > 0.0 and again.deflected == 0, str(again))
	rogue.queue_free()
	game.world.rogue = null


func _bone(rogue: Node3D, part: String) -> Transform3D:
	var rig := rogue.find_child("Skeleton3D", true, false) as Skeleton3D
	return rig.global_transform.orthonormalized() * rig.get_bone_pose(rig.find_bone(part))


# The skip's bucket lies upside down on it, the tender's boom stands straight up.
func _locked(rogue: Node3D) -> bool:
	match String(rogue.kind):
		"rogue_skip":
			return _bone(rogue, "SkipBucket").basis.y.y < -0.99
		"rogue_tender":
			return -_bone(rogue, "TenderBoom").basis.z.y > 0.99 and -_bone(rogue, "TenderHarpoon").basis.z.y > 0.99
	return false


func _solid_where_drawn(rogue: Node3D) -> bool:
	if String(rogue.kind) != "rogue_tender":
		return true
	# Held still, so that the space knows where it stands.
	var ran := rogue.is_physics_processing()
	rogue.set_physics_process(false)
	await physics_frame
	await physics_frame
	var rig := rogue.find_child("Skeleton3D", true, false) as Skeleton3D
	var boom := rig.find_bone("TenderBoom")
	var drawn: Vector3 = rig.global_transform * (rig.get_bone_pose(boom) * BOOM_FAR)
	var turned := 1.5 if rogue.leaving else 0.0
	var other: Vector3 = rig.global_transform * (rig.get_bone_rest(boom).origin + Quaternion(Vector3.RIGHT, 1.5 - turned) * BOOM_FAR)
	var fits := _solid(rogue, drawn) and not _solid(rogue, other)
	rogue.set_physics_process(ran)
	return fits


func _solid(rogue: Node3D, at: Vector3) -> bool:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = at
	query.collision_mask = rogue.collision_layer
	return rogue.get_world_3d().direct_space_state.intersect_point(query).any(func(hit): return hit.collider == rogue)


# What one blow is answered with.
func _answers(rogue: Node3D, kind: String) -> Dictionary:
	var juice = game.presentation.juice
	var vfx = game.presentation.vfx
	var audio = game.presentation.audio
	await _wait(1.0)
	juice.flush()
	juice.reset_stops()
	audio.clear_sound_gap()
	audio.cue_log.clear()
	stops = 0
	deflected = 0
	var spray: int = vfx.spawned.get("impact_spray", 0)
	var dust: int = vfx.spawned.get("burst_dust", 0)
	var speed: Vector3 = game.player.body().linear_velocity
	var health: float = rogue.hp
	game.ctx.spawner.strike(rogue, kind, 40.0)
	juice.flush()
	var loud := []
	if vfx.spawned.get("impact_spray", 0) > spray:
		loud.append("spray")
	if stops > 0:
		loud.append("stop")
	return {"lost": health - rogue.hp, "deflected": deflected, "loud": loud, "light": rogue.flash_amount(),
		"heard": audio.cue_log.filter(func(cue): return cue[2] == "now").map(func(cue): return cue[1]),
		"dust": int(vfx.spawned.get("burst_dust", 0)) - dust, "pushed": (game.player.body().linear_velocity - speed).length()}


# On open ground the ball rolls right at it. How much of its speed it has kept at the slowest, against the same roll with
# nobody there, and what became of the machine.
func _rolled_over(rogue: Node3D, side: float, speed: float) -> Dictionary:
	var stood := rogue.global_position
	var slowest := []
	var out := {}
	for there in [true, false]:
		# The crane would leap away before the ball is there.
		rogue.set_physics_process(there and rogue.kind != "rogue_crane")
		rogue.velocity = Vector3.ZERO
		rogue.end_throw()
		var z: float = OPEN_GROUND.y + rogue.radius + RUN_IN_M
		rogue.global_position = game.ctx.terrain.drop_point(OPEN_GROUND.x if there else OPEN_GROUND.x + 60.0, z, rogue.half_height + 0.1)
		rogue.rotation.y = deg_to_rad(side)
		game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y, Tuning.RADIUS + 0.05), Vector3.BACK * speed)
		game.camera.snap(Vector3.BACK)
		# The last blow is over: the crane, held still since, could not say so itself.
		game.player.exceptions.release(rogue)
		if there and T.plant_active("--plant-stands-firm"):
			# Held still, and out of the world's hands, which would send it home again.
			game.world.rogue = null
			rogue.set_physics_process(false)
			rogue.leaving = false
		deflected = 0
		var links := [0]
		var ran := func(_body): links[0] += 1
		game.player.ran_through.connect(ran)
		# The crane stands still for the ball only up to the blow.
		var wakes := func(_e, _k, _p, _pl): rogue.set_physics_process(true)
		game.events.strike_deflected.connect(wakes)
		var least := INF
		var shoved := 0.0
		var quarter := 0.0
		var nearest := INF
		var met := -1
		var hidden := 0
		var ticks := roundi((2.0 * RUN_IN_M + 2.0 * rogue.radius) / speed * Engine.physics_ticks_per_second)
		for i in ticks:
			await physics_frame
			if deflected > 0 and T.plant_active("--plant-stays-in-line"):
				rogue.set_physics_process(false)
			if deflected > 0 and rogue.leaving:
				shoved = maxf(shoved, absf(rogue.global_position.x - OPEN_GROUND.x))
				met = i if met < 0 else met
				@warning_ignore("integer_division")
				if i - met <= Engine.physics_ticks_per_second / 4:
					quarter = shoved
				if rogue.gone_at_lens and not rogue.covers_line(game.player.shown_position(), game.camera.cam.global_position):
					hidden += 1
			nearest = minf(nearest, Footprint.gap(rogue, game.player.ball_position()) - Tuning.RADIUS)
			least = minf(least, game.player.body().linear_velocity.dot(Vector3.BACK))
		game.player.ran_through.disconnect(ran)
		game.events.strike_deflected.disconnect(wakes)
		rogue.leaving = rogue.sent_home
		game.world.rogue = rogue
		slowest.append(least)
		if there:
			out = {"shoved": shoved, "quarter": quarter, "nearest": nearest, "hidden": hidden, "deflected": deflected, "chain": links[0]}
	out["kept"] = slowest[0] / slowest[1]
	rogue.global_position = stood
	rogue.velocity = Vector3.ZERO
	rogue.end_throw()
	game.player.reset_to(game.ctx.terrain.drop_point(stood.x + BESIDE_M, stood.z, Tuning.RADIUS + 0.05))
	game.camera.snap(Vector3.LEFT)
	if rogue.kind == "rogue_crane":
		# Down again, if it leapt: in the air it lets the ball pass without a blow.
		for i in 5 * Engine.physics_ticks_per_second:
			if not rogue.in_flight():
				break
			rogue.set_physics_process(true)
			await physics_frame
	rogue.set_physics_process(not opens and rogue.kind != "rogue_crane")
	return out


# The player looks at it, sees what the hook would take, and throws.
func _hook_thrown(rogue: Node3D) -> Dictionary:
	var marked := 0
	var stood := rogue.global_position
	rogue.set_physics_process(false)
	game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y, Tuning.RADIUS + 0.05))
	rogue.global_position = game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y + THROWN_M, rogue.half_height + 0.2)
	game.camera.snap(game.player.shown_position().direction_to(rogue.global_position))
	for i in 10:
		await physics_frame
		marked += int(game.player.kit.aim.get("body") == rogue or game.player.kit.aim.get("beyond", {}).get("body") == rogue)
	game.presentation.audio.clear_sound_gap()
	game.presentation.audio.cue_log.clear()
	deflected = 0
	game.player.source.press["harpoon_pressed"] = true
	await _wait(0.8)
	var hooked: bool = game.player.kit.hooked
	rogue.global_position = stood
	rogue.set_physics_process(not opens and rogue.kind != "rogue_crane")
	game.player.reset_to(game.ctx.terrain.drop_point(stood.x + BESIDE_M, stood.z, Tuning.RADIUS + 0.05))
	game.camera.snap(Vector3.LEFT)
	return {"marked": marked, "deflected": deflected, "hooked": hooked,
		"heard": game.presentation.audio.cue_log.map(func(cue): return cue[1])}


# The ball really rolls into it.
func _rammed(rogue: Node3D) -> Dictionary:
	var rams := [0]
	var ram := func(body: Node3D, _kind: String, _force: float) -> void: rams[0] += int(body == rogue)
	game.player.struck.connect(ram)
	game.presentation.audio.clear_sound_gap()
	game.presentation.audio.cue_log.clear()
	deflected = 0
	var health: float = rogue.hp
	var side: Vector3 = rogue.global_basis.x
	side = Vector3(side.x, 0.0, side.z).normalized()
	var from: Vector3 = rogue.global_position + side * RUN_UP_M
	game.player.reset_to(game.ctx.terrain.drop_point(from.x, from.z, Tuning.RADIUS + 0.05), -side * RAM_MPS)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if rams[0] > 0:
			break
	await physics_frame
	game.player.struck.disconnect(ram)
	await _wait(0.5)
	return {"bent": not rogue.active_diegetic_statuses().is_empty(), "rams": rams[0], "deflected": deflected, "lost": health - rogue.hp,
		"heard": game.presentation.audio.cue_log.map(func(cue): return cue[1])}
