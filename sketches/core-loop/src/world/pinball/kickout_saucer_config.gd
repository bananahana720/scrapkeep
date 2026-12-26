class_name KickoutSaucerConfig
extends KineticToyConfig

## Tunable capture, whine-charge, shot-overload, lane-ejection, and cooldown settings for Kickout Saucers.

@export_group("Dish & Lane Geometry")
@export_range(1.8, 5.0, 0.05) var outer_funnel_radius_m: float = 3.10
@export_range(1.0, 3.5, 0.05) var inner_pocket_radius_m: float = 1.85
@export_range(0.8, 3.5, 0.1) var capture_height_m: float = 2.0
@export_range(2.4, 6.5, 0.1) var reentry_exit_radius_m: float = 3.60
@export_range(6.0, 28.0, 1.0) var exit_lane_length_m: float = 15.0
@export_range(1.2, 4.5, 0.1) var exit_lane_half_width_m: float = 2.30

@export_group("Charge & Hysteresis")
@export_range(0.25, 1.5, 0.05) var charge_duration_s: float = 0.65
@export_range(0.02, 0.25, 0.01) var overload_snap_s: float = 0.09
@export_range(0.4, 3.5, 0.05) var actor_reentry_cooldown_s: float = 1.35
@export_range(0.0, 1.0, 0.05) var player_seat_immunity_s: float = 0.30

@export_group("Player Capture & Cannon Eject")
@export_range(6.0, 28.0, 0.5) var pocket_omega: float = 15.0
@export_range(40.0, 240.0, 5.0) var max_capture_accel: float = 140.0
@export_range(4.0, 22.0, 0.5) var slow_funnel_max_speed_mps: float = 12.0
@export_range(6.0, 40.0, 1.0) var slow_funnel_accel: float = 20.0
@export_range(16.0, 52.0, 1.0) var eject_speed_mps: float = 34.0
@export_range(0.0, 1.0, 0.05) var entry_carry_mult: float = 0.55
@export_range(8.0, 40.0, 1.0) var eject_speed_bonus_mps: float = 24.0
@export_range(28.0, 64.0, 1.0) var eject_speed_cap_mps: float = 46.0
@export_range(1.0, 14.0, 0.5) var eject_lift_mps: float = 5.5
@export_range(1.0, 1.6, 0.05) var overload_speed_mult: float = 1.25

@export_group("Enemy Living Bowling Ball")
@export_range(0.0, 1.0, 0.05) var enemy_weight_carry: float = 0.65
@export_range(4.0, 28.0, 1.0) var enemy_spin_rad_s: float = 16.0
@export_range(0.3, 2.5, 0.05) var lane_bowl_duration_s: float = 1.15
@export_range(8.0, 60.0, 2.0) var lane_bowl_damage: float = 30.0
@export_range(1.0, 2.0, 0.05) var overload_damage_mult: float = 1.45
