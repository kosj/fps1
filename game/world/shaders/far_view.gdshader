shader_type spatial;
// 지평선의 먼 경치. 그림은 두 줄이다: 윗줄이 방위 0~180도, 아랫줄이 180~360도(tools/asset_pipeline/make_backdrop.py).
// 빛과 안개는 그림에 이미 들어 있고, 산자락만 맵의 안개 색으로 녹여 땅과 잇는다.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D view : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 haze : source_color = vec3(0.7);

void fragment() {
	float turn = UV.x * 2.0;
	float row = floor(min(turn, 1.9999));
	// 줄의 끝에서 이웃 줄이 새어 들지 않게 반 텍셀 안쪽만 읽는다.
	vec2 half_texel = 0.5 / vec2(textureSize(view, 0));
	vec2 at = vec2(
		clamp(turn - row, half_texel.x, 1.0 - half_texel.x),
		(clamp(UV.y, half_texel.y * 4.0, 1.0 - half_texel.y * 4.0) + row) * 0.5
	);
	vec4 seen = textureGrad(view, at, dFdx(UV) * vec2(2.0, 0.5), dFdy(UV) * vec2(2.0, 0.5));
	// 지평선(높이 0도)이 놓인 자리.
	float foot = smoothstep(0.74, 0.86, UV.y);
	ALBEDO = mix(seen.rgb, haze, foot);
	ALPHA = max(seen.a, smoothstep(0.80, 0.85, UV.y));
}
