extends "res://tests/purchase_given_back_test.gd"
# smoke: fixed-fps=60 timeout=300s
# PLANT --plant-keeps-charges -> [with every ability empty no piece leaves more behind than it found]
# PLANT --plant-hidden-use -> [once its charge is used it stays bought, though it is full again]

# Every piece of the catalogue is bought and given back at once: with every ability empty, and with every ability full.
# Afterwards no charge, no refill, no health and no cog is more than before, but for what the seconds in between refill.
# Any use of an ability that a piece filled makes the sale final, however full it is again. A charge earned meanwhile stays.

const WorldPrompt = preload("res://src/ui/world_prompt.gd")
const HZ := 60
const MASS := 400.0
# The four that refilled an ability for nothing.
const REFILLS := ["muzzle_heart", "twin_barrel", "spare_spring"]
const CELL := "spare_cell"


func _suite() -> String:
	return "purchase_gains_nothing_test"


func _run() -> void:
	Engine.physics_ticks_per_second = HZ
	await _c.start(1)
	await _enter()
	# What the signs say is in purchase_given_back_test.
	_racks.sign_offers = Callable()
	_racks.dear_offers = Callable()
	# Some parts turn the scrap on the ball into health.
	_game.run.mass = MASS
	# The scrap may put the ball in a heavier class. It is told so by its next part, before the first piece is bought.
	_game.run.add_part("static_burr", "test")
	var pieces: Array = Parts.ids().filter(func(id: String) -> bool: return not Relics.is_relic(id))
	pieces.append_array(Relics.ids().map(Relics.part_of))
	for full: bool in [false, true]:
		var gained := []
		var back := 0
		for id: String in pieces:
			var left := _there_and_back(id, full)
			if left == "kept":
				continue
			back += 1
			if left != "":
				gained.append("%s: %s" % [id, left])
		var what := "full" if full else "empty"
		_t.check("nearly every piece can be given back, abilities %s" % what, back >= pieces.size() * 0.8, "%d of %d" % [back, pieces.size()])
		_t.check("with every ability %s no piece leaves more behind than it found" % what, gained.is_empty(), "; ".join(gained).left(900))
	for id: String in REFILLS.map(Relics.part_of) + [CELL]:
		_earned(id)
		await _used(id)
	await _c.built()
	_c.close()
	quit(_t.verdict())


func _fill(full: bool) -> void:
	var abilities = _game.player.abilities
	abilities.refill()
	if full:
		return
	for slot: String in abilities.SLOTS:
		abilities.slot(slot).charges = 0


# Lets this time pass at the racks alone, so that the whole catalogue is through in a minute.
func _pass(rack, seconds: float) -> void:
	for delta: float in [seconds * 0.5, seconds * 0.5, 0.02, 0.02, 0.02]:
		_racks.step(_under(rack, 0), Vector3.FORWARD, delta)


# "" when nothing is gained, "kept" when it cannot be given back.
func _there_and_back(id: String, full: bool) -> String:
	var rack = _hang([_ware(id)])
	_pass(rack, 0.6)
	var abilities = _game.player.abilities
	_fill(full)
	var before: Dictionary = abilities.fill()
	var most := {}
	for slot: String in before:
		most[slot] = [abilities.slot(slot).max_charges, abilities.cooldown_of(slot), abilities.id_of(slot), abilities.slot(slot).is_pressure]
	var whole: float = _game.run.max_hp
	if not _racks.buy():
		return "not bought"
	if rack.hooks[0].back.is_empty():
		return "kept"
	_pass(rack, HookRacks.BUY_AGAIN_S + 0.1)
	var seconds: float = rack.hooks[0].back["seconds"] + 0.05 if not rack.hooks[0].back.is_empty() else 0.0
	if not _racks.buy() or id in _game.run.parts:
		return "not given back"
	if T.plant_active("--plant-keeps-charges"):
		abilities.grant(abilities.SPECIAL, 1)
	var now: Dictionary = abilities.fill()
	var out := []
	for slot: String in before:
		var cooldown: float = most[slot][1]
		var refilled: float = INF if cooldown <= 0.0 else seconds / cooldown
		var had: float = before[slot]["full"]
		var has: float = now[slot]["full"]
		if most[slot] != [abilities.slot(slot).max_charges, abilities.cooldown_of(slot), abilities.id_of(slot), abilities.slot(slot).is_pressure]:
			out.append("%s is another" % slot)
		elif has > had + (refilled if not most[slot][3] else 0.0) + 0.001:
			out.append("%s %.2f, was %.2f" % [slot, has, had])
		elif full and has < had - 0.001:
			out.append("%s %.2f, lost from %.2f" % [slot, has, had])
	if _game.run.cogs != COGS or absf(_game.run.hp - whole) > 0.01 or absf(_game.run.max_hp - whole) > 0.01:
		out.append("cogs %d, health %.1f of %.1f, was %.1f" % [_game.run.cogs, _game.run.hp, _game.run.max_hp, whole])
	return ", ".join(out)


func _used(id: String) -> void:
	var rack = _hang([_ware(id)])
	_pass(rack, 0.6)
	var abilities = _game.player.abilities
	_fill(false)
	var before: Dictionary = abilities.fill()
	_racks.buy()
	var got: Array = abilities.SLOTS.filter(func(slot: String) -> bool: return abilities.fill()[slot]["full"] > before[slot]["full"])
	if not _t.check("%s brings a charge" % id, not got.is_empty() and not rack.hooks[0].back.is_empty()):
		return
	_t.check("%s: the sign says beforehand that a use ends the offer" % id, WorldPrompt.back_line(1, _racks.ahead().get("unused", false)) == "Give back unused for 1 cogs", str(_racks.ahead()))
	# Refilled first, so that the one that is used does not show in the number.
	abilities.grant(got[0], abilities.slot(got[0]).max_charges)
	await _steps(2)
	_t.check("%s: refilled it can still be given back" % id, not rack.hooks[0].back.is_empty())
	if not T.plant_active("--plant-hidden-use"):
		abilities.spend(got[0])
	abilities.grant(got[0], 1)
	await _steps(2)
	_t.check("%s: once its charge is used it stays bought, though it is full again" % id, rack.hooks[0].back.is_empty())


# A charge the ball earns while the piece is on it stays when the piece goes.
func _earned(id: String) -> void:
	for had: int in [0, 1]:
		var rack = _hang([_ware(id)])
		_pass(rack, 0.6)
		var abilities = _game.player.abilities
		_fill(false)
		var slots: Array = abilities.SLOTS
		var whole := {}
		for slot: String in slots:
			whole[slot] = abilities.slot(slot).max_charges
			abilities.slot(slot).charges = mini(had, whole[slot])
		var before: Dictionary = abilities.fill()
		_racks.buy()
		var got: Array = slots.filter(func(slot: String) -> bool: return abilities.fill()[slot]["full"] > before[slot]["full"])
		if got.is_empty():
			# Already full: nothing to earn.
			_pass(rack, HookRacks.BUY_AGAIN_S + 0.1)
			_racks.buy()
			continue
		var with_it: float = abilities.fill()[got[0]]["full"]
		abilities.grant(got[0], 1)
		var earned: float = abilities.fill()[got[0]]["full"] - with_it
		_pass(rack, HookRacks.BUY_AGAIN_S + 0.1)
		_racks.buy()
		var want: float = minf(before[got[0]]["full"] + earned, whole[got[0]])
		var has: float = abilities.fill()[got[0]]["full"]
		_t.check("%s with %d: what was earned in between stays" % [id, had], id not in _game.run.parts and has >= want - 0.001 and has <= maxf(want, before[got[0]]["full"] + 1.0) + 0.001, "%.2f, earned %.2f, now %.2f" % [before[got[0]]["full"], earned, has])
