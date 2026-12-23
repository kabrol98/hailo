shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// Where a shell of Rime's is about to land. Hoarfrost takes the ground from
// the rim of the blast inward, and closes over the middle as the shell lands.
// x: 0..1 of the flight, and on to 2 as what is left melts, y: the flicker, z: seed
instance uniform vec3 state;
instance uniform float radius = 3.5;
uniform sampler2D fern : repeat_enable, filter_linear_mipmap;
uniform sampler2D rime : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 pos;
#include "res://scripts/thorn/film.gdshaderinc"

void vertex() {
	pos = VERTEX.xz;
	VERTEX = pulled(VERTEX+MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD)-MODEL_MATRIX[3].xyz;
}

void fragment() {
	float d = length(pos);
	vec4 patches = texture(rime,pos*0.13+state.z);
	vec4 grain = texture(rime,pos*0.57-state.z);
	float reach = radius+0.16*(patches.b-0.5)+0.10*(grain.b-0.5);
	float into = reach-d;
	if (into < 0.0) { discard; }
	// needles: the ridges of the texture wrapped round the centre, bent out of
	// line by the ground. The level is fixed so the wrap leaves no seam.
	float lod = clamp(log2(max(fwidth(d)*150.0,1.0)),0.0,5.0);
	float a = atan(pos.y,pos.x)/6.2832+0.035*(patches.b-0.5)*into;
	vec4 long_ones = textureLod(fern,vec2(a*2.0+state.z,d*0.09),lod);
	vec4 short_ones = textureLod(fern,vec2(a*7.0+state.z,d*0.37),lod);
	float needle = clamp(1.4*(long_ones.b-0.32)+0.8*(short_ones.b-0.40),0.0,1.0);
	float grown = radius*(0.16+0.95*min(state.x,1.0));
	float front = grown*(0.55+0.75*needle+0.35*(patches.b-0.5))-into;
	float cover = smoothstep(0.0,0.45,front);
	float feather = cover*smoothstep(0.20,0.62,needle+0.45*(grain.b-0.45));
	float tip = smoothstep(0.0,0.05,front)*(1.0-smoothstep(0.05,0.40,front));
	// the rim is the edge of the blast itself, and never fades until the blast. Far
	// off, or on a face seen edge on, it stays two pixels wide
	float thin = 2.0*fwidth(d);
	float line = smoothstep(0.0,min(0.06,0.5*thin+0.01),into)*(1.0-smoothstep(max(0.13,thin),max(0.22+0.20*needle,1.6*thin),into));
	float spent = max(state.x-1.0,0.0);
	line *= 1.0-step(1e-4,spent);
	// a trench of deep blue ice inside it, which is what shows on snow
	float trench = smoothstep(0.08,0.16,into)*(1.0-smoothstep(0.16+0.42*needle,0.40+1.05*needle,into+0.22*(grain.b-0.5)));
	float cracks = smoothstep(0.42,0.60,short_ones.b+0.5*(grain.a-0.4));
	float shine = 0.5+0.5*state.y;
	vec3 blue = vec3(0.020,0.34,0.95);
	NORMAL = normalize(NORMAL+(VIEW_MATRIX*vec4((grain.r-0.5)*1.4,0.0,(grain.g-0.5)*1.4,0.0)).xyz);
	ALBEDO = mix(vec3(0.03,0.10,0.19),vec3(0.42,0.60,0.70),feather*(0.55+0.45*needle));
	ALBEDO = mix(ALBEDO,mix(vec3(0.001,0.030,0.17),vec3(0.05,0.20,0.42),cracks),max(trench*(1.0-0.45*feather),line));
	EMISSION = blue*(max(line*(0.70+0.70*shine),trench*(0.05+0.10*shine)*(0.6+1.2*cracks))+tip*feather*0.35*(1.0-trench)+cover*0.03);
	ROUGHNESS = mix(0.16,0.6,feather);
	SPECULAR = 0.6;
	ALPHA = clamp(max(max(line,trench)*(0.86+0.14*shine),cover*0.34+feather*0.55),0.0,1.0);
	// after the blast no edge is left to read as a warning, and the rest goes to wet
	// patches and then to nothing
	float held = smoothstep(spent*1.25-0.35,spent*1.25,0.15+0.55*patches.b+0.45*needle-0.4*smoothstep(1.0,0.0,into));
	ALPHA *= mix(1.0,held*(1.0-spent),step(1e-4,spent));
	EMISSION *= mix(1.0,0.35*(1.0-spent),step(1e-4,spent));
	// broken up by the blast, so that its flash doesn't lie on it as on a mirror
	ROUGHNESS = mix(ROUGHNESS,0.75,step(1e-4,spent));
}
