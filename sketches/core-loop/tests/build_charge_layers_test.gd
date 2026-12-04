extends SceneTree

const AbilityState := preload("res://src/core/ability_state.gd")
const ItemEffects := preload("res://src/build/item_effects.gd")
const T := preload("res://tests/support/t.gd")


class Stub:
	extends RefCounted
	var abilities


var _t := T.new("build_charge_layers_test")


func _initialize() -> void:
	var abilities := AbilityState.new()
	var player := Stub.new()
	player.abilities = abilities
	var items := ItemEffects.new(null)
	var slot := AbilityState.SPECIAL

	abilities.set_max_charges(slot, abilities.slot(slot).max_charges + 1)
	abilities.set_cooldown_scale(slot, abilities.slot(slot).cooldown_scale * 0.8)
	items.apply_abilities(player)
	_t.check("pick survives an empty item pass", abilities.slot(slot).max_charges == 2 and is_equal_approx(abilities.slot(slot).cooldown_scale, 0.8),
		"cap %d, scale %.2f" % [abilities.slot(slot).max_charges, abilities.slot(slot).cooldown_scale])

	items.charges[slot] = 1
	items.cooldown_scale[slot] = 0.5
	items.apply_abilities(player)
	_t.check("item adds on top of the pick", abilities.slot(slot).max_charges == 3 and is_equal_approx(abilities.slot(slot).cooldown_scale, 0.4),
		"cap %d, scale %.2f" % [abilities.slot(slot).max_charges, abilities.slot(slot).cooldown_scale])

	items.apply_abilities(player)
	_t.check("re-apply is stable", abilities.slot(slot).max_charges == 3 and is_equal_approx(abilities.slot(slot).cooldown_scale, 0.4),
		"cap %d, scale %.2f" % [abilities.slot(slot).max_charges, abilities.slot(slot).cooldown_scale])

	abilities.set_max_charges(slot, abilities.slot(slot).max_charges + 1)
	items.apply_abilities(player)
	_t.check("second pick survives a later purchase", abilities.slot(slot).max_charges == 4,
		"cap %d" % abilities.slot(slot).max_charges)

	items.charges[slot] = 0
	items.cooldown_scale[slot] = 1.0
	items.apply_abilities(player)
	_t.check("sell-back removes only the item layer", abilities.slot(slot).max_charges == 3 and is_equal_approx(abilities.slot(slot).cooldown_scale, 0.8),
		"cap %d, scale %.2f" % [abilities.slot(slot).max_charges, abilities.slot(slot).cooldown_scale])

	items.charges[slot] = 9
	items.apply_abilities(player)
	var capped: int = abilities.slot(slot).max_charges
	items.charges[slot] = 0
	items.apply_abilities(player)
	_t.check("cap holds and unwinds", capped == ItemEffects.MAX_CHARGES and abilities.slot(slot).max_charges == 3,
		"capped %d, after %d" % [capped, abilities.slot(slot).max_charges])

	quit(_t.verdict())
