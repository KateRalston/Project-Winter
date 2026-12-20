// 楼顶、窗台、檐口、雨棚、车顶上的积雪：雪下得越大，雪层越厚（顶面往上长，有上限，见 snow_grow.gd）。
// 和普通雪材质（asset_lib.dress_snow）同样的颜色、粗糙度和轮廓光，法线/AO 用 snow_02 的世界三平面贴图。
// 雪堆网格（snow_grow.gd 的 pillow）用顶点色 r 记每个顶点长高的比例；没顶点色的圆柱雪帽原点在中心，y>0 就是顶。
shader_type spatial;

uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_scale = 0.625;
uniform float depth = 0.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	// r = 这个顶点跟着雪量长高的比例：雪堆中间和靠墙处长得多，边缘少，底面不动
	float top = COLOR.a < 0.5 ? COLOR.r : step(0.001, VERTEX.y);
	VERTEX.y += depth * top;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 n = abs(NORMAL);
	TANGENT = vec3(0.0, 0.0, -1.0) * n.x + vec3(1.0, 0.0, 0.0) * n.y + vec3(1.0, 0.0, 0.0) * n.z;
	BINORMAL = vec3(0.0, 1.0, 0.0) * n.x + vec3(0.0, 0.0, -1.0) * n.y + vec3(0.0, 1.0, 0.0) * n.z;
}

vec4 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy) * w.x + texture(t, p.xz) * w.y + texture(t, p.xy) * w.z;
}

void fragment() {
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = wpos * tile_scale;
	vec4 arm = tri(tex_arm, p, w);
	ALBEDO = vec3(0.88, 0.91, 0.96);
	ROUGHNESS = arm.g * 0.72;
	METALLIC = 0.0;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.0;
	NORMAL_MAP = tri(tex_normal, p, w).rgb;
	RIM = 0.35;
	RIM_TINT = 0.6;
}
