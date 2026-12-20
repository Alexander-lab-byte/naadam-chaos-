shader_type spatial;
// Under each wrestler: a soft contact shadow + a ring that shows when his moves are ready.
// Left half = PUSH (team colour), right half = GRAB (gold). Each half fills up from the
// front as the move recovers, and glows when it is ready. Works in the browser renderer.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 shadow_color : source_color = vec4(0.05, 0.04, 0.02, 0.55);
uniform vec4 push_color : source_color = vec4(0.85, 0.1, 0.1, 1.0);
uniform vec4 grab_color : source_color = vec4(0.96, 0.76, 0.22, 1.0);
uniform vec4 empty_color : source_color = vec4(0.16, 0.10, 0.07, 0.35);
uniform float push_ready = 1.0;   // 0 = just used, 1 = ready
uniform float grab_ready = 1.0;
uniform float ring_alpha = 1.0;   // 0 = no ring (menu, between rounds)
uniform float fade = 0.0;         // 1 = invisible (wrestler flying high)

void fragment() {
	vec2 p = UV * 2.0 - 1.0;              // -1..1, +y = towards the camera
	float r = length(p);
	float shadow = shadow_color.a * (1.0 - smoothstep(0.05, 0.6, r));
	// ring band
	float band = 1.0 - smoothstep(0.035, 0.06, abs(r - 0.82));
	band *= smoothstep(0.03, 0.07, abs(p.x));                 // small gaps front and back
	// how far along its half this pixel is: 0 = front (towards camera), 1 = back
	float along = acos(clamp(p.y / max(r, 0.0001), -1.0, 1.0)) / 3.14159;
	bool left = p.x < 0.0;
	float ready = left ? push_ready : grab_ready;
	vec4 full = left ? push_color : grab_color;
	bool filled = along <= ready;
	vec4 ring = filled ? full : empty_color;
	// a ready move glows a little brighter
	float glow = ready >= 0.999 ? 1.0 : 0.75;
	float ring_a = band * ring.a * glow * ring_alpha;
	vec3 col = mix(shadow_color.rgb, ring.rgb * (filled ? 1.15 : 1.0), clamp(ring_a / max(ring_a + shadow * 0.5, 0.0001), 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(max(shadow, ring_a), 0.0, 1.0) * (1.0 - fade);
}
