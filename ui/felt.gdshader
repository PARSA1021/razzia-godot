shader_type canvas_item;
render_mode unshaded;
// Razzia table felt v2: dark green cloth with fibre grain, a soft lamp vignette and a state tint.
// Original shader (no third-party art). Tuned to look the same on PC (1080p-4K, 16:9-21:9),
// Steam Deck (1280x800 16:10), UMPCs (small high-DPI 16:10 / 4:3) and phones.
//
// Notes:
//  - Driven solely by `script_time` (FeltTable.gd) with no `TIME` built-in, so Godot's
//    low_processor_usage_mode stays truly idle (0% redraws) in BATTERY / DECK_40 / reduce-motion.
//  - Grain is defined in reference pixels (1080p) and anti-aliased (`aa_noise`) against shimmer.
//  - Dave Hoskins hash (`hash12`) avoids sin() banding on mobile / integrated GPUs.
//  - Triangular dither eliminates dark-corner banding on 8-bit panels.

group_uniforms felt;
uniform vec4 base_color : source_color = vec4(0.085, 0.27, 0.17, 1.0);
uniform float fibre_strength : hint_range(0.0, 1.0) = 0.34;
// Grain cycles per reference pixel (reference = 1080 px tall).
uniform float fibre_density : hint_range(0.1, 2.0) = 0.6;
// Subtle directional "nap" of the cloth (quality 2 only).
uniform float nap_strength : hint_range(0.0, 1.0) = 0.25;
uniform float nap_angle : hint_range(-3.1416, 3.1416) = 0.45;
uniform float cloud_strength : hint_range(0.0, 1.0) = 0.3;
uniform float cloud_scale : hint_range(0.5, 8.0) = 2.2;

group_uniforms vignette;
uniform vec2 vignette_center = vec2(0.5, 0.46);
uniform float vignette_inner : hint_range(0.0, 1.5) = 0.15;
uniform float vignette_outer : hint_range(0.1, 2.0) = 0.95;
uniform float vignette_dark : hint_range(0.0, 1.0) = 0.55;
uniform float vignette_light : hint_range(0.5, 2.0) = 1.2;

group_uniforms state;
// Tweened by FeltTable.set_state (police / negotiation / climax / headlines / game over).
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float tint_amount : hint_range(0.0, 1.0) = 0.0;

group_uniforms display;
uniform float reference_height = 1080.0;
uniform float brightness : hint_range(0.5, 1.5) = 1.0;
uniform float contrast : hint_range(0.5, 1.5) = 1.0;
uniform float dither_strength : hint_range(0.0, 2.0) = 1.0;

group_uniforms performance;
// 0 = low (static, 1 noise), 1 = medium (3 noises), 2 = high (5 noises)
uniform int quality : hint_range(0, 2) = 2;
// Driven by FeltTable.gd (loops seamlessly every 1800s; freezes cleanly for reduce-motion / battery).
uniform float script_time = 0.0;
group_uniforms;

// Dave Hoskins' hash: no sin(), stable on mobile / integrated GPUs.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Noise that fades to its mean (0.5) as its cells approach pixel size: no aliasing / shimmer,
// and the average brightness of the cloth stays the same on every screen.
float aa_noise(vec2 p, float cycles_per_px) {
	float keep = 1.0 - smoothstep(0.35, 0.75, cycles_per_px);
	return keep > 0.0 ? mix(0.5, vnoise(p), keep) : 0.5;
}

void fragment() {
	vec2 uv = UV;

	// Rect size in real render pixels, from UV derivatives (follows window / stretch changes).
	vec2 uv_per_px = max(abs(vec2(dFdx(uv.x), dFdy(uv.y))), vec2(0.000001));
	vec2 rect_px = 1.0 / uv_per_px;
	float aspect = rect_px.x / rect_px.y;
	float px_scale = rect_px.y / reference_height;      // real px per reference px
	vec2 hv = uv * vec2(aspect, 1.0);                    // height-normalised coords
	vec2 ref = hv * reference_height;                    // reference-pixel coords

	// --- fibre grain ---
	float mid_density = fibre_density * 0.255;
	float fibre = aa_noise(ref * mid_density + 17.0, mid_density / px_scale);
	if (quality >= 1) {
		float fine = aa_noise(ref * fibre_density, fibre_density / px_scale);
		fibre = fine * 0.6 + fibre * 0.4;
	}
	if (quality >= 2 && nap_strength > 0.0) {
		float cs = cos(nap_angle);
		float sn = sin(nap_angle);
		vec2 q = mat2(vec2(cs, sn), vec2(-sn, cs)) * ref;
		vec2 nap_freq = vec2(0.12, 0.9) * fibre_density;
		float nap = aa_noise(q * nap_freq + 41.0, max(nap_freq.x, nap_freq.y) / px_scale);
		fibre = mix(fibre, nap, nap_strength);
	}

	// --- slow drifting "smoke / lamp light" patches (circular drift = seamless loop) ---
	float cloud = 0.5;
	if (quality >= 1) {
		float wa = script_time * TAU / 600.0;   // 10 min loop
		vec2 drift_a = vec2(cos(wa), sin(wa)) * 1.91;
		cloud = vnoise(hv * cloud_scale + drift_a);
		if (quality >= 2) {
			float wb = script_time * TAU / 900.0; // 15 min loop
			vec2 drift_b = vec2(cos(wb), sin(wb)) * 2.15;
			cloud = cloud * 0.6 + vnoise(hv * cloud_scale * 2.33 - drift_b) * 0.4;
		}
	}

	vec3 col = base_color.rgb
		* (0.95 + fibre_strength * (fibre - 0.5))
		* (1.0 + cloud_strength * (cloud - 0.5));

	// --- aspect-aware vignette (== v1 at 16:9, rounder at 4:3, capped at ultrawide) ---
	float ellipse = clamp(aspect * 0.871, 1.0, 1.8);
	vec2 d = uv - vignette_center;
	d.x *= aspect / ellipse;
	float v = 1.0 - smoothstep(vignette_inner, vignette_outer, length(d));
	col *= mix(vignette_dark, vignette_light, v);

	// --- state tint (keeps grain and lamp falloff) ---
	col = mix(col, tint.rgb * (0.5 + 0.5 * fibre) * (0.4 + 0.8 * v), tint_amount);

	// --- display adjustments for handhelds / player settings ---
	float pivot = dot(base_color.rgb, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(pivot), col, contrast) * brightness;

	// --- triangular dither (+-1 LSB) against banding on 8-bit panels ---
	vec2 fc = FRAGCOORD.xy;
	float n = hash12(fc) + hash12(fc + 71.3) - 1.0;
	col += n * dither_strength / 255.0;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
