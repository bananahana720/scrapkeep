extends SceneTree

const Today := preload("res://src/core/today.gd")
const LastDay := preload("res://src/core/last_day.gd")
const Profile := preload("res://src/core/profile.gd")
const T := preload("res://tests/support/t.gd")

# Which of several is it today.
#   the first morning is the first choice; thirty mornings never give yesterday's answer again;
#   every choice comes round; the answer holds all day and after a save and a launch;
#   two questions do not move in step.

const MORNINGS := 30
const PATH := "user://today_test.json"


func _initialize() -> void:
	var t := T.new("today_test")
	for choices in [2, 3, 4, 5, 7, 12]:
		var seen := {}
		var again := 0
		var outside := 0
		var last := -1
		for morning in MORNINGS:
			var got: int = Today.on_morning(morning, "guard", choices)
			again += int(got == last)
			outside += int(got < 0 or got >= choices)
			seen[got] = true
			last = got
		t.eq("%d choices begin with the first" % choices, Today.on_morning(0, "guard", choices), 0)
		t.check("%d choices never repeat yesterday" % choices, again == 0 and outside == 0, "%d repeats, %d outside" % [again, outside])
		t.eq("%d choices all come round" % choices, seen.size(), choices)
	t.check("one choice or none is the first", Today.on_morning(9, "guard", 1) == 0 and Today.on_morning(9, "guard", 0) == 0)
	var guard := range(MORNINGS).map(func(m): return Today.on_morning(m, "guard", 3))
	t.check("two questions do not move in step", guard != range(MORNINGS).map(func(m): return Today.on_morning(m, "rival", 3)))

	var profile = Profile.new(PATH)
	profile.load_profile()
	var kept := []
	var changed := 0
	for morning in MORNINGS:
		var today: int = Today.pick(profile, "guard", 3)
		kept.append(today)
		profile.save()
		var launched = Profile.new(PATH)
		launched.load_profile()
		changed += int(Today.pick(launched, "guard", 3) != today or Today.pick(profile, "guard", 3) != today)
		LastDay.close(profile, "run-%d" % morning)
	t.eq("the answer holds all day, after a save and a launch too", changed, 0)
	t.eq("and follows the number of the morning", kept, guard)
	DirAccess.remove_absolute(PATH)
	quit(t.verdict())
