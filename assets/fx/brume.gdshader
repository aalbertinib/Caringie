shader_type canvas_item;
// Title screen mist over the map (TitleBackdrop): a far and a near fog layer of scrolling
// fbm noise, a veil and a vignette in the background colour so the menu stays readable.
// t, far_ofs and near_ofs come from the script (drift and mouse parallax).

uniform vec4 fog_col : source_color = vec4(1.0);
uniform vec4 veil_col : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float veil = 0.45;
uniform float vignette = 0.7;
uniform float focus = 0.4;
uniform float t = 0.0;
uniform vec2 aspect = vec2(1.78, 1.0);
uniform vec2 far_ofs = vec2(0.0);
uniform vec2 near_ofs = vec2(0.0);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = r * p * 2.03;
		a *= 0.5;
	}
	return v;
}

vec4 over(vec4 dst, vec3 c, float a) {
	float oa = a + dst.a * (1.0 - a);
	return vec4((c * a + dst.rgb * dst.a * (1.0 - a)) / max(oa, 1e-4), oa);
}

void fragment() {
	vec2 p = UV * aspect;
	// far: slow, wide banks; domain warp keeps the shapes changing, never repeating
	vec2 fp = p * 1.6 + far_ofs + vec2(t * 0.012, t * 0.004);
	float far = fbm(fp + 0.6 * fbm(fp * 0.7 - t * 0.01));
	far = smoothstep(0.35, 0.85, far);
	// near: faster wisps, thinner
	vec2 np = p * 2.6 + near_ofs + vec2(t * 0.03, -t * 0.008);
	float near = fbm(np + 0.8 * fbm(np * 0.5 + t * 0.02));
	near = smoothstep(0.5, 0.95, near);

	vec4 c = vec4(veil_col.rgb, veil);
	c = over(c, fog_col.rgb, far * 0.4);
	c = over(c, fog_col.rgb, near * 0.45);
	// darker behind the centred menu column
	vec2 m = (UV - 0.5) * vec2(aspect.x * 1.6, 1.1);
	c = over(c, veil_col.rgb, (1.0 - smoothstep(0.15, 0.7, length(m))) * focus);
	vec2 d = (UV - 0.5) * vec2(1.0, 1.2);
	c = over(c, veil_col.rgb, smoothstep(0.35, 0.85, length(d)) * vignette);
	COLOR = c;
}
