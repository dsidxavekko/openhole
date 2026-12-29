shader_type spatial;
// Black hole skin, see SkinMeshes.vortex(). UV = (distance in hole radii,
// angle 0..1), UV2.x = 1 on the disc over the rim.
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled, depth_draw_never;

uniform float phase = 0.0;  // 0..1, one step of the swirl
uniform float glow = 1.0;
uniform float drop = 0.3;   // depth of the funnel's edge, in hole radii
uniform float lean = 0.47;
uniform bool detail = true;
uniform vec3 hot : source_color = vec3(1.0, 0.93, 0.72);
uniform vec3 warm : source_color = vec3(1.0, 0.48, 0.07);
uniform vec3 cold : source_color = vec3(0.42, 0.08, 0.85);

varying float disc;

void vertex() {
	disc = UV2.x;
	if (UV2.x > 0.5) {
		VERTEX.y = 0.035;
	} else {
		float sink = max(1.0 - UV.x, 0.0);
		VERTEX.y = -drop - 0.75 * sink * sink;
		// Keeps the eye of the storm in the middle as seen by the camera.
		VERTEX.z -= min((drop + 0.5) * lean, 0.34) * min(1.3 - UV.x, 1.0);
	}
}

void fragment() {
	float d = UV.x;
	float a = UV.y;
	// Spiral arms: whole numbers of arms, so there is no seam.
	float twist = log(d + 0.12);
	float arms = 0.5 + 0.5 * sin(TAU * (a * 3.0 + twist * 1.7 + phase * 3.0));
	if (detail) {
		float fine = 0.5 + 0.5 * sin(TAU * (a * 7.0 + twist * 3.1 + phase * 5.0));
		arms = arms * 0.65 + fine * arms * 0.6;
	}
	vec3 col;
	float alpha;
	if (disc < 0.5) {
		col = mix(warm, cold, smoothstep(0.38, 0.85, d));
		col *= (0.12 + 1.1 * arms * arms) * (1.0 - 0.45 * smoothstep(0.6, 1.15, d)) * glow;
		// The bright ring around the point of no return.
		float ring = 1.0 - smoothstep(0.0, 0.12, abs(d - 0.34));
		col = mix(col, hot * (0.8 + 0.35 * arms) * min(glow, 1.15), ring);
		col *= smoothstep(0.23, 0.29, d);
		alpha = 1.0;
	} else {
		float band = smoothstep(0.94, 1.04, d) * (1.0 - smoothstep(1.08, 1.38, d));
		col = mix(hot, warm, smoothstep(1.0, 1.14, d));
		col = mix(col, cold, smoothstep(1.14, 1.34, d));
		alpha = clamp(band * (0.25 + 0.95 * arms) * glow, 0.0, 0.92);
	}
	ALBEDO = col;
	ALPHA = alpha;
}
