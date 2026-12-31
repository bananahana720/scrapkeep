class_name PopBumperConfig
extends KineticToyConfig

## Tunable impulse, blast, chain, and cooldown settings for Giant Pop Bumpers.

@export_group("Geometry & Hysteresis")
@export_range(0.8, 4.0, 0.05) var core_radius_m: float = 1.65
@export_range(1.0, 5.0, 0.05) var trigger_radius_m: float = 2.05
@export_range(2.0, 12.0, 0.25) var blast_radius_m: float = 5.8
@export_range(1.2, 6.0, 0.1) var height_m: float = 3.2
@export_range(0.4, 3.0, 0.05) var rearm_leave_margin_m: float = 1.25

@export_group("Player Bounce Feel")
@export_range(0.8, 1.5, 0.02) var player_radial_bounce_mult: float = 1.08
@export_range(0.0, 10.0, 0.5) var player_speed_bonus_mps: float = 4.5
@export_range(16.0, 48.0, 1.0) var player_bonus_fade_low_mps: float = 32.0
@export_range(24.0, 60.0, 1.0) var player_bonus_fade_high_mps: float = 44.0

@export_group("Shot-Trigger & Overcharge")
@export_range(1.0, 2.0, 0.05) var shot_trigger_mult: float = 1.25
@export_range(0.0, 2.0, 0.05) var shot_damage_share: float = 0.65
@export_range(0.05, 2.0, 0.02) var shot_cooldown_s: float = 0.35
@export_range(1.0, 2.0, 0.05) var overcharge_force_mult: float = 1.25
@export_range(1.0, 2.0, 0.05) var overcharge_damage_mult: float = 1.30
@export_range(1.0, 12.0, 0.5) var overcharge_max_s: float = 5.0
