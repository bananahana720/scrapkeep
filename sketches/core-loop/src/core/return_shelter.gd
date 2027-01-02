extends RefCounted

# A ball that is brought back is safe until the player can see and steer again, or strikes first. The times are
# RunState's (shelter_return).

const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")


static func wire(owner: Node, run: RunState, player: Node, events: GameEvents, combat: Node) -> void:
	SignalLifetime.listen(owner, Signal(player, "brought_back"), run.shelter_return)
	SignalLifetime.listen(owner, events.shot_fired, func(_weapon: String, _from: Vector3, _to: Vector3) -> void:
		# A volley an upgrade lets off by itself, on a dash for one, is not the player's.
		var shot: Dictionary = combat.get("last_shot")
		if not shot.get("by_itself", false):
			run.leave_shelter())
	SignalLifetime.listen(owner, events.machine_thrown, run.leave_shelter.unbind(4))
	SignalLifetime.listen(owner, events.slot_cast, run.leave_shelter.unbind(3))
	SignalLifetime.listen(owner, events.ultimate_started, run.leave_shelter.unbind(5))
	SignalLifetime.listen(owner, events.enemy_struck, func(_enemy: Node3D, kind: String, _force: float) -> void:
		if kind == "ram":
			run.leave_shelter())
