extends RefCounted


# The highest wall on the way from a place to the ball: the most the ground drops within near_m, metre by metre. The way
# ends where the sky begins.
static func drop(terrain, from: Vector2, ball: Vector2, near_m: int) -> float:
	var sky: float = terrain.map().sky_below()
	var heights := PackedFloat32Array()
	var most := 0.0
	for i in floori(from.distance_to(ball)) + 1:
		var on_way := from.move_toward(ball, i)
		heights.append(terrain.height(on_way.x, on_way.y))
		if heights[i] < sky:
			break
		for back in range(1, mini(near_m, i) + 1):
			most = maxf(most, heights[i - back] - heights[i])
	return most
