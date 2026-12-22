shader_type spatial;
// Archers and judges on the archery range behind the wrestling field (scripts/archery_range.gd).
// The same little people as the crowd (vertex color = base color, UV2.x = 1 on the deel, UV2.y = 1 on the arms),
// but the game poses their arms. An archer stands side-on: the left arm (+x) points at the target.
//   INSTANCE_CUSTOM: r = random phase, g = deel color index, b = shoulder height,
//   a = pose: 0..1 the bow comes up (left arm to the target, right hand to the string)
//             1..2 the draw (the right arm pulls back past the shoulder)
//             3..4 a judge: both arms up and waving ("Уухай!")
#include "res://shaders/common.gdshaderinc"

const vec3 DEEL[10] = vec3[10](
	vec3(0.48, 0.03, 0.04), vec3(0.03, 0.09, 0.42), vec3(0.75, 0.42, 0.05), vec3(0.03, 0.22, 0.12),
	vec3(0.17, 0.05, 0.25), vec3(0.75, 0.72, 0.62), vec3(0.62, 0.17, 0.03), vec3(0.08, 0.25, 0.48),
	vec3(0.32, 0.04, 0.1), vec3(0.12, 0.1, 0.09));

varying vec3 col;
varying vec3 wpos;

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(vec2(c, s), vec2(-s, c)); }

void vertex() {
	float ph = INSTANCE_CUSTOM.r * 6.2831;
	vec3 deel = DEEL[int(INSTANCE_CUSTOM.g * 9.99)];
	col = mix(COLOR.rgb, COLOR.rgb * deel * 1.5, UV2.x);
	float side = sign(VERTEX.x);
	vec2 sh = vec2(side * 0.2, INSTANCE_CUSTOM.b);
	vec2 p = VERTEX.xy - sh;
	float pose = INSTANCE_CUSTOM.a;
	if (pose < 2.5) {
		float raise = clamp(pose, 0.0, 1.0);
		float draw = clamp(pose - 1.0, 0.0, 1.0);
		p = rot(raise * 1.5708) * p;                         // both arms swing up to point at the target
		if (side < 0.0) {
			// the right hand: at the string, then back past the shoulder (a straight arm that folds)
			p.x *= mix(1.0, mix(0.75, -0.62, draw), raise);
		}
	} else {
		float up = clamp(pose - 3.0, 0.0, 1.0);
		p = rot((up * 2.5 + sin(TIME * 7.0 + ph) * 0.35 * up) * side) * p;
	}
	VERTEX.xy = mix(VERTEX.xy, sh + p, UV2.y);
	VERTEX.y += sin(TIME * 1.1 + ph) * 0.01;
	wpos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	ALBEDO = col * nc_cloud_shadow(wpos.xz, TIME);
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
}
