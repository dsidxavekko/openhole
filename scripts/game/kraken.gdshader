shader_type spatial;
// Tentacles of the Octopus skin: one mesh for all of them. Each runs along a
// quadratic curve from the depth to its wrist and ends in a flat curl. UV.x =
// 0..1 along the arm, UV.y = angle around it (0..1), UV2.x = arm index.
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

const int ARMS = 8;
const float CURL_FROM = 0.62;

uniform vec4 base[ARMS];  // xyz = root deep in the hole, w = half width
uniform vec4 bend[ARMS];  // xyz = control point, w = sideways wave
uniform vec4 tip[ARMS];   // xyz = wrist, w = curl radius, signed = turning way
uniform vec3 color : source_color = vec3(0.48, 0.19, 0.70);
uniform vec3 sucker : source_color = vec3(1.0, 0.72, 0.86);

varying float shade;
varying float along_arm;
varying vec2 around;  // cos, sin of the angle from the row of suckers

void vertex() {
	int i = int(UV2.x + 0.5);
	float t = UV.x;
	vec3 a = base[i].xyz;
	vec3 b = bend[i].xyz;
	vec3 c = tip[i].xyz;
	float turn = tip[i].w < 0.0 ? -1.0 : 1.0;
	vec2 chord = c.xz - a.xz;
	chord = length(chord) > 0.001 ? normalize(chord) : vec2(1.0, 0.0);
	vec3 side = vec3(-chord.y, 0.0, chord.x);
	vec3 p;
	vec3 along;
	if (t < CURL_FROM) {
		float u = t / CURL_FROM;
		p = mix(mix(a, b, u), mix(b, c, u), u);
		along = normalize(mix(b - a, c - b, u) + vec3(0.0, 0.0001, 0.0));
	} else {
		float s = (t - CURL_FROM) / (1.0 - CURL_FROM);
		float phi = s * (4.9 + 0.7 * sin(TIME * 2.3 + float(i) * 1.9));
		float radius = abs(tip[i].w);
		float shrink = radius * (1.0 - 0.6 * s);
		vec3 fwd = vec3(chord.x, 0.0, chord.y);
		vec3 inward = side * turn;
		p = c + inward * (radius - cos(phi) * shrink) + fwd * sin(phi) * shrink;
		p.y += s * radius * 0.25;
		along = normalize(fwd * cos(phi) + inward * sin(phi));
		side = vec3(-along.z, 0.0, along.x);
	}
	vec3 up = normalize(cross(side, along));
	p += side * sin(t * 8.0 - TIME * 4.0 + float(i) * 2.0) * sin(min(t / CURL_FROM, 1.0) * PI) * bend[i].w;
	// Thick at the root, thin at the tip, closed by a round end.
	float w = base[i].w * mix(1.2, 0.3, pow(t, 0.9)) * sqrt(max(1.0 - pow(max(t - 0.94, 0.0) / 0.06, 2.0), 0.0));
	float ang = UV.y * TAU;
	vec3 n = side * cos(ang) + up * sin(ang) * 0.7;
	VERTEX = p + n * w;
	float from = ang - (PI * 0.5 - turn * 0.95);
	around = vec2(cos(from), sin(from));
	along_arm = t;
	// Baked light and black in the depth of the hole.
	shade = (0.62 + 0.48 * max(sin(ang), 0.0)) * smoothstep(-2.0 * base[i].w - 1.0, 0.1, p.y);
}

void fragment() {
	// Lighter towards the tip, with blotches.
	vec3 col = mix(color, color * 1.45, smoothstep(0.35, 1.0, along_arm));
	col *= 1.0 - 0.18 * step(0.55, sin(along_arm * 61.0) * sin(around.x * 5.0 + along_arm * 17.0));
	// A row of suckers along one flank, smaller and closer towards the tip.
	float cell = fract(pow(along_arm, 1.5) * 19.0) - 0.5;
	float d = length(vec2(cell * 2.3, atan(around.y, around.x) * 1.15));
	float aa = fwidth(along_arm) * 30.0 + 0.04;
	float ring = 1.0 - smoothstep(0.95 - aa, 0.95 + aa, d);
	float hollow = 1.0 - smoothstep(0.42 - aa, 0.42 + aa, d);
	col = mix(col, sucker, ring * step(0.25, along_arm));
	col = mix(col, color * 0.55, hollow * step(0.25, along_arm));
	ALBEDO = col * shade;
}
