shader_type spatial;
// 연기, 먼지, 불덩이, 불티, 파편 한 조각. 수백 개가 멀티메시 하나(그리기 호출 한 번)이고, 움직임은
// 태어난 시각에서 여기서 계산한다. 인스턴스의 행렬은 자리가 아니라 값 묶음이다(game/fx/fx_hub.gd emit):
//   0열 속도, 1열 (태어난 시각, 수명, 처음 크기), 2열 (끝 크기, 중력, 공기 저항), 3열 태어난 자리
//   COLOR 물체 색과 가림, INSTANCE_CUSTOM (칸 번호, 장면 수, 돌림, 열의 세기)
//   장면 수가 0이면 두 칸짜리 큰 그림. 돌림이 100 이상이면 속도 방향으로 늘인다(배율 = 값 - 100),
//   -100 이하면 돌리지 않고 세워 둔다(먼지 기둥).
// 색에 가림을 미리 곱해 내보내므로(premul) 연기와 불빛을 한 번에 그린다.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled,
	skip_vertex_transform, fog_disabled;

#include "res://game/fx/shaders/fx_common.gdshaderinc"

varying vec2 uv_now;
varying vec2 uv_next;
varying vec3 look; // 다음 장면과 섞는 비율, 가림, 열의 세기

void vertex() {
	vec3 velocity = MODEL_MATRIX[0].xyz;
	vec3 clock = MODEL_MATRIX[1].xyz;
	vec3 shape = MODEL_MATRIX[2].xyz;
	float age = now - clock.x;
	float t = age / max(clock.y, 0.001);
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0); // 한 점으로 모아 그리지 않는다(POSITION을 쓰면 모든 꼭짓점이 그 값을 따른다).
	} else {
		float drag = max(shape.z, 0.01);
		float slowed = (1.0 - exp(-drag * age)) / drag;
		vec3 at = MODEL_MATRIX[3].xyz + velocity * slowed;
		at.y -= shape.y * (age - slowed) / drag;
		vec3 center = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		// 처음에 빨리, 나중에 천천히 부푼다.
		float size = mix(clock.z, shape.x, 1.0 - (1.0 - t) * (1.0 - t));
		float turn = fract(clock.x * 17.17 + at.x * 3.1) * TAU;
		vec2 corner = VERTEX.xy;
		if (INSTANCE_CUSTOM.z >= 100.0) {
			vec3 speed = velocity * exp(-drag * age) - vec3(0.0, shape.y * slowed, 0.0);
			vec2 way = (VIEW_MATRIX * vec4(speed, 0.0)).xy;
			turn = atan(way.y, way.x);
			corner.x *= INSTANCE_CUSTOM.z - 100.0;
		} else if (INSTANCE_CUSTOM.z <= -100.0) {
			turn = 0.0;
			corner.y += 0.46;
		} else {
			turn += INSTANCE_CUSTOM.z * age;
		}
		vec2 spread = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
		vec3 spot = center + vec3(spread * size, 0.0);
		// 화면에서의 자리와 크기는 그대로 두고 깊이만 당겨, 바닥과 벽에 칼로 자른 듯 박히지 않게 한다.
		float away = max(-center.z, 0.05);
		VERTEX = spot * (max(away - size * 0.35, away * 0.5) / away);
		float frames = max(INSTANCE_CUSTOM.y, 1.0);
		float step_at = t * (frames - 1.0);
		float span = INSTANCE_CUSTOM.y < 0.5 ? 2.0 : 1.0;
		vec2 place = vec2(UV.x, UV.y);
		uv_now = cell_uv(INSTANCE_CUSTOM.x + floor(step_at), place, span);
		uv_next = cell_uv(INSTANCE_CUSTOM.x + min(floor(step_at) + 1.0, frames - 1.0), place, span);
		// 카메라를 뒤덮는 큰 판은 지운다.
		float clear = smoothstep(0.15, 0.25 + size * 0.75, away);
		float fade = 1.0 - smoothstep(0.55, 1.0, t);
		look = vec3(fract(step_at), COLOR.a * fade * clear, INSTANCE_CUSTOM.w * (1.0 - t * t * 0.7));
	}
}

void fragment() {
	vec4 texel = mix(texture(atlas, uv_now), texture(atlas, uv_next), look.x);
	vec4 drawn = fx_color(texel, COLOR.rgb, look.y, look.z);
	// 연기가 섞이지 않은 불빛은 뒤를 가리는 대신 더한다(빛이 번져 보인다).
	float light = clamp(texel.g * abs(look.z) - texel.a, 0.0, 1.0);
	ALBEDO = drawn.rgb * drawn.a;
	ALPHA = drawn.a * (1.0 - 0.75 * light);
}
