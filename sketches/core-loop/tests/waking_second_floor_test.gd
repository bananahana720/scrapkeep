extends SceneTree

# PLANT --plant-mute-bar -> [every blow that does something moves the bar]
# PLANT --plant-kind-crew -> [a mended plate takes its part of the bar back]

# The bar of the second floor counts the blows it still needs, one for one, and the dial on the floor
# counts the plates that lie open.
# Evidence limit: the rules alone and the values the dial is drawn from, not pixels.

const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("waking_second_floor_test")


func _initialize() -> void:
	var f := Floors.new()
	f.descend(1)
	f.age = 10.0
	var shares: Array[float] = [f.floor_share()]
	var open: Array[int] = [f.lamps()]
	for blow in 2 * Floors.TEARS:
		_strike(f, blow / 2)
		shares.append(0.1 if T.plant_active("--plant-mute-bar") and blow > 0 else f.floor_share())
		open.append(f.lamps())
	print("bar of floor two, blow by blow: ", " ".join(shares.map(func(s): return "%.2f" % s)))
	t.check("every blow that does something moves the bar", range(1, shares.size()).all(func(i): return shares[i] > shares[i - 1] + 0.05), str(shares))
	t.eq("the dial counts the plates that lie open", open, [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5])
	t.check("only opening the floor finishes the piece", shares.max() < 0.995 and f.open_now())
	var before := f.floor_share()
	f.leaves[f.repairs.pop_front()] = Floors.TORN if T.plant_active("--plant-kind-crew") else Floors.PATCH
	t.check("a mended plate takes its part of the bar back", f.floor_share() < before - 0.05, "%.2f, then %.2f" % [before, f.floor_share()])
	_strike(f, 0)
	t.near("one blow tears the patch and gives it back", f.floor_share(), before, 0.001)
	_strike(f, 0)
	t.check("one right blow more opens the floor", f.opening == 0 and f.floor_share() == 1.0)
	t.check("a plate that breaks moves it more than a crack", shares[2] - shares[1] > 1.5 * (shares[1] - shares[0]), str(shares))
	# All six cracked first: each of the first five moves it, the sixth is one more than the floor needs.
	var wide := Floors.new()
	wide.descend(1)
	var steps: Array[float] = [wide.floor_share()]
	for i in Floors.LEAVES:
		_strike(wide, i)
		steps.append(wide.floor_share())
	t.check("cracking all plates first counts as well", range(1, 6).all(func(i): return steps[i] > steps[i - 1] + 0.05) and steps[6] == steps[5], str(steps))
	quit(t.verdict())


func _strike(f: Floors, i: int) -> void:
	f.lockout = 0.0
	f.last_struck = -1
	f.strike(Floors.spoke(i) * Floors.RING, true, 0.0)
