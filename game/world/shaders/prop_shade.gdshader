shader_type spatial;
// 소품 밑에 번지는 접지 그림자. 소품 수와 상관없이 그리기 호출 한 번이다(game/world/props.gd).
// INSTANCE_CUSTOM.xy는 판에서 소품이 차지하는 몫, z는 진하기.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

varying vec3 shape;

void vertex() {
	shape = INSTANCE_CUSTOM.xyz;
}

void fragment() {
	vec2 at = abs(UV * 2.0 - 1.0);
	vec2 past = max(at - shape.xy, vec2(0.0)) / max(vec2(1.0) - shape.xy, vec2(0.01));
	float fade = clamp(1.0 - length(past), 0.0, 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = fade * fade * shape.z;
}
