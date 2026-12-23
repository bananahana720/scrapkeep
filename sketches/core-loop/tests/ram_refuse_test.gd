extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MotionSettings := preload("res://src/core/motion_prefs.gd")

# A hit never buys, bets, bleeds or chooses. On the launch table, at 60, 90 and 120 Hz, a ball set
# coasting with a full purse at everything that costs something by choice:
#   touch  under the hit speed it gives no answer;
#   hit    it answers with one knock, a shake that ends where it began and a swell of its sign,
#          and takes no scrap, cogs, cores or hull and gives no part.
# The shake moves only what is drawn: the ball's speed is the same with it and without.
# Planted faults, each must fail: "plant_deaf" raises the hit speed out of reach, "plant_press"
# presses E after the hit, "plant_shove" slows the ball when the thing answers.
# Every wait is counted in physics frames; none reads the wall clock.

const RATES := [60, 90, 120]
const HIT_MPS := 14.0
const TOUCH_MPS := 4.0
const BALL_Y := 1.05
const RUN_M := 6.0
const LOSS_MPS := 0.35
# The stage each stands on, and how its id begins. A ward stands on whichever later park has one.
const THINGS := [
	{"what": "the bet crate", "stages": [1], "id": "dam_bet_crate"},
	{"what": "the contract chest", "stages": [1], "id": "contract_"},
	{"what": "the counter's chest", "stages": [1], "id": "trade_"},
	{"what": "the blood shrine", "stages": [1], "id": "risk_dam_roof_ramp"},
	{"what": "a healing ward", "stages": [3, 4, 5, 6], "id": "ward_"},
]

var _t := preload("res://tests/support/t.gd").new("ram_refuse_test")
var _game
# A script error drops the rest of its part and nothing else: each part says it reached its end.
var _ran := 0


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _fresh(row: Dictionary):
	for stage: int in row.stages:
		_game.ctx.given.begin()
		_game.world.rescue.forget()
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		await _frames(Engine.physics_ticks_per_second)
		for device in _game.ctx.root.get_node("Interact").devices:
			if is_instance_valid(device) and not device.is_queued_for_deletion() and String(device.id).begins_with(row.id):
				if _t.plant_active("plant_deaf"):
					device.spec["hard"] = 1000.0
				_game.run.scrap = 500
				_game.run.cogs = 500
				_game.run.bonus_cores = 20
				_game.run.hp = _game.run.max_hp
				return device
	return null


# What a ram must never change.
func _purse(device) -> Array:
	return [_game.run.scrap, _game.run.cogs, _game.run.bonus_cores, _game.run.hp, _game.run.parts.size(), device.spent]


# The ball's way at the thing's first box, from whichever side the ground is levellest.
func _way(device) -> Dictionary:
	var box: Dictionary = device.knock_boxes()[0]
	var centre: Vector3 = device.global_transform * (box.at as Vector3)
	var floor_y: float = centre.y - (box.at as Vector3).y
	var best := {}
	for side: Vector3 in [device.global_basis.z, -device.global_basis.z, device.global_basis.x, -device.global_basis.x]:
		var from := Vector3(side.x, 0.0, side.z).normalized()
		var most := 0.0
		for out in [RUN_M, 4.5, 3.0]:
			var at: Vector3 = centre + from * out
			most = maxf(most, absf(_game.ctx.terrain.height(at.x, at.z) - floor_y))
		if best.is_empty() or most < best.most:
			best = {"most": most, "from": from, "centre": centre, "floor": floor_y}
	return best


func _roll(device, speed: float) -> Dictionary:
	var way := _way(device)
	var into: Vector3 = -(way.from as Vector3)
	var start: Vector3 = way.centre + (way.from as Vector3) * RUN_M
	start.y = float(way.floor) + BALL_Y
	_game.camera.snap(into)
	_game.player.reset_to(start, into * speed)
	_game.player.body().global_position = start
	var views: Array = device.find_children("*", "MeshInstance3D", true, false)
	var home: Array = views.map(func(view): return view.global_position)
	var knocks: int = device.knocks
	var speeds: Array = []
	var shaken := 0.0
	var swell := 1.0
	for tick in int(Engine.physics_ticks_per_second * (RUN_M / speed + 0.6)):
		await physics_frame
		var v: Vector3 = _game.player.state.velocity
		if _t.plant_active("plant_shove") and device.knocks > knocks and not MotionSettings.reduced_motion:
			_game.player.reset_to(_game.player.ball_position(), v * 0.5)
			knocks = device.knocks
		speeds.append(Vector2(v.x, v.z).length())
		for i in views.size():
			if is_instance_valid(views[i]):
				shaken = maxf(shaken, views[i].global_position.distance_to(home[i]))
		if device.prompt != null:
			swell = maxf(swell, device.prompt.scale.x)
	var left := 0.0
	for i in views.size():
		if is_instance_valid(views[i]):
			left = maxf(left, views[i].global_position.distance_to(home[i]))
	return {"speeds": speeds, "shaken": shaken, "left": left, "swell": swell}


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.run.run_seed_override = 4242
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true

	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		for row: Dictionary in THINGS:
			var at := "%s at %d Hz" % [row.what, rate]
			var device = await _fresh(row)
			if device == null:
				_t.check("%s stands" % at, false)
				continue
			var before := _purse(device)
			await _roll(device, TOUCH_MPS)
			_t.eq("a touch gets no answer from %s" % at, device.knocks, 0)

			device = await _fresh(row)
			before = _purse(device)
			var hit := await _roll(device, HIT_MPS)
			if _t.plant_active("plant_press"):
				_game.ctx.root.get_node("Interact").fire(device)
				await _frames(rate)
			_t.check("a hit is answered by %s" % at, device.knocks >= 1, "%d knocks" % device.knocks)
			_t.check("it shakes and settles where it was: %s" % at, hit.shaken > 0.03 and hit.left < 0.01,
				"%.3f m, left %.3f" % [hit.shaken, hit.left])
			_t.check("its sign swells: %s" % at, hit.swell > 1.15, "%.2f" % hit.swell)
			_t.eq("the hit takes and gives nothing: %s" % at, _purse(device), before)

			MotionSettings.reduced_motion = true
			device = await _fresh(row)
			var still := await _roll(device, HIT_MPS)
			MotionSettings.reduced_motion = false
			_t.check("with reduced motion it stands still: %s" % at, still.shaken < 0.01, "%.3f m" % still.shaken)
			var apart := 0.0
			for i in mini(hit.speeds.size(), still.speeds.size()):
				apart = maxf(apart, absf(float(hit.speeds[i]) - float(still.speeds[i])))
			_t.check("the answer costs the ball no speed: %s" % at, apart <= LOSS_MPS, "%.2f m/s apart" % apart)
			_ran += 1

	_t.eq("every part ran to its end", _ran, RATES.size() * THINGS.size())
	quit(_t.verdict())
