// The only "light" in Echo Tag. Every mesh uses this shader: it is black until a sound ring has
// reached it. SoundBus (sound/sound_bus.gd) fills the event arrays; light_at() there uses the same maths.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

const int MAX_EVENTS = 32;
uniform int event_count = 0;
uniform float now = 0.0;
uniform vec4 ev_pos[MAX_EVENTS];      // xyz = where, w = start time
uniform vec4 ev_shape[MAX_EVENTS];    // radius, fade seconds, strength, speed
uniform vec4 ev_color[MAX_EVENTS];
uniform int ev_layer[MAX_EVENTS];     // which layer of `fields`
uniform sampler2DArray fields : filter_nearest, repeat_disable;   // extra path length around walls, per cell
uniform float cell = 0.5;

// 0 plain, 1 planks, 2 carpet, 3 tiles, 4 gravel, 5 puddle, 6 round body, 7 wall
instance uniform int kind = 0;
instance uniform vec3 tint : source_color = vec3(1.0);

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// Extra distance a sound travels to get round the walls to this spot (0 = straight line).
float excess_at(int layer, vec2 p) {
	ivec2 size = textureSize(fields, 0).xy;
	vec2 q = p / cell - 0.5;
	ivec2 b = ivec2(floor(q));
	vec2 f = fract(q);
	float sum = 0.0;
	float ws = 0.0;
	float wall = 99.0;
	for (int i = 0; i < 4; i++) {
		ivec2 o = ivec2(i & 1, i >> 1);
		float v = texelFetch(fields, ivec3(clamp(b + o, ivec2(0), size - 1), layer), 0).r;
		float w = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
		if (v >= 0.0) {
			sum += v * w;
			ws += w;
		} else {
			wall = min(wall, -v - 1.0);
		}
	}
	return ws > 0.02 ? sum / ws : wall;
}

// Anti-aliased line where dist is 0, width in metres.
float line(float dist, float width) {
	float aa = fwidth(dist);
	float w = max(width, aa * 0.9);
	return (1.0 - smoothstep(w, w + aa * 1.2, abs(dist))) * clamp(width / max(aa, 0.0001) * 2.0, 0.25, 1.0);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Distance to the nearest pebble border.
float pebbles(vec2 p) {
	vec2 g = floor(p);
	vec2 f = fract(p);
	float a = 8.0;
	float b = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			float d = length(o + hash2(g + o) * 0.8 + 0.1 - f);
			if (d < a) {
				b = a;
				a = d;
			} else if (d < b) {
				b = d;
			}
		}
	}
	return b - a;
}

void fragment() {
	float edge = 0.0;
	float pattern = 0.0;
	float near = 1.0 - smoothstep(6.0, 16.0, length(VERTEX));
	if (kind == 6) {
		float rim = 1.0 - abs(dot(normalize(NORMAL), VIEW));
		edge = smoothstep(0.5, 0.85, rim);
		pattern = 0.5;
	} else if (kind == 5) {
		vec2 c = UV / UV2 * 2.0 - 1.0;
		float ang = atan(c.y, c.x);
		float blob = length(c) - (0.82 + 0.09 * sin(ang * 3.0 + UV2.x) + 0.05 * sin(ang * 7.0));
		if (blob > 0.0) {
			discard;
		}
		edge = line(blob * min(UV2.x, UV2.y) * 0.5, 0.02);
	} else {
		vec2 e = min(UV, UV2 - UV);
		edge = max(line(e.x, 0.014), line(e.y, 0.014));
		if (kind == 1) {
			float row = floor(wpos.z / 0.25);
			pattern = max(line(fract(wpos.z / 0.25) * 0.25, 0.006), line(fract(wpos.x / 2.0 + row * 0.37) * 2.0, 0.006)) * 0.8;
		} else if (kind == 2) {
			vec2 g = wpos.xz / 0.12;
			vec2 h = hash2(floor(g));
			pattern = step(0.45, h.x) * (1.0 - smoothstep(0.1, 0.2, length((fract(g) - 0.5) * vec2(1.0, 2.2)))) * 0.8 * near;
		} else if (kind == 3) {
			vec2 g = fract(wpos.xz / 0.5) * 0.5;
			pattern = max(line(g.x, 0.008), line(g.y, 0.008));
		} else if (kind == 4) {
			pattern = (1.0 - smoothstep(0.03, 0.16, pebbles(wpos.xz / 0.16))) * near;
		} else if (kind == 7) {
			pattern = max(line(wpos.y - 0.14, 0.008), line(fract(UV.x) - 0.5, 0.005) * 0.35);
		}
	}
	vec3 col = vec3(0.0);
	for (int i = 0; i < event_count; i++) {
		vec4 p = ev_pos[i];
		vec4 s = ev_shape[i];
		float age = now - p.w;
		float front = age * s.w;
		float d = length(wpos - p.xyz);
		if (d > s.x || d > front) {
			continue;
		}
		d += excess_at(ev_layer[i], wpos.xz + wnormal.xz * 0.2);
		if (d > s.x || d > front) {
			continue;
		}
		float behind = front - d;
		float fade = clamp(1.0 - behind / (s.w * s.y), 0.0, 1.0);
		fade *= sqrt(fade);
		float att = pow(1.0 - d / s.x, 0.6) * s.z;
		float wave = smoothstep(0.0, 0.06, behind) * exp(-behind * 3.2);
		float ripple = 0.0;
		if (kind == 5) {
			ripple = pow(0.5 + 0.5 * sin(d * 16.0 - age * 9.0), 6.0) * fade;
		}
		vec3 ink = kind == 6 ? mix(ev_color[i].rgb, tint, 0.75) : ev_color[i].rgb * tint;
		col += ink * att * (edge * (fade + wave * 1.3) + pattern * fade * 0.42 + wave * 0.3 + fade * 0.025 + ripple * 0.7);
	}
	ALBEDO = col;
}
