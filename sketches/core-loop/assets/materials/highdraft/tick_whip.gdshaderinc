// A cloth at work cracks like a whip on every tick of its park: a wave runs down to the loose end and dies out.
// x is the share of the turn since the tick, y how hard. src/world/tick_watch.gd sets it, 0 where nothing ticks.
global uniform vec2 tick_crack;

vec3 tick_whip(vec3 normal, float loose) {
	return normal * loose * sin(9.0 * (1.6 * tick_crack.x - loose)) * tick_crack.y * 1.8;
}
