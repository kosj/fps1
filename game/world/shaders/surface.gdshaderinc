// 맵 표면(벽, 바닥, 상자, 컨테이너)의 재질. 축에 나란한 면이 거의 전부라, 세 방향을 다 섞는
// 트라이플래너 대신 법선이 가장 큰 축 하나로만 텍스처를 읽는다(텍스처 읽기가 1/3이고 흐려지지 않는다).
// 남는 몫을 얼룩과 닳은 모서리, 반복 깨기에 쓴다.
//
// 켜는 것(#define): LOW_GRAPHICS 색만, GROUND 바닥(반복 깨기, 웅덩이), BOXES 합친 상자(모서리·처마
// 자국. UV = 면의 왼쪽 위에서 잰 거리 m, UV2 = 면의 크기 m, COLOR.r = 상자마다 다른 값, COLOR.g = 빗면,
// COLOR.b = 땅보다 낮은 수로 바닥에 선 상자),
// PANEL 컨테이너 모델의 몸통(BOXES와 같은 자료이고, 색을 상자마다 더 크게 달리한다),
// PATCHED 회벽(군데군데 떨어져 나가 밑의 벽돌이 드러난다), COAT 벽과 바닥에 덧칠한 얇은 면(살짝 띄운다).
// 모델을 합친 메시는 COLOR.a가 0이고 COLOR.r이 하나하나 다른 값이다(game/world/map_look.gd).

#include "res://game/world/shaders/world_light.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
// R 큰 얼룩, G 잔 얼룩, B 세로로 흐른 자국 (tools/asset_pipeline/make_grunge.py).
uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
// 1m당 텍스처 반복 수.
uniform float tile = 0.5;
// 색 텍스처를 얼마나 회색으로 누를지(0 그대로, 1 회색).
uniform float mute = 0.0;
uniform vec3 grime : source_color = vec3(0.16, 0.14, 0.12);
uniform float grime_amount = 0.5;
uniform vec3 wear : source_color = vec3(0.6, 0.6, 0.6);
uniform float wear_amount = 0.0;
uniform float wetness = 0.0;
// 바닥 반복 깨기의 세기. 줄눈이 있는 바닥은 돌려 섞으면 줄이 어긋나므로 0.
uniform float shuffle = 1.0;
uniform float bump = 1.0;
uniform float gloss = 1.0;
// 넓은 얼룩의 세기. 고르게 칠한 철판은 작다.
uniform float blotch = 1.0;
// 1이면 orm의 파랑이 금속이 아니라 칠이 벗겨져 녹슨 자리다(container_paint).
uniform float chipped = 0.0;
// 가까이에서 더하는 잔 결의 세기. 결이 이미 고운 나무판은 작다(크면 거친 천으로 보인다).
uniform float grainy = 1.0;
// 눈이면 1: 사진의 잔 얼룩을 눌러 희게 하고, 그늘에서 푸르게 비치고, 가까이에서 반짝인다.
uniform float snowy = 0.0;

#ifdef PATCHED
// 떨어져 나간 자리에 보이는 벽돌과, 떨어진 정도(0이면 멀쩡하다).
uniform sampler2D under_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bare = 0.0;
const float UNDER_TILE = 0.62;
#endif

#if defined(BOXES) || defined(PANEL)
#define EDGES
varying vec2 face_at;
varying vec2 face_size;
#endif
varying vec2 box_mark;
varying float box_sunk;
const float SNOW_WHITE = 0.80;
#ifndef LOW_GRAPHICS
// 이 거리(m) 안에서는 잔 결을 더한다: 벽에 붙어 서면 1K 텍스처의 한 점이 화면 여러 점으로 늘어난다.
const float CLOSE = 5.0;
const float GRIT = 2.3;
#endif

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
#ifdef EDGES
	face_at = UV;
	face_size = UV2;
#endif
#ifdef BOXES
	box_mark = COLOR.rg;
	box_sunk = COLOR.b;
#else
	box_mark = COLOR.a < 0.5 ? vec2(COLOR.r, 0.0) : vec2(0.5, 0.0);
	box_sunk = 0.0;
#endif
#ifdef COAT
	// 밑의 면과 겹쳐 깜박이지 않게 띄운다. 탄흔(game/fx/shaders/mark.gdshader)보다는 늘 아래다.
	VERTEX += NORMAL * (0.002 + distance(CAMERA_POSITION_WORLD, world_position) * 0.0006);
#endif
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
		vec3 share = abs(n);
		vec2 uv;
		vec3 along;
		vec3 down;
		if (share.y >= share.x && share.y >= share.z) {
			uv = world_position.xz;
			along = vec3(1.0, 0.0, 0.0);
			down = vec3(0.0, 0.0, 1.0);
		} else if (share.x >= share.z) {
			uv = vec2(world_position.z, -world_position.y);
			along = vec3(0.0, 0.0, 1.0);
			down = vec3(0.0, -1.0, 0.0);
		} else {
			uv = vec2(world_position.x, -world_position.y);
			along = vec3(1.0, 0.0, 0.0);
			down = vec3(0.0, -1.0, 0.0);
		}
#ifdef BOXES
		// 상자마다 무늬를 조금씩 밀어 같은 자리가 나란히 되풀이되지 않게 한다.
		vec2 map_uv = uv * tile + floor(box_mark.x * 7.0) * vec2(0.37, 0.0);
#else
		vec2 map_uv = uv * tile;
#endif
		vec3 broad = texture(grunge, uv * 0.043).rgb;
		vec3 fine = texture(grunge, uv * 0.31 + broad.xy * 0.02).rgb;
		vec3 color = texture(albedo_map, map_uv).rgb;
#ifndef LOW_GRAPHICS
		vec3 bumps = texture(normal_map, map_uv).rgb;
		vec3 orm = texture(orm_map, map_uv).rgb;
#endif
#ifdef GROUND
		// 같은 사진을 크게, 돌려서 한 번 더 읽고 넓은 얼룩을 따라 섞는다: 타일 간격의 반복이 사라진다.
		mat2 turn = mat2(vec2(0.79, 0.61), vec2(-0.61, 0.79));
		vec2 far_uv = turn * uv * tile * 0.37 + vec2(0.31, 0.17);
		float swap = smoothstep(0.38, 0.62, broad.r + (fine.g - 0.5) * 0.25) * shuffle;
		color = mix(color, texture(albedo_map, far_uv).rgb, swap);
#ifndef LOW_GRAPHICS
		bumps = mix(bumps, texture(normal_map, far_uv).rgb, swap);
#endif
#endif
		color = mix(color, vec3(dot(color, vec3(0.3, 0.55, 0.15))), mute) * tint;

		color = mix(color, tint * SNOW_WHITE, 0.4 * snowy);

		vec3 light = baked_light(world_position, n);
		float open = light.x;
		float corner = light.z;

		// 넓은 얼룩: 밝기만 살짝 흔든다.
		color *= 1.0 + (0.32 * mix(broad.r, broad.g, 0.4) - 0.16) * blotch;
#ifndef LOW_GRAPHICS
		// 잔 결: 가까이에서만. 밝기와 요철을 함께 흔든다.
		float near = 1.0 - smoothstep(CLOSE * 0.3, CLOSE, -VERTEX.z);
		vec2 grit_slope = vec2(0.0);
		if (near > 0.0) {
			float lod = max(log2(-VERTEX.z * 0.9), 0.0);
			float grit = textureLod(grunge, uv * GRIT, lod).g;
			grit_slope.x = textureLod(grunge, uv * GRIT + vec2(0.004, 0.0), lod).g - grit;
			grit_slope.y = textureLod(grunge, uv * GRIT + vec2(0.0, 0.004), lod).g - grit;
			color *= 1.0 + (grit - 0.5) * 0.14 * near * grainy;
			// 매끈한 쇠는 잔 요철이 빛을 받아 반짝이 가루처럼 보인다.
			grit_slope *= near * 0.9 * grainy * (1.0 - 0.85 * orm.b * (1.0 - chipped));
		}
#endif
		float dirt = 0.0;
		float worn = 0.0;
#ifdef GROUND
		// 벽 밑과 구석에 쌓인 먼지, 넓은 때.
		dirt = smoothstep(0.75, 0.3, corner + (fine.r - 0.5) * 0.5);
		dirt = max(dirt, smoothstep(0.62, 0.9, broad.g) * 0.6);
#else
		// 바닥에서 튄 흙(무릎 아래)과 구석의 때.
		float low = exp(-above_floor(world_position.y, box_sunk) * 3.2);
#ifdef COAT
		low *= 1.0 - 0.7 * step(0.7, n.y);
#endif
		dirt = smoothstep(0.35, 0.95, low + (fine.r - 0.5) * 0.7);
		dirt = max(dirt, smoothstep(0.55, 0.2, corner + (fine.g - 0.5) * 0.4) * 0.5);
#endif
#ifdef PANEL
		// 같은 색으로 칠한 컨테이너도 저마다 다르게 바랬다: 밝기, 채도, 녹슨 정도.
		float faded = fract(box_mark.x * 7.31);
		float rusted = 0.45 + 0.9 * fract(box_mark.x * 13.7);
		color *= 0.80 + 0.42 * box_mark.x;
		color = mix(color, vec3(dot(color, vec3(0.3, 0.55, 0.15))) * 1.12, faded * 0.45);
#else
		color *= 0.88 + 0.24 * box_mark.x;
#endif
#ifdef PATCHED
		float bare_near = 0.0;
#endif
#ifdef EDGES
		vec2 rest = face_size - face_at;
		float edge = min(min(face_at.x, rest.x), min(face_at.y, rest.y));
		if (share.y < 0.7) {
			// 윗변에서 빗물이 흘러내린 자국.
			float streak = texture(grunge, vec2(uv.x * 0.23, uv.y * 0.035)).b;
			dirt = max(dirt, smoothstep(0.52, 0.85, streak) * exp(-face_at.y * 1.1) * 0.9);
		}
#ifdef PATCHED
		bare_near = 0.06 * exp(-edge * 5.0);
#endif
#ifdef PANEL
		// 녹은 틀과 만나는 가장자리에서 번져 나온다.
		float seep = 1.0 - smoothstep(0.0, 0.05 + 0.22 * fine.g * fine.g * rusted, edge);
		worn = seep * smoothstep(0.35, 0.7, fine.r + 0.25 * rusted);
#else
		// 모서리가 닳아 밑색이 드러난다.
		float chip = 1.0 - smoothstep(0.0, 0.035 + 0.06 * fine.g, edge + (fine.r - 0.45) * 0.05);
		worn = max(chip, box_mark.y * smoothstep(0.25, 0.55, fine.g));
#endif
#endif
#ifndef LOW_GRAPHICS
		float flaked = orm.b * chipped;
#ifdef PANEL
		flaked *= smoothstep(0.0, 0.5, broad.g + rusted - 0.75);
#endif
		worn = max(worn, flaked);
#endif
#ifdef PATCHED
		float whole = 1.0;
		if (bare > 0.0) {
			float loose = texture(grunge, uv * 0.115 + vec2(box_mark.x, 0.4)).r * 0.74 + fine.g * 0.26;
			// 눕힌 면(난간 위)의 갓은 떨어지지 않는다.
			float lip = loose - 1.0 + bare + bare_near + 0.07 * low - step(0.7, share.y);
			whole = 1.0 - smoothstep(0.0, 0.008, lip);
			// 남은 회벽의 가장자리는 밝게 부서지고, 바로 안쪽의 벽돌에는 그늘이 진다.
			color *= 1.0 + 0.16 * smoothstep(-0.03, 0.0, lip);
			vec3 brick = texture(under_map, uv * UNDER_TILE).rgb * vec3(0.62, 0.55, 0.48);
			brick *= 0.45 + 0.55 * smoothstep(0.0, 0.05, lip);
			color = mix(brick, color, whole);
			worn *= whole;
		}
#endif
		color = mix(color, grime * (0.6 + 0.8 * fine.g), clamp(dirt * grime_amount, 0.0, 0.92));
		color = mix(color, wear * (0.75 + 0.5 * fine.r), clamp(worn * wear_amount, 0.0, 1.0));

		float wet = 0.0;
#ifdef GROUND
		if (wetness > 0.0) {
			float level = broad.r * 0.75 + fine.r * 0.25;
			wet = smoothstep(1.0 - wetness, 1.0 - wetness + 0.05, level);
			color *= 1.0 - 0.55 * smoothstep(1.0 - wetness - 0.12, 1.0 - wetness + 0.04, level);
		}
#endif

		vec3 shaded = n;
#ifdef LOW_GRAPHICS
		ROUGHNESS = mix(0.95, 0.12, wet);
#else
		vec2 slope = ((bumps.xy * 2.0 - 1.0) * bump - grit_slope) * (1.0 - wet);
		// 노멀 맵의 초록은 위쪽(OpenGL)이라 down의 반대다.
		shaded = normalize(n + along * slope.x - down * slope.y);
		ROUGHNESS = mix(clamp(orm.g * gloss + dirt * 0.2, 0.05, 1.0), 0.05, wet);
		// 엔진은 하늘 반사를 가림 없이 얹는다. 천장 밑과 방 안의 쇠가 하늘을 비추지 않게 함께 줄인다.
		METALLIC = orm.b * (1.0 - chipped) * (1.0 - dirt) * (1.0 - wet) * open * 0.7;
		open *= mix(1.0, orm.r, 0.6);
#endif
		NORMAL = normalize((VIEW_MATRIX * vec4(shaded, 0.0)).xyz);
		ALBEDO = color;
		SPECULAR = (0.35 + 0.15 * wet) * light.x;
		AO = open * (0.55 + 0.45 * corner);
		EMISSION = color * bounced(light.y, world_position, n, light.x * snowy);
		sun_visible = dot(n, sun_back) > 0.0 ? sun_visibility(world_position, n, true) : 0.0;
#ifndef LOW_GRAPHICS
		if (snowy * near > 0.0) {
			// 눈 결정: 보는 자리가 바뀌면 다른 알갱이가 반짝인다.
			vec3 look = normalize(CAMERA_POSITION_WORLD - world_position);
			float grain = textureLod(grunge, uv * 5.3 + look.xz * 0.35, 0.0).g;
			EMISSION += vec3(0.55) * step(0.988, grain) * near * (0.25 + 0.75 * sun_visible) * snowy;
		}
#endif
	}
}

void light() {
	float seen = LIGHT_IS_DIRECTIONAL ? sun_visible : 1.0;
	add_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION * seen, ALBEDO, ROUGHNESS, METALLIC,
		DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
