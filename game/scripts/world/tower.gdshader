shader_type spatial;
render_mode unshaded, fog_disabled;
uniform float gust;
uniform vec3 cladding : source_color;
uniform float variant;
// 天色由 atmosphere.gd 每帧写进全局参数：远景楼跟着昼夜和天气变，夜里不会白得发亮
global uniform vec3 far_sky;
global uniform float far_light;
global uniform float far_fog;
global uniform float far_wet;
varying vec3 pos;
varying vec3 face;
float hash(vec2 p){return fract(sin(dot(p,vec2(65.31,12.57)))*8437.2);}
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	face=abs(NORMAL);
}
void fragment(){
	float x=face.x>.5?pos.z:pos.x;
	vec2 cell=vec2(x/(variant<1.5?1.72:2.42),pos.y/3.45);
	vec2 pane=fract(cell);
	float rand=hash(floor(cell));
	vec2 aa=clamp(fwidth(cell)*.65,vec2(.001),vec2(.4));
	vec2 margin=vec2(variant<1.5?.046:.16,variant<.5?.12:.21);
	vec2 frame=smoothstep(margin-aa,margin+aa,min(pane,1.-pane));
	float glass=frame.x*frame.y;
	float fin=1.-smoothstep(.025,.09+aa.x,abs(fract(cell.x*.25)-.5));
	vec3 wall=cladding*(.92+.14*hash(vec2(floor(cell.x*.25),variant)));
	vec3 win=mix(vec3(.028,.043,.056),vec3(.14,.17,.19),rand*.63+.26*pane.y);
	vec3 col=mix(wall,win,glass)*(1.-fin*.33);
	col*=.8+.2*face.z;
	if(face.y>.5)col=vec3(.66,.7,.74);
	col*=far_light;
	// 零星亮着灯的窗（有人用发电机）：夜里也亮
	if(glass>.5 && rand>.987 && hash(floor(cell)+vec2(2.,7.))>.66)col=vec3(.97,.59,.22)*mix(1.,.55,far_light);
	float dist=length(VERTEX);
	float g=gust*far_wet;
	float fog=1.-exp(-dist*(far_fog+g*.013+smoothstep(.34,.86,g)*.085));
	fog*=1.-.29*smoothstep(10.,130.,pos.y)*(1.-smoothstep(.22,.64,g));
	ALBEDO=mix(col,far_sky,fog);
}
