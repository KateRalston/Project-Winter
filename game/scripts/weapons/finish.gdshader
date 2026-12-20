shader_type spatial;
uniform vec3 paint : source_color;
uniform float sheen;
uniform float rough;
uniform float snow;
uniform float wet;
uniform float deposit;
varying vec3 local;
varying vec3 n;
float hash(vec3 p){
	p=fract(p*.1031);
	p+=dot(p,p.zyx+31.32);
	return fract((p.x+p.y)*p.z);
}
float grain(vec3 p){
	vec3 a=floor(p), b=fract(p);
	b=b*b*(3.0-2.0*b);
	vec2 d=vec2(0,1);
	return mix(mix(mix(hash(a),hash(a+d.yxx),b.x),mix(hash(a+d.xyx),hash(a+d.yyx),b.x),b.y),
		mix(mix(hash(a+d.xxy),hash(a+d.yxy),b.x),mix(hash(a+d.xyy),hash(a+1.),b.x),b.y),b.z);
}
void vertex(){
	local=VERTEX;
	n=NORMAL;
}
void fragment(){
	vec3 p=local+vec3(.37,12.41,6.37);
	float coarse=grain(p*1.38);
	float dust=grain(p*6.1);
	float detail=mix(grain(p*27.),.5,smoothstep(.02,.12,length(fwidth(p))));
	float streak=grain(p*vec3(32.,19.,1.5));
	float slope=max(max(abs(n.x),abs(n.y)),abs(n.z));
	float bevel=1.-smoothstep(.77,.995,slope);
	float wear=bevel*(.18+.65*dust)+smoothstep(.78,.94,streak)*.21+smoothstep(.74,.98,dust)*.08;
	vec3 base=mix(paint*(.71+.37*coarse+.18*detail),vec3(.32,.35,.37),wear);
	float grain_mix=coarse*.52+dust*.32+detail*.16;
	float up=smoothstep(.19,.99,n.y);
	float mask=smoothstep(.86,.99,grain_mix+snow*.82*deposit-(1.-up)*.39)*smoothstep(.0,.15,snow)*up;
	ALBEDO=mix(base,vec3(.68,.76,.86)*(.72+.43*detail),mask);
	METALLIC=mix(sheen,0.,mask);
	ROUGHNESS=mix(clamp(rough+.21*(dust-.5)-wear*.19-wet*.18,.22,.86),.84,mask);
	NORMAL_MAP=vec3(.5+(detail-.5)*.21,.5+(dust-.5)*.17,1.);
	NORMAL_MAP_DEPTH=.26+mask*.74;
}
