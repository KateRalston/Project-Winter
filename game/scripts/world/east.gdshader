shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
void fragment(){
	float h=1.-UV.y;
	float x=abs(UV.x-.5);
	float core=exp(-x*x*2900.);
	float halo=exp(-x*x*110.);
	float cloud=exp(-x*x*19.)*exp(-h*3.);
	float fade=smoothstep(.015,.14,h)*(1.-smoothstep(.46,.98,h));
	ALBEDO=mix(vec3(.004,.13,1.45),vec3(.04,1.3,4.5),core);
	ALPHA=fade*min(.96,.69*core+.49*halo+.22*cloud);
}

