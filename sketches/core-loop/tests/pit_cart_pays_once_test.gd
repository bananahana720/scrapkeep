extends SceneTree
# smoke: timeout=600s fixed-fps=60

# The Pit's loaded cart is a cart and two chocks, and the ball may meet any of them first. The game is closed and
# continued twice, and each time the ball meets another part: the cart has still paid once. So it has after a Continue
# from a save that was written before the parts knew of each other, for that save holds the same names. Whoever leaves
# the park and enters it anew finds everything in it anew: the walled cache shut and the cart unpaid.
# PLANT --plant-apart -> [has paid once], every part pays for itself

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 3
const CART := "moab_bench_cart"
# Aside of the middle, where the ball starts, and the way it rolls.
const MEETS := {"cart": [0.0, -160.0, 1.0], "chock1": [1.1, -143.0, -1.0], "chock-1": [-1.1, -143.0, -1.0]}
const ORDERS := [["cart", "chock1", "chock-1"], ["chock1", "cart", "chock-1"], ["chock-1", "chock1", "cart"]]

var _t := T.new("pit_cart_pays_once_test")
var _c


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for order: Array in ORDERS:
		_c = Continued.new(self, "pit_cart_pays_once_test")
		await _c.start(STAGE)
		await _stand()
		var pays := int(_row().scrap_reward)
		_t.check("the cart is worth something", pays > 0)
		var met := PackedStringArray()
		for k in order.size():
			var part: String = order[k]
			if k > 0:
				_c.game.flow.keep_now()
				_t.check("%s: Continue goes on" % ", ".join(met), await _c.again())
				await _stand()
				_t.eq("%s: after Continue the cart stands again" % ", ".join(met), _c.game.world.falls.state_of(CART), "held")
			met.append(part)
			await _meet(part)
			_t.eq("met at %s, with a Continue between: the cart has paid once" % ", ".join(met), _paid(), pays)
		if order == ORDERS[0]:
			await _anew(pays)
		_c.close()
	quit(_t.verdict())


func _anew(pays: int) -> void:
	var sites: Array = _c.game.world.activities.sites.filter(func(s) -> bool: return s.wall != null)
	_c.game.world.activities.carve_near(sites[0].global_position, 0.5)
	_t.check("a walled cache is opened", sites[0].done)
	var id: String = sites[0].given_id
	for stage: int in [STAGE + 1, STAGE]:
		_c.game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
		await _c.built()
	await _stand()
	var again: Array = _c.game.world.activities.sites.filter(func(s) -> bool: return s.given_id == id)
	_t.check("left and entered anew, the cache is shut again", again.size() == 1 and not again[0].done)
	_t.eq("and the cart has paid nothing yet", _paid(), 0)
	await _meet("chock1")
	_t.eq("and pays once more, as the cache does", _paid(), pays)


func _stand() -> void:
	_c.game.ctx.calm = true
	for i in 500:
		if _c.game.world.falls != null and _c.game.ctx.terrain.is_ready(STAGE):
			break
		await physics_frame
	_t.check("falls and terrain are ready", _c.game.world.falls != null and _c.game.ctx.terrain.is_ready(STAGE))
	await _c.ticks(40)
	if T.plant_active("--plant-apart"):
		for part: String in _c.game.world.falls.parts_of(CART):
			_c.game.ctx.destructibles.share_pay([part])


func _row() -> Dictionary:
	return _c.game.ctx.terrain.map_for(STAGE).park.fall_rows.filter(func(row: Dictionary) -> bool: return row.id == CART)[0]


func _paid() -> int:
	return int(_c.game.ctx.destructibles.loot().scrap)


func _meet(part: String) -> void:
	var how: Array = MEETS[part]
	var at := Vector3(float(_row().at[0]) + how[0], 0.0, how[1])
	at.y = _c.game.ctx.terrain.height(at.x, at.z) + 1.03
	_c.game.player.reset_to(at, Vector3(0.0, 0.0, how[2]) * 12.0)
	await _c.ticks(60)
	_t.check("the ball at %s breaks the cart loose" % part, _c.game.world.falls.state_of(CART) != "held")
	_t.check("and %s went first" % part, _c.game.ctx.destructibles.break_order().any(func(id: String) -> bool: return id.ends_with("_" + part)),
			str(_c.game.ctx.destructibles.break_order()))
