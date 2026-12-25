# smoke: solo timeout=300s
extends SceneTree

# A rogue on its way home cannot be hurt, and says so (rogue.gd hit_is_futile). At 60, 90 and 120 Hz: it locks down, and
# a hit on it gets the "no" of every hit that changes nothing: one dull clank and grey dust, no spray, no stop, no light.
# The ball rolls on as it did. What it meets of the machine is where the machine is drawn. Fighting on, it opens again and
# a hit counts as before.
# PLANT --plant-open -> [60 Hz, rogue_skip going home: it is locked down], [60 Hz, rogue_tender going home: it is locked down]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const KINDS := ["rogue_skip", "rogue_tender", "rogue_crane"]
const HITS := ["ram", "slam", "cannon"]
const BESIDE_M := 22.0
const FOLDED_S := 1.2
const RUN_UP_M := 14.0
const RAM_MPS := 30.0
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
	game.flow.open_warden_fight()
	await _wait(0.1)
	t.check(says + "going home: it goes", rogue.leaving)
	if opens:
		rogue.set_physics_process(false)
		rogue.leaving = false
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
	if kind != "rogue_crane":
		var rolled := await _rammed(rogue)
		t.check(says + "going home: a ball that rolls into it hears it too", rolled.rams > 0 and rolled.deflected > 0
			and "armor_holds" in rolled.heard and rolled.lost == 0.0, str(rolled))
		t.check(says + "going home: and it does not bend", not rolled.bent)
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
