// 컨테이너 몸통의 골판. 모델은 maps/props/container.glb의 body_*: UV = 판의 왼쪽 위에서 잰 거리(m), UV2 = 판의 크기(m),
// COLOR.rgb 칠 색, COLOR.a 구운 가림. 골의 깊이와 그늘은 corrugated.gdshaderinc, 칠과 녹은 maps/textures/container_paint.
// 켜는 것: LOW_GRAPHICS, MERGED(prop.gdshaderinc와 같다: 가까운 모습이 대신하는 동안 사라진다).

#include "res://game/world/shaders/world_light.gdshaderinc"
#include "res://game/world/shaders/corrugated.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;
uniform vec3 settled : source_color = vec3(0.46, 0.43, 0.38);
uniform float settled_amount = 0.35;
uniform vec3 splash : source_color = vec3(0.26, 0.23, 0.19);
uniform float splash_amount = 0.55;
#ifdef MERGED
uniform vec3 near_from = vec3(0.0, -100000.0, 0.0);
#endif
const float TILE = 0.4;
const vec3 RUST = vec3(0.33, 0.20, 0.13);
const vec3 RUST_DEEP = vec3(0.20, 0.125, 0.09);
// 이보다 멀면(m) 골의 깊이를 재지 않는다. 한 골이 몇 픽셀이라 노멀 맵으로 충분하다.
const float RELIEF_FAR = 34.0;

varying vec3 paint;
varying float crease;
varying float mark;
varying vec3 along;

void vertex() {
#ifdef MERGED
	vec3 middle = CUSTOM0.xyz;
	if (!in_shadow_map(PROJECTION_MATRIX) && distance(middle, near_from) < CUSTOM0.w) {
		VERTEX = middle;
	}
#else
	vec3 middle = MODEL_MATRIX[3].xyz;
#endif
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// 판의 가로 방향: 벽은 보는 사람의 오른쪽, 지붕은 긴 쪽이다.
	along = normalize(mat3(MODEL_MATRIX) * TANGENT);
	paint = painted_color(COLOR.rgb);
	crease = COLOR.a;
	mark = fract(sin(dot(floor(middle * 4.0), vec3(12.99, 78.23, 37.72))) * 43.7585);
}

void fragment() {
	if (in_shadow_map(PROJECTION_MATRIX)) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		sun_visible = 0.0;
		EMISSION = packed_depth(-VERTEX.z / SUN_RANGE);
	} else {
		vec3 n = normalize(world_normal);
		vec3 right = normalize(along - n * dot(along, n));
		vec2 at = UV;
		vec2 rest = UV2 - UV;
		float edge = min(min(at.x, rest.x), min(at.y, rest.y));
		float roof = step(0.7, n.y);
		float shade = 1.0;
		float self_lit = 1.0;
		vec2 smooth_uv = at * TILE;
#ifndef LOW_GRAPHICS
		float away = -VERTEX.z;
		if (away < RELIEF_FAR) {
			vec3 look = normalize(CAMERA_POSITION_WORLD - world_position);
			vec3 down_way = cross(right, n);
			float facing = max(dot(look, n), 0.14);
			float share = 1.0 - smoothstep(RELIEF_FAR * 0.6, RELIEF_FAR, away);
			float deep = rib_hit(at.x, dot(look, right) / facing) * share;
			at -= vec2(dot(look, right), dot(look, down_way)) / facing * deep;
			shade = 1.0 - 0.45 * deep / RIB_DEPTH;
			float sunny = dot(sun_back, n);
			if (sunny > 0.02) {
				self_lit = mix(1.0, rib_sun(at.x, deep, dot(sun_back, right) / max(sunny, 0.12)), share);
			}
		}
#endif
		// 컨테이너마다 그림을 골 몇 줄만큼 밀어, 같은 녹이 나란히 되풀이되지 않게 한다.
		vec2 shift = vec2(floor(mark * 9.0) / 9.0, fract(mark * 17.0));
		vec2 map_uv = at * TILE + shift;
		vec2 step_x = dFdx(smooth_uv);
		vec2 step_y = dFdy(smooth_uv);
		vec3 texel = textureGrad(albedo_map, map_uv, step_x, step_y).rgb;
		vec3 broad = texture(grunge, at * vec2(0.11, 0.11) + mark * 3.0).rgb;
		vec3 fine = texture(grunge, at * 0.47 + mark).rgb;
		// 같은 색으로 칠한 것도 저마다 다르게 바랬다.
		vec3 body = paint * (0.86 + 0.28 * mark);
		body = mix(body, vec3(dot(body, vec3(0.3, 0.55, 0.15))) * 1.15, fract(mark * 7.31) * 0.40);
		body *= 1.0 + (broad.r - 0.5) * 0.16;
		vec3 color = texel * body;
		vec3 light = baked_light(world_position, n);
		// 햇빛에 바랜 윗부분, 위쪽 보에서 흘러내린 녹물과 물때, 바닥에서 튄 흙
		float streak = texture(grunge, vec2(at.x * 0.42 + mark, at.y * 0.045)).b;
		float worse = 0.55 + 0.75 * fract(mark * 13.7);
		float runs = smoothstep(0.66, 0.95, streak) * exp(-at.y * 0.75) * (1.0 - roof);
		float seep = 1.0 - smoothstep(0.0, 0.03 + 0.16 * fine.g * fine.g * worse, edge);
		float low = exp(-above_floor(world_position.y) * 3.4);
		float dirt = smoothstep(0.32, 0.95, low + (fine.r - 0.5) * 0.7) * splash_amount * (1.0 - roof);
		float rusty = seep * smoothstep(0.35, 0.7, fine.r + 0.2 * worse);
#ifndef LOW_GRAPHICS
		vec3 bumps = textureGrad(normal_map, map_uv, step_x, step_y).rgb;
		vec3 orm = textureGrad(orm_map, map_uv, step_x, step_y).rgb;
		rusty = max(rusty, orm.b * smoothstep(0.0, 0.5, broad.g + worse - 0.85));
#endif
		color = mix(color, RUST * (0.7 + 0.6 * fine.g), clamp(runs * 0.55 * worse, 0.0, 0.7));
		color = mix(color, mix(RUST_DEEP, RUST, fine.g), clamp(rusty, 0.0, 1.0) * 0.9);
		color = mix(color, splash * (0.6 + 0.8 * fine.g), dirt * 0.75);
		float dust = roof * smoothstep(0.30, 0.80, broad.r * 0.6 + fine.g * 0.3 + 0.35 * settled_amount);
		dust *= settled_amount * smoothstep(0.25, 0.7, light.x);
		color = mix(color, settled * (0.82 + 0.3 * fine.r), dust);
		float open = light.x;
#ifndef LOW_GRAPHICS
		vec2 slope = (bumps.xy * 2.0 - 1.0) * (1.0 - 0.6 * dust);
		vec3 down = cross(right, n);
		vec3 bent = normalize(n + right * slope.x - down * slope.y);
		NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
		ROUGHNESS = clamp(mix(orm.g * 0.92, 0.95, max(max(rusty, dirt), dust)) + runs * 0.2, 0.2, 1.0);
		SPECULAR = 0.42 * open * crease;
		open *= mix(1.0, orm.r, 0.5);
#else
		ROUGHNESS = 0.9;
#endif
		ALBEDO = color;
		AO = open * (0.55 + 0.45 * light.z) * crease * shade;
		EMISSION = color * bounced(light.y * crease * shade, world_position, n);
		sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(world_position, n, true) * self_lit : 0.0;
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
