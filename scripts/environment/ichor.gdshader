shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Living blight spreads in branching capillaries across the dead plates.
// The pocket owns strength, including its fade on completion and reload.
uniform sampler2D cells : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color;
uniform float strength;
varying vec2 pos;

void vertex() {
	pos = VERTEX.xz;
}

void fragment() {
	float u = COLOR.r*2.0 - 1.0;
	vec4 cell = texture(cells,pos*0.268);
	float sweep = dot(pos,vec2(2.16,3.48));
	float axis = u + 0.227*sin(sweep*1.616) + 0.092*sin(4.257*sweep) + (cell.b-0.401)*0.513;
	float pulse = 0.5 + 0.5*sin(sweep-TIME*1.8);
	float fork = abs(axis + 0.436*sin(1.91*sweep+cell.r));
	float gradient = min(0.818,fwidth(axis));
	float thick = 0.184+cell.a*0.066;
	float vessel = 1.0-smoothstep(0.027,thick+gradient*0.61,abs(axis));
	float twig = 1.0-smoothstep(0.002,0.092+gradient*0.6,fork);
	float light = (vessel+twig*0.348)*thick/(thick+gradient*0.46);
	float flesh = 1.0-smoothstep(0.13,0.533+cell.b*0.446,abs(axis));
	vec3 rim = mix(vec3(0.031,0.002,0.022),vec3(0.117,0.028,0.104),cell.a)*flesh;
	ALBEDO = rim + tint*light*(0.421+1.073*pulse+cell.a*0.466);
	ALPHA = (1.0-smoothstep(0.474,1.0,abs(u)))*COLOR.a*strength*clamp(flesh+twig+0.096,0.0,1.0);
}
