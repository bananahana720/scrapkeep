extends RefCounted

var weapon: String = ""
var trigger: String = "hold_auto"
var ready: bool = true
var cooldown: float = 0.0
var recover: float = 0.0
var held: bool = false
var hold: float = 0.0
var buffered: bool = false
var chamber: int = 0
var mag: int = 0
var hot: int = 0
var hot_pierce: bool = false
var reloading: bool = false
var reload: float = 0.0
var reload_t: float = 0.0
var reload_s: float = 0.0
var charge: float = 0.0
var charging: bool = false
var charge_armed: bool = false
var instant_charge: bool = false
var instant_charge_left: float = 0.0
var lob_charging: bool = false
var snap_locked: bool = false
var snap_token: int = 0
var beat: int = 0
var window: String = "idle"
var window_open: bool = false
var window_spent: bool = false
var window_t: float = 0.0
var window_range: Vector2 = Vector2.ZERO
var painted: bool = false
var lock_stage: String = "idle"
var lock_bracket: float = 1.0
var stamp_streak: int = 0
var cast_cost: float = 1.0
var refund: float = 0.0
var pending_pulses: int = 0
var hit_seq: int = 0
var fire_seq: int = 0
var last_shot_kind: String = ""
var mechanical_mode: bool = false
var mechanic_kind: String = "legacy"
var heat: float = 0.0
var heat_zone: String = "cool"
var heat_seam_range: Vector2 = Vector2.ZERO
var overcharge: float = 0.0
var overcharge_state: String = "idle"
var primed_stacks: int = 0
var primed_max: int = 0
var primer_hot: bool = false
var airburst_ready: bool = false
var fault_active: bool = false
var fault_kind: String = ""
var fault_frac: float = 0.0
var vent_state: String = "idle"
var vent_t: float = 0.0
var vent_s: float = 0.0
var vent_range: Vector2 = Vector2.ZERO
var rhythm_state: String = "idle"
var rhythm_frac: float = 0.0
var rhythm_t: float = 0.0
var rhythm_s: float = 0.0
var rhythm_range: Vector2 = Vector2.ZERO
var phase_gap: float = 1.0
var combo_count: int = 0
var combo_max: int = 0
var piston_latched: bool = false
var return_pressurized: bool = false
var breech_primed: bool = false
var mech_event_seq: int = 0
var mech_event_kind: String = ""
var mech_intensity: float = 0.0


func to_dict() -> Dictionary:
	return {
		"weapon": weapon,
		"trigger": trigger,
		"ready": ready,
		"cooldown": cooldown,
		"recover": recover,
		"held": held,
		"hold": hold,
		"buffered": buffered,
		"chamber": chamber,
		"mag": mag,
		"hot": hot,
		"hot_pierce": hot_pierce,
		"reloading": reloading,
		"reload": reload,
		"reload_t": reload_t,
		"reload_s": reload_s,
		"charge": charge,
		"charging": charging,
		"charge_armed": charge_armed,
		"instant_charge": instant_charge,
		"instant_charge_left": instant_charge_left,
		"lob_charging": lob_charging,
		"snap_locked": snap_locked,
		"snap_token": snap_token,
		"beat": beat,
		"window": window,
		"window_open": window_open,
		"window_spent": window_spent,
		"window_t": window_t,
		"window_range": window_range,
		"painted": painted,
		"lock_stage": lock_stage,
		"lock_bracket": lock_bracket,
		"stamp_streak": stamp_streak,
		"cast_cost": cast_cost,
		"refund": refund,
		"pending_pulses": pending_pulses,
		"hit_seq": hit_seq,
		"fire_seq": fire_seq,
		"last_shot_kind": last_shot_kind,
		"mechanical_mode": mechanical_mode,
		"mechanic_kind": mechanic_kind,
		"heat": heat,
		"heat_zone": heat_zone,
		"heat_seam_range": heat_seam_range,
		"overcharge": overcharge,
		"overcharge_state": overcharge_state,
		"primed_stacks": primed_stacks,
		"primed_max": primed_max,
		"primer_hot": primer_hot,
		"airburst_ready": airburst_ready,
		"fault_active": fault_active,
		"fault_kind": fault_kind,
		"fault_frac": fault_frac,
		"vent_state": vent_state,
		"vent_t": vent_t,
		"vent_s": vent_s,
		"vent_range": vent_range,
		"rhythm_state": rhythm_state,
		"rhythm_frac": rhythm_frac,
		"rhythm_t": rhythm_t,
		"rhythm_s": rhythm_s,
		"rhythm_range": rhythm_range,
		"phase_gap": phase_gap,
		"combo_count": combo_count,
		"combo_max": combo_max,
		"piston_latched": piston_latched,
		"return_pressurized": return_pressurized,
		"breech_primed": breech_primed,
		"mech_event_seq": mech_event_seq,
		"mech_event_kind": mech_event_kind,
		"mech_intensity": mech_intensity,
	}
