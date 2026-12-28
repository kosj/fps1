shader_type spatial;
// 벽과 바닥에 남는 자국(탄흔, 그을음). 맵과 같은 빛(하늘빛, 해 그림자)을 받아 그 표면의 일부처럼 보인다.
// 인스턴스의 행렬(game/fx/fx_hub.gd mark): 0열 오른쪽, 1열 위(길이가 크기), 2열 (생긴 시각, 수명, 0),
// 3열 자리. COLOR 표면의 색과 진하기, INSTANCE_CUSTOM (칸 번호, 칸 폭).
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, specular_disabled;

#include "res://game/world/shaders/world_light.gdshaderinc"
#include "res://game/fx/shaders/fx_common.gdshaderinc"

varying vec2 spot_uv;
varying float strength;
varying vec3 lit; // 하늘빛, 튕긴 빛, 해가 보이는 정도

void vertex() {
	vec3 right = MODEL_MATRIX[0].xyz;
	vec3 up = MODEL_MATRIX[1].xyz;
	vec3 clock = MODEL_MATRIX[2].xyz;
	float t = (now - clock.x) / max(clock.y, 0.001);
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0); // 한 점으로 모아 그리지 않는다(POSITION을 쓰면 모든 꼭짓점이 그 값을 따른다).
	} else {
		vec3 n = normalize(cross(right, up));
		vec3 center = MODEL_MATRIX[3].xyz;
		world_position = center + right * VERTEX.x + up * VERTEX.y;
		world_normal = n;
		vec3 eye = (VIEW_MATRIX * vec4(world_position + n * 0.004, 1.0)).xyz;
		// 먼 자국이 벽과 겹쳐 깜박이지 않게 깊이만 조금 당긴다.
		VERTEX = eye * 0.9975;
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		vec3 baked = baked_light(center + n * 0.05, n);
		lit = vec3(baked.x * (0.55 + 0.45 * baked.z), baked.y,
			dot(n, sun_back) > 0.0 ? sun_visibility(center, n, false) : 0.0);
		spot_uv = cell_uv(INSTANCE_CUSTOM.x, UV, INSTANCE_CUSTOM.y);
		strength = COLOR.a * (1.0 - smoothstep(0.8, 1.0, t));
	}
}

void fragment() {
	vec4 texel = texture(atlas, spot_uv);
	vec3 color = COLOR.rgb * texel.r / max(texel.a, 0.02);
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color, vec3(2.2));
	ALPHA = texel.a * strength;
	ROUGHNESS = 1.0;
	AO = lit.x;
	EMISSION = ALBEDO * bounced(lit.y, world_position, normalize(world_normal));
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? lit.z : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * (max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * seen / PI);
}
