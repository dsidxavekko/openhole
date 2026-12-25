shader_type spatial;
// Ribbon behind the player's hole: the mesh is a flat strip of indices, and
// every frame the script moves its cross-sections through `points`.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

const int COUNT = 16;

// x, y: world x and z; z: half width; w: opacity. Newest first.
uniform highp vec4 points[16];
uniform vec4 tint : source_color = vec4(1.0);
uniform float rainbow = 0.0;

varying float v_side;
varying float v_alpha;

void vertex() {
	int i = int(UV.x + 0.5);
	highp vec4 p = points[i];
	highp vec2 dir = points[max(i - 1, 0)].xy - points[min(i + 1, COUNT - 1)].xy;
	highp float len = length(dir);
	highp vec2 side = len > 0.001 ? vec2(-dir.y, dir.x) / len : vec2(0.0);
	highp vec2 at = p.xy + side * p.z * UV.y;
	VERTEX = vec3(at.x, 0.12, at.y);
	v_side = UV.y;
	v_alpha = p.w;
}

void fragment() {
	vec3 col = tint.rgb;
	if (rainbow > 0.5) {
		float hue = floor(clamp(v_side * 0.5 + 0.5, 0.0, 0.999) * 6.0) / 6.0;
		col = pow(clamp(abs(fract(hue + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0) * 0.9 + 0.1, vec3(2.2));
	} else {
		// Darker edges keep it readable on light pavement, a thin core shines.
		col = mix(col, col * 0.3, smoothstep(0.45, 0.8, abs(v_side)));
		col = mix(col, vec3(1.0), (1.0 - smoothstep(0.0, 0.25, abs(v_side))) * 0.5);
	}
	ALBEDO = col;
	ALPHA = v_alpha * tint.a;
}
