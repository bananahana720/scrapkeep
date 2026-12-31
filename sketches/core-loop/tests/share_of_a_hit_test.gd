extends SceneTree
# guards: src/build/build.gd item_hit _on_struck_trigger _punch_behind

# An item that adds a share of a blow adds that share: once, whatever the build's weapon damage, its curses or
# the ball's weight. A blow already carries its modifiers, and a ram announces its speed, not its damage.

const T := preload("res://tests/support/t.gd")
const Measurement := preload("res://tools/pattern_dps.gd")
const Triggers := preload("res://src/build/triggers.gd")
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
	_game.free()
	quit(_t.verdict())
	return true


func _near(label: String, share: float, wanted: float) -> void:
	_t.check(label, absf(share - wanted) < 0.001, "added %.3f of the blow, wanted %.3f" % [share, wanted])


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
