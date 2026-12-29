shader_type spatial;
// Two eyes with flat pupils looking up from the deep of the Octopus skin; they
// blink now and then.
render_mode unshaded, fog_disabled, shadows_disabled;

void fragment() {
	float shut = smoothstep(0.93, 0.99, sin(TIME * 1.1));
	vec2 p = UV * 2.0 - 1.0;
	p.x = abs(p.x) - 0.36;
	vec2 q = vec2(p.x, p.y / max(1.0 - shut, 0.08));
	float eye = length(q / vec2(0.24, 0.2));
	if (eye > 1.0) {
		discard;
	}
	float pupil = length(q / vec2(0.17, 0.055));
	vec3 col = mix(vec3(1.0, 0.62, 0.05), vec3(0.45, 0.16, 0.02), smoothstep(0.55, 1.0, eye));
	col = mix(col, vec3(0.02, 0.0, 0.03), 1.0 - smoothstep(0.85, 1.05, pupil));
	col = mix(col, vec3(1.0), 1.0 - smoothstep(0.03, 0.05, length(q - vec2(-0.07, -0.08))));
	ALBEDO = col;
}
