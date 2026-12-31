class_name SlingshotConfig
extends KineticToyConfig

## Tunable impulse, ricochet, mortar-deflection, and cooldown settings for Triangular Slingshots.

@export_group("Geometry & Hysteresis")
@export_range(2.5, 12.0, 0.1) var face_length_m: float = 6.4
@export_range(1.2, 6.0, 0.1) var apex_depth_m: float = 2.8
@export_range(-2.0, 2.0, 0.05) var apex_offset_x_m: float = -0.65
@export var mirror_x: bool = false
@export_range(0.3, 1.2, 0.02) var post_radius_m: float = 0.52
@export_range(0.1, 1.2, 0.05) var endcap_margin_m: float = 0.40
@export_range(0.25, 1.5, 0.02) var trigger_depth_m: float = 0.62
@export_range(1.4, 5.0, 0.1) var height_m: float = 3.0
@export_range(0.4, 3.0, 0.05) var rearm_leave_margin_m: float = 1.30

@export_group("Player Wall-Kick Feel")
@export_range(0.8, 1.6, 0.02) var player_normal_bounce_mult: float = 1.15
@export_range(0.0, 10.0, 0.5) var player_tangent_boost_mps: float = 3.5

@export_group("Enemy Wall-Fling")
@export_range(0.0, 0.6, 0.05) var enemy_tangent_blend: float = 0.25

@export_group("Bolt Ricochet & Mortar Deflection")
@export_range(1.0, 2.5, 0.05) var ricochet_damage_mult: float = 1.45
@export_range(1.0, 2.0, 0.05) var ricochet_speed_mult: float = 1.35
@export_range(4.0, 30.0, 1.0) var ricochet_min_knock: float = 14.0
@export_range(12.0, 80.0, 2.0) var ricochet_bonus_range_m: float = 38.0
@export_range(10.0, 60.0, 2.0) var ricochet_home_reach_m: float = 30.0
@export_range(0.0, 1.0, 0.05) var ricochet_home_turn: float = 0.85
@export_range(1, 5, 1) var max_bolt_ricochets: int = 3
@export_range(0.25, 1.5, 0.05) var shell_deflect_flight_s: float = 0.55
@export_range(1.0, 2.5, 0.05) var shell_deflect_damage_mult: float = 1.50
@export_range(1.0, 2.0, 0.05) var overcharge_force_mult: float = 1.25
@export_range(1.0, 2.0, 0.05) var overcharge_damage_mult: float = 1.30
