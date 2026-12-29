// 바다: 서로 엇갈려 흐르는 잔물결 두 겹의 법선에 하늘이 비친다. 새 텍스처 없이 얼룩 텍스처(grunge)의 결을
// 물결의 높이로 읽는다. 켜는 것: LOW_GRAPHICS(잔물결 한 겹).
// 하늘의 반사는 엔진에 맡기지 않고 낮은 하늘과 높은 하늘의 두 색을 섞어 셈한다: 흐린 하늘이 바다를 온통
// 하얗게 덮지 않게 세기를 정할 수 있고, 반짝임이 없는 저사양에서도 같게 보인다.

uniform sampler2D grunge : filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.055, 0.105, 0.125);
uniform vec3 shallow : source_color = vec3(0.12, 0.21, 0.22);
uniform vec3 foam_color : source_color = vec3(0.74, 0.78, 0.78);
uniform vec3 low_sky : source_color = vec3(0.60, 0.65, 0.68);
uniform vec3 high_sky : source_color = vec3(0.30, 0.36, 0.41);
// 안벽이 선 x(m). 이 앞에서 물이 부딪쳐 흰 거품 띠가 넘실댄다.
uniform float shore = 0.0;

varying vec3 at;

// 물결 한 겹: xy 기울기, z 높이(0~1).
vec3 ripple(vec2 uv, float reach) {
	float here = texture(grunge, uv).g;
	float right = texture(grunge, uv + vec2(reach, 0.0)).g;
	float ahead = texture(grunge, uv + vec2(0.0, reach)).g;
	return vec3(here - right, here - ahead, here);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = length(VERTEX);
	// 큰 너울: 두 방향의 사인파. 먼 바다에서도 밝고 어두운 띠가 천천히 밀려온다.
	float a = dot(at.xz, vec2(0.23, 0.11)) - TIME * 0.62;
	float b = dot(at.xz, vec2(0.09, -0.31)) + TIME * 0.48;
	vec2 slope = vec2(0.23, 0.11) * cos(a) * 0.42 + vec2(0.09, -0.31) * cos(b) * 0.36;
	vec3 near = ripple(at.xz * 0.047 + TIME * vec2(0.0075, 0.0041), 0.006);
	slope += near.xy * 1.5;
	float crest = near.z;
#ifndef LOW_GRAPHICS
	vec3 fine = ripple(at.zx * 0.113 + TIME * vec2(-0.0125, 0.0094), 0.008);
	slope += fine.xy * 1.0;
	crest = crest * 0.6 + fine.z * 0.4;
#endif
	// 수평선에 가까울수록 물결이 서로 묻힌다: 기울기를 눌러 반짝임이 지글거리지 않게 한다.
	slope *= mix(1.0, 0.25, smoothstep(20.0, 260.0, away));
	vec3 normal = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	float lift = 0.5 + 0.25 * sin(a) + 0.25 * sin(b);
	float swell = texture(grunge, at.xz * 0.0063 + TIME * 0.0006).r;
	vec3 color = mix(deep, shallow, clamp(lift * 0.6 + crest * 0.5 - 0.15, 0.0, 1.0));
	color *= 0.75 + 0.5 * swell;
	// 바람에 부서지는 물마루와 안벽의 거품.
	float white = smoothstep(0.80, 0.95, crest) * smoothstep(0.6, 0.95, lift) * 0.4;
	float beat = 0.55 + 0.25 * sin(at.z * 0.35 + TIME * 0.9) + 0.2 * sin(at.z * 0.13 - TIME * 0.6);
	white = max(white, (1.0 - smoothstep(0.0, 1.3 * beat, at.x - shore)) * smoothstep(0.35, 0.75, crest));
	vec3 view = normalize(CAMERA_POSITION_WORLD - at);
	vec3 bounce = reflect(-view, normal);
	float mirror = 0.03 + 0.75 * pow(1.0 - max(dot(normal, view), 0.0), 4.0);
	vec3 sky = mix(low_sky, high_sky, smoothstep(0.02, 0.55, bounce.y));
	ALBEDO = mix(color * (1.0 - mirror), foam_color, white);
	EMISSION = sky * mirror * (1.0 - white);
	ROUGHNESS = 0.6;
	SPECULAR = 0.12;
}
