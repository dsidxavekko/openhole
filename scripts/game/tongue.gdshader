shader_type spatial;
// Tongues of the Maw skin: one mesh for all of them, bent along a quadratic
// curve per tongue. UV.x = 0..1 along the tongue, UV.y = angle around it (0..1),
// UV2.x = tongue index.
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

const int TONGUES = 6;

uniform vec4 base[TONGUES];  // xyz = root deep in the hole, w = half width
uniform vec4 bend[TONGUES];  // xyz = control point, w = sideways wave
uniform vec4 tip[TONGUES];   // xyz = tip
uniform vec3 color : source_color = vec3(0.93, 0.27, 0.38);

varying float shade;

void vertex() {
	int i = int(UV2.x + 0.5);
	float t = UV.x;
	vec3 a = base[i].xyz;
	vec3 b = bend[i].xyz;
	vec3 c = tip[i].xyz;
	vec3 p = mix(mix(a, b, t), mix(b, c, t), t);
	vec3 along = normalize(mix(b - a, c - b, t) + vec3(0.0, 0.0001, 0.0));
	// The chord gives a steady side direction, also where the curve is vertical.
	vec2 chord = c.xz - a.xz;
	chord = length(chord) > 0.001 ? normalize(chord) : vec2(1.0, 0.0);
	vec3 side = vec3(-chord.y, 0.0, chord.x);
	vec3 up = normalize(cross(side, along));
	p += side * sin(t * 7.0 - TIME * 14.0) * sin(t * PI) * bend[i].w;
	// Broad towards the end, closed by a round tip.
	float w = base[i].w * mix(0.65, 1.15, smoothstep(0.3, 0.85, t))
		* sqrt(max(1.0 - pow(max(t - 0.86, 0.0) / 0.14, 2.0), 0.0));
	float ang = UV.y * TAU;
	vec3 n = side * cos(ang) + up * sin(ang) * 0.45;
	VERTEX = p + n * w;
	// Baked light, a groove down the middle, and black in the depth of the hole.
	float groove = 1.0 - 0.3 * smoothstep(0.9, 1.0, abs(sin(ang)));
	shade = (0.72 + 0.28 * abs(sin(ang))) * groove * smoothstep(-3.0 * base[i].w - 1.2, 0.0, p.y);
}

void fragment() {
	ALBEDO = color * shade;
}
