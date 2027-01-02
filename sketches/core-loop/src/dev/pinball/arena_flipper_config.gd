class_name ArenaFlipperConfig
extends KineticToyConfig

## Tunable sweep, lever-arm, trigger linkage, and cooldown settings for Giant Arena Flippers.

@export_group("Blade Geometry")
@export_range(4.0, 14.0, 0.25) var blade_length_m: float = 9.0
@export_range(0.6, 2.5, 0.05) var blade_root_width_m: float = 1.30
@export_range(0.4, 1.8, 0.05) var blade_tip_width_m: float = 0.76
@export_range(0.5, 2.5, 0.05) var blade_height_m: float = 0.95
@export_range(0.6, 2.0, 0.05) var hinge_radius_m: float = 1.15
@export_range(0.2, 2.0, 0.05) var hinge_dead_radius_m: float = 0.70
@export_range(1.0, 4.0, 0.1) var enemy_hit_height_m: float = 2.0
@export_range(1.0, 5.0, 0.1) var shell_hit_height_m: float = 2.8

@export_group("Sweep Timing & Lever Curve")
@export_range(-60.0, 60.0, 1.0) var rest_angle_deg: float = -24.0
@export_range(25.0, 95.0, 1.0) var sweep_angle_deg: float = 68.0
@export_range(0.05, 0.35, 0.01) var snap_duration_s: float = 0.11
@export_range(0.05, 1.0, 0.02) var hold_duration_s: float = 0.36
@export_range(0.10, 1.0, 0.02) var return_duration_s: float = 0.38
@export_range(0.5, 2.5, 0.05) var lever_exponent: float = 1.25

@export_group("Enemy Squad Swat")
@export_range(1.0, 2.5, 0.05) var enemy_tip_multiplier: float = 1.60
@export_range(24.0, 80.0, 2.0) var enemy_max_launch_mps: float = 64.0
@export_range(5.0, 60.0, 1.0) var enemy_launch_pitch_deg: float = 30.0
@export_range(0.0, 0.4, 0.02) var enemy_tip_fan_share: float = 0.12
@export_range(0.0, 2.0, 0.05) var enemy_tip_knockdown_bonus_s: float = 0.65
@export_range(1.0, 2.5, 0.05) var enemy_tip_damage_mult: float = 1.60

@export_group("Player Aerial Launch")
@export_range(8.0, 36.0, 0.5) var player_base_forward_mps: float = 18.0
@export_range(1.0, 2.0, 0.05) var player_tip_multiplier: float = 1.45
@export_range(2.0, 20.0, 0.5) var player_min_kick_mps: float = 8.0
@export_range(8.0, 32.0, 0.5) var player_base_up_mps: float = 18.5
@export_range(0.0, 14.0, 0.5) var player_tip_up_bonus_mps: float = 6.0
@export_range(0.0, 12.0, 0.5) var player_apex_boost_up_mps: float = 4.0
@export_range(0.0, 12.0, 0.5) var player_apex_boost_fwd_mps: float = 5.0
@export_range(0.05, 0.4, 0.01) var player_timing_window_s: float = 0.16
@export_range(4.0, 15.0, 0.5) var player_plain_up_mps: float = 8.0
@export_range(4.0, 15.0, 0.5) var player_top_up_mps: float = 15.0
@export_range(0.4, 1.0, 0.05) var player_ramp_ride_scale: float = 0.75

@export_group("Trigger Linkages")
@export var plate_local_offset: Vector3 = Vector3(-1.4, 0.0, 3.6)
@export_range(1.2, 4.0, 0.05) var plate_enter_radius_m: float = 2.15
@export_range(1.6, 5.0, 0.05) var plate_exit_radius_m: float = 2.65
@export var shot_switch_local_offset: Vector3 = Vector3(-2.1, 0.0, -0.6)
@export_range(0.6, 2.0, 0.05) var shot_switch_radius_m: float = 1.15
@export_range(1.2, 4.0, 0.1) var shot_switch_height_m: float = 2.45
@export var auto_spring_enabled: bool = true
@export_range(6.0, 30.0, 0.5) var auto_spring_min_speed_mps: float = 15.0
