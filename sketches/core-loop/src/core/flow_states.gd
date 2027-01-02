class_name FlowStates
extends RefCounted


class WardenState extends RefCounted:
	enum Phase { CLEAR, HELD, GUARDING, SIGHTED, ENGAGED, ENGAGED_EARLY, FALLING }

	const NAMES := ["clear", "held", "guarding", "sighted", "engaged", "engaged_early", "falling"]

	var phase: Phase = Phase.CLEAR
	var node: Node3D = null
	var at: Vector3 = Vector3.ZERO
	var seen_s: float = 0.0
	var weight_wait: float = 0.0
	var arrival: Dictionary = {}

	func reset_for_stage(p_sealed: bool, p_warden: Node3D) -> void:
		node = p_warden
		at = p_warden.global_position if p_warden != null else Vector3.ZERO
		seen_s = 0.0
		arrival = {}
		phase = Phase.GUARDING if (p_sealed and p_warden != null) else Phase.CLEAR

	func set_sealed_compat(on: bool) -> void:
		if on:
			if not is_sealed():
				phase = Phase.GUARDING
		elif is_sealed():
			phase = Phase.CLEAR

	func set_engaged_compat(on: bool) -> void:
		if on:
			phase = Phase.ENGAGED
		elif is_engaged():
			phase = Phase.GUARDING if is_instance_valid(node) else Phase.CLEAR

	func hold() -> bool:
		if is_engaged() or not is_sealed() or not is_instance_valid(node):
			return false
		phase = Phase.HELD
		return true

	func wake() -> bool:
		if phase != Phase.HELD:
			return false
		phase = Phase.GUARDING
		return true

	func mark_sighted() -> bool:
		if phase != Phase.GUARDING:
			return false
		phase = Phase.SIGHTED
		return true

	func engage(early := false) -> bool:
		if is_engaged():
			if phase == Phase.ENGAGED_EARLY and not early:
				phase = Phase.ENGAGED
			return false
		phase = Phase.ENGAGED_EARLY if early else Phase.ENGAGED
		return true

	func begin_fall() -> void:
		phase = Phase.FALLING
		node = null

	func finish_fall(wait_s: float) -> void:
		phase = Phase.CLEAR
		weight_wait = wait_s

	func clear_weight_wait() -> void:
		weight_wait = 0.0

	func step_weight_wait(delta: float) -> bool:
		if weight_wait <= 0.0:
			return false
		weight_wait -= delta
		return weight_wait <= 0.0

	func is_sealed() -> bool:
		return phase == Phase.HELD or phase == Phase.GUARDING or phase == Phase.SIGHTED or phase == Phase.ENGAGED or phase == Phase.ENGAGED_EARLY

	func is_engaged() -> bool:
		return phase == Phase.ENGAGED or phase == Phase.ENGAGED_EARLY

	func is_early() -> bool:
		return phase == Phase.ENGAGED_EARLY

	func is_sighted() -> bool:
		return phase == Phase.SIGHTED or phase == Phase.ENGAGED or phase == Phase.ENGAGED_EARLY

	func is_held() -> bool:
		return phase == Phase.HELD

	func is_falling() -> bool:
		return phase == Phase.FALLING

	func phase_name() -> String:
		return NAMES[phase]

	func clear() -> void:
		phase = Phase.CLEAR
		node = null
		at = Vector3.ZERO
		seen_s = 0.0
		weight_wait = 0.0
		arrival.clear()


class ExitTransition extends RefCounted:
	enum Mode { NONE, LAUNCHED, SEAM_TAKE, RIDE_TAKE }

	const NAMES := ["none", "launched", "seam_take", "ride_take"]

	var mode: Mode = Mode.NONE
	var flight_s: float = 0.0
	var ride_s: float = 0.24
	var exit_ride: Variant = null
	var ended_ride: Variant = null
	var exit_net: Variant = null
	var taken_part: String = ""

	func reset_stage() -> void:
		mode = Mode.NONE
		flight_s = 0.0

	func begin_launch() -> void:
		mode = Mode.LAUNCHED
		flight_s = 0.0

	func attach_seam_take() -> void:
		if mode == Mode.LAUNCHED:
			mode = Mode.SEAM_TAKE

	func finish_seam_take() -> bool:
		var was_launched := is_launched()
		if mode == Mode.SEAM_TAKE:
			mode = Mode.LAUNCHED
		return was_launched

	func begin_ride_take(duration_s: float) -> void:
		mode = Mode.RIDE_TAKE
		flight_s = 0.0
		ride_s = duration_s

	func finish_ride_take() -> bool:
		var was_ride := mode == Mode.RIDE_TAKE
		if was_ride:
			mode = Mode.NONE
		return was_ride

	func cancel_ride_take() -> void:
		if mode == Mode.RIDE_TAKE:
			mode = Mode.NONE

	func step_flight(delta: float) -> void:
		flight_s += delta

	func is_launched() -> bool:
		return mode == Mode.LAUNCHED or mode == Mode.SEAM_TAKE

	func is_seam_take() -> bool:
		return mode == Mode.SEAM_TAKE

	func is_ride_take() -> bool:
		return mode == Mode.RIDE_TAKE

	func flight_complete(launch_flight: float, in_launch: bool) -> bool:
		return flight_s >= launch_flight or not (in_launch and is_launched())

	func ride_covered(in_victory: bool) -> bool:
		return flight_s >= ride_s or not in_victory

	func riding_exit() -> bool:
		return exit_ride != null

	func spraying() -> Variant:
		return exit_ride if exit_ride != null else ended_ride

	func clear_ride() -> void:
		exit_net = null
		if exit_ride is Object:
			var ride_obj: Object = exit_ride
			var _cleared: Variant = ride_obj.call("clear")
			ended_ride = exit_ride
			exit_ride = null

	func release_all() -> void:
		clear_ride()
		ended_ride = null
		mode = Mode.NONE
		flight_s = 0.0
		taken_part = ""

	func trace_snapshot() -> Dictionary:
		return {
			"launched": is_launched(),
			"flight": flight_s,
			"seam_take": is_seam_take(),
		}

	func mode_name() -> String:
		return NAMES[mode]


class VictoryState extends RefCounted:
	enum Phase { NONE, TELLING, PLAY_OUT, ROAMING, LEAVING, ENDING_LAP }

	const NAMES := ["none", "telling", "play_out", "roaming", "leaving", "ending_lap"]

	var phase: Phase = Phase.NONE
	var left_s: float = 0.0
	var hold_s: float = 0.0
	var veil_s: float = 0.0
	var play_out_s: float = 0.0
	var roams_enabled: bool = false

	func reset() -> void:
		phase = Phase.NONE
		left_s = 0.0
		hold_s = 0.0
		veil_s = 0.0
		play_out_s = 0.0
		roams_enabled = false

	func begin(base_s: float, plan: Dictionary) -> void:
		left_s = base_s
		hold_s = maxf(0.0, float(plan.get("hold", 0.0)))
		left_s += hold_s
		veil_s = maxf(0.0, float(plan.get("veil", 0.0)))
		play_out_s = veil_s if bool(plan.get("play_out", false)) else 0.0
		roams_enabled = float(plan.get("roams", 0.0)) > 0.0
		play_out_s = maxf(play_out_s, float(plan.get("roams", 0.0)))
		phase = Phase.ROAMING if roams_enabled else (Phase.PLAY_OUT if play_out_s > 0.0 else Phase.TELLING)

	func step(delta: float) -> void:
		left_s -= delta
		play_out_s = maxf(0.0, play_out_s - delta)
		if play_out_s <= 0.0 and (phase == Phase.PLAY_OUT or phase == Phase.ROAMING):
			phase = Phase.TELLING

	func cut(seconds: float) -> void:
		var back := clampf(seconds, 0.0, hold_s)
		hold_s -= back
		left_s = maxf(0.0, left_s - back)
		veil_s = 0.0

	func end_play_out(leaves: bool) -> void:
		play_out_s = 0.0
		left_s = -INF if leaves else 0.0
		phase = Phase.LEAVING if leaves else Phase.TELLING

	func enter_ending_lap() -> void:
		left_s = INF
		phase = Phase.ENDING_LAP

	func is_playing_out(choice_open: bool) -> bool:
		return play_out_s > 0.0 or choice_open

	func is_roaming(choice_open: bool) -> bool:
		return is_playing_out(choice_open) and roams_enabled

	func has_left() -> bool:
		return left_s == -INF

	func is_ride_overdue(cap_s: float) -> bool:
		return left_s < -cap_s

	func phase_name() -> String:
		return NAMES[phase]


class ContinueSyncState extends RefCounted:
	enum Phase { READY, ENTERING, RESUMING_ENTERING, RESUMING_WAIT }

	const NAMES := ["ready", "entering", "resuming_entering", "resuming_wait"]

	var phase: Phase = Phase.READY
	var entrance_due: bool = false
	var park_due: bool = false

	func reset() -> void:
		phase = Phase.READY
		entrance_due = false
		park_due = false

	func begin_resume() -> void:
		phase = Phase.RESUMING_WAIT
		entrance_due = false
		park_due = false

	func begin_enter_stage() -> void:
		phase = Phase.RESUMING_ENTERING if is_resuming() else Phase.ENTERING

	func finish_enter_stage() -> bool:
		if is_resuming():
			phase = Phase.RESUMING_WAIT
			entrance_due = true
			return true
		phase = Phase.READY
		return false

	func note_park_due() -> void:
		if is_resuming():
			park_due = true

	func finish_resume() -> Dictionary:
		var flags := {"park_due": park_due, "entrance_due": entrance_due}
		reset()
		return flags

	func is_resuming() -> bool:
		return phase == Phase.RESUMING_ENTERING or phase == Phase.RESUMING_WAIT

	func is_park_open_sync() -> bool:
		return phase == Phase.READY

	func phase_name() -> String:
		return NAMES[phase]
