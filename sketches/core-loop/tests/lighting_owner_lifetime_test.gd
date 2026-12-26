# PLANT --plant-kept-arena -> [arena exit releases the arena owner and keeps the Dig's world row]
extends SceneTree
# 2026-10-09 re-pin (VX-LIGHT): every stage enters its world look row (world_look.gd), owned by the
# stage root's WorldLook node, so a live game always holds one "world" row; leaving the pit
# restores the Dig's row (measured: background, ambient, energy and saturation differ from stage 1).

const Probe := preload("res://tests/support/lighting_harness.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Preset := preload("res://src/presentation/graphics_preset.gd")
const T := preload("res://tests/support/t.gd")
var _t := T.new("lighting_owner_lifetime_test")


func _initialize() -> void:
	call_deferred("_run")


# The lighting rows kept for the environment a game plays in. Its title screen has an environment of its own.
func _kept(game) -> Array:
	return Preset._lighting.filter(func(row): return row.environment.get_ref() == game.ctx.terrain.environment)


func _run() -> void:
	var first = await Probe.boot(self)
	var second = await Probe.boot(self)
	if not _t.check("both independent games booted", first.flow != null and second.flow != null):
		first.free()
		second.free()
		quit(_t.verdict())
		return
	first.flow.enter_stage(5, Vector3.ZERO, false)
	second.flow.enter_stage(second.ctx.stages.last_of(2), Vector3.ZERO, false)
	var dig := Probe.lighting(second)
	Harness.enter_world(second, 2)
	var pit := Probe.lighting(second)
	_t.eq("two environments have independent lighting owners", [_kept(first).size(), _kept(second).size()], [1, 1])
	_t.check("each game has an environment of its own", first.ctx.terrain.environment != second.ctx.terrain.environment)
	first.free()
	Probe.check_lighting(_t, "disposing Highdraft leaves the other game's pit intact", second, pit)
	second.set_quality(1)
	Probe.check_lighting(_t, "remaining pit survives preset synchronization", second, pit)
	if not T.plant_active("--plant-kept-arena"):
		Harness.module(second, 2).exit_arena()
	Probe.check_lighting(_t, "remaining pit exit restores its own world", second, dig)
	_t.check("arena exit releases the arena owner and keeps the Dig's world row", _kept(second).size() == 1
		and _kept(second)[0].overrides.all(func(row): return row.slot != "arena") and _kept(second)[0].overrides.any(func(row): return row.slot == "world"),
		str(_kept(second).map(func(row): return row.overrides.map(func(o): return o.slot))))
	second.flow.enter_stage(5, Vector3.ZERO, false)
	Harness.enter_world(second, 3)
	_t.eq("Mind and Highdraft share one environment baseline", _kept(second).size(), 1)
	second.free()
	_t.check("disposing an active Mind game releases every lighting owner", Preset._lighting.is_empty())
	_t.check("disposing both games releases dressing registrations", Preset._dressing_hosts.is_empty())
	quit(_t.verdict())
