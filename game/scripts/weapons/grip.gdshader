shader_type spatial;
render_mode cull_disabled;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
	vec2 uv=vec2(p.z+p.y*.37-12.25,p.y+7.92);
	float inset=1.-smoothstep(.88,1.,length(uv/vec2(1.65,3.29)));
	vec2 cell=fract(vec2(uv.x+uv.y,uv.y-uv.x)*5.)-.5;
	float dots=(1.-smoothstep(.17,.45,length(cell)))*inset;
	ALBEDO=vec3(.021,.025,.027)*(.8+dots*.38+inset*.23);
	ROUGHNESS=.78+.1*dots;
}
