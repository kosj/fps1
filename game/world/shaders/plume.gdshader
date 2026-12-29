shader_type spatial;
// 굴뚝 연기와 플레어 불꽃(game/world/plumes.gd). 네모 한 장이 한 덩이이고, 태어나 흩어지기까지를 시각으로 되풀이한다.
// CUSTOM0 [처음 크기, 끝 크기, 오르는 높이, 수명], CUSTOM1 [첫 칸, 장면 수, 저마다 다른 때, 열의 세기].
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled,
	skip_vertex_transform;

#include "res://game/fx/shaders/fx_common.gdshaderinc"

uniform vec3 wind = vec3(1.0, 0.0, 0.0);
// 연기가 수명 동안 바람에 밀리는 거리(오르는 높이의 몇 배).
uniform float lean = 0.8;

varying vec2 uv_now;
varying vec2 uv_next;
varying vec3 look; // 다음 장면과 섞는 비율, 가림, 열의 세기

void vertex() {
	bool burning = CUSTOM1.w > 0.0;
	float turns = TIME / CUSTOM0.w + CUSTOM1.z;
	float age = fract(turns);
	// 되풀이할 때마다 조금씩 다른 자리로 오른다.
	float own = fract(floor(turns) * 0.618 + CUSTOM1.z * 7.3);
	bool halo = CUSTOM0.z == 0.0;
	float climb = burning ? age : 1.0 - pow(1.0 - age, 1.5);
	vec3 at = VERTEX + vec3(0.0, CUSTOM0.z * climb, 0.0);
	float push = burning ? 0.35 : lean;
	at += wind * (CUSTOM0.z * push * pow(age, 1.5));
	float sway = CUSTOM0.x * (own - 0.5) * (burning ? 0.7 : 1.5) * age;
	at += vec3(sway, 0.0, -sway);
	float size = mix(CUSTOM0.x, CUSTOM0.y, burning ? age * age : sqrt(age));
	float turn = halo ? 0.0 : (own - 0.5) * (burning ? 1.4 : TAU) + age * (own - 0.5) * 1.5;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * UV;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(corner * size, 0.0);
	float frames = CUSTOM1.y;
	float step_at = age * (frames - 1.0);
	vec2 place = UV * vec2(0.5, -0.5) + 0.5;
	uv_now = cell_uv(CUSTOM1.x + floor(step_at), place, 1.0);
	uv_next = cell_uv(CUSTOM1.x + min(floor(step_at) + 1.0, frames - 1.0), place, 1.0);
	float fade = smoothstep(0.0, burning ? 0.06 : 0.14, age) * (1.0 - smoothstep(0.45, 1.0, age));
	float heat = CUSTOM1.w * (1.15 - 0.75 * age);
	if (halo) {
		fade = 0.85 + 0.15 * sin(TIME * 11.0) * sin(TIME * 7.3);
		heat = CUSTOM1.w;
	}
	look = vec3(fract(step_at), COLOR.a * fade, heat);
}

void fragment() {
	vec4 texel = mix(texture(atlas, uv_now), texture(atlas, uv_next), look.x);
	vec4 seen = fx_color(texel, COLOR.rgb, look.y, look.z);
	ALBEDO = seen.rgb;
	ALPHA = seen.a;
}
