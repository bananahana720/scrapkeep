extends Resource

const MECHANIC_LEGACY := "legacy"
const MECHANIC_COIL_PEAK := "coil_peak"
const MECHANIC_IRON_HEAT := "iron_heat"
const MECHANIC_PRIMER_SKIM := "primer_skim"
const MECHANIC_PISTON_LATCH := "piston_latch"
const MECHANIC_ESCAPEMENT_SNAP := "escapement_snap"
const MECHANIC_BREECH_CYCLE := "breech_cycle"
const MECHANIC_PHASE_SNAP := "phase_snap"

const VALID_MECHANICS := [
	MECHANIC_LEGACY,
	MECHANIC_COIL_PEAK,
	MECHANIC_IRON_HEAT,
	MECHANIC_PRIMER_SKIM,
	MECHANIC_PISTON_LATCH,
	MECHANIC_ESCAPEMENT_SNAP,
	MECHANIC_BREECH_CYCLE,
	MECHANIC_PHASE_SNAP,
]

const DELIVERY_STANDARD := "standard"
const DELIVERY_PINCH := "pinch"
const DELIVERY_CRESCENT := "crescent"
const DELIVERY_STICKY_ARC := "sticky_arc"
const DELIVERY_TALLY_SLUG := "tally_slug"
const DELIVERY_CANNON_ORDNANCE := "cannon_ordnance"

const VALID_DELIVERIES := [
	DELIVERY_STANDARD,
	DELIVERY_PINCH,
	DELIVERY_CRESCENT,
	DELIVERY_STICKY_ARC,
	DELIVERY_TALLY_SLUG,
	DELIVERY_CANNON_ORDNANCE,
]

const EJECT_NONE := "none"
const EJECT_HARDWARE := "hardware"
const EJECT_FLAT_CARD := "flat_card"

const VALID_EJECT_POOLS := [EJECT_NONE, EJECT_HARDWARE, EJECT_FLAT_CARD]

@export_group("Identity")
@export var weapon_id: String = ""
@export var display_name: String = ""
@export var alias_ids: PackedStringArray = PackedStringArray()

@export_group("Active Mechanics")
@export var active_mechanics_enabled: bool = true
@export_enum("legacy", "coil_peak", "iron_heat", "primer_skim", "piston_latch", "escapement_snap", "breech_cycle", "phase_snap")
var mechanic_kind: String = MECHANIC_LEGACY
@export_range(0.0, 0.20, 0.01) var input_buffer_s: float = 0.10
@export_range(0.0, 0.12, 0.01) var mobility_window_bonus_s: float = 0.04

@export_subgroup("Sweet-Spot & Overcharge")
@export var sweet_window_s: Vector2 = Vector2.ZERO
@export_range(1.0, 2.5, 0.01) var sweet_damage_mult: float = 1.0
@export_range(1.0, 2.0, 0.05) var sweet_radius_mult: float = 1.0
@export_range(1.0, 3.0, 0.05) var sweet_knock_mult: float = 1.0
@export_range(0, 4, 1) var sweet_chain_bonus: int = 0
@export_range(0.0, 8.0, 0.5) var sweet_chain_range_bonus: float = 0.0
@export var sweet_pierce: bool = false
@export var sweet_breaks_props: bool = false
@export_range(0.0, 1.0, 0.02) var overcook_span_s: float = 0.0
@export_range(0.2, 1.0, 0.05) var misfire_damage_mult: float = 0.65
@export_range(0.0, 20.0, 0.5) var misfire_spread_deg: float = 0.0
@export_range(0.0, 0.5, 0.02) var mounted_window_bonus_s: float = 0.0

@export_subgroup("Thermal, Drift & Fault Vent")
@export_range(0.0, 1.0, 0.01) var heat_per_shot: float = 0.0
@export_range(0.0, 1.0, 0.01) var heat_per_alt_shot: float = 0.0
@export_range(0.0, 1.0, 0.01) var heat_per_finisher_shot: float = 0.0
@export_range(0.0, 2.0, 0.02) var heat_cool_per_s: float = 0.30
@export_range(0.0, 2.0, 0.02) var heat_reload_cool_per_s: float = 0.65
@export var heat_seam_range: Vector2 = Vector2.ZERO
@export_range(1.0, 1.5, 0.01) var heat_seam_damage_mult: float = 1.0
@export_range(1.0, 1.5, 0.05) var heat_seam_width_mult: float = 1.0
@export_range(0.0, 1.5, 0.05) var fault_duration_s: float = 0.0
@export var vent_window_s: Vector2 = Vector2.ZERO
@export_range(0.0, 1.0, 0.05) var vent_heat_reset: float = 0.0
@export_range(0.0, 0.4, 0.02) var fumble_penalty_s: float = 0.0

@export_subgroup("Cadence, Cycle & Finisher")
@export var cycle_window_s: Vector2 = Vector2.ZERO
@export_range(0.0, 0.30, 0.01) var cycle_recover_trim_s: float = 0.0
@export_range(0.0, 0.50, 0.02) var cycle_armor_extend_s: float = 0.0
@export_range(0, 6, 1) var finisher_combo_count: int = 0
@export_range(1.0, 2.5, 0.01) var finisher_damage_mult: float = 1.0
@export_range(1.0, 2.0, 0.05) var finisher_radius_mult: float = 1.0
@export_range(0.0, 1.0, 0.05) var finisher_refund: float = 0.0
@export_range(0.0, 0.25, 0.01) var prime_charge_bonus: float = 0.0
@export_range(1.0, 3.0, 0.05) var max_effective_charge_rate: float = 2.25
@export_range(0.0, 0.20, 0.01) var tempo_compress_max: float = 0.0
@export_range(0.0, 25.0, 0.5) var drift_max_spread_deg: float = 0.0

@export_group("Recoil & Ballistics")
@export var recoil_ballistics_enabled: bool = true
@export_enum("standard", "pinch", "crescent", "sticky_arc", "tally_slug", "cannon_ordnance")
var delivery_mode: String = DELIVERY_STANDARD

@export_subgroup("Ball Recoil Impulse")
@export_range(0.0, 20.0, 0.1) var recoil_mps: float = 0.0
@export_range(0.0, 20.0, 0.1) var recoil_alt_mps: float = 0.0
@export_range(0.0, 20.0, 0.1) var recoil_finisher_mps: float = 0.0
@export_range(-1.0, 1.0, 2.0) var recoil_sign: float = -1.0
@export_range(0.0, 1.5, 0.05) var ground_recoil_mult: float = 0.15
@export_range(0.0, 1.5, 0.05) var carve_recoil_mult: float = 0.60
@export_range(0.0, 1.8, 0.05) var air_recoil_mult: float = 1.0
@export_range(0.0, 1.0, 0.05) var mounted_recoil_mult: float = 0.0
@export_range(0.0, 0.5, 0.05) var ground_oppose_share: float = 0.0
@export_range(0.0, 0.8, 0.05) var air_oppose_share: float = 0.20
@export_range(0.5, 1.6, 0.05) var tail_boost_mult: float = 1.0
@export_range(0.5, 1.6, 0.05) var carve_lat_mult: float = 1.15
@export_range(0.0, 18.0, 0.5) var air_up_cap_mps: float = 10.0
@export_range(0.2, 1.0, 0.02) var air_recoil_decay: float = 0.72
@export_range(16.0, 55.0, 1.0) var speed_cap_mps: float = 40.0
@export var piton_cancels_recoil: bool = false
@export_range(1.0, 1.5, 0.05) var piton_reach_mult: float = 1.0

@export_subgroup("Muzzle Climb & Bloom")
@export_range(0.0, 4.0, 0.05) var climb_per_shot_deg: float = 0.0
@export_range(0.0, 10.0, 0.1) var climb_max_deg: float = 0.0
@export_range(1.0, 40.0, 1.0) var climb_decay_deg_s: float = 14.0
@export_range(0.0, 4.0, 0.05) var cant_alt_deg: float = 0.0
@export_range(0.0, 5.0, 0.1) var bloom_per_shot_deg: float = 0.0
@export_range(0.0, 12.0, 0.2) var bloom_max_deg: float = 0.0
@export_range(1.0, 40.0, 1.0) var bloom_decay_deg_s: float = 14.0
@export_range(0.0, 0.4, 0.01) var settle_delay_s: float = 0.08
@export_range(0.5, 3.0, 0.05) var alt_bloom_mult: float = 1.0
@export var reset_on_skill_window: bool = true
@export_range(0.0, 0.4, 0.02) var loft_climb_per_shot: float = 0.0

@export_subgroup("Projectile Ballistics")
@export_range(10.0, 300.0, 1.0) var muzzle_speed_mps: float = 120.0
@export_range(10.0, 300.0, 1.0) var alt_muzzle_speed_mps: float = 140.0
@export_range(10.0, 300.0, 1.0) var finisher_muzzle_speed_mps: float = 120.0
@export_range(0.0, 40.0, 0.5) var gravity_mps2: float = 0.0
@export_range(0.0, 40.0, 0.5) var alt_gravity_mps2: float = 0.0
@export_range(0.0, 40.0, 0.5) var finisher_gravity_mps2: float = 0.0
@export_range(-80.0, 120.0, 1.0) var accel_mps2: float = 0.0
@export_range(-80.0, 120.0, 1.0) var alt_accel_mps2: float = 0.0
@export_range(5.0, 200.0, 1.0) var min_speed_mps: float = 30.0
@export_range(20.0, 320.0, 5.0) var max_speed_mps: float = 240.0
@export_range(0.0, 1.0, 0.05) var inherit_fwd_share: float = 0.35
@export_range(0.0, 1.0, 0.05) var inherit_lat_share: float = 0.05
@export_range(0.0, 0.5, 0.02) var kinetic_damage_scale: float = 0.0

@export_subgroup("Ricochet, Penetration & Shaping")
@export_range(0, 3, 1) var skip_bounces: int = 0
@export_range(0, 3, 1) var alt_skip_bounces: int = 0
@export_range(0.0, 75.0, 1.0) var skip_max_grazing_deg: float = 38.0
@export_range(0.0, 75.0, 1.0) var alt_skip_max_grazing_deg: float = 42.0
@export_range(0.5, 1.5, 0.02) var skip_speed_mult: float = 0.92
@export_range(0.5, 1.5, 0.02) var alt_skip_speed_mult: float = 1.05
@export_range(0.8, 1.8, 0.05) var skip_damage_mult: float = 1.15
@export_range(0.8, 1.8, 0.05) var alt_skip_damage_mult: float = 1.25
@export_range(0, 3, 1) var skip_chain_bonus: int = 0
@export_range(0.0, 1.0, 0.05) var skip_home_turn: float = 0.0
@export_range(0.0, 40.0, 1.0) var skip_home_reach_m: float = 16.0
@export_range(0, 5, 1) var base_pierce_bonus: int = 0
@export_range(0, 5, 1) var alt_pierce_bonus: int = 0
@export_range(0, 2, 1) var pierce_on_weakpoint: int = 0
@export_range(0.5, 1.0, 0.02) var pierce_speed_keep: float = 0.90
@export_range(0.5, 1.0, 0.02) var pierce_damage_keep: float = 0.90
@export_range(1.0, 2.0, 0.05) var pierce_plating_shred_bonus: float = 1.0
@export_range(0.0, 2.0, 0.02) var pinch_offset_m: float = 0.0
@export var pinch_range_m: Vector2 = Vector2(10.0, 32.0)
@export_range(1.0, 1.8, 0.05) var pinch_bonus_mult: float = 1.0
@export_range(0.0, 0.6, 0.02) var braid_amp: float = 0.0
@export_range(0.0, 10.0, 0.5) var braid_hz: float = 0.0
@export_range(-90.0, 90.0, 1.0) var arc_start_deg: float = -40.0
@export_range(-90.0, 90.0, 1.0) var arc_end_deg: float = 38.0
@export_range(0.5, 4.0, 0.1) var arc_r_start_m: float = 1.3
@export_range(2.0, 12.0, 0.2) var arc_r_end_m: float = 5.6
@export var sticky_speed_range: Vector2 = Vector2(14.0, 32.0)
@export var sticky_loft_deg_range: Vector2 = Vector2(12.0, 22.0)
@export_range(0.1, 0.95, 0.02) var sticky_restitution: float = 0.52
@export_range(0.1, 0.95, 0.05) var sticky_stick_normal_y: float = 0.55
@export_range(1.0, 1.8, 0.05) var sticky_bank_bonus_mult: float = 1.25

@export_group("Tactile Feedback")
@export var tactile_feedback_enabled: bool = true

@export_subgroup("Camera Kick Curve")
@export_range(-0.2, 0.5, 0.005) var cam_back_m: float = 0.055
@export_range(-0.1, 0.1, 0.005) var cam_up_m: float = 0.0
@export_range(-0.1, 0.1, 0.005) var cam_side_m: float = 0.0
@export var cam_alternate_side: bool = false
@export_range(-2.0, 2.0, 0.05) var cam_pitch_deg: float = 0.0
@export_range(-3.0, 3.0, 0.05) var cam_roll_deg: float = 0.0
@export_range(-6.0, 4.0, 0.1) var cam_fov_deg: float = 0.0
@export_range(0.04, 0.40, 0.01) var cam_fov_s: float = 0.10
@export_range(100.0, 800.0, 10.0) var cam_spring_stiffness: float = 420.0
@export_range(8.0, 40.0, 0.5) var cam_spring_damping: float = 20.0
@export_range(1.0, 2.5, 0.05) var cam_power_shot_mult: float = 1.5
@export_range(0.0, 0.30, 0.01) var ball_squash_recoil: float = 0.045
@export_range(35, 160, 5) var feel_cooldown_ms: int = 70

@export_subgroup("Physical Ejection")
@export_enum("none", "hardware", "flat_card") var eject_pool: String = EJECT_NONE
@export var eject_port_markers: PackedStringArray = PackedStringArray()
@export var eject_fallback_local: Vector3 = Vector3(0.45, 0.05, 0.15)
@export var eject_mesh_scale: Vector3 = Vector3(0.016, 0.042, 0.016)
@export var eject_color: Color = Color("c9a24b")
@export_range(0.0, 3.0, 0.1) var eject_hot_emit: float = 0.0
@export_range(0, 8, 1) var eject_count: int = 1
@export_range(0, 8, 1) var eject_power_count: int = 2
@export var eject_dir_local: Vector3 = Vector3(0.75, 0.65, 0.10)
@export_range(0.5, 10.0, 0.2) var eject_speed_mps: float = 3.2
@export_range(0.0, 40.0, 1.0) var eject_spin_rad_s: float = 18.0
@export_range(3.0, 20.0, 0.5) var eject_gravity: float = 14.0
@export_range(0.0, 0.7, 0.05) var eject_bounce: float = 0.38
@export_range(0.15, 1.2, 0.05) var eject_life_s: float = 0.45

@export_subgroup("Audio Signature")
@export var fire_sfx_id: String = "weapon_zap"
@export var power_fire_sfx_id: String = ""
@export var vent_misfire_sfx_id: String = ""
@export var impact_crunch_sfx_id: String = ""
@export_range(-6.0, 6.0, 0.5) var fire_db_offset: float = 0.0
@export_range(0.0, 60.0, 5.0) var pitch_jitter_cents: float = 25.0
@export_range(0.0, 3.0, 0.25) var alt_shot_semitones: float = 0.0
@export_range(0.0, 1.0, 0.05) var rumble_weak: float = 0.22
@export_range(0.0, 1.0, 0.05) var rumble_strong: float = 0.06
@export_range(20, 140, 5) var rumble_ms: int = 38

@export_subgroup("Weapon Rig & Reticle")
@export_range(0.05, 0.30, 0.01) var rig_recoil_kick: float = 0.19
@export_range(0.08, 0.45, 0.01) var rig_recoil_return_s: float = 0.20
@export_range(0.10, 0.32, 0.01) var rig_recoil_max: float = 0.22
@export_range(0.0, 20.0, 0.5) var rig_spin_kick: float = 10.5
@export_range(1.0, 8.0, 0.2) var rig_spin_decay: float = 3.4
@export_range(0.05, 0.60, 0.02) var rig_heat_kick: float = 0.24
@export_range(0.15, 1.20, 0.05) var rig_heat_decay: float = 0.55
@export var rig_heat_tint: Color = Color("e0963b")
@export_range(0.0, 8.0, 0.2) var reticle_bloom_px: float = 2.4
@export_range(0.06, 0.45, 0.02) var reticle_bloom_return_s: float = 0.16
@export_range(0.0, 14.0, 0.5) var reticle_bloom_cap_px: float = 8.0


func validate() -> Array[String]:
	var problems: Array[String] = []
	if weapon_id.strip_edges() == "":
		problems.append("weapon_id is empty")
	if not (mechanic_kind in VALID_MECHANICS):
		problems.append("%s: unknown mechanic_kind %s" % [weapon_id, mechanic_kind])
	if not (delivery_mode in VALID_DELIVERIES):
		problems.append("%s: unknown delivery_mode %s" % [weapon_id, delivery_mode])
	if not (eject_pool in VALID_EJECT_POOLS):
		problems.append("%s: unknown eject_pool %s" % [weapon_id, eject_pool])
	if sweet_window_s.y < sweet_window_s.x:
		problems.append("%s: sweet_window_s inverted %s" % [weapon_id, str(sweet_window_s)])
	if vent_window_s.y < vent_window_s.x:
		problems.append("%s: vent_window_s inverted %s" % [weapon_id, str(vent_window_s)])
	if fault_duration_s > 0.0 and vent_window_s.y > vent_window_s.x and vent_window_s.y - vent_window_s.x < 0.14 - 0.0001:
		problems.append("%s: vent_window_s narrower than 0.14s (%s)" % [weapon_id, str(vent_window_s)])
	if absf(cam_pitch_deg) > 2.0:
		problems.append("%s: cam_pitch_deg exceeds 2.0 deg cap (%.2f)" % [weapon_id, cam_pitch_deg])
	if ground_oppose_share > 0.25:
		problems.append("%s: ground_oppose_share breaks forward momentum rule (%.2f)" % [weapon_id, ground_oppose_share])
	if min_speed_mps <= 0.0 or max_speed_mps < min_speed_mps:
		problems.append("%s: invalid speed range [%.1f, %.1f]" % [weapon_id, min_speed_mps, max_speed_mps])
	return problems
