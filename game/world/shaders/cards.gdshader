shader_type spatial;
// 경기장 밖의 나무: 빛까지 구운 그림(tools/asset_pipeline/make_foliage.py)을 엇갈린 네모에 입힌다.
// INSTANCE_CUSTOM: R 두 그루 가운데 어느 것, G 밝기.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
varying flat vec2 pick;

void vertex() {
	pick = INSTANCE_CUSTOM.rg;
	// 꼭대기일수록 바람에 흔들린다.
	float high = 1.0 - UV.y;
	vec3 root = MODEL_MATRIX[3].xyz;
	VERTEX.xz += vec2(sin(TIME * 0.9 + root.x), cos(TIME * 0.7 + root.z)) * high * high * 0.10;
}

void fragment() {
	vec4 leaf = texture(sheet, vec2((UV.x + pick.x) * 0.5, UV.y));
	// 멀어져 흐려져도 잎의 윤곽을 또렷하게 자른다.
	float edge = (leaf.a - 0.42) / max(fwidth(leaf.a), 0.02) + 0.5;
	if (edge < 0.5) {
		discard;
	}
	ALBEDO = leaf.rgb * tint * (0.82 + 0.34 * pick.y);
}
