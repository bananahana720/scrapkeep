extends SceneTree
# guards: src/build/build.gd item_hit _on_struck_trigger _punch_behind

# An item that adds a share of a blow adds that share: once, whatever the build's weapon damage, its curses or
# the ball's weight. A blow already carries its modifiers, and a ram announces its speed, not its damage.

# A power hit that a timed shot loads is wound by the clock, and lands with the hit after the shot, ram or bolt.
# PLANT --plant-by-itself -> [a wound power hit waits for a timed shot]
# PLANT --plant-one-mark -> [a hit that another part loaded leaves the wound one waiting]
# PLANT --plant-any-charge -> [half a charge does not load it]
# PLANT --plant-left-behind -> [the ring goes along with the ball]

const Effects := preload("res://src/combat/effects.gd")
const T := preload("res://tests/support/t.gd")
const Measurement := preload("res://tools/pattern_dps.gd")
const Triggers := preload("res://src/build/triggers.gd")
const Build := preload("res://src/build/build.gd")
const Combat := preload("res://src/combat/combat.gd")
const ItemEffects := preload("res://src/build/item_effects.gd")
const BuffLedger := preload("res://src/core/buff_ledger.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const MakerBonuses := preload("res://src/build/maker_bonuses.gd")
const Parts := preload("res://src/build/parts.gd")

const BLOW := 10.0
const RAM_MPS := 25.0
const SETTLE_TICKS := 40
# Louder shots and nothing else at this distance.
const LOUDER := ["horizon_optic", "horizon_optic", "horizon_optic", "horizon_optic"]
# Three Mind Glass pieces: a blow on a weak spot splinters.
const NOTICED := ["live_line", "synergy_lens", "par_chip"]
const BURDENS := ["cracked_plating", "cracked_plating"]
# The payout part also chips one point off each struck machine.
const PAYOUT_CHIP := 1.0


class StillMachine extends "res://src/combat/enemy.gd":
	var weak := 1.0

	func state_name() -> String:
		return "idle"

	func hit_mult(_kind: String, _part := "") -> float:
		return weak


var _t := T.new("share_of_a_hit_test")
var _game
var _started := false


func _initialize() -> void:
	_game = Measurement.MeasurementGame.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if not _game.ticked or _started:
		return false
	_started = true
	Measurement.prepare(_game)
	for mods in [[], LOUDER]:
		var copies: int = mods.size()
		_near("armed hit, %d damage parts" % copies, _armed(mods, "weapon"), 0.6)
		_near("payout of two burdens, %d damage parts" % copies, _payout(mods), _payout_share())
		_near("knocked machine, %d damage parts" % copies, _pinned(mods), 0.5)
		_near("splinter under a curse, %d damage parts" % copies, _splinter(mods), MakerBonuses.SPLINTER_SHARE)
	for mass in [0.0, 1350.0]:
		_game.run.mass = mass
		_near("armed ram at heft %.1f" % _game.run.heft(), _armed([], "ram"), 0.6)
	_timed_power()
	_game.free()
	quit(_t.verdict())
	return true


func _near(label: String, share: float, wanted: float) -> void:
	_t.check(label, absf(share - wanted) < 0.001, "added %.3f of the blow, wanted %.3f" % [share, wanted])


func _timed_power() -> void:
	var half := {"kind": WeaponDriver.SHOT_CHARGED, "charge": 1.0 if T.plant_active("--plant-any-charge") else 0.5}
	var full := {"kind": WeaponDriver.SHOT_CHARGED, "charge": 1.0}
	var given := {"kind": WeaponDriver.SHOT_CHARGED, "charge": 1.0, "instant_charge": true}
	var snap := {"kind": WeaponDriver.SHOT_SNAP}
	_near("a wound power hit waits for a timed shot", _power({}, "ram"), 0.0)
	_near("half a charge does not load it", _power(half, "ram"), 0.0)
	_near("a charge that a part gives does not load it", _power(given, "ram"), 0.0)
	_near("a full charge loads the next ram", _power(full, "ram"), 1.0)
	_near("a timed shot loads the next ram", _power(snap, "ram"), 1.0)
	_near("a timed shot loads the next bolt", _power(snap, "weapon"), 1.0)
	_two_parts()
	_ring_rides()
	_near("a timed shot before the clock has wound it loads nothing", _power(snap, "ram", 3.0), 0.0)


# Overpressure loads its own hit after 8 s. It lands first; the wound one still shows, and still waits for its shot.
func _two_parts() -> void:
	var target := _target(["sunforged_core", "overpressure"]) as StillMachine
	var build: Build = _game.build
	var combat: Combat = _game.combat
	var effects: ItemEffects = build.effects
	var ledger: BuffLedger = _game.ctx.buffs
	for _i in int(8.2 / Measurement.DT):
		build._physics_process(Measurement.DT)
	combat.strike(target, "ram", RAM_MPS)
	for _i in SETTLE_TICKS:
		build._physics_process(Measurement.DT)
	if T.plant_active("--plant-one-mark"):
		ledger.clear()
	var shown: Array = ledger.active_rows(8).map(func(row: Dictionary) -> String: return row["id"])
	var _waits := _t.check("a hit that another part loaded leaves the wound one waiting",
		"item_wound_hit" in shown and not "item_armed_hit" in shown, str(shown))
	var _loads := _t.check("and a timed shot still loads it", combat.note_shots([{"kind": WeaponDriver.SHOT_SNAP}]) and effects.has_armed_hit(), "")
	target.free()


# The ring that says it is loaded stays round a ball at speed.
func _ring_rides() -> void:
	var place: Array[Vector3] = [Vector3.ZERO]
	var drawn := Effects.new()
	drawn.setup()
	# A view of its own, without a camera that could cut the line off.
	var view := SubViewport.new()
	root.add_child(view)
	view.add_child(drawn)
	drawn.watch_ball(func() -> Vector3: return place[0])
	if T.plant_active("--plant-left-behind"):
		drawn.ring(place[0], 2.4, Color.WHITE)
	else:
		drawn.ball_ring(2.4, Color.WHITE)
	drawn._process(0.03)
	place[0] = Vector3(0.0, 0.0, 20.0)
	drawn._process(0.03)
	var lines := drawn.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var box := lines.mesh.get_aabb()
	var _rides := _t.check("the ring goes along with the ball", box.size.x > 4.0 and box.get_center().distance_to(place[0]) < 1.0, str(box))
	view.free()


# The share the power part adds to the blow after `shot`. No shot: the clock alone.
func _power(shot: Dictionary, kind: String, wait_s := 6.1) -> float:
	var target := _target(["sunforged_core"]) as StillMachine
	var build: Build = _game.build
	var combat: Combat = _game.combat
	var effects: ItemEffects = build.effects
	for _i in int(wait_s / Measurement.DT):
		build._physics_process(Measurement.DT)
	if T.plant_active("--plant-by-itself"):
		var _loaded := effects.timed_shot()
	if not shot.is_empty():
		var _timed := combat.note_shots([shot])
	var before: float = target.hp
	if kind == "ram":
		combat.strike(target, "ram", RAM_MPS)
	else:
		combat.strike(target, "runner", _shot(), "", "weapon")
	return _share(target, before)


func _target(held: Array) -> Node3D:
	_game.run.parts.assign(held)
	_game.build.recompute()
	_game.build.reset_queues()
	_game.build.effects.reset_stage()
	var target := StillMachine.new()
	target.hp = 1000000.0
	target.max_hp = target.hp
	target.collision_layer = 0
	target.collision_mask = 0
	_game.add_child(target)
	target.global_position = Measurement.BALL + Vector3.FORWARD * 5.0
	target.add_to_group("enemy")
	_game.combat.spatial_hash.rebuild([target])
	return target


func _shot() -> float:
	return BLOW * _game.ctx.tuning.mod("weapon_damage")


func _armed(mods: Array, kind: String) -> float:
	var target := _target(mods + ["overpressure"])
	var wait := int(9.0 / Measurement.DT)
	while not _game.build.effects.has_armed_hit() and wait > 0:
		_game.build._physics_process(Measurement.DT)
		wait -= 1
	var before: float = target.hp
	if kind == "ram":
		_game.combat.strike(target, "ram", RAM_MPS)
	else:
		_game.combat.strike(target, "runner", _shot(), "", "weapon")
	return _share(target, before)


func _payout(mods: Array) -> float:
	var target := _target(mods + ["load_dividend"] + BURDENS)
	_game.combat.strike(target, "runner", _shot(), "", "weapon")
	# Another trick of this pair raises the blow as it lands, so the share is held against the blow as it left.
	return _share(target, target.hp + _shot())


func _payout_share() -> float:
	return _game.build.effects.burden_payout(Parts.def("load_dividend"), 1) + PAYOUT_CHIP / BLOW


func _pinned(mods: Array) -> float:
	var target := _target(mods + ["pin_setter"])
	_game.build.post_trigger(Triggers.Kind.ON_SMASH, "smash", Triggers.DISCRETE_PROC, Measurement.BALL)
	_game.build._physics_process(Measurement.DT)
	var before: float = target.hp
	_game.combat.wreck_hit(target, Vector3.FORWARD, 10.0, BLOW)
	return _share(target, before)


func _splinter(mods: Array) -> float:
	_game.run.add_curse("test", 4)
	var target := _target(mods + NOTICED)
	target.weak = 2.0
	_t.check("three Mind Glass pieces splinter", "noticed" in _game.build.maker_bonuses(), str(_game.build.maker_bonuses()))
	var before: float = target.hp
	_game.combat.strike(target, "runner", _shot(), "", "weapon")
	target.weak = 1.0
	var share := _share(target, before)
	_game.run.remove_curse("test", 4)
	return share


# What the items add in the ticks after the blow, as a share of the blow.
func _share(target: Node3D, before: float) -> float:
	var landed: float = target.hp
	for _i in SETTLE_TICKS:
		_game.build._physics_process(Measurement.DT)
	var added: float = landed - target.hp
	target.free()
	return added / (before - landed)
