// The outline of a machine about to strike, near the lens. 1 on the line, else 0.
// away: from the lens, in metres. facing: 1 looks at the lens, 0 is seen edge on. turns: how much facing changes from one
// pixel to the next.
// A round side turns away within a few pixels, so its line is as wide at every distance. A flat side seen edge on does not:
// close to the lens all of it would be line and fill the picture. It counts only from farther off.
const float NEAR_EDGE_FACING = 0.38;
const vec2 NEAR_EDGE_FLAT_M = vec2(1.5, 4.5);
const float NEAR_EDGE_PIXELS = 4.0;

float near_edge_line(float away, float facing, float turns) {
	float flat_side = NEAR_EDGE_FACING * smoothstep(NEAR_EDGE_FLAT_M.x, NEAR_EDGE_FLAT_M.y, away);
	return 1.0 - step(max(flat_side, min(NEAR_EDGE_FACING, turns * NEAR_EDGE_PIXELS)), facing);
}
