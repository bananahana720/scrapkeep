extends RefCounted

const Augments := preload("res://src/movement/augments.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")

var enabled := {}
var movement_id := ""
var smash_id := ""
var smash_flavour := ""
var abilities = AbilityState.new()
var tree = UpgradeTree.new()
var cloaked := false

var hooked := false
var anchor := Vector3.ZERO
var anchor_normal := Vector3.ZERO
var rope := 0.0
var aim := Augments.no_aim()

var on_body := false
var anchor_body: Node3D = null
var anchor_offset := Vector3.ZERO
var line_state := Augments.LINE_IDLE
var winching := false
var reel_body: Node3D = null
var reel_left := 0.0
var line_end := ""
var smash_left := 0.0
var smash_floor := 0.0
var line_closing := 0.0
var lock_body: Node3D = null
# Where the last look for a target went, what it weighed best, and which half of a crowd it took.
var lock_look := Vector3.ZERO
var lock_best: Array[Dictionary] = []
var lock_half := false
# Where the view last looked for a target and what it found, what the last picture showed of that, and the tick it was drawn after.
var look := Vector3.ZERO
var look_from := Vector3.ZERO
var view_aim := {}
var shown_aim := {}
var shown_tick := 0
# The last target a picture showed, and when. A picture without one leaves it.
var seen_aim := {}
var seen_tick := 0
var grip := ""
var pole_time := 0.0
var rewind_left := 0.0

var gliding := false
# Set by the place: over open sky every ball has a sail.
var open_sky := false
# Rising air has hold of the ball this tick. An open sail then stays open on the way up.
var in_updraft := false

var slamming := false
var slam_fall := 0.0
var slam_velocity := Vector3.ZERO
var slam_landed := 0.0
var slam_flat := 0.0
var brake_from_ground := false

var plant_time := 0.0
var plant_total := 0.0
var plant_at := Vector3.ZERO
var plant_normal := Vector3.UP
var plant_exit := Vector3.ZERO
var plant_jump := false
var plant_boost := false

var mounted := false
var mount_point := Vector3.ZERO
var mount_face := Vector3.ZERO
var mount_normal := Vector3.ZERO
var mount_block := 0.0
var pass_buffer := 0.0
var sling_closing := false
var fresh_pole: Node3D
var fresh_left := 0.0
var pass_fresh := false
# The machine a claw leap would reach now, and the one the ball is on its way to.
var leap_aim: Node3D
var leap_body: Node3D
var leap_left := 0.0
var leap_rest := 0.0
var pass_faces: Array[String] = []
var mount_planted := false
var mount_banked := 0.0
# For rolling off a wall: whether this mount allows it, how long it has lasted, how long a direction key
# has been held on it, the keys down now, those still down from before it, and the way the ball came.
var mount_rolls := false
var mount_age := 0.0
var mount_key_s := 0.0
var mount_keys := Vector2.ZERO
var mount_key_old := Vector2.ZERO
var mount_along := Vector3.ZERO
var dismount_fired := false
var dismount_velocity := Vector3.ZERO
var slingshot = AbilityState.Gauge.new(Augments.SLINGSHOT_CHARGE)
var slingshot_aim := {}
# The pack is attacking the hung ball.
var hemmed_in := false

var vault_faces := {}
var last_vault_face := ""
var vault_aim := {}

var mass_on := false
var mass_q := 0.0
var mass_gap := 0.0

var sprinting := false
var sprint_left := 0.0
var sprint_gear := 0
var movement_buffer := 0.0
var harpoon_buffer := 0.0
# A hook thrown at nothing: how long it has been out (below 0 none is), which way from the ball and how far it flies,
# the one target it was thrown at if one was marked, and whether its key is still down.
var empty_age := -1.0
var empty_way := Vector3.ZERO
var empty_reach := 0.0
var empty_mark := {}
var empty_held := false
var slam_buffer := 0.0

var facts: Array = []


func _init() -> void:
	fit(Augments.DEFAULT_MOVEMENT, "")


func fit(movement: String, smash: String) -> void:
	movement_id = movement
	smash_id = smash
	smash_flavour = AbilityState.ABILITIES.get(smash, {}).get("flavour", "")
	var keys: Array = AbilityState.ABILITIES.get(movement, {}).get("augments", []) + Augments.SHARED
	keys = keys + [Augments.GRAPPLE]
	for spec in Augments.SPECS:
		set_on(spec["key"], spec["key"] in keys)


# A pole just thrown is what the next hook is for, unless the aim is locked on a machine.
func offer_pole(pole: Node3D) -> void:
	fresh_pole = pole
	fresh_left = Augments.FRESH_POLE_S


func knob(name: String) -> Variant:
	return tree.knob(name)


func on(key: String) -> bool:
	return enabled.get(key, false)


# Whether the claw goes to the machine that is marked for it.
func leaps() -> bool:
	return knob("claw_leap") or abilities.cap(AbilityState.MOVEMENT, "leaps", false)


func can_glide() -> bool:
	return on(Augments.GLIDE) or open_sky


# Rising air says this on every tick it carries the ball.
func lifted_by_air() -> void:
	in_updraft = true


# A pilot who brings their own glide to an open sky can also hold the sail on the way up.
func climbs_on_sail() -> bool:
	return open_sky and on(Augments.GLIDE)


func set_on(key: String, value: bool) -> void:
	enabled[key] = value
	if not value:
		_stop(key)


func toggle(key: String) -> bool:
	set_on(key, not on(key))
	return enabled[key]


func tick_timers(delta: float) -> void:
	mount_block = maxf(0.0, mount_block - delta)
	pass_buffer = maxf(0.0, pass_buffer - delta)
	fresh_left = maxf(0.0, fresh_left - delta)
	leap_left = maxf(0.0, leap_left - delta)
	leap_rest = maxf(0.0, leap_rest - delta)
	reel_left = maxf(0.0, reel_left - delta)
	if reel_left <= 0.0:
		reel_body = null
	rewind_left = maxf(0.0, rewind_left - delta)
	mass_gap = maxf(0.0, mass_gap - delta)
	for key in vault_faces.keys():
		vault_faces[key] -= delta
		if vault_faces[key] <= 0.0:
			vault_faces.erase(key)


func refresh_vault() -> void:
	vault_faces.erase(last_vault_face)


func release_holds() -> void:
	plant_time = 0.0
	mounted = false
	mount_planted = false
	dismount_fired = false
	slingshot.cancel()


func drop_line(end := "let_go") -> void:
	if hooked:
		line_end = end
	hooked = false
	on_body = false
	anchor_body = null
	grip = ""
	pole_time = 0.0
	line_state = Augments.LINE_IDLE
	winching = false
	smash_left = 0.0
	smash_floor = 0.0
	line_closing = 0.0
	sling_closing = false


func clear_runtime() -> void:
	for spec in Augments.SPECS:
		_stop(spec["key"])
	release_holds()
	slam_landed = 0.0
	brake_from_ground = true
	mount_block = 0.0
	pass_buffer = 0.0
	fresh_left = 0.0
	pass_faces.clear()
	mount_banked = 0.0
	vault_faces.clear()
	reel_body = null
	reel_left = 0.0
	mass_gap = 0.0
	last_vault_face = ""
	vault_aim = {}
	slingshot_aim = {}
	hemmed_in = false
	lock_body = null
	lock_look = Vector3.ZERO
	lock_best = []
	lock_half = false
	view_aim = {}
	shown_aim = {}
	seen_aim = {}
	rewind_left = 0.0
	movement_buffer = 0.0
	forget_press()
	slam_buffer = 0.0
	facts.clear()


# A new picture: what its hook's mark is on, nothing while the rope holds.
func note_picture() -> void:
	shown_aim = {} if hooked else view_aim
	shown_tick = Engine.get_physics_frames()
	if hooked:
		seen_aim = {}
	elif int(shown_aim.get("state", Augments.AIM_NONE)) != Augments.AIM_NONE:
		seen_aim = shown_aim
		seen_tick = shown_tick


# Neither a press that waits nor an empty throw is left.
func forget_press() -> void:
	harpoon_buffer = 0.0
	empty_age = -1.0
	empty_mark = {}


func _stop(key: String) -> void:
	match key:
		Augments.GRAPPLE:
			drop_line("reset")
			aim = Augments.no_aim()
			forget_press()
		Augments.GLIDE:
			gliding = false
			in_updraft = false
		Augments.SLAM:
			slamming = false
			slam_fall = 0.0
			plant_time = 0.0
			slam_buffer = 0.0
		Augments.PYLON:
			mounted = false
			slingshot.cancel()
		Augments.SPRINT:
			sprinting = false
			sprint_left = 0.0
			movement_buffer = 0.0
			abilities.slot(AbilityState.MOVEMENT).active = false
		Augments.VAULT:
			vault_aim = {}
