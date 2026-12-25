# smoke: fixed-fps=60 timeout=600s
extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const Objectives := preload("res://src/core/objectives.gd")
const T := preload("res://tests/support/t.gd")

# The goal lamp and the goal line name the same goal, in every park:
# - An outpost whose crew is awake takes the line only while the lamp stands on it.
# - A run closed between winning an outpost and taking its part: after Continue the lamp and the line lead to that part
#   first, and leave it once it is taken.
#
# PLANT --plant-side-line -> [park_crown: an outpost the lamp has left does not take the line]
# PLANT --plant-forgets-the-part -> [park_dam: after Continue the lamp leads to the part]

const PARKS := 6

var _t := T.new("goal_continue_test")
var _c


func _initialize() -> void:
	if _t.refused:
		return
	_c = Continued.new(self, "goal_continue_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for stage in range(1, PARKS + 1):
		await _park(stage)
	_c.close()
	quit(_t.verdict())


func _park(stage: int) -> void:
	var game = _c.game
	if game.run.stage != stage:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	var tag := "%s: " % game.ctx.terrain.map().park.map
	var camp = _c.site("enemy_camp")
	if not _t.check(tag + "(premise) it has an outpost", camp != null):
		return
	await _line_follows_lamp(tag, camp)
	game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	camp = _c.site("enemy_camp")
	await _win(camp)
	if not _t.check(tag + "(premise) the outpost is won and its part lies there", camp.done and is_instance_valid(camp.pickup)):
		return
	var id: String = camp.given_id
	game.flow.keep_now()
	_t.check(tag + "Continue goes on", await _c.again())
	game = _c.game
	await _c.built()
	await _c.ticks(Engine.physics_ticks_per_second)
	if T.plant_active("--plant-forgets-the-part"):
		game.world.park_lead.begin(game.ctx.terrain.map().park.map, {})
	var lead: Dictionary = game.world.park_lead.leading()
	var part = _site(id)
	_t.check(tag + "after Continue the lamp leads to the part", lead.get("kind", "") == "prize" and lead.site == part, str(lead))
	_t.eq(tag + "and the line names it", game.hud.objective_reading().words, Objectives.lead_words("prize"))
	await _c.roll_to(part.pickup.global_position, Engine.physics_ticks_per_second / 2)
	_t.check(tag + "once it is taken the lamp leaves it", part.pickup_taken and game.world.park_lead.leading().get("site") != part)


# The crew wakes, and the lamp goes on to the Warden: from then on the line does too.
func _line_follows_lamp(tag: String, camp) -> void:
	var game = _c.game
	camp.started = true
	game.world.activities.set_physics_process(false)
	# With no limit left to take anything under, the lamp is the Warden's.
	var row: Dictionary = LockRows.park_first(game.ctx.terrain.map().park.map)
	row.most = 0
	game.world.park_lead.begin(game.ctx.terrain.map().park.map, row)
	if T.plant_active("--plant-side-line"):
		game.world.park_lead.begin(game.ctx.terrain.map().park.map, {})
	await _c.roll_to(camp.global_position + Vector3(10.0, 1.2, 0.0), Engine.physics_ticks_per_second / 2)
	_t.eq(tag + "an outpost the lamp has left does not take the line", game.hud.objective_reading().id, "find_warden")
	game.world.activities.set_physics_process(true)


# Its crew falls and its machine breaks.
func _win(camp) -> void:
	var pieces = _c.game.world.activities.camp_machines()
	# In its ring, and out of the way of the door its crew comes through.
	var behind: Vector3 = camp.global_position - camp.crew_forward * float(camp.rule.ring) * 0.7
	var beside: Vector3 = _c.game.ctx.terrain.drop_point(behind.x, behind.z, 1.2)
	for i in 60:
		await _c.roll_to(beside, 12)
		for foe in camp.pack:
			if is_instance_valid(foe) and not foe.is_dead():
				foe.take_damage(100000.0)
		if camp.started and pieces.has_piece(camp.camp_piece_id) and pieces.state_of(camp.camp_piece_id) == "intact":
			pieces.hit_piece(camp.camp_piece_id, "ram", 200.0, camp.global_position, Vector3.FORWARD, 18.0, false, "ram")
		if camp.done:
			return


func _site(id: String):
	for site in _c.game.world.activities.sites:
		if site.given_id == id:
			return site
	return null
