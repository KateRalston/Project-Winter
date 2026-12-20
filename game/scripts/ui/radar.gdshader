shader_type canvas_item;
uniform vec2 center;
uniform vec2 east;
void fragment(){
	vec2 offset=UV*2.-1.;
	vec2 coord=center+vec2(dot(offset,east),dot(offset,vec2(-east.y,east.x)))*46.;
	vec3 col=texture(TEXTURE,(vec2(800.,1504.)+coord*4.)/vec2(2560.,2048.)).rgb;
	float r=length(offset);
	float ring=1.-smoothstep(.003,.012,abs(r-.5));
	COLOR=vec4(col*(1.-.26*smoothstep(.7,1.,r))+ring*.048,.96*(1.-smoothstep(.99,1.,r)));
}


