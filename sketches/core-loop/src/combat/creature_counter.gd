extends "res://src/combat/counter.gd"

const CreatureRig := preload("res://src/combat/creature_rig.gd")
const Forge := preload("res://src/combat/creature_forge.gd")
const FITTINGS := [
	preload("res://src/combat/roster_dig.gd").FITTINGS,
	preload("res://src/combat/roster_highdraft.gd").FITTINGS,
	preload("res://src/combat/roster_specials.gd").FITTINGS,
]
const CreaturePrefs := preload("res://src/core/motion_prefs.gd")
const STRIKE_INK := {"stripe": 0.32, "stripe_motion": 0.48, "fill": 0.35}

var _fittings: CreatureRig


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)
	if machine != null:
		return
	if _fittings == null:
		for catalog in FITTINGS:
			if catalog.has(kind):
				_fittings = CreatureRig.new(_fitting_parent(), catalog[kind], _visual_parent(), half_height)
				break
		if _material != null:
			_material.rim = maxf(_material.rim, 0.48) if _material.rim_enabled else 0.48
			_material.rim_tint = maxf(_material.rim_tint, 0.35) if _material.rim_enabled else 0.35
			_material.rim_enabled = true
	else:
		_fittings.reset()


func _fitting_parent() -> Node3D:
	return _visual_parent()


func _fitting_charge() -> float:
	return _warn_progress() if phase == Phase.WARN else 0.0


func _creature_motion() -> float:
	return EnemyMotion.motion_scale if EnemyMotion.active() and not CreaturePrefs.reduced_motion else 0.0


func _step_counter(delta: float, tick_dt: float) -> void:
	var previous := global_position
	super(delta, tick_dt)
	if _fittings != null and lod_tier == LodTier.NEAR and not is_dead():
		_fittings.step(delta, global_position - previous, _fitting_charge(), _t if phase == Phase.LIVE else -1.0, _creature_motion())


func _seat_strike(ring: Node3D) -> Node3D:
	_clear_telegraph()
	_telegraph = ring
	var zone: Dictionary = ring.descriptor()
	var marks := Threat.marks(zone, false) + Threat.driven_marks(zone)
	for mark in marks:
		if STRIKE_INK.has(mark.layer):
			mark.tone.a *= STRIKE_INK[mark.layer]
	ring.painter().paint(marks, STRIKE_INK.keys())
	_facts_begin(ring)
	return ring
