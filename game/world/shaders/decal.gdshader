shader_type spatial;
// 바닥과 벽에 깔아 둔 자국(기름, 바퀴 자국, 배수구, 칠한 글자). 맵 하나에 멀티메시 하나, 그리기 호출 한 번이다
// (game/world/props.gd add_marks, 그림은 maps/props/decals.png). 맵과 같은 하늘빛과 해 그림자를 받는다.
// INSTANCE_CUSTOM.x 칸 번호(가로세로 넷씩), y 젖은 정도(1이면 하늘을 비추는 물웅덩이), COLOR 색과 진하기.
render_mode blend_mix, depth_draw_never, specular_disabled;

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;

global uniform vec3 air_light;

varying vec2 spot;
varying float wet;
varying vec3 baked;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float cell = INSTANCE_CUSTOM.x;
	spot = (vec2(mod(cell, 4.0), floor(cell / 4.0)) + mix(vec2(0.02), vec2(0.98), UV)) * 0.25;
	wet = INSTANCE_CUSTOM.y;
	baked = baked_light(world_position, world_normal);
	// 면에서 살짝 띄운다. 먼 자국이 바닥과 겹쳐 깜박이지 않게 멀수록 더 띄운다.
	float away = distance(CAMERA_POSITION_WORLD, world_position);
	VERTEX.y += 0.006 + away * 0.0009;
}

void fragment() {
	if (in_shadow_map(PROJECTION_MATRIX)) {
		discard;
	}
	vec4 texel = texture(atlas, spot);
	vec3 color = painted_color(texel.rgb * COLOR.rgb);
	ALBEDO = color;
	float cover = texel.a * COLOR.a;
	ROUGHNESS = 0.9;
	AO = baked.x * (0.6 + 0.4 * baked.z);
	vec3 n = normalize(world_normal);
	EMISSION = color * bounced(baked.y, world_position, n);
	if (wet > 0.5) {
		// 물: 가장자리가 또렷하고, 비스듬히 볼수록 하늘빛이 짙게 비친다.
		float glance = 1.0 - max(dot(n, normalize(CAMERA_POSITION_WORLD - world_position)), 0.0);
		float mirror = 0.06 + 0.8 * glance * glance * glance;
		EMISSION += painted_color(air_light) * mirror * baked.x;
		cover = smoothstep(0.10, 0.34, texel.a) * mix(0.55, 0.92, mirror) * COLOR.a;
	}
	ALPHA = cover;
	sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(world_position, n, true) : 0.0;
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * (max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * seen / PI);
}
