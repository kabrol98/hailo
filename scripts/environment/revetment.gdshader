shader_type spatial;
// Woven blast-wall liners. The welds are 10 cm apart. Integrate the
// wire over the pixel footprint, including at glancing angles.
uniform sampler2D fill : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local;
varying vec3 world;
varying vec3 axis;
varying float seed;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	axis = abs(NORMAL);
	local = VERTEX;
	seed = fract(dot(MODEL_MATRIX[3].xz,vec2(0.371,0.129)));
}

vec2 weld(vec2 p, vec2 aa, float width) {
	vec2 d = abs(fract(p+0.5)-0.5);
	vec2 wire = 1.0-smoothstep(vec2(width)-aa,vec2(width)+aa,d);
	return mix(wire,vec2(2.0*width),smoothstep(0.185,0.65,aa));
}

void fragment() {
	vec2 plane = vec2(axis.z > 0.5 ? local.x : local.z,local.y);
	vec2 uv = (axis.y>0.5 ? world.xz : plane*vec2(0.57,0.83))+seed;
	vec4 canvas = texture(fill,uv);
	vec4 sand = texture(fill,world.xz*0.559);
	vec4 creases = texture(fill,uv*vec2(0.353,1.64));
	float fold = smoothstep(0.176,0.673,creases.b+0.172*canvas.a);
	float seam = 1.0-smoothstep(0.011,0.026,abs(abs(plane.x)-0.375));
	float rolled = smoothstep(0.374,0.484,abs(plane.y));
	vec2 grid = plane*vec2(10.0,14.0) + vec2(0.064*sin(7.0*plane.y+seed*9.1),0.023*sin(13.0*plane.x));
	vec2 aa = max(fwidth(grid)*0.491,vec2(0.002));
	vec2 strands = weld(grid,aa,0.031);
	vec2 cast = weld(grid-vec2(0.032,-0.063),aa,0.044);
	float shadow = max(cast.x,cast.y);
	float steel = max(strands.x,strands.y);
	float grime = 1.0-smoothstep(-0.536,-0.197,plane.y);
	vec3 khaki = mix(vec3(0.144,0.114,0.078),vec3(0.329,0.246,0.137),seed);
	vec3 liner = khaki*(0.321+0.616*fold+0.514*canvas.b)*(1.0-0.348*grime);
	liner *= 1.0-seam*0.438-rolled*0.191;
	vec3 clip = mix(vec3(0.069,0.057,0.038),vec3(0.316,0.309,0.259),canvas.b);
	vec3 basket = mix(liner*(1.0-0.412*shadow),clip,steel);
	vec3 gravel = mix(vec3(0.043,0.032,0.032),vec3(0.314,0.239,0.161),smoothstep(0.165,0.73,sand.b));
	ALBEDO = mix(basket,gravel,axis.y);
	METALLIC = (1.0-axis.y)*steel*0.826;
	ROUGHNESS = 0.819-METALLIC*0.521;
	vec2 slope = mix((canvas.rg-0.5)*0.279+(creases.rg-0.5)*0.371,(sand.rg-0.5)*0.732,axis.y);
	NORMAL_MAP = vec3(0.5+slope*0.5,1.0);
}
