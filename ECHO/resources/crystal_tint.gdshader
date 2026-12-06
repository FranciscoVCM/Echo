shader_type canvas_item;
// Recolours the green crystal sprite to a note colour: the coloured pixels (crystal and glow)
// keep their light and shade but take `tint`; the grey shadow is left alone.
// `saturation` / `value` dim an unlit crystal, `glow` brightens a ringing one.

uniform vec4 tint : source_color = vec4(1.0);
uniform float saturation = 1.0;
uniform float value = 1.0;
uniform float glow = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float high = max(tex.r, max(tex.g, tex.b));
	float low = min(tex.r, min(tex.g, tex.b));
	float chroma = high - low;
	float coloured = smoothstep(0.025, 0.12, chroma);
	// Shade of the source pixel (the green is brightest, so use the max channel).
	float shade = high;
	vec3 tinted = tint.rgb * shade * 1.35;
	// The brightest facets lean towards white, like light on glass.
	tinted = mix(tinted, vec3(1.0), smoothstep(0.8, 1.0, shade) * 0.2);
	float grey = dot(tinted, vec3(0.299, 0.587, 0.114));
	tinted = mix(vec3(grey), tinted, saturation) * value;
	tinted = mix(tinted, vec3(1.0), glow * 0.4);
	vec3 rgb = mix(tex.rgb, clamp(tinted, 0.0, 1.0), coloured);
	// (COLOR already holds texture x modulate in Godot 4, so it is replaced, not multiplied.)
	COLOR = vec4(rgb, tex.a);
}
