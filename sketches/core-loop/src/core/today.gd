extends RefCounted

# Which of these is it today? Every place that has several answers asks here:
#
#   Today.pick(ctx.profile, "dam_guard", 3)      0, 1 or 2
#
# The answer holds all day and is never yesterday's. The first morning is 0 for everybody. All choices come
# round before one comes twice in a round. Nothing is stored: the number of the morning decides.

const LastDay := preload("res://src/core/last_day.gd")


static func pick(profile, what: String, choices: int) -> int:
	return on_morning(LastDay.mornings(profile), what, choices)


static func on_morning(morning: int, what: String, choices: int) -> int:
	if choices <= 1:
		return 0
	# Two choices can only take turns.
	if choices == 2:
		return posmod(morning, 2)
	@warning_ignore("integer_division")
	var number := maxi(morning, 0) / choices
	var today := _round(number, what, choices)
	if number > 0 and today[0] == _round(number - 1, what, choices)[-1]:
		_swap(today, 0, 1)
	return today[maxi(morning, 0) % choices]


# One order of all choices. Its last one stays last whatever is swapped in front, so the next round can ask for it.
static func _round(number: int, what: String, choices: int) -> Array:
	var order := range(choices)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("%s %d" % [what, number])
	# The first round begins with the first choice.
	for i in range(choices - 1, 1 if number == 0 else 0, -1):
		_swap(order, i, dice.randi_range(1 if number == 0 else 0, i))
	return order


static func _swap(order: Array, a: int, b: int) -> void:
	var kept = order[a]
	order[a] = order[b]
	order[b] = kept
