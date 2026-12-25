extends RefCounted

# When what a mark on the floor announces will hit. Its thrower says so in fields and constants of its own.
const Projectile := preload("res://src/combat/projectile.gd")

# What adds up to the time from a mark on the floor to its hit, by who made it.
const LANDS := {
	"bola_thrower": ["warn_seconds", "FLIGHT"],
	"chaser": ["VAULT_WINDUP", "VAULT_FLIGHT"],
	"dispatcher": ["warn_seconds"],
	"line_cutter": ["warn_seconds", "FLIGHT"],
	"pit_jaw": ["warn_seconds"],
	"plated_brute": ["warn_seconds"],
	"rogue_crane": ["wind_ring"],
	"rogue_skip": ["wind_ring"],
}
const LANDS_UNKNOWN_S := 1.0


# Seconds from this mark to its hit. A mark nobody holds is a shell in the air.
static func lands_in(mark: Node) -> float:
	for enemy in mark.get_tree().get_nodes_in_group("enemy"):
		if LANDS.has(enemy.get("kind")) and enemy.has_method("telegraph") and enemy.telegraph() == mark:
			return LANDS[enemy.get("kind")].reduce(func(sum: float, field: String) -> float: return sum + float(enemy.get(field)), 0.0)
	var flight: float = mark.flight_seconds(Projectile.GRAVITY) if mark.has_method("flight_seconds") else 0.0
	if flight > 0.0:
		return flight
	var warns = mark.get("warn_seconds")
	return float(warns) if warns is float and warns > 0.0 else LANDS_UNKNOWN_S
