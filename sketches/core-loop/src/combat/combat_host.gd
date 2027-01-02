@abstract
extends Node

const _HostBolts := preload("res://src/combat/bolts.gd")
const _HostCannonTurns := preload("res://src/combat/cannon_turns.gd")
const _HostDevices := preload("res://src/core/devices.gd")
const _HostEffects := preload("res://src/combat/effects.gd")
const _HostEnemyCombatLedger := preload("res://src/combat/enemy_combat_state.gd")
const _HostPattern := preload("res://src/combat/pattern.gd")
const _HostSpatialHash := preload("res://src/combat/spatial_hash.gd")
const _HostSticky := preload("res://src/combat/sticky.gd")
const _HostWeaponDriver := preload("res://src/combat/weapon_driver.gd")
const _HostWeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")

var volleys := 0
var last_shot := {}
var last_burst := {}
var enemy_ledger := _HostEnemyCombatLedger.new()
var weapon_driver := _HostWeaponDriver.new()
var cloak_left := 0.0
var cannon_turns := _HostCannonTurns.new()
var spatial_hash := _HostSpatialHash.new()


@abstract func active_weapon() -> String
@abstract func apply_weapon_recoil(feel: _HostWeaponFeelProfile, forward: Vector3, shot_desc: Dictionary) -> Vector3
@abstract func floor_at(at: Vector3) -> Vector3
@abstract func flat_aim() -> Vector3
@abstract func discover(id: String, at: Vector3) -> void
@abstract func damage_mod(weapon: String) -> float
@abstract func start_cloak() -> void
@abstract func pattern_of(weapon: String) -> _HostPattern
@abstract func clock_now() -> float
@abstract func ground_under(at: Vector3) -> Vector3
@abstract func floor_hit(at: Vector3) -> Dictionary
@abstract func knob(key: String) -> Variant
@abstract func rate_of(weapon: String) -> float
@abstract func hit_target(enemy: Node3D, kind: String, damage: float, direction: Vector3, knock: float, part := "", source := "", impact := "", chip := 0.2) -> void
@abstract func ult_hit_target(enemy: Node3D, kind: String, damage: float, at: Vector3, landing: bool) -> float
@abstract func enemies_pool() -> Array
@abstract func hooked_foe() -> Node3D
@abstract func shape_blasts(shape: Dictionary) -> Array
@abstract func expose_target(enemy: Node3D, window: float, verb: String) -> void
@abstract func hull_of(enemy: Node3D) -> float
@abstract func cloak_shot() -> float
@abstract func stuff_under(at: Vector3) -> String
@abstract func hero_fx() -> Node
@abstract func synergy_live(id: String) -> bool
@abstract func evolution_live(id: String) -> bool
@abstract func step_exposure() -> void
@abstract func show_detonate_rings(at: Vector3, radius: float, is_snapped: bool) -> void
@abstract func has_posture_hook(enemy: Node3D) -> bool
@abstract func apply_posture_hit(enemy: Node3D, judged: Dictionary) -> void
@abstract func mass_radius_scale() -> float
@abstract func trigger_pack_relay(origin: Vector3, trigger_kind := "relay", enemies: Array = []) -> int
@abstract func in_ring_target(centre: Vector3, radius: float, enemy: Node3D) -> bool
@abstract func bolts_host() -> _HostBolts
@abstract func effects_host() -> _HostEffects
@abstract func sticky_host() -> _HostSticky
@abstract func devices_host() -> _HostDevices
