// 컨테이너에 찍은 스텐실(game/world/container_marks.gd, 그림은 maps/props/container_marks.png). 철판의 골과
// 같은 자리의 색과 노멀을 읽어, 스티커가 아니라 골을 따라 칠한 것처럼 보인다.
// COLOR.rgb 칠 색(그림의 밝기에 곱한다), COLOR.a 남은 정도, UV2.x 골이 진 면인지(1) 평평한 면인지(0). 켜는 것: LOW_GRAPHICS(노멀 맵을 뺀다).
render_mode blend_mix, depth_draw_never, specular_disabled;

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D panel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D panel_normal : filter_linear_mipmap_anisotropic, repeat_enable;
// 철판 재질의 1m당 반복 수와 평균 밝기(game/world/surfaces.gd).
uniform float tile = 0.4;
uniform float panel_mean = 0.71;

varying vec3 baked;
varying vec4 paint;
varying float ribbed;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	baked = baked_light(world_position, world_normal);
	paint = vec4(painted_color(COLOR.rgb), COLOR.a);
	ribbed = UV2.x;
	// 철판에서 살짝 띄운다. 먼 글자가 깜박이지 않게 멀수록 더 띄운다.
	VERTEX += NORMAL * (0.004 + distance(CAMERA_POSITION_WORLD, world_position) * 0.0009);
}

void fragment() {
	if (in_shadow_map(PROJECTION_MATRIX)) {
		discard;
	}
	vec3 n = normalize(world_normal);
	bool side = abs(n.x) > abs(n.z);
	vec2 at = vec2(side ? world_position.z : world_position.x, -world_position.y) * tile;
	vec3 along = side ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec4 texel = texture(atlas, UV);
	vec3 color = texel.rgb * paint.rgb * mix(vec3(1.0), texture(panel, at).rgb / panel_mean, ribbed);
	ALBEDO = color;
	ALPHA = texel.a * paint.a;
	ROUGHNESS = 0.8;
	AO = baked.x * (0.55 + 0.45 * baked.z);
#ifndef LOW_GRAPHICS
	vec2 slope = (texture(panel_normal, at).xy * 2.0 - 1.0) * ribbed;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + along * slope.x + vec3(0.0, slope.y, 0.0)), 0.0)).xyz);
#endif
	EMISSION = color * bounced(baked.y, world_position, n);
	sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(world_position, n, true) : 0.0;
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * (max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * seen / PI);
}
