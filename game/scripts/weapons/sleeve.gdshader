shader_type spatial;
// 羽绒服袖子：哑光尼龙 + 物理形变。蒙皮之后再做三种形变：
// 1) 惯性晃动：转身、走路、换弹时，鼓包中间的面料（UV2.x 大）被甩得滞后一点，绗缝处被缝线拉住基本不动；
// 2) 肘弯压缩：手臂弯得越多，肘部附近的鼓包被挤得越鼓、褶子越深；
// 3) 后坐抖动：开枪时一阵沿袖子传播、很快衰减的细小颤动。
// UV.x 绕袖一圈，UV.y 沿袖长距离；UV2.x 蓬松度（鼓包中心 1，绗缝 0），UV2.y 0 = 上臂、1 = 前臂。

uniform vec3 albedo : source_color = vec3(0.137, 0.161, 0.216);
uniform sampler2D weave : hint_normal;
uniform vec3 lag_upper = vec3(0.0);
uniform vec3 lag_fore = vec3(0.0);
uniform float shiver = 0.0;
uniform float compress = 0.0;
uniform float elbow_v = 36.0;
uniform float snow = 0.0;

varying float v_loose;

void vertex() {
	float loose = UV2.x;
	v_loose = loose;
	float free_cloth = 1.0 - smoothstep(elbow_v+16.0,elbow_v+18.8,UV.y);
	vec3 lag = mix(lag_upper, lag_fore, UV2.y)*free_cloth;
	VERTEX += lag * (0.25 + 0.75 * loose);
	float wave = sin(UV.y * 1.4 - TIME * 42.0) * sin(UV.x * 18.85 + UV.y * 0.6);
	VERTEX += NORMAL * shiver * free_cloth * (0.3 + 0.7 * loose) * wave * 0.12;
	float near = exp(-pow((UV.y - elbow_v) / 4.5, 2.0));
	float crease = 0.6 + 0.4 * sin(UV.x * 31.4 + UV.y * 1.7);
	VERTEX += NORMAL * compress * near * (0.3 + 0.7 * loose) * crease * 0.7;
}

float h21(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 col = albedo;
	// 鼓包中心受光略亮、绗缝压痕处略暗，增加体积感。
	col *= 0.82 + 0.22 * v_loose;
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float up = smoothstep(0.35, 0.9, wn.y);
	// 平滑噪声：雪是一片片积在鼓包顶上的，边缘柔和；再叠一层很细的雪粒。
	vec2 q = vec2(UV.x * 18.0, UV.y * 0.9);
	float patchy = vn(q) * 0.6 + vn(q * 2.7) * 0.28 + vn(q * 7.1) * 0.12;
	float grain = smoothstep(0.8, 0.9, vn(vec2(UV.x * 160.0, UV.y * 7.0)));
	float cover = up * snow * (smoothstep(0.62 - v_loose * 0.18, 0.86, patchy) * 0.85 + grain * 0.25);
	col = mix(col, vec3(0.85, 0.89, 0.94), cover * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(0.58, 0.9, cover);
	SPECULAR = 0.38;
	NORMAL_MAP = texture(weave, vec2(UV.x * 7.0, UV.y * 0.25)).rgb;
	NORMAL_MAP_DEPTH = 0.3;
	RIM = 0.18;
	RIM_TINT = 0.7;
}
