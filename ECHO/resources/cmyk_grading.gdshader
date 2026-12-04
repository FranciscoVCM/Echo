shader_type canvas_item;
render_mode unshaded;
// Restores the environment's colour channel by channel, in the CMYK sense:
// each colour is split into a grey part (K) and chroma in C, M and Y; only the chroma of
// restored channels is kept. Nothing restored = a dark, grey world.
// On top of that:
//  - area_full: an area whose blobs AND vassal were all helped gets its colour even stronger;
//  - bloom (after K): the whole world opens into a soft rainbow, stronger the more blobs
//    were helped along the journey.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform vec3 restored = vec3(0.0); // C, M, Y amounts 0..1
uniform float brightness = 0.55;
// Restored inks come back a little stronger than they were, so each return is noticeable.
uniform float chroma_boost = 1.8;
// World rects (x, y, w, h) of the three sense areas: vista, som, tato.
uniform vec4 area_rect_0 = vec4(0.0);
uniform vec4 area_rect_1 = vec4(0.0);
uniform vec4 area_rect_2 = vec4(0.0);
uniform vec3 area_full = vec3(0.0);
uniform float bloom = 0.0;
uniform float time_s = 0.0;
// Small, persistent color returns use the same ground grading pass as the vassal inks.
uniform int local_return_count = 0;
uniform vec4 local_returns[128]; // world x, world y, final radius, growth (0..1)
uniform vec4 local_colors[128];  // rgb and strength

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float rect_weight(vec4 rect, vec2 p) {
	if (rect.z <= 0.0) {
		return 0.0;
	}
	vec2 center = rect.xy + rect.zw * 0.5;
	vec2 d = abs(p - center) - rect.zw * 0.5;
	float outside = length(max(d, vec2(0.0)));
	return 1.0 - smoothstep(0.0, 260.0, outside);
}

vec3 hue(float h) {
	return clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

void fragment() {
	vec3 rgb = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	vec3 cmy = vec3(1.0) - rgb;
	float k = min(cmy.r, min(cmy.g, cmy.b));
	float full = area_full.x * rect_weight(area_rect_0, world_pos)
		+ area_full.y * rect_weight(area_rect_1, world_pos)
		+ area_full.z * rect_weight(area_rect_2, world_pos);
	float boost = chroma_boost + 0.9 * full + 0.7 * bloom;
	// The ink is usually already at full strength, so "stronger" means lighter and more vivid:
	// less of the grey/black part under it (a fully cleared area glows in its colour).
	// Only on coloured surfaces (floors, flora): walls and the black Nascente stay dark.
	float chroma = max(cmy.r, max(cmy.g, cmy.b)) - k;
	float k_left = 1.0 - (0.5 * full + 0.25 * bloom) * smoothstep(0.03, 0.15, chroma);
	vec3 graded = clamp(vec3(k * k_left) + (cmy - vec3(k)) * restored * boost, 0.0, 1.0);
	vec3 result = (vec3(1.0) - graded);
	// Slightly darker greys while colour is missing, so restored areas feel alive.
	float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
	result = mix(vec3(luma), result, 0.35 + 0.65 * max(restored.r, max(restored.g, restored.b)));
	result *= brightness * (1.0 + 0.18 * full);
	// Local color returns grow through the same pass, beneath raised walls and barriers.
	float ground_luma = dot(rgb, vec3(0.299, 0.587, 0.114));
	float ground_mask = smoothstep(0.10, 0.24, ground_luma);
	for (int i = 0; i < local_return_count; i++) {
		vec4 local = local_returns[i];
		if (local.w <= 0.0 || local.z <= 0.0) {
			continue;
		}
		float distance_to_return = distance(world_pos, local.xy);
		float radius = max(local.z * local.w, 1.0);
		float field = 1.0 - smoothstep(radius * 0.58, radius, distance_to_return);
		float mix_amount = field * local_colors[i].a * ground_mask * 0.62;
		vec3 returned_color = local_colors[i].rgb * (0.35 + ground_luma * 1.35);
		result = mix(result, returned_color, clamp(mix_amount, 0.0, 0.72));
	}
	// After the end: a slow rainbow drifting over the ground (every colour, not only CMYK).
	if (bloom > 0.0) {
		float h = world_pos.x * 0.00045 - world_pos.y * 0.00035 + sin(world_pos.y * 0.0021 + time_s * 0.15) * 0.18 + time_s * 0.01;
		vec3 rainbow = hue(h);
		float rl = dot(result, vec3(0.299, 0.587, 0.114));
		vec3 tinted = mix(result, rainbow * (rl * 1.7 + 0.035), 0.55);
		result = mix(result, tinted, clamp(bloom, 0.0, 1.0) * 0.6);
	}
	COLOR = vec4(result, 1.0);
}
