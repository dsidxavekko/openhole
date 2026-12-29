shader_type spatial;
// Eyeball of the Eye skin: a dome with everything painted on it. The iris sits
// where the dome faces the gaze; the lids cover it in the dome's own space.
render_mode unshaded, fog_disabled, shadows_disabled;

uniform vec2 gaze = vec2(0.0);  // -1..1 towards what it looks at (x, z)
uniform float open : hint_range(0.0, 1.0) = 1.0;
uniform float pupil : hint_range(0.0, 1.0) = 0.0;
uniform bool detail = true;
uniform vec3 iris_color : source_color = vec3(0.55, 0.78, 0.12);
uniform vec3 lid_color : source_color = vec3(0.62, 0.30, 0.33);

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 p = normalize(at);
	// Towards the camera by default.
	vec3 g = normalize(vec3(gaze.x * 0.75, 1.0, 0.3 + gaze.y * 0.65));
	float d = length(p - g);
	float aa = fwidth(d) + 0.002;

	vec3 col = vec3(0.93, 0.9, 0.84);
	col = mix(col, vec3(0.85, 0.45, 0.4), smoothstep(0.55, 1.35, d) * 0.6);
	if (detail) {
		vec3 side = normalize(cross(g, vec3(0.0, 0.0, 1.0)));
		float a = atan(dot(p, cross(side, g)), dot(p, side));
		float vein = 1.0 - smoothstep(0.0, 0.22, abs(sin(a * 6.0 + sin(d * 11.0 + a * 3.0) * 1.1)));
		col = mix(col, vec3(0.75, 0.08, 0.1), vein * smoothstep(0.62, 1.15, d));
	}

	// Iris with a dark ring and streaks, then the pupil.
	float iris = 1.0 - smoothstep(0.53 - aa, 0.53 + aa, d);
	vec3 ic = mix(iris_color * 1.35, iris_color * 0.55, smoothstep(0.18, 0.5, d));
	if (detail) {
		float s = atan(p.z - g.z, p.x - g.x);
		ic *= 0.85 + 0.3 * abs(sin(s * 11.0 + sin(s * 7.0)));
	}
	ic = mix(ic, vec3(0.03, 0.06, 0.01), smoothstep(0.45, 0.53, d));
	col = mix(col, ic, iris);
	// A cat's slit that rounds out while eating.
	vec2 q = vec2(p.x - g.x, p.z - g.z);
	float slit = length(q / vec2(mix(0.10, 0.34, pupil), mix(0.36, 0.38, pupil)));
	col = mix(col, vec3(0.0), (1.0 - smoothstep(0.92, 1.08, slit)) * iris);

	// Round shading and two glints.
	col *= mix(0.45, 1.05, smoothstep(0.1, 0.95, p.y));
	vec3 glint = normalize(g + vec3(-0.3, 0.1, -0.25));
	col = mix(col, vec3(1.0), 1.0 - smoothstep(0.09, 0.13, length(p - glint)));
	col = mix(col, vec3(1.0), (1.0 - smoothstep(0.035, 0.06, length(p - g - vec3(0.18, 0.0, 0.12)))) * 0.8);

	// Lids: an almond opening with a dark lash line.
	float half_h = open * 0.86 * (1.0 - 0.62 * p.x * p.x) - 0.03;
	float lid = abs(p.z - 0.06) - half_h;
	float w = fwidth(lid) + 0.002;
	col *= 1.0 - 0.45 * smoothstep(-0.2, 0.0, lid);
	vec3 skin = lid_color * mix(1.0, 0.45, smoothstep(0.0, 0.7, lid)) * mix(0.55, 1.0, p.y);
	col = mix(col, skin, smoothstep(-w, w, lid));
	col = mix(col, vec3(0.12, 0.02, 0.05), 1.0 - smoothstep(0.035, 0.035 + w, abs(lid)));
	ALBEDO = col;
}
