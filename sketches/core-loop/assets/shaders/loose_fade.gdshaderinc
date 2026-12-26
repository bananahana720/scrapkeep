// What flies loose thins before the lens (src/core/loose_paint.gd): gone nearer than the first figure, whole beyond the
// second, in metres, with the dither the machines have. As it stands here everything is whole.
uniform vec2 lens_fade = vec2(-1.0, 0.0);

bool lens_cut(vec3 eye, vec2 pixel) {
	return smoothstep(lens_fade.x, lens_fade.y, length(eye)) <= fract(52.982 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}
