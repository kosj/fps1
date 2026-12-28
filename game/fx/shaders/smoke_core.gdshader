shader_type spatial;
// 연막탄 연기의 속(game/fx/smoke_cloud.gd): 아무것도 칠하지 않고 깊이만 적어, 연기 뒤의 불꽃과 예광탄, 먼지를
// 가린다. 겉에서 깊이를 적으면 둘레의 연기 조각이 공의 면에 잘려 각진 자국이 남는다.
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled, fog_disabled;

// 보이는 공에 견준 크기. 눈이 연기 속이면 눈을 둘러싼 막과 같다.
uniform float share = 0.7;

void vertex() {
	VERTEX *= share;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
