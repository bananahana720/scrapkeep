class_name PhysicsTuning
extends RefCounted

var drive_accel: float = 34.0
var cruise: float = 14.0
var air_control: float = 0.25
var gravity: float = 26.0
var jump_speed: float = 13.0
var restitution: float = 0.35
var rolling_resistance: float = 0.30
var rigid_torque: float = 220.0
var dash_impulse: float = 16.0
var glide_gravity: float = 0.30
var glide_lift: float = 1.30
var sail_turn: float = 10.0
var rope_range: float = 45.0
var rope_spring: float = 12.0
var grapple_assist_deg: float = 4.0
var reel_force: float = 45.0
var reel_speed: float = 16.0
var slam_speed: float = 42.0
var slam_anchor_max: float = 0.30
var slam_flat_exp: float = 4.0
var slam_downhill: float = 0.50
var slingshot_keep: float = 0.85
var slingshot_boost: float = 6.0
var harpoon_smash_speed: float = 24.0
var harpoon_lock_deg: float = 20.0
var harpoon_rewind: float = 1.0
var steer_look: float = 1.0


func sync_key(key: String, value: float) -> void:
	match key:
		"drive_accel": drive_accel = value
		"cruise": cruise = value
		"air_control": air_control = value
		"gravity": gravity = value
		"jump_speed": jump_speed = value
		"restitution": restitution = value
		"rolling_resistance": rolling_resistance = value
		"rigid_torque": rigid_torque = value
		"dash_impulse": dash_impulse = value
		"glide_gravity": glide_gravity = value
		"glide_lift": glide_lift = value
		"sail_turn": sail_turn = value
		"rope_range": rope_range = value
		"rope_spring": rope_spring = value
		"grapple_assist_deg": grapple_assist_deg = value
		"reel_force": reel_force = value
		"reel_speed": reel_speed = value
		"slam_speed": slam_speed = value
		"slam_anchor_max": slam_anchor_max = value
		"slam_flat_exp": slam_flat_exp = value
		"slam_downhill": slam_downhill = value
		"slingshot_keep": slingshot_keep = value
		"slingshot_boost": slingshot_boost = value
		"harpoon_smash_speed": harpoon_smash_speed = value
		"harpoon_lock_deg": harpoon_lock_deg = value
		"harpoon_rewind": harpoon_rewind = value
		"steer_look": steer_look = value


func lookup(key: String) -> Variant:
	match key:
		"drive_accel": return drive_accel
		"cruise": return cruise
		"air_control": return air_control
		"gravity": return gravity
		"jump_speed": return jump_speed
		"restitution": return restitution
		"rolling_resistance": return rolling_resistance
		"rigid_torque": return rigid_torque
		"dash_impulse": return dash_impulse
		"glide_gravity": return glide_gravity
		"glide_lift": return glide_lift
		"sail_turn": return sail_turn
		"rope_range": return rope_range
		"rope_spring": return rope_spring
		"grapple_assist_deg": return grapple_assist_deg
		"reel_force": return reel_force
		"reel_speed": return reel_speed
		"slam_speed": return slam_speed
		"slam_anchor_max": return slam_anchor_max
		"slam_flat_exp": return slam_flat_exp
		"slam_downhill": return slam_downhill
		"slingshot_keep": return slingshot_keep
		"slingshot_boost": return slingshot_boost
		"harpoon_smash_speed": return harpoon_smash_speed
		"harpoon_lock_deg": return harpoon_lock_deg
		"harpoon_rewind": return harpoon_rewind
		"steer_look": return steer_look
	return null
