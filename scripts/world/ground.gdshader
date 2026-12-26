shader_type spatial;
// Ground with procedural roads and circular cut-outs for every hole.
// All edges are anti-aliased with fwidth() so nothing shimmers at a distance.
// World-space math stays highp: the fragment default mediump on mobile GPUs
// turns coordinates near the map edge into blotchy, wandering noise.

const int MAX_HOLES = 16;

uniform vec4 holes[MAX_HOLES];        // x, z, radius, phase of the cracks; only holes on screen
uniform vec4 hole_colors[MAX_HOLES];  // rim colors (linear rgb), a = pattern id (Skins.Pattern)
uniform int hole_count = 0;

uniform float half_extent = 132.0;
uniform float block_size = 30.0;
uniform float pitch = 42.0;
uniform float road = 12.0;
uniform float sidewalk = 3.0;
uniform vec3 grass_color : source_color = vec3(0.42, 0.62, 0.32);
uniform vec3 walk_color : source_color = vec3(0.78, 0.78, 0.76);
uniform vec3 road_color : source_color = vec3(0.30, 0.31, 0.34);
uniform vec3 line_color : source_color = vec3(0.95, 0.92, 0.75);
uniform vec3 outside_color : source_color = vec3(0.38, 0.55, 0.36);
uniform bool simple_ground = false;

// Railway theme: one road strip along Z becomes a track with a platform.
uniform bool has_rail = false;
uniform highp float rail_x = 0.0;
uniform highp vec4 platform = vec4(0.0);  // x0, z0, x1, z1

// Port theme: everything east of the quay wall is water.
uniform bool has_water = false;
uniform highp float water_x = 0.0;

// Airport theme: everything east of field_x is the airfield.
uniform bool has_field = false;
uniform highp float field_x = 0.0;
// Runway centre x, taxiway centre x, apron width, runway half width.
uniform highp vec4 field_marks = vec4(0.0);
// First stand z, spacing, count, stand x from field_x.
uniform highp vec4 gates = vec4(0.0);

// Battle zone: x, z, radius; radius <= 0 disables it.
uniform vec3 zone = vec3(0.0, 0.0, 0.0);

varying highp vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 1 inside [a, b], 0 outside, smooth over one pixel.
float band(highp float x, highp float a, highp float b, highp float w) {
	return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x));
}

// Highp through the whole hash: mediump fract() of values in the tens of
// thousands collapses to garbage on mobile GPUs.
float hash12(highp vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(highp vec2 p) {
	highp vec2 i = floor(p);
	highp vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

// The quay edge with its hazard stripes, then still water (no animation).
vec3 water_color(highp vec2 p, highp vec2 w, vec3 col) {
	highp float d = p.x - water_x;
	float stripe = step(fract((p.x + p.y) * 0.7), 0.5);
	stripe = mix(stripe, 0.5, smoothstep(0.2, 0.5, max(w.x, w.y)));
	col = mix(col, mix(vec3(0.02), vec3(0.8, 0.55, 0.05), stripe), band(d, -0.9, 0.0, w.x));
	if (d < -w.x) {
		return col;
	}
	vec3 sea = vec3(0.022, 0.16, 0.25);
	if (!simple_ground) {
		sea *= 0.85 + 0.3 * vnoise(p * vec2(0.12, 0.2));
		// Short wave crests.
		float crest = smoothstep(0.66, 0.8, vnoise(p * vec2(0.45, 1.6) + 17.0));
		sea += vec3(0.05, 0.11, 0.14) * crest;
	}
	// Shadow and foam along the wall.
	sea *= 0.55 + 0.45 * smoothstep(0.0, 1.8, d);
	sea = mix(sea, vec3(0.5, 0.65, 0.7), band(d, 0.0, 0.18, w.x) * 0.6);
	return mix(col, sea, smoothstep(-w.x, w.x, d));
}

// Apron, taxiway and runway. The runway carries on past both ends of the map,
// where the planes come from.
vec3 field_color(highp vec2 p, highp vec2 w, vec3 col) {
	highp float fx = p.x - field_x;
	float in_field = smoothstep(-w.x, w.x, fx);
	float z_in = 1.0 - smoothstep(half_extent - w.y, half_extent + w.y, abs(p.y));
	float x_in = 1.0 - smoothstep(half_extent - w.x, half_extent + w.x, p.x);
	float inside = in_field * z_in * x_in;
	vec3 grass = vec3(0.16, 0.29, 0.08);
	if (!simple_ground) {
		// Mowing stripes and patches.
		grass *= 0.88 + 0.24 * vnoise(p * 0.35);
		grass *= mix(1.0, 1.1, step(fract(p.x * 0.125), 0.5));
	}
	col = mix(col, grass, inside);

	// Concrete apron, up to a little short of the taxiway.
	highp float apron_w = field_marks.z;
	float apron = band(fx, 0.6, apron_w, w.x) * z_in;
	if (apron > 0.0) {
		vec3 concrete = vec3(0.29, 0.3, 0.31);
		if (!simple_ground) {
			concrete *= 0.93 + 0.14 * vnoise(p * 0.18);
			float joint = max(step(0.975, fract(p.x / 6.0)), step(0.975, fract(p.y / 6.0)));
			concrete *= 1.0 - 0.22 * joint * (1.0 - smoothstep(0.1, 0.3, max(w.x, w.y)));
		}
		// Yellow lead-in line of each stand with its stop bar.
		if (gates.z > 0.5) {
			highp float i = clamp(floor((p.y - gates.x) / gates.y + 0.5), 0.0, gates.z - 1.0);
			highp float gz = p.y - (gates.x + i * gates.y);
			float lead = band(gz, -0.16, 0.16, w.y) * band(fx, gates.w - 8.0, apron_w, w.x);
			float stop = band(fx, gates.w - 8.3, gates.w - 7.9, w.x) * band(gz, -1.4, 1.4, w.y);
			concrete = mix(concrete, vec3(0.8, 0.55, 0.03), max(lead, stop));
			// Red safety lines between neighbouring stands.
			float edge = band(abs(gz), gates.y * 0.5 - 0.12, gates.y * 0.5 + 0.12, w.y)
				* band(fx, 18.0, apron_w - 3.0, w.x);
			concrete = mix(concrete, vec3(0.55, 0.07, 0.05), edge);
		}
		col = mix(col, concrete, apron);
	}

	// Taxiway with links to the runway.
	highp float rx = p.x - field_marks.x;
	highp float tx = p.x - field_marks.y;
	highp float rhalf = field_marks.w;
	highp float link_z = abs(mod(p.y + 36.0, 72.0) - 36.0);
	float has_taxi = step(1.0, apron_w);
	float taxi = band(tx, -4.0, 4.0, w.x) * z_in * has_taxi;
	float link = band(link_z, -4.0, 4.0, w.y) * band(p.x, field_x + apron_w - 0.5, field_marks.x, w.x)
		* z_in * has_taxi;
	float paved = max(taxi, link);
	vec3 asphalt = vec3(0.13, 0.135, 0.15);
	col = mix(col, asphalt, paved);
	float taxi_line = max(band(tx, -0.14, 0.14, w.x) * taxi,
		band(link_z, -0.14, 0.14, w.y) * link * step(field_marks.y, p.x));
	float taxi_edge = band(abs(tx), 3.4, 3.65, w.x) * taxi * (1.0 - band(link_z, -4.0, 4.0, w.y));
	col = mix(col, vec3(0.8, 0.55, 0.03), max(taxi_line, taxi_edge));

	// Runway.
	float run = band(rx, -rhalf, rhalf, w.x);
	if (run > 0.0) {
		vec3 tar = vec3(0.07, 0.074, 0.085);
		if (!simple_ground) {
			tar *= 0.92 + 0.16 * vnoise(p * vec2(0.6, 0.12));
			// Rubber left in the touchdown zones.
			float rubber = band(abs(p.y), half_extent * 0.3, half_extent * 0.75, 8.0)
				* band(abs(rx), 0.8, 4.0, 1.2);
			tar *= 1.0 - 0.45 * rubber * vnoise(p * vec2(2.5, 0.25));
		}
		float fade = 1.0 - smoothstep(0.2, 0.6, max(w.x, w.y));
		float white = band(abs(rx), rhalf - 0.75, rhalf - 0.35, w.x);
		// Centre dashes, threshold bars at both ends and the aiming blocks.
		white = max(white, band(rx, -0.25, 0.25, w.x) * band(mod(p.y, 9.0), 0.0, 5.0, w.y)
			* step(abs(p.y), half_extent - 16.0));
		float bars = band(mod(abs(rx) - 0.9, 1.5), 0.0, 0.8, w.x) * band(abs(rx), 0.9, rhalf - 1.4, w.x);
		white = max(white, mix(0.45, bars, fade) * band(abs(p.y), half_extent - 12.0, half_extent - 4.0, w.y));
		white = max(white, band(abs(rx), 2.2, 4.0, w.x)
			* band(abs(p.y), half_extent * 0.52, half_extent * 0.52 + 9.0, w.y));
		col = mix(col, mix(tar, vec3(0.75, 0.76, 0.76), white), run);
	}

	// Perimeter fence along the road.
	float fence = band(fx, 0.15, 0.55, w.x) * z_in;
	float post = band(mod(p.y, 2.5), 0.0, 0.35, w.y);
	return mix(col, mix(vec3(0.16, 0.18, 0.2), vec3(0.6, 0.63, 0.66), post), fence);
}

// Ballast, sleepers, rails and the platform. Where a cross street passes
// (rz = 1) the asphalt stays and only the rails run through it.
vec3 rail_color(highp vec2 p, highp vec2 w, vec3 col, float strip, float rz) {
	highp float x = p.x - rail_x;
	highp float ax = abs(x);
	float open_track = strip * (1.0 - rz);
	vec3 bed = vec3(0.36, 0.31, 0.25);
	vec3 gravel = vec3(0.3, 0.28, 0.26);
	if (!simple_ground) {
		gravel *= 0.75 + 0.5 * vnoise(p * 3.0);
		bed *= 0.85 + 0.3 * vnoise(p * 0.3);
	}
	col = mix(col, mix(bed, gravel, band(ax, -1.0, 2.3, w.x)), open_track);
	// Sleepers every 1.1 m; their average colour once thinner than pixels.
	float tie = band(mod(p.y, 1.1), 0.25, 0.75, w.y);
	tie = mix(tie, 0.45, smoothstep(0.2, 0.5, w.y));
	col = mix(col, vec3(0.085, 0.05, 0.03), open_track * tie * band(ax, -1.0, 1.55, w.x));
	// Two steel rails, dark flange grooves beside them on the crossings.
	col = mix(col, vec3(0.04), strip * rz * band(ax, 0.55, 1.05, w.x));
	col = mix(col, vec3(0.45, 0.47, 0.52), strip * band(ax, 0.68, 0.9, w.x));
	// Platform: paving with a yellow line along the track side.
	float on = band(p.x, platform.x, platform.z, w.x) * band(p.y, platform.y, platform.w, w.y);
	col = mix(col, vec3(0.42, 0.4, 0.37), on);
	return mix(col, vec3(0.85, 0.55, 0.05), on * band(p.x, platform.x + 0.15, platform.x + 0.45, w.x));
}

// rgb = surface colour.
vec3 city_color(highp vec2 p) {
	highp vec2 w = max(fwidth(p), vec2(0.001));
	// Layout along each axis: road, block, road, block, ..., road.
	highp vec2 m = mod(p + vec2(half_extent), pitch);
	// Distance-to-edge masks (1 = road on that axis).
	float rx = 1.0 - band(m.x, road, pitch, w.x);
	float rz = 1.0 - band(m.y, road, pitch, w.y);
	float is_road = max(rx, rz);

	highp vec2 b = m - vec2(road);
	float inner_x = band(b.x, sidewalk, block_size - sidewalk, w.x);
	float inner_z = band(b.y, sidewalk, block_size - sidewalk, w.y);
	float grass = inner_x * inner_z;

	vec3 walk_c = walk_color;
	vec3 grass_c = grass_color;
	vec3 road_c = road_color;
	if (!simple_ground) {
		// Sidewalk: tile joints every 1.6 m.
		walk_c *= 1.0 - 0.10 * max(step(0.93, fract(b.x * 0.625)),
			step(0.93, fract(b.y * 0.625)));
		// Grass: patchiness with occasional dirt spots.
		float gn = vnoise(p * 0.5);
		grass_c *= 0.84 + 0.32 * gn;
		float dirt = step(0.92, hash12(floor(p / 5.0))) * clamp(gn * 1.4 - 0.2, 0.0, 1.0);
		grass_c = mix(grass_c, grass_color * vec3(1.05, 0.82, 0.55), dirt * 0.55);

		// Asphalt: wear noise, sparse manholes and darker repair patches.
		float wear = vnoise(p * 0.21);
		road_c *= 0.9 + 0.18 * wear;
		highp vec2 cell = floor(p / 7.0);
		highp float mh = hash12(cell + 3.7);
		highp vec2 mo = (vec2(hash12(cell + 1.3), hash12(cell + 2.6)) - 0.5) * 4.6;
		highp float md = length(mod(p, 7.0) - 3.5 + mo);
		road_c = mix(road_c, road_c * 0.45, step(0.8, mh) * smoothstep(0.85, 0.6, md));
		float patch = step(0.86, hash12(floor(p / 11.0) + 9.1));
		road_c *= 1.0 + patch * (wear - 0.5) * 0.16;
	}
	vec3 block_col = mix(walk_c, grass_c, grass);

	// Zebra bars on the four approaches of every crossing.
	float zeb = rx * (band(m.y, 0.5, 2.1, w.y) + band(m.y, road - 2.1, road - 0.5, w.y))
			* step(fract(p.y / 1.7), 0.5)
		+ rz * (band(m.x, 0.5, 2.1, w.x) + band(m.x, road - 2.1, road - 0.5, w.x))
			* step(fract(p.x / 1.7), 0.5);
	// 1 on the road strip that became the railway.
	float strip = has_rail ? band(p.x, rail_x - road * 0.5, rail_x + road * 0.5, w.x) : 0.0;
	zeb = clamp(zeb, 0.0, 1.0) * is_road;
	zeb *= 1.0 - strip * (1.0 - rz);

	// Dashed centre lines, faded out where they would be thinner than a pixel.
	float lw = 0.12;
	float lx = band(m.x, road * 0.5 - lw, road * 0.5 + lw, w.x) * (1.0 - rz);
	float lz = band(m.y, road * 0.5 - lw, road * 0.5 + lw, w.y) * (1.0 - rx);
	float dash_x = band(mod(p.y, 4.0), 0.0, 2.0, w.y);
	float dash_z = band(mod(p.x, 4.0), 0.0, 2.0, w.x);
	float fade = 1.0 - smoothstep(0.08, 0.25, max(w.x, w.y));
	float line = max(lx * dash_x, lz * dash_z) * fade;
	float marks = clamp(line * (1.0 - strip) * 0.9 + zeb * 0.7, 0.0, 1.0);
	vec3 road_col = mix(road_c, line_color, marks);

	vec3 col = mix(block_col, road_col, is_road);
	if (has_rail) {
		col = rail_color(p, w, col, strip, rz);
	}
	float outside = max(smoothstep(half_extent - w.x, half_extent + w.x, abs(p.x)),
		smoothstep(half_extent - w.y, half_extent + w.y, abs(p.y)));
	col = mix(col, outside_color, outside);
	if (has_water) {
		col = water_color(p, w, col);
	}
	if (has_field && p.x > field_x - w.x) {
		col = field_color(p, w, col);
	}
	return col;
}

vec3 hsv_rgb(float h) {
	vec3 k = clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	return pow(k, vec3(2.2));
}

// Rim colour at offset q from the hole centre; u is 0..1 across the rim.
vec3 rim_color(vec3 c, int pattern, highp vec2 q, highp float u, highp float r) {
	float ang = atan(q.y, q.x);
	if (pattern == 1) {        // stripes, slowly turning
		float s = smoothstep(0.42, 0.5, abs(fract(ang / TAU * 16.0 + TIME * 0.25) - 0.5) * 2.0);
		return mix(c, c * 0.35, s);
	} else if (pattern == 2) { // dots
		float n = max(10.0, floor(r * 6.0));
		float cell = fract(ang / TAU * n + TIME * 0.1) - 0.5;
		float dd = length(vec2(cell * 2.2, (u - 0.5) * 2.0));
		return mix(c * 0.45, min(c * 1.4 + 0.15, vec3(1.0)), 1.0 - smoothstep(0.45, 0.6, dd));
	} else if (pattern == 3) { // rainbow
		return hsv_rgb(fract(ang / TAU + TIME * 0.15));
	} else if (pattern == 4) { // pulse
		return mix(c * 0.4, min(c * 1.5 + 0.1, vec3(1.0)), 0.5 + 0.5 * sin(TIME * 5.0));
	} else if (pattern == 5) { // shimmer: a bright highlight running around
		float hl = smoothstep(0.8, 1.0, cos(ang - TIME * 2.5));
		return mix(c, vec3(1.0), hl * 0.85);
	} else if (pattern == 6) { // teeth: lumpy gums (the teeth are meshes, see Maw)
		return c * (0.6 + 0.4 * abs(sin(ang * 7.0 + TIME * 0.6))) * mix(0.75, 1.0, u);
	} else if (pattern == 7) { // eye: veined flesh around the socket (see EyeLook)
		float vein = smoothstep(0.93, 1.0, sin(ang * 13.0 + sin(ang * 5.0 + u * 4.0) * 2.0));
		return mix(c * mix(0.55, 1.05, u), c * vec3(0.55, 0.15, 0.2), vein);
	} else if (pattern == 8) { // vortex: hot streaks spiralling into a dark violet edge
		float s = smoothstep(0.35, 1.0, sin(ang * 5.0 + u * 5.0 + TIME * 4.0));
		return mix(vec3(0.05, 0.01, 0.12), mix(c, vec3(1.0, 0.85, 0.5), 1.0 - u), s * (1.0 - u * 0.6));
	} else if (pattern == 9) { // kraken: wet sea rock with pale rings (tentacles: see Kraken)
		float n = max(9.0, floor(r * 5.0));
		float cell = fract(ang / TAU * n) - 0.5;
		float dd = length(vec2(cell * 2.4, (u - 0.5) * 2.2));
		float ring = smoothstep(0.3, 0.4, dd) * (1.0 - smoothstep(0.6, 0.72, dd));
		vec3 sea = c * (0.35 + 0.12 * sin(ang * 3.0 - TIME * 1.5));
		return mix(sea, min(c * 1.6 + 0.1, vec3(1.0)), ring);
	}
	return c;
}

void fragment() {
	highp vec2 p = wpos.xz;
	vec3 col = city_color(p);
	highp vec2 pixel = fwidth(p);
	highp float aa = max((pixel.x + pixel.y) * 0.6, 0.001);
	for (int i = 0; i < MAX_HOLES; i++) {
		if (i >= hole_count) break;
		highp vec4 h = holes[i];
		highp float d = distance(p, h.xy);
		if (d < h.z) discard;
		float rim = 0.1 + h.z * 0.07;
		// Nearly every pixel is far from every hole: nothing more to do there.
		if (d > h.z + rim + 0.9 + h.z * 0.25 + aa) continue;
		float t = 1.0 - smoothstep(h.z + rim - aa, h.z + rim + aa, d);
		if (t > 0.0) {
			vec3 rc = rim_color(hole_colors[i].rgb, int(hole_colors[i].a + 0.5), p - h.xy, (d - h.z) / rim, h.z);
			col = mix(col, rc, t);
		}
		// Soft shadow with radial cracks in the asphalt just outside the rim.
		highp float edge = h.z + rim;
		float sh = (1.0 - smoothstep(edge, edge + 0.8 + h.z * 0.25, d)) * (1.0 - t);
		float cracks = 0.0;
		if (!simple_ground) {
			highp float cang = atan(p.y - h.y, p.x - h.x);
			cracks = smoothstep(0.65, 0.95, sin(cang * 7.0 + h.w))
				* smoothstep(edge, edge + 0.35, d) * (1.0 - smoothstep(edge + 0.4, edge + 0.9, d));
		}
		col *= 1.0 - sh * (0.20 + 0.14 * cracks);
	}
	if (zone.z > 0.0) {
		highp float zd = distance(p, zone.xy);
		highp float aa = max(fwidth(zd), 0.001);
		float zout = smoothstep(zone.z - aa, zone.z + aa, zd);
		float zedge = band(zd, zone.z - 0.6, zone.z, aa);
		// Rotating dashes on the edge line.
		highp float zang = atan(p.y - zone.y, p.x - zone.x);
		float dash = 0.55 + 0.45 * step(0.5, fract(zang / TAU * 48.0 + TIME * 0.3));
		col = mix(col, vec3(0.85, 0.15, 0.2), 0.45 * zout);
		col = mix(col, vec3(1.0, 0.3, 0.3) * (0.6 + 0.4 * dash), zedge);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
