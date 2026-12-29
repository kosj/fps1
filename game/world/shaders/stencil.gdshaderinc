// 컨테이너에 찍은 스텐실(game/world/container_marks.gd, 그림은 maps/props/container_marks.png). 골판에 찍은 것은 몸통과
// 같은 식(corrugated.gdshaderinc)으로 골의 깊이를 재어 그 자리의 그림을 읽는다: 스티커가 아니라 골을 따라 칠한 것처럼 꺾인다.
// COLOR.rgb 칠 색(그림의 밝기에 곱한다), COLOR.a 남은 정도, UV2 = (판의 왼쪽 끝에서 잰 거리 m, 골이 진 면인지),
// CUSTOM0 = 칸 안의 자리(0~1)와 1 m가 차지하는 칸의 몫(가로, 세로), CUSTOM1.xy = 1 m가 차지하는 그림의 몫. 켜는 것: LOW_GRAPHICS.
render_mode blend_mix, depth_draw_never, specular_disabled;

#include "res://game/world/shaders/world_light.gdshaderinc"
#include "res://game/world/shaders/corrugated.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

varying vec3 baked;
varying vec4 paint;
varying vec4 spot;
varying vec2 per_metre;
varying vec2 rib;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	baked = baked_light(world_position, world_normal);
	paint = vec4(painted_color(COLOR.rgb), COLOR.a);
	spot = CUSTOM0;
	per_metre = CUSTOM1.xy;
	rib = UV2;
	// 철판에서 살짝 띄운다. 먼 글자가 깜박이지 않게 멀수록 더 띄운다.
	VERTEX += NORMAL * (0.004 + distance(CAMERA_POSITION_WORLD, world_position) * 0.0009);
}

void fragment() {
	if (in_shadow_map(PROJECTION_MATRIX)) {
		discard;
	}
	vec3 n = normalize(world_normal);
	vec2 uv = UV;
	float shade = 1.0;
	float self_lit = 1.0;
	float inside = 1.0;
#ifndef LOW_GRAPHICS
	vec2 step_x = dFdx(UV);
	vec2 step_y = dFdy(UV);
	if (rib.y > 0.5) {
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), n));
		vec3 look = normalize(CAMERA_POSITION_WORLD - world_position);
		float facing = max(dot(look, n), 0.14);
		vec2 slant = vec2(dot(look, right), look.y) / facing;
		float deep = rib_hit(rib.x, slant.x);
		vec2 moved = vec2(-slant.x, slant.y) * deep;
		vec2 at = spot.xy + moved * spot.zw;
		inside = step(0.0, min(min(at.x, at.y), min(1.0 - at.x, 1.0 - at.y)));
		uv += moved * per_metre;
		float u = rib.x + moved.x;
		float tilt = (rib_depth(u + 0.004) - rib_depth(u - 0.004)) / 0.008;
		vec3 bent = normalize(n + right * tilt);
		NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
		shade = 1.0 - 0.45 * deep / RIB_DEPTH;
		float sunny = dot(sun_back, n);
		if (sunny > 0.02) {
			self_lit = rib_sun(u, deep, dot(sun_back, right) / max(sunny, 0.12));
		}
	}
	vec4 texel = textureGrad(atlas, uv, step_x, step_y);
#else
	vec4 texel = texture(atlas, uv);
#endif
	vec3 color = texel.rgb * paint.rgb;
	ALBEDO = color;
	ALPHA = texel.a * paint.a * inside;
	ROUGHNESS = 0.8;
	AO = baked.x * (0.55 + 0.45 * baked.z) * shade;
	EMISSION = color * bounced(baked.y * shade, world_position, n);
	sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(world_position, n, true) * self_lit : 0.0;
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * (max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * seen / PI);
}
