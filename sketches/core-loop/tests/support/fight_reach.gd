extends RefCounted

static func distance(site: Dictionary, p: Vector2) -> float:
	var at: Vector2 = site["at"]
	if site.has("ring"):
		var ring: Vector2 = site["ring"]
		var d := p.distance_to(at)
		return maxf(0.0, maxf(ring.x - d, d - ring.y))
	var local := (p - at).rotated(deg_to_rad(float(site["yaw_deg"])))
	var half: Vector2 = site["half"]
	return Vector2(maxf(0.0, absf(local.x) - half.x), maxf(0.0, absf(local.y) - half.y)).length()


static func nearest(sites: Array, p: Vector2) -> float:
	var best := INF
	for site in sites:
		best = minf(best, distance(site, p))
	return best
