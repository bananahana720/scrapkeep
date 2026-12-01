extends RefCounted

const FlashGuard := preload("res://src/presentation/flash_guard.gd")


static func peak(color: Color) -> Color:
	return Color(color, FlashGuard.info(color.a))


static func scaled_damage(ctx, base: float, scale := 1.0) -> float:
	var punch := 0.0
	if ctx != null and ctx.build != null and ctx.build.has_method("punch_bonus"):
		punch = float(ctx.build.punch_bonus())
	var mult := float(ctx.tuning.mod("weapon_damage")) if ctx != null and ctx.tuning != null else 1.0
	return (base + punch) * mult * scale


static func pattern_level(ctx, id: String) -> int:
	if ctx != null and ctx.build != null and ctx.build.has_method("pattern_level"):
		return int(ctx.build.pattern_level(id))
	return ctx.run.parts.count(id) if ctx != null and ctx.run != null else 0


static func flat_aim(ctx) -> Vector3:
	var forward: Vector3 = ctx.aim_forward()
	forward.y = 0.0
	return forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD


static func target_spot(ctx, combat, lock_reach: float, ahead: float) -> Vector3:
	var ball: Vector3 = ctx.player.ball_position()
	var near: Array = combat.nearest_enemies(ball, lock_reach, 1)
	if not near.is_empty() and is_instance_valid(near[0]):
		return (near[0] as Node3D).global_position
	return ball + flat_aim(ctx) * ahead


static func enemy_hull(enemy: Node3D, fallback := 0.6) -> float:
	var r = enemy.get("radius")
	return float(r) if r != null else fallback


static func strike_and_chain(combat, enemy: Node3D, spec: Dictionary) -> void:
	var dmg := float(spec["damage"])
	var kind := String(spec["kind"])
	var knock := float(spec["knock"])
	var source := String(spec["source"])
	combat.apply_kit_hit(enemy, kind, dmg, spec["dir"], {
		"knock": knock,
		"source": source,
		"impact": String(spec.get("impact", "")),
	})
	var jumps := int(spec.get("jumps", 0))
	if jumps > 0:
		var bolt := {
			"damage": dmg,
			"chain_jumps": jumps,
			"chain_range": float(spec.get("chain_range", 8.0)),
			"chain_falloff": float(spec.get("chain_falloff", 0.7)),
			"kind": kind,
			"knock": knock,
			"source": source,
		}
		bolt["color"] = peak(spec["color"])
		combat.chain_from(enemy, spec.get("at", enemy.global_position), bolt)
