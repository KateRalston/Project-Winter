shader_type spatial;
uniform sampler2D pavement : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D powder : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool walkway;
varying vec2 world;
varying vec2 local_m;
varying vec2 half_size;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
	local_m = VERTEX.xz;
	half_size = abs(VERTEX.xz);
}
float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.103,.0973));
	q += dot(q,q.yzx + 33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2d(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.0),f.x),f.y);
}
void fragment() {
	bool east=half_size.x>half_size.y;
	vec2 p=east?local_m.yx:local_m;
	float half_w=min(half_size.x,half_size.y);
	float footprint=length(fwidth(world));
	float detail=mix(noise2d(world*21.0),.5,smoothstep(.012,.055,footprint));
	float patchy=noise2d(world*.63)*.55+noise2d(world*3.7)*.3+detail*.15;
	float rim=1.0-smoothstep(.0,walkway?.55:1.32,half_w-abs(p.x));
	float lane=abs(p.x+.095*sin(p.y*.38)+.08*(patchy-.5));
	float track=min(abs(lane-1.7),abs(lane-3.3));
	if(half_w<3.0){track=abs(lane-.82);}
	float rut=walkway?0.0:1.0-smoothstep(.07,.24,track+patchy*.09);
	float snow=smoothstep(.32,.78,patchy+rim*.46-rut*.47+(walkway?.1:.0));
	// 车辙被压实、化了又冻上，是最亮最滑的冰；别处零星的冰斑
	float ice=smoothstep(.24,.58,patchy+rut*.42)*(1.0-snow);
	vec2 uv=world/(walkway?2.0:4.0);
	vec3 base=texture(pavement,uv).rgb;
	float joint=abs(fract(p.y/1.5+.5)-.5)*1.5;
	if(walkway){base*=1.0-.32*(1.0-smoothstep(.004,.012+min(.03,footprint),joint))*(1.0-smoothstep(.015,.09,footprint));}
	base=mix(base,vec3(.075,.104,.125),rut*.64);
	ALBEDO=mix(base,vec3(.69,.77,.85)*(.82+patchy*.23),snow);
	float glaze=ice*(.75+.25*noise2d(world*1.43));
	ROUGHNESS=mix(.86,.035,pow(glaze,.67));
	SPECULAR=mix(.26,.60,glaze);
	NORMAL_MAP=mix(texture(relief,uv).rgb,texture(powder,world*.54).rgb,snow);
	// 冰面几乎是平的（凹凸太大反射会碎掉）
	NORMAL_MAP_DEPTH=mix(.82,.07,ice)*(1.0-.7*smoothstep(.02,.14,footprint));
}

