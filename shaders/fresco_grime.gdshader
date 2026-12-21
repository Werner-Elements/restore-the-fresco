shader_type spatial;
render_mode cull_disabled;

// The fresco with grime layered on top, each layer drawn from its mask (white = covered).
// Layer order, top to bottom: dust, soot, varnish.

uniform sampler2D fresco : source_color, filter_linear_mipmap;
uniform sampler2D mask_dust : filter_linear;
uniform sampler2D mask_soot : filter_linear;
uniform sampler2D mask_varnish : filter_linear;
uniform sampler2D sealed_map : filter_nearest;
uniform sampler2D grime_noise : filter_linear_mipmap, repeat_enable;

uniform vec3 dust_color : source_color = vec3(0.74, 0.71, 0.66);
uniform vec3 soot_color : source_color = vec3(0.13, 0.11, 0.10);
uniform vec3 varnish_tint : source_color = vec3(0.80, 0.58, 0.26);

uniform vec2 hover_uv = vec2(-1.0, -1.0);
uniform float brush_radius_uv = 0.02;
uniform vec3 brush_color : source_color = vec3(1.0, 0.95, 0.8);

void fragment() {
	vec3 col = texture(fresco, UV).rgb;
	float n = texture(grime_noise, UV * 3.0).r;
	float n2 = texture(grime_noise, UV * 11.0 + vec2(0.37, 0.61)).r;

	float varnish = texture(mask_varnish, UV).r;
	col = mix(col, col * varnish_tint, varnish * 0.85);

	float soot = texture(mask_soot, UV).r;
	col = mix(col, soot_color * (0.55 + 0.9 * n), soot * (0.85 + 0.1 * n2));

	float dust = texture(mask_dust, UV).r;
	col = mix(col, dust_color * (0.82 + 0.35 * n2), dust * (0.80 + 0.15 * n));

	// Section state: 0 = working, 0.5 = ready to seal, 1 = sealed.
	float state = texture(sealed_map, UV).r;
	float sealed = step(0.75, state);
	float ready = step(0.25, state) * (1.0 - sealed);
	col = mix(col, vec3(0.75, 1.0, 0.7), ready * (0.10 + 0.08 * sin(TIME * 3.0)));

	// Brush outline where the pointer is.
	float d = distance(UV, hover_uv);
	float ring = smoothstep(brush_radius_uv * 0.88, brush_radius_uv * 0.94, d)
		- smoothstep(brush_radius_uv, brush_radius_uv * 1.06, d);
	col = mix(col, brush_color, clamp(ring, 0.0, 1.0) * 0.8);

	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.45, sealed);
	SPECULAR = mix(0.2, 0.5, sealed);
}
