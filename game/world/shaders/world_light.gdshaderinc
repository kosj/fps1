// 모든 3D 재질이 함께 쓰는 빛: 미리 구운 간접광(하늘이 보이는 정도와 한 번 튕긴 햇빛)과
// 해 그림자 지도 두 장(움직이지 않는 맵, 움직이는 병사). 값은 game/world/world_light.gd가 채운다.
//
// 엔진의 그림자 조명을 쓰지 않는 까닭: 호환성 렌더러는 그림자 있는 해를 따로 한 번 더 그려
// 톤매핑을 마친 색에 더하므로(sRGB 덧셈) 햇빛 자리가 하얗게 뜨고 그리기 호출도 두 배가 된다.
// 여기서는 해를 기본 패스에서 정확히 더하고, 그림자는 한 번 그려 둔 지도에서 읽는다.
//
// 호환성 렌더러의 fragment()는 sRGB 값으로 일한다(ALBEDO와 EMISSION을 엔진이 나중에 선형으로 바꾼다).
// Forward+는 선형이다. shown()과 painted_color()가 두 경우를 맞춘다.
//
// 쓰는 법: vertex()에서 world_vertex(), fragment() 끝에서 world_fragment(), light()에서 world_light().
// 그림자 지도를 그리는 카메라(직교 투영)로 그릴 때는 색 대신 깊이를 내보낸다.

global uniform sampler3D light_volume : filter_linear, repeat_disable;
global uniform sampler2D sun_map : filter_nearest, repeat_disable;
global uniform sampler2D actor_map : filter_nearest, repeat_disable;
// 구운 부피의 자리(m)와 1/크기. 크기가 0이면 구운 빛이 없는 맵이다.
global uniform vec3 volume_origin;
global uniform vec3 volume_scale;
// 튕긴 햇빛의 색과 세기.
global uniform vec3 bounce_light;
// 폭발과 총구 화염의 빛 하나: 자리(xyz)와 닿는 거리(m, 0이면 꺼짐, 음수면 섬광탄의 푸른 흰빛).
// game/fx/fx_hub.gd가 채운다.
global uniform vec4 blast_light;
// 그림자 지도 카메라의 축과, 두 지도의 가운데(xyz)와 한 변의 길이(w).
global uniform vec3 sun_right;
global uniform vec3 sun_up;
global uniform vec3 sun_back;
global uniform vec4 sun_frame;
global uniform vec4 actor_frame;
// 그림자 지도의 깊이 범위(m). 카메라는 가운데에서 이 절반만큼 해 쪽에 있다.
const float SUN_RANGE = 160.0;
// 하늘이 전혀 보이지 않는 자리에도 남기는 하늘빛의 몫.
const float ROOM_LIGHT = 0.50;
// 하늘이 보이지 않는 방 안을 떠도는 빛. 바닥에서 튀어 올라 천장과 벽을 밝힌다.
const float ROOM_BOUNCE = 0.16;

varying vec3 world_position;
varying vec3 world_normal;
varying float sun_visible;

bool in_shadow_map(mat4 projection) {
	return projection[3][3] > 0.5;
}

vec3 linear_from_srgb(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

// 선형으로 계산한 빛의 양을 fragment()의 색 공간으로. 색(ALBEDO와 같은 공간)에 곱해 EMISSION에 쓴다.
vec3 shown(vec3 amount) {
	return OUTPUT_IS_SRGB ? pow(amount, vec3(1.0 / 2.2)) : amount;
}

// sRGB로 적힌 색(정점 색)을 fragment()의 색 공간으로.
vec3 painted_color(vec3 color) {
	return OUTPUT_IS_SRGB ? color : linear_from_srgb(color);
}

// 0~1 깊이를 빨강(위 8비트)과 초록(아래 8비트)에 나눠 담는다.
vec3 packed_depth(float depth) {
	float value = floor(clamp(depth, 0.0, 1.0) * 65535.0 + 0.5);
	float high = floor(value / 256.0);
	return painted_color(vec3(high, value - high * 256.0, 0.0) / 255.0);
}

float unpacked_depth(vec4 texel) {
	vec2 bytes = floor(texel.rg * 255.0 + 0.5);
	return (bytes.x * 256.0 + bytes.y) / 65535.0;
}

// 지도 좌표(텍셀)와 깊이. frame은 지도 한 장의 가운데와 크기.
vec3 sun_coordinates(vec3 at, vec4 frame, float size) {
	vec3 offset = at - frame.xyz;
	vec2 uv = vec2(dot(offset, sun_right), -dot(offset, sun_up)) / frame.w + 0.5;
	return vec3(uv * size - 0.5, 0.5 - dot(offset, sun_back) / SUN_RANGE);
}

float lit_texel(sampler2D map, ivec2 at, ivec2 limit, float depth) {
	return step(depth, unpacked_depth(texelFetch(map, clamp(at, ivec2(0), limit), 0)));
}

// 텍셀 네 개를 견줘 거리로 섞는다(가장자리가 계단지지 않는다).
float sun_test_4(sampler2D map, vec3 at, float size) {
	ivec2 base = ivec2(floor(at.xy));
	vec2 f = at.xy - floor(at.xy);
	ivec2 limit = ivec2(int(size) - 1);
	float a = lit_texel(map, base, limit, at.z);
	float b = lit_texel(map, base + ivec2(1, 0), limit, at.z);
	float c = lit_texel(map, base + ivec2(0, 1), limit, at.z);
	float d = lit_texel(map, base + ivec2(1, 1), limit, at.z);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 텍셀 열여섯 개(4x4)를 부드러운 무게로 섞은, 폭 두 텍셀짜리 반그림자.
float sun_test_16(sampler2D map, vec3 at, float size) {
	ivec2 base = ivec2(floor(at.xy));
	vec2 f = at.xy - floor(at.xy);
	ivec2 limit = ivec2(int(size) - 1);
	vec4 wx = vec4(1.0 - f.x, 1.0, 1.0, f.x) / 3.0;
	vec4 wy = vec4(1.0 - f.y, 1.0, 1.0, f.y) / 3.0;
	float sum = 0.0;
	for (int y = 0; y < 4; y++) {
		for (int x = 0; x < 4; x++) {
			sum += wx[x] * wy[y] * lit_texel(map, base + ivec2(x - 1, y - 1), limit, at.z);
		}
	}
	return sum;
}

// 바닥에서 잰 높이(m). 0보다 낮은 곳은 파 놓은 수로(maps/refinery/refinery.gd의 DITCH)이고 그 바닥이 땅이다.
// 땅에서 튄 흙과 녹(각 재질의 low)을 이 높이로 재야 수로의 벽이 온통 흙빛으로 덮이지 않는다.
const float DITCH = -1.8;
float above_floor(float y) {
	return y < 0.0 ? max(y - DITCH, 0.0) : y;
}

// 수로 바닥에 서서 땅 위로 솟은 상자(sunk 1)는 끝까지 수로 바닥에서 잰다. 0 m에 금이 생기지 않는다.
float above_floor(float y, float sunk) {
	return sunk > 0.5 ? max(y - DITCH, 0.0) : above_floor(y);
}

// 해가 보이는 정도(0~1). normal 쪽으로 조금 띄워 재서 제 면의 그림자 얼룩을 막는다.
float sun_visibility(vec3 at, vec3 normal, bool actors) {
	if (sun_frame.w <= 0.0) {
		return 1.0;
	}
	float size = float(textureSize(sun_map, 0).x);
	float texel = sun_frame.w / size;
	float slope = clamp(1.0 - dot(normal, sun_back), 0.0, 1.0);
	vec3 lifted = at + normal * texel * (1.0 + slope * 1.5) + sun_back * 0.02;
	vec3 where = sun_coordinates(lifted, sun_frame, size);
	float lit = 1.0;
	if (all(greaterThan(where.xy, vec2(2.0))) && all(lessThan(where.xy, vec2(size - 3.0)))) {
#ifdef LOW_GRAPHICS
		lit = sun_test_4(sun_map, where, size);
#else
		lit = sun_test_16(sun_map, where, size);
#endif
	}
#ifndef LOW_GRAPHICS
	if (actors && actor_frame.w > 0.0 && lit > 0.0) {
		float actor_size = float(textureSize(actor_map, 0).x);
		vec3 near = sun_coordinates(at + sun_back * 0.06, actor_frame, actor_size);
		vec2 edge = min(near.xy, vec2(actor_size) - near.xy);
		if (min(edge.x, edge.y) > 3.0) {
			lit *= sun_test_4(actor_map, near, actor_size);
		}
	}
#endif
	return lit;
}

// 그 자리의 간접광: x 하늘빛(열린 곳에서 1), y 튕긴 햇빛, z 구석(0 구석, 1 트인 곳).
// 부피에는 R 하늘이 보이는 정도, G 바닥에서 튄 빛, B 옆과 위에서 튄 빛, A 구석이 들어 있다.
vec3 baked_light(vec3 at, vec3 normal) {
	if (volume_scale.x <= 0.0) {
		return vec3(1.0, 0.35 - 0.25 * normal.y, 1.0);
	}
	// 부피의 조각은 위에서 내려다본 평면이라 텍스처 좌표는 (x, z, y) 순서다.
	vec3 where = (at + normal * 0.3 - volume_origin) * volume_scale;
	vec4 baked = texture(light_volume, where.xzy);
	// 위를 보는 면은 하늘 전체를, 벽은 절반을 본다.
	float up = normal.y * 0.5 + 0.5;
	float sky = clamp(baked.r / (0.5 + 0.5 * max(normal.y, 0.0)), 0.0, 1.0);
	// 방 안도 하늘빛의 이만큼은 받는다: 사진처럼 어두우면 구석의 적이 보이지 않는다.
	float room = ROOM_BOUNCE * (1.0 - smoothstep(0.0, 0.4, sky)) * (1.0 - 0.6 * up);
	sky = mix(ROOM_LIGHT, 1.0, sky);
	float bounce = mix(baked.g * 1.6, baked.g * 0.1, up) + baked.b * 0.6;
	return vec3(sky, bounce + room, baked.a);
}

const float HELD_FILL = 0.17;
const float HELD_KEY = 1.1;

// 내 손과 총이 받는 빛. 그늘에 서도 모양이 보이도록 바닥값을 둔다(보는 사람에게만 보이므로 괜찮다).
vec3 held_light(vec3 at, vec3 normal) {
	return max(baked_light(at, normal), vec3(0.78, 0.10, 0.85));
}

// 폭발 빛이 그 면을 비추는 양(선형).
vec3 blast_on(vec3 at, vec3 normal) {
	if (blast_light.w == 0.0) {
		return vec3(0.0);
	}
	vec3 offset = blast_light.xyz - at;
	float away = length(offset) / abs(blast_light.w);
	float fall = max(1.0 - away, 0.0);
	float facing = dot(normal, offset / max(length(offset), 0.01)) * 0.7 + 0.3;
	vec3 glow = blast_light.w > 0.0 ? vec3(2.6, 1.35, 0.5) : vec3(2.5, 2.8, 3.3);
	return glow * (fall * fall * max(facing, 0.0));
}

// 튕긴 햇빛의 몫과 폭발 빛. 색에 곱해 EMISSION에 더한다.
vec3 bounced(float amount, vec3 at, vec3 normal) {
	return shown(bounce_light * amount + blast_on(at, normal));
}

// 눈: 빛이 속에서 흩어져 그늘에서도 푸르게 비친다. snow는 하늘이 보이는 정도.
const vec3 SNOW_GLOW = vec3(0.035, 0.065, 0.12);
vec3 bounced(float amount, vec3 at, vec3 normal, float snow) {
	return shown(bounce_light * amount + blast_on(at, normal) + SNOW_GLOW * snow);
}

// 내 손과 총에만 보태는 빛: 튕긴 햇빛에, 카메라 왼쪽 위에서 늘 비추는 약한 빛을 더한다. 그늘에서도
// 모서리와 면이 나뉘어 보이게 하는 것이라, 해가 비치는 만큼 줄인다.
vec3 held_glow(float amount, vec3 at, vec3 normal, vec3 view_normal, float sun) {
	float key = max(dot(view_normal, vec3(-0.446, 0.743, 0.5)), 0.0);
	vec3 lamp = vec3(0.94, 0.97, 1.0) * (HELD_FILL + HELD_KEY * key) * (1.0 - 0.8 * sun);
	return shown(bounce_light * amount + blast_on(at, normal) + lamp);
}

// 기본 램버트 확산광과 GGX 반짝임. 저사양에서는 확산광만.
void add_light(
	vec3 normal, vec3 light, vec3 view, vec3 color, float attenuation, vec3 albedo,
	float roughness, float metallic, inout vec3 diffuse, inout vec3 specular
) {
	float facing = max(dot(normal, light), 0.0);
	diffuse += color * (facing * attenuation / PI);
#ifndef LOW_GRAPHICS
	// 등불이 눈과 물체 사이에 있으면(정조준한 총구의 불) 합이 0에 가까워, 그대로 나누면 검은 점이 찍힌다.
	vec3 halfway = light + view;
	halfway /= max(length(halfway), 0.001);
	float alpha = max(roughness * roughness, 0.02);
	float a2 = alpha * alpha;
	float nh = max(dot(normal, halfway), 0.0);
	float nv = max(dot(normal, view), 0.001);
	float base = nh * nh * (a2 - 1.0) + 1.0;
	float spread = a2 / (PI * base * base);
	float mask = 0.5 / mix(2.0 * facing * nv, facing + nv, alpha);
	vec3 f0 = mix(vec3(0.04), albedo, metallic);
	float grazing = pow(1.0 - clamp(dot(light, halfway), 0.0, 1.0), 5.0);
	vec3 fresnel = f0 + (vec3(clamp(50.0 * f0.g, 0.0, 1.0)) - f0) * grazing;
	specular += color * fresnel * (spread * min(mask, 4.0) * facing * attenuation);
#endif
}
