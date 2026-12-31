class_name KineticToyConfig
extends Resource

const Palette := preload("res://src/core/palette.gd")

## Base tunable configuration for all Scrapkeep pinball kinetic playfield toys.
## Every toy affects both player combat positioning and enemy physics; purely
## decorative props are banned.

@export_group("Identity & Cadence")
@export var toy_id: StringName = &""
@export var display_name: String = "Kinetic Toy"
@export_range(0.05, 5.0, 0.01) var cooldown_s: float = 0.25
@export_range(0.05, 3.0, 0.01) var target_cooldown_s: float = 0.22

@export_group("Enemy Physics & Chains")
@export_range(4.0, 60.0, 0.5) var enemy_impulse: float = 24.0
@export_range(0.0, 20.0, 0.5) var enemy_lift: float = 5.5
@export_range(0.0, 1.0, 0.05) var enemy_weight_exp: float = 0.45
@export_range(0.0, 3.0, 0.05) var enemy_knockdown_s: float = 0.55
@export_range(0.0, 50.0, 1.0) var contact_damage: float = 12.0
@export_range(1.0, 1.4, 0.01) var chain_speed_mult: float = 1.15
@export_range(0.0, 10.0, 0.5) var chain_speed_floor: float = 3.5
@export_range(16.0, 64.0, 1.0) var max_chain_speed: float = 48.0
@export_range(0.0, 20.0, 1.0) var chain_damage_step: float = 8.0
@export_range(0, 6, 1) var max_chain_stacks: int = 3
@export_range(0.5, 5.0, 0.1) var chain_window_s: float = 2.4

@export_group("Player Momentum & Impulse")
@export_range(4.0, 40.0, 0.5) var player_slow_kick: float = 20.0
@export_range(4.0, 40.0, 0.5) var player_fast_kick: float = 15.0
@export_range(0.0, 12.0, 0.5) var player_lift: float = 4.0
@export_range(16.0, 60.0, 1.0) var player_max_exit_speed: float = 48.0

@export_group("Projectiles & Readability")
@export_range(0, 3, 1) var bolt_ricochet_bounces: int = 1
@export var accent_color: Color = Palette.LEDGER_CREAM
@export_range(0.5, 4.0, 0.1) var active_emission: float = 2.2
