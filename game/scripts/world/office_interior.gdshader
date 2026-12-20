shader_type spatial;
// 写字楼窗后面的"假室内"：没加载真实室内的楼层，用视差室内映射画出有深度的房间
// （天花板灯盘、地毯、后墙、隔断、窗边百叶）。玩家所在的那几层由 band_lo..band_hi 挖掉，露出真实室内。
render_mode unshaded, cull_back;

uniform float band_lo = -100.0;
uniform float band_hi = -100.0;
uniform float y0 = 5.445;         // 第一层楼板顶面（世界坐标）
uniform float pitch = 3.45;
uniform float bay = 3.0;          // 一间"房间"沿立面的宽度
uniform float depth = 6.0;        // 房间进深
uniform vec3 carpet : source_color = vec3(0.25, 0.3, 0.33);
uniform vec3 wall : source_color = vec3(0.78, 0.76, 0.7);
uniform float seed = 0.0;
uniform float lit = 0.8;          // 开着灯的房间比例
global uniform float far_light;   // 天光（atmosphere.gd 写入）：城里停电，夜里窗后一片黑

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.13) * 43758.5453); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (wpos.y > band_lo && wpos.y < band_hi) discard;
	if (abs(wnrm.y) > 0.5) {
		ALBEDO = vec3(0.04) * far_light;
	} else {
		vec3 n = wnrm;
		vec3 t = vec3(-n.z, 0.0, n.x);
		vec2 uv = vec2(dot(wpos, t) / bay, (wpos.y - y0) / pitch);
		vec2 cell = floor(uv);
		vec2 f = fract(uv);
		float r = hash(cell);
		float r2 = hash(cell + vec2(3.1, 7.7));
		vec3 vd = normalize(wpos - CAMERA_POSITION_WORLD);
		// 房间单位盒：x 沿立面 0..1，y 地面到天花 0..1，z 进深 0..1
		vec3 d = vec3(dot(vd, t) / bay, vd.y / pitch, max(dot(vd, -n), 0.02) / depth);
		vec3 p0 = vec3(f, 0.0);
		vec3 tt;
		tt.x = ((d.x > 0.0 ? 1.0 : 0.0) - p0.x) / d.x;
		tt.y = ((d.y > 0.0 ? 1.0 : 0.0) - p0.y) / d.y;
		tt.z = 1.0 / d.z;
		float tm = min(tt.x, min(tt.y, tt.z));
		vec3 h = p0 + d * tm;
		bool on = r < lit;
		vec3 col;
		if (tm == tt.y && d.y > 0.0) {
			// 天花：矿棉板 + 一排排 600×1200 灯盘
			vec2 g = vec2(h.x * bay / 0.6, h.z * depth / 0.6);
			col = vec3(0.62);
			vec2 lp = fract(vec2(h.x * bay / 2.4, h.z * depth / 2.4));
			if (abs(lp.x - 0.5) < 0.13 && abs(lp.y - 0.5) < 0.26) col = on ? vec3(1.6, 1.62, 1.66) : vec3(0.5);
			if (min(fract(g.x), fract(g.y)) < 0.04) col *= 1.1;
		} else if (tm == tt.y) {
			col = carpet * (0.9 + 0.1 * r2);
		} else if (tm == tt.z) {
			col = wall * (0.85 + 0.1 * r2);
			// 后墙上的门和文件柜剪影
			if (abs(h.x - (0.25 + r2 * 0.5)) < 0.08 && h.y < 0.62) col = vec3(0.35, 0.28, 0.2);
			if (r > 0.5 && abs(h.x - 0.8) < 0.12 && h.y < 0.38) col = vec3(0.45, 0.45, 0.43);
		} else {
			col = wall * 0.78;
		}
		// 半路的隔断板（开放办公区），高度一米三左右
		float tp = (0.42 - p0.z) / d.z;
		if (r2 > 0.35 && tp > 0.0 && tp < tm) {
			vec3 q = p0 + d * tp;
			if (q.y < 0.38) {
				col = mix(vec3(0.42, 0.45, 0.47), vec3(0.3, 0.36, 0.38), step(0.7, r2));
				if (q.y > 0.36) col = vec3(0.2);
				tm = tp;
			}
		}
		col *= on ? mix(1.0, 0.62, clamp(tm * d.z, 0.0, 1.0)) : 0.28;
		// 窗边的百叶帘：从窗顶往下放下一截
		float drop = r2 < 0.3 ? 0.0 : (0.12 + 0.5 * hash(cell + vec2(9.0, 1.0)));
		float top = 1.0 - 0.58 / pitch;
		if (f.y < top && f.y > top - drop) {
			float slat = step(0.35, fract(f.y * pitch / 0.025));
			col = mix(vec3(0.55, 0.53, 0.48), vec3(0.78, 0.76, 0.7), slat) * (on ? 1.0 : 0.6);
		}
		ALBEDO = col * far_light;
	}
}
