// How the trough bends while its bridge breaks. Trough.bow() is the same curve; tests/trough_ride_test.gd holds the two together.
// bow_span: where the bend begins, the edge, the far end of what falls. bow_m: metres of sag and of lip.
uniform vec3 bow_span = vec3(0.0, 1.0, 2.0);
uniform vec2 bow_m = vec2(0.0);
const float SINKS = 0.46;
const float RISES = 0.75;
const float TIPS_FROM = 0.27;

// Metres up at `d` metres along the trough. bent.x is the sag, bent.y the tip up at the edge, both 0 to 1.
float bow_up(float d, vec2 bent) {
	float share = (d - bow_span.x) / (bow_span.y - bow_span.x);
	float sinks = smoothstep(0.0, SINKS, share) - RISES * smoothstep(SINKS, 1.0, share);
	sinks -= (1.0 - RISES) * smoothstep(bow_span.y, bow_span.z, d);
	return bent.y * (bow_m.y + bow_m.x * (1.0 - RISES)) * pow(max(share - TIPS_FROM, 0.0) / (1.0 - TIPS_FROM), 2.0) - bent.x * bow_m.x * sinks;
}
