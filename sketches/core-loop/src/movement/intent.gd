extends RefCounted


var move := Vector2.ZERO
var jump_pressed := false
var jump_held := false
var boost_pressed := false
var brake_held := false
var winch_held := false
var mount_pressed := false
var mount_held := false
var interact_pressed := false
var fire_pressed := false
var fire_held := false
var fire_released := false
var special_pressed := false
var special_held := false
var special_released := false
var line_pressed := false
var line_held := false
var line_released := false
var movement_pressed := false
var movement_held := false
var movement_released := false
var shift_pressed := false
var shift_held := false
var shift_released := false
var harpoon_pressed := false
var harpoon_held := false
var harpoon_released := false
var cancel_pressed := false
var slot_pick := -1
var ultimate_pressed := false
var active_pressed := false


func clear() -> void:
	move = Vector2.ZERO
	jump_pressed = false
	jump_held = false
	boost_pressed = false
	brake_held = false
	winch_held = false
	mount_pressed = false
	mount_held = false
	interact_pressed = false
	fire_pressed = false
	fire_held = false
	fire_released = false
	special_pressed = false
	special_held = false
	special_released = false
	line_pressed = false
	line_held = false
	line_released = false
	movement_pressed = false
	movement_held = false
	movement_released = false
	harpoon_pressed = false
	harpoon_held = false
	harpoon_released = false
	cancel_pressed = false
	shift_pressed = false
	shift_held = false
	shift_released = false
	slot_pick = -1
	ultimate_pressed = false
	active_pressed = false


# For a pilot whose own move is on the hook's button. The shared hook is then on the other one.
func trade_hook_and_burst() -> void:
	var hook := [harpoon_pressed, harpoon_held, harpoon_released]
	harpoon_pressed = shift_pressed
	harpoon_held = shift_held
	harpoon_released = shift_released
	shift_pressed = hook[0]
	shift_held = hook[1]
	shift_released = hook[2]


# True on the tick the player starts anything that moves the ball, the stick apart. Shooting does not.
func starts_a_move() -> bool:
	return jump_pressed or boost_pressed or line_pressed or movement_pressed or shift_pressed or harpoon_pressed


# True on the tick the player strikes out: a shot, a special, a slam or a dash. Held fire is none.
func strikes_out() -> bool:
	return fire_pressed or special_pressed or line_pressed or movement_pressed or shift_pressed or boost_pressed


# Whether the player does anything but push the stick: a move, a shot, the brake, a tool.
func busy_hands() -> bool:
	return starts_a_move() or jump_held or brake_held or winch_held or mount_held or interact_pressed or fire_pressed or fire_held or special_held \
		or line_held or movement_held or shift_held or harpoon_held or ultimate_pressed or active_pressed or slot_pick >= 0


class Source:
	extends RefCounted

	func poll(out) -> void:
		out.clear()


class Scripted:
	extends Source

	var hold := {}
	var press := {}

	func poll(out) -> void:
		out.clear()
		for key in hold:
			out.set(key, hold[key])
		for key in press:
			out.set(key, press[key])
		press = {}


class Keyboard:
	extends Source

	const SPENT_ACTIONS := ["cl_bay_1", "cl_bay_2", "cl_bay_3", "cl_jump", "cl_boost"]

	# The press that closed a card or a menu is spent there. Until it is let go it picks no tool, and neither
	# jumps nor boosts. A tap can be over before the next poll and still count as just pressed in it.
	var enabled := true:
		set(on):
			if on and not enabled:
				_spent = SPENT_ACTIONS.filter(func(action: String):
					return Input.is_action_pressed(action) or Input.is_action_just_pressed(action))
			enabled = on
	var held := false
	var walk := false
	var tuning
	var _consumed := {}
	var _spent: Array = []

	func consume_button(button: JoyButton) -> void:
		_consumed[button] = true

	func poll(out) -> void:
		out.clear()
		var consumed := _consumed
		if not consumed.is_empty():
			_consumed = {}
		if not enabled or held:
			return
		out.move = Input.get_vector("cl_left", "cl_right", "cl_back", "cl_forward")
		out.jump_pressed = Input.is_action_just_pressed("cl_jump") and not _spent.has("cl_jump")
		out.jump_held = Input.is_action_pressed("cl_jump")
		out.shift_pressed = Input.is_action_just_pressed("cl_boost") and not _spent.has("cl_boost")
		out.shift_held = Input.is_action_pressed("cl_boost")
		out.shift_released = Input.is_action_just_released("cl_boost")
		out.brake_held = Input.is_action_pressed("cl_haul")
		out.winch_held = Input.is_action_pressed("cl_winch")
		out.mount_pressed = Input.is_action_just_pressed("cl_interact")
		out.mount_held = Input.is_action_pressed("cl_interact")
		out.fire_pressed = Input.is_action_just_pressed("cl_fire")
		out.fire_held = Input.is_action_pressed("cl_fire")
		out.fire_released = Input.is_action_just_released("cl_fire")
		out.harpoon_pressed = Input.is_action_just_pressed("cl_harpoon")
		out.harpoon_held = Input.is_action_pressed("cl_harpoon")
		out.harpoon_released = Input.is_action_just_released("cl_harpoon")
		out.ultimate_pressed = not consumed.has(JOY_BUTTON_LEFT_SHOULDER) and Input.is_action_just_pressed("cl_ultimate")
		out.active_pressed = not consumed.has(JOY_BUTTON_DPAD_DOWN) and Input.is_action_just_pressed("cl_active")
		var picks := ["cl_bay_1", "cl_bay_2", "cl_bay_3"]
		for i in picks.size():
			if not consumed.has([JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT][i]) and Input.is_action_just_pressed(picks[i]) \
					and not _spent.has(picks[i]):
				out.slot_pick = i
		_spent = _spent.filter(func(action: String): return Input.is_action_pressed(action))
		if walk:
			out.mount_pressed = false
			out.mount_held = false
			out.fire_pressed = false
			out.fire_held = false
			out.fire_released = false
			out.harpoon_pressed = false
			out.harpoon_held = false
			out.harpoon_released = false
			out.ultimate_pressed = false
			out.slot_pick = -1
