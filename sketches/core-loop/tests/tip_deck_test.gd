extends SceneTree

# A tall stack on a hinge (world/tip_deck.gd): it stands, falls away from the hinge, lies as a ramp at its angle, and is
# solid while it stands and once it lies, never while it falls or while a ball is where it lies.

const T := preload("res://tests/support/t.gd")
const TipDeck := preload("res://src/world/tip_deck.gd")
const LONG := 33.0
const RISE := 23.0


func _initialize() -> void:
	var t := T.new("tip_deck_test")
	for rate: int in [60, 90, 120]:
		var deck := TipDeck.new()
		root.add_child(deck)
		# The ground climbs under it. It stands level all the same.
		deck.setup(Vector2.ZERO, Vector2(9, LONG), 0.0, deg_to_rad(RISE), func(_x, z): return maxf(0.0, z) * 0.4, true)
		var tip := func() -> Vector3: return deck.transform * Vector3(0, 0, LONG)
		t.check("%d Hz: it stands" % rate, tip.call().y > LONG * 0.99 and deck.collision_layer == 1, str(tip.call()))
		deck.rise_now()
		var under := Vector3(0, 6.0, 15)
		var before := INF
		var falls := true
		for i in 2 * rate:
			deck.step(1.0 / rate, under)
			falls = falls and tip.call().y <= before + 0.001
			before = tip.call().y
			if not deck.is_up() and deck.collision_layer != 0:
				t.check("%d Hz: nothing is solid while it falls" % rate, false)
		t.check("%d Hz: it only ever falls" % rate, falls)
		t.check("%d Hz: it lies as a ramp" % rate, absf(tip.call().y - LONG * sin(deg_to_rad(RISE))) < 0.05, str(tip.call()))
		t.check("%d Hz: it waits for a ball in the way" % rate, deck.collision_layer == 0)
		deck.step(1.0 / rate, Vector3(0, 30, 0))
		t.check("%d Hz: then it is solid" % rate, deck.collision_layer == 1)
		var foot := 0.0
		for p: Vector3 in deck.heap():
			foot = maxf(foot, (deck.transform * p).z)
		t.check("%d Hz: it is solid as far as its boxes are drawn" % rate, absf(foot - LONG / cos(deg_to_rad(RISE))) < 0.6, str(foot))
		deck.free()
	quit(t.verdict())
