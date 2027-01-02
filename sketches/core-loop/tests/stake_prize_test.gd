extends SceneTree
# A stake never takes a payment for a part that the ball cannot wear (world/stake_devices.gd renew_prize). The chest shows
# only how many stars its part has. The part is drawn when the chest is built, and the ball can fill up on it after that.
# - For every pilot and every part a chest can hold, filled up after the offer: what is paid for is a part that fits, with
#   the stars the chest showed, and no surplus is paid instead. It is of the same rarity where one is left.
# - A prize that still fits stays the one that was drawn.
# - The same for the half of a pair that a hunt keeps back since the offer, and for a relic whose slot another one has taken.
# - Paid in health it is the same, and a player who cannot pay loses nothing and gains nothing.
# - With every part of those stars that has a limit at its limit, there is still one that fits, for every pilot.

@warning_ignore_start("return_value_discarded")

const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Hunts := preload("res://src/build/hunts.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const PartDef := preload("res://src/build/part_def.gd")
const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const RunState := preload("res://src/core/run_state.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("stake_prize_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var full := 0
	var wrong: Array[String] = []
	var moved: Array[String] = []
	var nothing_left: Array[String] = []
	for pilot: ClassDef in ClassDef.all():
		for tier: int in StakeDevices.TIERS:
			var limited: Array[String] = []
			for id: String in Parts.offer_pool(pilot.id, ItemGen.RARITIES):
				if (Parts.def(id) as PartDef).tier != tier:
					continue
				var open := _take(pilot, id, tier, [])
				if open.won != id or not open.ok:
					moved.append("%s %s: %s" % [pilot.id, id, open])
				var most := _most(id)
				if most < 1:
					continue
				full += 1
				limited.append(id)
				var held: Array = []
				held.resize(most)
				held.fill(id)
				var got := _take(pilot, id, tier, held)
				if not got.ok or got.won == id or got.stars != tier or got.surplus or got.gained != [got.won] \
						or got.rarity != Parts.rarity_of(id):
					wrong.append("%s %s: %s" % [pilot.id, id, got])
			var all: Array = []
			for id: String in limited:
				for i: int in _most(id):
					all.append(id)
			if limited.is_empty():
				continue
			var last := _take(pilot, limited[0], tier, all)
			if last.surplus or not last.ok or last.gained != [last.won] or last.stars != tier:
				nothing_left.append("%s %d stars: %s" % [pilot.id, tier, last])
	_t.check("parts with a limit were tried", full > 0, "%d" % full)
	_t.check("a full part gives way to one that fits, with the same stars and rarity", wrong.is_empty(), "%d wrong: %s" % [wrong.size(), wrong.slice(0, 5)])
	_t.check("a part that fits stays the one drawn", moved.is_empty(), "%d moved: %s" % [moved.size(), moved.slice(0, 5)])
	_t.check("with all limited parts full one is left that fits", nothing_left.is_empty(), str(nothing_left.slice(0, 5)))
	_kept_back()
	_slot_taken()
	_in_health()
	quit(_t.verdict())


func _kept_back() -> void:
	var tried := 0
	var wrong: Array[String] = []
	for pilot: ClassDef in ClassDef.all():
		for half: String in Hunts.parts():
			var halves: Array = Hunts.halves(Hunts.pair_of(half))
			var other := String(halves[1] if halves[0] == half else halves[0])
			if other not in Hunts.withheld([half], 1, {}):
				continue
			tried += 1
			var stars := (Parts.def(other) as PartDef).tier
			var got := _take(pilot, other, stars, [half])
			if not got.ok or got.won == other or got.stars != stars or got.gained != [got.won]:
				wrong.append("%s %s: %s" % [pilot.id, other, got])
	_t.check("halves that a hunt keeps back were tried", tried > 0, "%d" % tried)
	_t.check("a half that a hunt keeps back gives way, with the same stars", wrong.is_empty(), "%d wrong: %s" % [wrong.size(), wrong.slice(0, 4)])


func _slot_taken() -> void:
	var tried := 0
	var wrong: Array[String] = []
	for pilot: ClassDef in ClassDef.all():
		var relics: Array = Relics.eligible(pilot.id, {}, null, 0, true)
		for drawn: String in relics:
			for worn: String in relics:
				if worn == drawn or Relics.slot_of(worn) != Relics.slot_of(drawn):
					continue
				tried += 1
				var part := Relics.part_of(drawn)
				var got := _take(pilot, part, (Parts.def(part) as PartDef).tier, [Relics.part_of(worn)])
				if not got.ok or got.won == part or got.stars != (Parts.def(part) as PartDef).tier or got.gained != [got.won]:
					wrong.append("%s %s: %s" % [pilot.id, part, got])
	_t.check("relics for a taken slot were tried", tried > 0, "%d" % tried)
	_t.check("a relic for a taken slot gives way, with the same stars", wrong.is_empty(), "%d wrong: %s" % [wrong.size(), wrong.slice(0, 4)])


func _in_health() -> void:
	var pilot: ClassDef = ClassDef.all()[0]
	var full := ""
	for id: String in Parts.offer_pool(pilot.id, ItemGen.RARITIES):
		if (Parts.def(id) as PartDef).tier == 1 and _most(id) == 1:
			full = id
	var paid := _take(pilot, full, 1, [full], "health")
	_t.check("paid in health it is the same", paid.ok and paid.won != full and paid.stars == 1 and paid.gained == [paid.won], str(paid))
	var poor := _take(pilot, full, 1, [full], "health", 2.0)
	_t.check("who cannot pay loses and gains nothing", not poor.ok and poor.charged == 0 and poor.gained == [] and not poor.surplus and poor.hp == 2.0, str(poor))


func _most(id: String) -> int:
	var def: PartDef = Parts.def(id)
	if not def.levels.is_empty():
		return PartDef.MAX_LEVEL
	return int(def.stack_cap) if def.stack_rule in ["linear", "capped"] else 0


# A chest drew `drawn` for an empty ball. By the time the ball pays, it holds `held`.
func _take(pilot: ClassDef, drawn: String, tier: int, held: Array, pay := "cogs", hp := INF) -> Dictionary:
	var run := RunState.new()
	var events: GameEvents = GameEvents.new()
	run.events = events
	run.class_def = pilot
	run.cogs = 100000
	run.hp = minf(run.hp, hp)
	Parts.bind_run(run)
	var offer := StakeDevices.make_offer("trade_chest", tier, pay, run, RandomNumberGenerator.new())
	offer["win"] = drawn
	run.parts.assign(held)
	var gained: Array = []
	var surplus: Array = []
	Signal(events, "part_gained").connect(func(id: String, _from: String) -> void: gained.append(id))
	Signal(events, "part_surplus").connect(func(id: String, _paid: int) -> void: surplus.append(id))
	var result := StakeDevices.take(offer, run, Vector3.ZERO)
	events.free()
	var won := String(offer["win"])
	return {"ok": bool(result.ok), "won": won, "charged": int(result.charged), "gained": gained, "hp": run.hp, "surplus": not surplus.is_empty(),
		"stars": (Parts.def(won) as PartDef).tier if won != "" else 0, "rarity": Parts.rarity_of(won) if won != "" else ""}
