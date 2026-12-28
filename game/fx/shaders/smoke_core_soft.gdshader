shader_type spatial;
// 연막탄 연기의 속(smoke_core.gdshader)을 화면의 구석 그늘(SSAO)이 켜진 화질에서 그리는 것. 그늘은 연기까지 다
// 그린 화면에 곱해지므로, 깊이가 갑자기 바뀌면 그 자리에 가는 선이 생긴다. 그래서 가운데는 연기 앞쪽의 납작한
// 판으로 적어 뒤의 물체를 덮고, 둘레로 갈수록 뒤에 있는 것의 깊이로 서서히 잇는다.
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
// 눈이 연기 속일 때 막에 견준 크기(smoke_core.gdshader와 같다). 밖에서는 보이는 공을 그대로 쓴다.
uniform float share = 0.45;
uniform vec3 center = vec3(0.0);
uniform float radius = 1.0;
uniform float flatten = 0.75;
uniform bool veil = false;
// 판을 놓는 자리: 가운데에서 눈 쪽으로 반지름의 이만큼.
const float FORWARD = 0.6;

varying vec3 world;

void vertex() {
	VERTEX *= veil ? share : 1.0;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
	DEPTH = FRAGCOORD.z;
	if (!veil) {
		// 시선이 공을 얼마나 깊이 지나는지: 0은 스치는 곳, 1은 한가운데(smoke.gdshaderinc와 같다).
		vec3 squash = vec3(1.0, 1.0 / flatten, 1.0);
		vec3 eye = (CAMERA_POSITION_WORLD - center) * squash;
		vec3 way = normalize(normalize(world - CAMERA_POSITION_WORLD) * squash);
		float along = dot(eye, way);
		float deep = (along * along - dot(eye, eye)) / (radius * radius) + 1.0;
		float hold = smoothstep(0.08, 0.6, deep);
		if (hold <= 0.0 || !FRONT_FACING) {
			discard;
		}
		float away = (VIEW_MATRIX * vec4(center, 1.0)).z + radius * FORWARD;
		vec4 plane = PROJECTION_MATRIX * vec4(0.0, 0.0, min(away, -0.3), 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		float near = plane.z / plane.w * 0.5 + 0.5;
#else
		float near = plane.z / plane.w;
#endif
		DEPTH = mix(texture(scene_depth, SCREEN_UV).r, near, hold);
	}
}
