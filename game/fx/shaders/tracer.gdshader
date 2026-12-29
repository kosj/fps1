shader_type spatial;
// 날아가는 예광탄: 총구에서 탄착점까지 달려가는 빛줄기 한 토막. 화면에서의 굵기를 거의 일정하게 두어
// 멀어도 보이고, 눈앞(3 m 안)에서는 사라져 화면을 가리지 않는다.
// 인스턴스의 행렬은 값 묶음이다(game/fx/fx_hub.gd streak): 0열 시작, 1열 끝, 2열 (출발 시각, 속력, 길이).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled,
	skip_vertex_transform, fog_disabled;

uniform float now = 0.0;

varying vec2 at;
varying float shown_part;

void vertex() {
	vec3 from = MODEL_MATRIX[0].xyz;
	vec3 to = MODEL_MATRIX[1].xyz;
	vec3 flight = MODEL_MATRIX[2].xyz;
	float reach = max(distance(from, to), 0.001);
	float head = (now - flight.x) * flight.y;
	float front = clamp(head, 0.0, reach);
	float back = clamp(head - flight.z, 0.0, reach);
	if (head < 0.0 || front - back < 0.02) {
		VERTEX = vec3(0.0, 0.0, 1.0); // 한 점으로 모아 그리지 않는다(POSITION을 쓰면 모든 꼭짓점이 그 값을 따른다).
	} else {
		vec3 spot = mix(from, to, mix(back, front, VERTEX.x + 0.5) / reach);
		vec3 eye = (VIEW_MATRIX * vec4(spot, 1.0)).xyz;
		vec3 way = normalize((VIEW_MATRIX * vec4(to - from, 0.0)).xyz);
		vec3 side = cross(way, normalize(eye));
		side = length(side) > 0.01 ? normalize(side) : vec3(1.0, 0.0, 0.0);
		float away = length(eye);
		VERTEX = eye + side * VERTEX.y * max(away * 0.0034, 0.012);
		at = vec2(VERTEX.x, UV.y * 2.0 - 1.0);
		at.x = UV.x;
		shown_part = COLOR.a * smoothstep(1.5, 4.5, away);
	}
}

void fragment() {
	float across = 1.0 - at.y * at.y;
	// 머리는 하얗게 달아 있고, 꼬리는 붉게 식으며 가늘어진다.
	float along = at.x * at.x * smoothstep(1.0, 0.97, at.x);
	across = clamp(1.0 - (1.0 - across) / max(0.25 + 0.75 * at.x, 0.05), 0.0, 1.0);
	vec3 color = mix(vec3(1.0, 0.34, 0.08), vec3(1.8, 1.45, 0.90), smoothstep(0.25, 0.9, across * at.x));
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color, vec3(2.2));
	ALPHA = across * along * shown_part;
}
