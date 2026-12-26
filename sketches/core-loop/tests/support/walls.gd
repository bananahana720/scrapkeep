extends RefCounted


# The highest wall on the way from a place to the ball: the most the ground drops within near_m, metre by metre, to ground
# that is still that low near_m further. So a cleft narrower than near_m is no wall. The way ends where the sky begins,
# and the flank that leads into the sky is no wall either: machines stop before it.
static func drop(terrain, from: Vector2, ball: Vector2, near_m: int) -> float:
	var sky: float = terrain.map().sky_below()
	var heights := PackedFloat32Array()
	for i in floori(from.distance_to(ball)) + 1:
		var on_way := from.move_toward(ball, i)
		var h: float = terrain.height(on_way.x, on_way.y)
		if h < sky:
			heights.resize(maxi(0, i - 2 * near_m))
			break
		heights.append(h)
	var most := 0.0
	for i in heights.size():
		var low := maxf(heights[i], heights[mini(i + near_m, heights.size() - 1)])
		for back in range(1, mini(near_m, i) + 1):
			most = maxf(most, heights[i - back] - low)
	return most
