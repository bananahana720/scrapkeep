extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# PLANT --plant-keeps-the-part -> [given back three times leaves the run as it was]

# The hook that just sold a piece takes it back with the use key for the full price, while the ball stays at the rack and
# buys nothing else. The run is then what it was before the sale: cogs, parts, health, the price of the next piece. What
# brought more than itself, or has already done something for the ball, stays bought. Nothing goes over Continue: a piece
# bought stays bought, and one given back hangs again. In a fight close by the hook winds up like every other.
# On the first park, at 60, 90 and 120 Hz.

const Continued := preload("res://tests/support/continued_run.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Parts := HookRacks.Parts
const Relics := HookRacks.Relics
const RackWords := preload("res://src/ui/rack_words.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RATES := [60, 90, 120]
const COGS := 5000
const TIMES := 3
const SETTLE_S := 1.0
# From here the whole sign is in the picture, also the one that hangs highest.
const AWAY_M := 7.0
# From one press to the next that counts.
const AGAIN_S := HookRacks.BUY_AGAIN_S + 0.3
const HEFT_PART := "ballast_drum"
const HEAD := "grapple_mut:hot_wire"
# What a save counts of time and of what was seen, not of what the player owns. The first trade of a run also hands in the
# ledger leaves, for good ("racks/known").
const COUNTS := ["run_time", "stage_time", "metrics", "wear_accum", "entry_", "camera_yaw", "/yaw", "/ball", "profile.json", "/facing", "/at", "start_at", "since_", "/clock", "/time", "active/charges", "active/progress", "racks/known"]

var _t := T.new(_suite())
var _c
var _game
var _racks
var _start := Vector3.ZERO
var _hz := ""


func _suite() -> String:
	return "purchase_given_back_test"


func _initialize() -> void:
	_c = Continued.new(self, _suite())
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		_hz = "%d Hz: " % hz
		await _enter()
		await _part()
		await _repair()
		await _swap()
		await _dear()
		await _ends()
		await _fight()
	await _continued()
	await _c.built()
	_c.close()
	quit(_t.verdict())


func _enter() -> void:
	_game = _c.game
	_racks = _game.build.racks
	_game.ctx.calm = true
	_game.flow.retry_stage()
	await _steps(5)
	_start = _game.player.ball_position()
	if _game.run.start_pick_pending():
		_game.run.take_start_pick(0)
	_game.run.cogs = COGS


func _part() -> void:
	var rack = _hang([_ware("static_burr"), _ware(_plain("static_burr"))])
	await _stay(rack, 0, SETTLE_S)
	var price: int = rack.price(rack.hooks[0].row)
	var before := _own()
	for i in TIMES:
		if not _t.check(_hz + "the use key buys", await _press(rack, 0) and _game.run.cogs == COGS - price and "static_burr" in _game.run.parts, "cogs %d" % _game.run.cogs):
			return
		_t.check(_hz + "right after it the key takes nothing", not _racks.can_buy() and _racks.on_the_key().is_empty())
		await _stay(rack, 0, AGAIN_S)
		_t.check(_hz + "the hook hangs down and says what the key does", rack.hooks[0].hoist <= 0.0 and rack.hooks[0].part == null and rack.hooks[0].leaf.visible \
			and _says() == "Give back for %d cogs" % price and _game.hud.rack_name.plate.keycap != "", _says())
		await _press(rack, 0)
		if T.plant_active("--plant-keeps-the-part"):
			_game.run.parts.append("static_burr")
		await _stay(rack, 0, AGAIN_S)
	var apart := Continued.fields_apart(before, _own())
	_t.check(_hz + "given back three times leaves the run as it was", apart.is_empty(), ", ".join(apart).left(600))
	_t.check(_hz + "and the piece hangs for the same price", rack.hooks[0].trades() and rack.price(rack.hooks[0].row) == price and _says().contains("%d cogs, you have %d" % [price, COGS]), _says())


func _repair() -> void:
	var rack = _hang([_ware("static_burr"), {"kind": HookRacks.REPAIR, "id": "", "tier": 1, "fits": "", "last": true}])
	var hurt: float = _game.run.max_hp * 0.4
	_game.run.hp = hurt
	await _stay(rack, 1, SETTLE_S)
	await _press(rack, 1)
	_t.check(_hz + "a repair heals", _game.run.hp > hurt + 1.0 and _game.run.cogs < COGS, "%.1f, then %.1f" % [hurt, _game.run.hp])
	var healed: float = _game.run.hp
	await _stay(rack, 1, AGAIN_S)
	healed = _game.run.hp - healed
	await _press(rack, 1)
	_t.check(_hz + "given back, the health goes and the cogs return", absf(_game.run.hp - hurt - healed) < 0.5 and _game.run.cogs == COGS, "%.1f, cogs %d" % [_game.run.hp, _game.run.cogs])
	await _stay(rack, 1, AGAIN_S)
	await _press(rack, 1)
	_game.run.hp -= 1.0
	await _stay(rack, 1, AGAIN_S)
	_t.check(_hz + "a repair that has taken a blow stays bought", _racks.on_the_key().is_empty() and not await _press(rack, 1) and _game.run.cogs < COGS)
	_game.run.hp = _game.run.max_hp


func _swap() -> void:
	var mate := _mate(HEAD)
	var rack = _hang([_ware(mate), _ware("static_burr")])
	for id: String in _halves(HEAD) + _halves(mate) + [HEAD]:
		if id not in _game.run.parts:
			_game.run.add_part(id, "test")
	_game.run.cogs = COGS
	var had: Array = _game.run.parts.duplicate()
	await _stay(rack, 0, SETTLE_S)
	await _press(rack, 0)
	if not _t.check(_hz + "a piece takes the place of another", mate in _game.run.parts and HEAD not in _game.run.parts and rack.hooks[0].spent, str(_game.run.parts)):
		return
	await _stay(rack, 0, AGAIN_S)
	_t.check(_hz + "the sign says which one comes back", _says().begins_with("%s comes back\nGive back for " % RackWords.name_of(HEAD)), _says())
	await _press(rack, 0)
	_t.check(_hz + "given back, the old one is on the ball again", _game.run.parts == had and _game.run.cogs == COGS and not rack.hooks[0].spent, str(_game.run.parts))
	await _stay(rack, 0, AGAIN_S)
	_t.check(_hz + "and the new one hangs on its hook", rack.hooks[0].trades() and rack.hooks[0].part.position.distance_to(Vector3.DOWN * HookRacks.ROPE) < 0.1)


func _dear() -> void:
	_racks.lay_out(null, 1)
	_reset_run()
	var id: String = Relics.part_of(Relics.eligible(_game.run.class_id(), {}, _game.player.tree, 0)[0])
	var facing := Vector3.BACK
	var at: Vector3 = _ground(_start)
	# Its name hangs with the gates, which stay closed here.
	var offers: Callable = _racks.dear_offers
	_racks.dear_offers = Callable()
	var rack = _racks.hang_dear(at, facing, id, 1)
	await _stay(rack, 0, HookRacks.DEAR_WAIT_S + SETTLE_S)
	var had: Array = _game.run.parts.duplicate()
	var price: int = rack.price(rack.hooks[0].row)
	_t.check(_hz + "a dear piece is bought", await _press(rack, 0) and id in _game.run.parts and _game.run.cogs == COGS - price)
	await _stay(rack, 0, AGAIN_S)
	_t.check(_hz + "beside the gates its sign says the same", _racks.dear_on_sale().get("back", false) and _racks.dear_on_sale().get("price", 0) == price)
	await _press(rack, 0)
	_t.check(_hz + "and it is given back", _game.run.parts == had and _game.run.cogs == COGS and Relics.held(_game.run.parts).is_empty())
	_racks.dear_offers = offers


# All that ends the offer.
func _ends() -> void:
	var other := _plain("static_burr")
	var rack = _hang([_ware("static_burr"), _ware(other)])
	await _stay(rack, 0, SETTLE_S)
	await _press(rack, 0)
	var left: int = _game.run.cogs
	_game.player.reset_to(_under(rack, 0) + Vector3.BACK * (HookRacks.LEFT_M + 8.0))
	await _steps(3)
	await _stay(rack, 0, AGAIN_S)
	_t.check(_hz + "a ball that left the rack finds the hook empty", rack.hooks[0].hoist >= 1.0 and not rack.hooks[0].open and _game.run.cogs == left)

	rack = _hang([_ware("static_burr"), _ware(other)])
	await _stay(rack, 0, SETTLE_S)
	await _press(rack, 0)
	await _stay(rack, 1, AGAIN_S)
	await _press(rack, 1)
	left = _game.run.cogs
	await _stay(rack, 0, AGAIN_S)
	_t.check(_hz + "the next purchase makes the first one final", other in _game.run.parts and rack.hooks[0].back.is_empty() and not rack.hooks[1].back.is_empty() and _game.run.cogs == left, str(_game.run.parts))

	rack = _hang([_ware(HEFT_PART), _ware(other)])
	await _stay(rack, 0, SETTLE_S)
	await _press(rack, 0)
	_t.check(_hz + "what brought scrap along stays bought", HEFT_PART in _game.run.parts and rack.hooks[0].back.is_empty())


func _fight() -> void:
	var rack = _hang([_ware("static_burr"), _ware(_plain("static_burr"))])
	await _stay(rack, 0, SETTLE_S)
	await _press(rack, 0)
	var left: int = _game.run.cogs
	var machine = _game.combat.spawn_enemy("chaser", _ground(_under(rack, 0) + Vector3.BACK * 9.0))
	machine.set_physics_process(false)
	_game.ctx.events.enemy_struck.emit(machine, "ram", 10.0)
	await _stay(rack, 0, AGAIN_S)
	_t.check(_hz + "in a fight close by the hook is wound up and takes nothing back", rack.hooks[0].hoist >= 1.0 and not await _press(rack, 0) and _game.run.cogs == left)
	machine.queue_free()
	await _steps(2)


func _continued() -> void:
	for back: bool in [false, true]:
		await _enter()
		var rack = _hang([_ware("static_burr"), _ware(_plain("static_burr"))])
		await _stay(rack, 0, SETTLE_S)
		await _press(rack, 0)
		if back:
			await _stay(rack, 0, AGAIN_S)
			await _press(rack, 0)
		var cogs: int = _game.run.cogs
		_game.flow.keep_now()
		var what := "given back" if back else "bought"
		if not _t.check("Continue after a piece was %s" % what, await _c.again()):
			return
		await _c.built()
		_game = _c.game
		_racks = _game.build.racks
		_game.ctx.calm = true
		rack = _racks.racks.filter(func(one) -> bool: return one.hooks[0].row["id"] == "static_burr")[0]
		await _stay(rack, 0, AGAIN_S)
		_t.check("after Continue the run has what it had, %s" % what, _game.run.cogs == cogs and ("static_burr" in _game.run.parts) != back)
		_t.check("after Continue the hook is %s" % ("full, at the first price" if back else "empty and gives nothing back"),
			(rack.hooks[0].trades() and rack.purchases == 0) if back else (not rack.hooks[0].open and rack.hooks[0].back.is_empty() and rack.purchases == 1))


# A rack that sells these. It is the only one in the park.
func _hang(rows: Array):
	_racks.lay_out(null, 1)
	_reset_run()
	var rack = _racks.hang_shop(_ground(_start), Vector3.BACK, 1)
	for i in rows.size():
		rack.hooks[i].row = rows[i]
		rack.hooks[i].signs_for = 0
	return rack


func _reset_run() -> void:
	for id in _game.run.parts.duplicate():
		_game.run.remove_part(id)
	_game.build.recompute()
	_game.run.cogs = COGS
	_game.run.hp = _game.run.max_hp


func _ware(id: String) -> Dictionary:
	return {"kind": HookRacks.PART, "id": id, "tier": 1, "fits": ""}


# A part of another look that swaps with nothing.
func _plain(id: String) -> String:
	return "flywheel" if id == "static_burr" else "static_burr"


func _halves(id: String) -> Array:
	return HookRacks.Synergies.evolution_pair(id)


func _mate(id: String) -> String:
	var rows: Dictionary = Parts.GRAPPLE_MUTATIONS
	var mine: Dictionary = rows[Parts.grapple_mutation_id_of(id)]
	for mut in rows:
		if rows[mut]["part_id"] != id and rows[mut]["swaps"] == mine["swaps"]:
			return rows[mut]["part_id"]
	return ""


func _own() -> Dictionary:
	var out := {}
	var saved: Dictionary = _c.saved_now()
	for line in _flat(saved, ""):
		if not COUNTS.any(func(skip: String) -> bool: return line[0].contains(skip)):
			out[line[0]] = line[1]
	return out


func _flat(doc: Variant, at: String) -> Array:
	var out := []
	if doc is Dictionary:
		for key in doc:
			out.append_array(_flat(doc[key], "%s/%s" % [at, key]))
	elif doc is Array:
		out.append([at + "/size", doc.size()])
		for i in doc.size():
			out.append_array(_flat(doc[i], "%s/%d" % [at, i]))
	else:
		out.append([at, doc])
	return out


func _says() -> String:
	return String(_game.hud.rack_name.plate.parts()["detail"]) if _game.hud.rack_name.plate.visible else ""


# The use key under a hook, with the sign as the player has it. Whether a purchase or its return came of it.
func _press(rack, hook: int) -> bool:
	var cogs: int = _game.run.cogs
	_game.player.source.press["mount_pressed"] = true
	_game.player.source.press["interact_pressed"] = true
	await _stay(rack, hook, 0.05)
	return _game.run.cogs != cogs


func _ground(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 0.0)


func _under(rack, hook: int) -> Vector3:
	var at: Vector3 = rack.hooks[hook].global_position + Vector3.BACK * AWAY_M
	return Vector3(at.x, _ground(at).y + Tuning.RADIUS, at.z)


# In front of a hook, looking at it, at rest.
func _stay(rack, hook: int, seconds: float) -> void:
	for i in maxi(1, roundi(seconds * Engine.physics_ticks_per_second)):
		_game.player.reset_to(_under(rack, hook))
		_game.camera.yaw = 0.0
		await physics_frame


func _steps(count: int) -> void:
	for i in count:
		await physics_frame
