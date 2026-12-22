shader_type spatial;
render_mode cull_disabled;
// Bows of the background archers (scripts/archery_range.gd): vertex colors, and the limbs bend back
// while the archer draws (INSTANCE_CUSTOM.r = 0..1).
#include "res://shaders/common.gdshaderinc"

varying vec3 wpos;

void vertex() {
	float t = VERTEX.y / 0.66;
	VERTEX.x -= INSTANCE_CUSTOM.r * 0.16 * t * t;
	wpos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb * nc_cloud_shadow(wpos.xz, TIME);
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
}
