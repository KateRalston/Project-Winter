shader_type spatial;
// 战术保暖手套：手背尼龙织纹 + 指背关节褶皱，掌心和指腹一块颗粒防滑皮，
// 两侧缝线（深色接缝 + 浅灰虚线针脚），手背指根一排软垫，护腕带魔术贴和收口罗纹。

uniform vec3 shell : source_color = vec3(0.105, 0.11, 0.118);
uniform vec3 leather : source_color = vec3(0.17, 0.155, 0.14);
uniform vec3 thread : source_color = vec3(0.42, 0.42, 0.4);
uniform float wet = 0.0;
uniform float snow = 0.0;
uniform float seed_off = 3.7;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float part = UV2.y;
	float wrinkle = UV2.x;
	float aside = abs(u - 0.5);               // 0 = 掌心正中，0.5 = 手背正中
	float palm = 1.0 - smoothstep(0.17, 0.2, aside);
	if (part > 1.5) palm = 0.0;
	vec3 col = shell;
	float rough = 0.78;
	vec2 slope = vec2(0.0);
	// 手背尼龙：细密斜纹。
	float weave = sin(u * 520.0 + v * 9.0) * sin(u * 180.0 - v * 26.0);
	slope += vec2(weave * 0.12, weave * 0.08);
	col *= 0.94 + 0.06 * vnoise(vec2(u * 90.0, v * 6.0));
	// 关节褶皱：手背一侧沿长度方向的几道弯曲压痕。
	float back = smoothstep(0.24, 0.36, aside);
	float w = wrinkle * back;
	float ridge = sin(v * 15.0 + sin(u * 31.0) * 0.9);
	slope.y += ridge * w * 1.3;
	col *= 1.0 - 0.18 * w * smoothstep(0.3, 1.0, ridge);
	// 手背指根软垫（手掌部分 y 6~7.8）。
	if (part < 0.5) {
		float pad = back * smoothstep(5.6, 6.0, v) * (1.0 - smoothstep(7.5, 7.9, v));
		float ribs = sin(u * 95.0);
		slope.x += ribs * pad * 0.9;
		col = mix(col, shell * 0.7, pad * 0.6);
	}
	// 掌心颗粒皮。
	float grain = vnoise(vec2(u * 260.0, v * 22.0)) + 0.5 * vnoise(vec2(u * 610.0, v * 51.0));
	col = mix(col, leather * (0.85 + 0.25 * grain), palm);
	rough = mix(rough, 0.58 - 0.12 * grain, palm);
	slope += vec2(grain - 0.7) * 0.6 * palm;
	// 缝线：防滑皮的边缘一道接缝，旁边一排针脚。
	float edge = abs(aside - 0.185);
	float seam = 1.0 - smoothstep(0.004, 0.009, edge);
	col *= 1.0 - 0.55 * seam;
	slope.x += sign(aside - 0.185) * seam * 2.0;
	float stitch_line = 1.0 - smoothstep(0.003, 0.006, abs(aside - 0.205));
	float dash = smoothstep(0.32,0.53,fract(v*2.6));
	if (part < 1.5) col = mix(col, thread, stitch_line * dash * 0.85);
		// 斜纹纱线在较远处平滑消失，避免移动时出现闪烁。
	vec2 yarn = vec2(u * 147.0, v * 9.0);
	float visible_yarn = 1.0 - smoothstep(0.18, 0.65, length(fwidth(yarn)));
	float twill = sin(6.283185*(yarn.x+yarn.y))*cos(3.14159*yarn.y);
	float nap = vnoise(vec2(u*46.0,v*3.3)+seed_off);
	float fabric = (1.0-palm)*(1.0-seam);
	col *= 1.0+fabric*(0.13*twill*visible_yarn+0.38*(nap-0.42));
	slope += vec2(0.48,-0.32)*fabric*twill*visible_yarn;
	rough = mix(rough,0.85-0.14*nap,fabric);
	// 指尖和掌根反复摩擦，皮面颜色变浅、反光收紧。
	float rub = palm*smoothstep(0.35,0.82,nap+wrinkle*0.2);
	col = mix(col,leather*1.52,0.56*rub);
	rough = mix(rough,0.38,rub);
	if(part<0.5){
		float line = abs(v-5.62+0.43*sin(6.283185*u+1.57));
		float welt = (1.0-smoothstep(0.04,0.15,line))*back;
		float sew = (1.0-smoothstep(0.015,0.046,abs(line-0.106)))*back;
		col *= 1.0-0.52*welt;
		slope.y+=1.25*welt;
		col=mix(col,thread,0.54*sew*smoothstep(0.2,0.46,fract(u*51.0)));
	}
	// 护腕：魔术贴一块、口部罗纹。
	if (part > 1.5) {
		float strap = smoothstep(0.38, 0.4, aside) * smoothstep(-2.6, -2.3, v) * (1.0 - smoothstep(0.1, 0.4, v));
		col = mix(col, shell*0.56, strap);
		rough = mix(rough, 0.95, strap);
		float rib = (1.0 - smoothstep(-3.4, -3.1, v)) * sin(u * 260.0);
		slope.x += rib * 0.8;
		float hem = 1.0 - smoothstep(0.02, 0.06, abs(v + 2.3));
		col *= 1.0 - 0.4 * hem * (1.0 - strap);
	}
	// 雪迹：下雪时落在手套上的雪。手背、指节朝上的地方积一层雪粉和细小雪粒，掌心握着东西基本没有；
	// 化掉的地方布料吸了水，颜色发深、表面带一点湿光。积雪量 snow 和湿度 wet 跟枪上的积雪同步。
	vec2 bp = vec2(u * 7.0, v * 0.55) + vec2(seed_off, seed_off * 0.7);
	float patchy = vnoise(bp * 1.7) * 0.55 + vnoise(bp * 4.3) * 0.3 + vnoise(bp * 11.0) * 0.15;
	float flakes = smoothstep(0.86, 0.93, vnoise(vec2(u * 140.0, v * 11.0) + seed_off));
	float exposed = back * (part > 1.5 ? 0.6 : 1.0);
	float cover = smoothstep(0.8 - snow * 0.22, 0.98 - snow * 0.18, patchy) * exposed * 0.85;
	float dust = max(cover, flakes * exposed * smoothstep(0.05, 0.4, snow));
	dust = clamp(dust + palm * flakes * snow * 0.25, 0.0, 1.0);
	float sparkle = step(0.985, hash(floor(vec2(u * 900.0, v * 70.0)))) * dust;
	vec3 white = vec3(0.84, 0.88, 0.93) * (0.9 + 0.1 * patchy);
	col = mix(col, white, dust * 0.9);
	col += sparkle * 0.6;
	rough = mix(rough, 0.92, dust);
	slope += vec2(patchy - 0.5) * dust * 1.5;
	// 融雪浸湿：雪边缘一圈和化掉的地方颜色加深。
	float soak = smoothstep(0.35, 0.6, patchy) * (1.0 - dust) * clamp(wet + snow * 0.3, 0.0, 1.0) * (1.0 - palm * 0.5);
	col *= 1.0 - 0.35 * soak;
	rough = mix(rough, 0.3, soak * 0.8);
	ALBEDO = col * (1.0 - wet * 0.35);
	ROUGHNESS = mix(rough, 0.35, wet);
	METALLIC = 0.0;
	SPECULAR = 0.42;
	NORMAL_MAP = normalize(vec3(-slope * 0.12, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	// 织物边缘的一点绒光。
	RIM = 0.15 * (1.0 - palm);
	RIM_TINT = 0.6;
}

