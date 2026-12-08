shader_type canvas_item;
render_mode unshaded;
// Wall-blocked visibility polygon with a soft radius and local light sources, such as
// freed blobs revealing parts of the dark caves.

const int MAX_POINTS = 384;
const int MAX_WORLD_BOUNDARY_POINTS = 256;
const int MAX_LIGHTS = 48;

uniform float visibility_radii[MAX_POINTS];
uniform int point_count = 0;
uniform vec2 world_boundary_points[MAX_WORLD_BOUNDARY_POINTS];
uniform int world_boundary_count = 0;
uniform vec2 viewport_size = vec2(1280.0, 720.0);
uniform vec2 player_uv = vec2(0.5, 0.5);
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float vision_radius_pixels = 250.0;
uniform vec4 fog_color : source_color = vec4(0.025, 0.03, 0.04, 1.0);
uniform float fog_opacity : hint_range(0.0, 1.0) = 0.7;
uniform float exterior_fog : hint_range(0.0, 1.0) = 0.0;
uniform float edge_softness = 120.0;
uniform float wall_edge_softness = 36.0;
uniform float blur_strength = 0.7;
// xy: screen pixels, z: radius in pixels, w: strength 0..1
uniform vec4 lights[MAX_LIGHTS];
uniform int light_count = 0;

void fragment() {
	vec2 pixel = UV * viewport_size;
	bool inside_world = world_boundary_count < 3;
	if (world_boundary_count >= 3) {
		inside_world = false;
		for (int index = 0; index < MAX_WORLD_BOUNDARY_POINTS; index++) {
			if (index >= world_boundary_count) {
				break;
			}
			int next_index = index + 1;
			if (next_index >= world_boundary_count) {
				next_index = 0;
			}
			vec2 a = world_boundary_points[index] * viewport_size;
			vec2 b = world_boundary_points[next_index] * viewport_size;
			if ((a.y > pixel.y) != (b.y > pixel.y)) {
				float crossing_x = (b.x - a.x) * (pixel.y - a.y) / (b.y - a.y) + a.x;
				if (pixel.x < crossing_x) {
					inside_world = !inside_world;
				}
			}
		}
	}
	vec2 player_pixel = player_uv * viewport_size;
	vec2 from_player = pixel - player_pixel;
	float distance_from_player = length(from_player);
	float angle = mod(atan(from_player.y, from_player.x) + 6.28318530718, 6.28318530718);
	float ray_position = angle / 6.28318530718 * float(point_count);
	int ray_a = int(floor(ray_position));
	int ray_b = (ray_a + 1) % point_count;
	float visible_radius = mix(visibility_radii[ray_a], visibility_radii[ray_b], fract(ray_position));
	bool inside_visibility = distance_from_player <= visible_radius;
	float nearest_edge = abs(distance_from_player - visible_radius);
	float range_fog = smoothstep(max(vision_radius_pixels - edge_softness, 0.0), vision_radius_pixels, distance_from_player);
	float wall_fog = 1.0 - smoothstep(0.0, max(wall_edge_softness, 0.001), nearest_edge);
	float fog_amount = inside_visibility ? max(range_fog, wall_fog) : 1.0;
	for (int index = 0; index < MAX_LIGHTS; index++) {
		if (index >= light_count) {
			break;
		}
		vec4 light = lights[index];
		float lit = 1.0 - smoothstep(light.z * 0.35, light.z, distance(pixel, light.xy));
		fog_amount = min(fog_amount, 1.0 - lit * light.w);
	}
	// Keep the exterior visible in ordinary areas, but let caves darken it with the world.
	if (!inside_world) {
		fog_amount = exterior_fog;
	}
	float blur_lod = blur_strength * smoothstep(0.08, 0.85, fog_amount);
	vec3 scene_color = textureLod(screen_texture, SCREEN_UV, blur_lod).rgb;
	COLOR = vec4(mix(scene_color, fog_color.rgb, fog_opacity * fog_amount), 1.0);
}
