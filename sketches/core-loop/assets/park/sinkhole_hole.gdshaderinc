// The Sinkhole's hole wall is drawn by the landmark's model. The height map stands it in 1 m steps, up to
// 1.3 m before that model, where it showed as smooth ribs and a pale lip. The floor's points there are
// drawn back behind the model's faces. Only the drawing moves, the ground a ball rolls on stays.
// The planes are sink_wall_x() and sink_wall_z() of tools/blender/park/landmarks.py, at the landmark (0, 350).
const vec2 HOLE_AT = vec2(0.0, 350.0);
const float HOLE_FLOOR = -100.0;
// How far before a plane a point still counts as the wall's: coarse rings of the floor step wider.
const float HOLE_REACH = 3.0;
// Behind the deepest rock of the wall's foot, see SINK_DEEP in landmarks.py.
const float HOLE_BACK = 1.4;

float hole_south(float x, float y) {
	const vec2 ALCOVE[14] = vec2[14](vec2(0.0, 66.0), vec2(12.0, 66.0), vec2(15.0, 65.0), vec2(18.0, 64.0),
			vec2(21.0, 63.0), vec2(24.0, 62.0), vec2(27.0, 61.0), vec2(30.0, 60.0), vec2(33.0, 59.0), vec2(36.0, 58.0),
			vec2(39.0, 55.0), vec2(42.0, 54.0), vec2(45.0, 49.0), vec2(46.5, 48.0));
	float z = 48.0;
	float ax = abs(x);
	for (int i = 0; i < 13; i++) {
		if (ax >= ALCOVE[i].x && ax <= ALCOVE[i + 1].x) {
			z = max(z, mix(ALCOVE[i].y, ALCOVE[i + 1].y, (ax - ALCOVE[i].x) / (ALCOVE[i + 1].x - ALCOVE[i].x)));
		}
	}
	return z + 0.02 * (y - HOLE_FLOOR);
}

vec3 behind_walls(vec3 at) {
	vec2 local = at.xz - HOLE_AT;
	float side = 124.0 + 0.02 * (at.y - HOLE_FLOOR);
	if (at.y < HOLE_FLOOR - 1.0 || at.y > 0.5 || local.y < -101.0 || abs(local.x) > side + 0.5) {
		return at;
	}
	float south = hole_south(local.x, at.y);
	if (south - local.y > -HOLE_BACK && south - local.y < HOLE_REACH) {
		at.z = HOLE_AT.y + south + HOLE_BACK;
	}
	if (side - abs(local.x) > -HOLE_BACK && side - abs(local.x) < HOLE_REACH && local.y < south) {
		at.x = HOLE_AT.x + sign(local.x) * (side + HOLE_BACK);
	}
	return at;
}
