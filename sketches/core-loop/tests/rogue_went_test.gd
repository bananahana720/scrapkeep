# smoke: solo timeout=300s
extends "res://tests/rogue_locked_test.gd"

# A rogue is no Warden, and it never just vanishes. At 60, 90 and 120 Hz, in the park: while it fights near the ball its
# plate stays, in the picture or not, and far off it goes. Sent home, beaten and wrecked are each said once, in few words.
# PLANT --plant-wordless -> [60 Hz: sent home it says so, once]

const BossPlate := preload("res://src/ui/boss_plate.gd")
const UNSEEN_S := 5.0
const FAR_M := 130.0
const MOST_WORDS := 8

var said: Array[String] = []


func _initialize() -> void:
	t = T.new("rogue_went_test")
	super._initialize()


func _goes_home(hz: int, kind: String) -> void:
	if kind != "rogue_crane":
		return
	var says := "%d Hz: " % hz
	var hears := func(how: String, crew: String): said.append(BossPlate.WENT[how].format({"crew": crew}))
	if not T.plant_active("--plant-wordless"):
		game.world.rogue_went.connect(hears)
	said.clear()
	var plan: Dictionary = game.world.rogue_plan.duplicate(true)
	var rogue := await _meets(plan, 1)
	if not t.check(says + "it is met", is_instance_valid(rogue)):
		return
	rogue.set_physics_process(false)
	_beside(rogue, BESIDE_M, Vector3.FORWARD)
	await _wait(0.3)
	t.check(says + "in the picture it has its plate", _shown())
	_beside(rogue, BESIDE_M, Vector3.BACK)
	await _wait(UNSEEN_S)
	t.check(says + "behind the player it still has it", _shown())
	_beside(rogue, FAR_M, Vector3.BACK)
	await _wait(UNSEEN_S)
	t.check(says + "far off it has none", not _shown())
	_beside(rogue, BESIDE_M, Vector3.FORWARD)
	rogue.set_physics_process(true)
	game.flow.open_warden_fight()
	await _wait(0.2)
	_said(says + "sent home it says so, once", "home", rogue)
	t.check(says + "and it has no plate beside the Warden", not _shown())
	game.flow.unseal()
	rogue.queue_free()
	game.world.rogue = null
	await _wait(0.2)

	rogue = await _meets(plan, 1)
	rogue.take_damage(rogue.max_hp)
	await _wait(0.2)
	_said(says + "beaten it says so, once", "beaten", rogue)
	rogue.queue_free()
	game.world.rogue = null
	await _wait(0.2)

	rogue = await _meets(plan, 2)
	rogue.take_damage(rogue.max_hp * 2.0)
	await _wait(0.2)
	_said(says + "wrecked it says so, once", "wrecked", null)
	game.world.rogue = null
	if game.world.rogue_went.is_connected(hears):
		game.world.rogue_went.disconnect(hears)


func _meets(plan: Dictionary, meeting: int) -> Node3D:
	game.world.rogue_plan = plan.merged({"kind": "rogue_crane", "meeting": meeting}, true)
	game.player.reset_to(game.ctx.terrain.drop_point(plan.at.x + BESIDE_M, plan.at.y, Tuning.RADIUS + 0.05))
	game.ctx.calm = false
	for i in 30:
		await physics_frame
		if is_instance_valid(game.world.rogue):
			break
	game.ctx.calm = true
	var rogue: Node3D = game.world.rogue
	if is_instance_valid(rogue):
		rogue.begin_act(rogue.Act.OPEN)
		await _wait(0.2)
	return rogue


func _beside(rogue: Node3D, metres: float, look: Vector3) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(rogue.global_position.x, rogue.global_position.z + metres, Tuning.RADIUS + 0.05))
	game.camera.snap(look)


func _shown() -> bool:
	var plate = game.hud.boss_plate
	return plate != null and plate.rogue() and plate.active() and plate.in_mind()


func _said(says: String, how: String, _rogue: Node3D) -> void:
	var words: String = BossPlate.WENT[how].format({"crew": "14"})
	t.check(says, said == [words] and words.split(" ").size() <= MOST_WORDS and _reads(words), str(said))
	said.clear()


# The words stand on the screen, or wait for the card that is there first.
func _reads(words: String) -> bool:
	return game.hud.find_children("*", "Label", true, false).any(func(label): return label.text == words and label.is_visible_in_tree())
