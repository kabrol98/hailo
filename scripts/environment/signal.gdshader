shader_type spatial;
uniform vec3 phosphor : source_color = vec3(0.4, 0.9, 0.8);
varying vec2 point;
varying float face;
varying float channel;

void vertex() {
	point = vec2(-VERTEX.x, VERTEX.y);
	face = -NORMAL.z;
	channel = mod(floor(MODEL_MATRIX[3].x),3.0);
}

float trace(float gap, float width, float blur) {
	return 1.0 - smoothstep(width-blur, width+blur, abs(gap));
}

void fragment() {
	vec2 p = point * vec2(1.6,1.0);
	float aa = max(0.002, fwidth(p.x)*0.66);
	float screen = step(0.9,face) * (1.0-smoothstep(0.424-aa,0.424+aa,max(abs(p.x)*0.59,abs(p.y))));
	vec2 q = p - vec2(-0.115,0.0);
	float mask = 1.0-smoothstep(0.34-aa,0.34+aa,max(abs(q.x)*0.64,abs(q.y)));
	vec2 grid = abs(fract(q*8.0 + 0.5)-0.5);
	float light = trace(min(grid.x,grid.y),0.02,aa*8.0) * 0.139 * mask;
	if (channel < 0.5) {
		// Direction finder and its paired returns.
		float radial = length(q);
		light += trace(radial-0.307,0.005,aa) + trace(radial-0.152,0.004,aa)*0.56;
		light += trace(dot(q, vec2(0.728,-0.68)),0.006,aa)*step(0.0,q.x)*step(radial,0.315);
		light += trace(length(q-vec2(-0.18,0.07)),0.017,aa) + trace(length(q-vec2(0.16,0.13)),0.013,aa);
	} else if (channel < 1.5) {
		float band = floor(q.x*21.0);
		float h = 0.24+0.22*cos(band*0.439+0.21)*sin(band*1.282)+0.11*cos(band*0.61);
		light += mask * step(q.y+0.33,h) * step(0.22,fract(q.x*21.0)) * 0.73;
	} else {
		float y = sin(q.x*18.5)*0.045 + 0.23*sin(47.0*q.x)*exp(-23.0*q.x*q.x);
		light += trace(q.y-y,0.009,aa*1.84)*mask;
	}
	vec2 readout = p - vec2(0.564,0.0);
	light += trace(readout.x,0.082,aa)*trace(readout.y-0.282,0.029,aa)*0.72;
	light += trace(readout.x,0.071,aa)*trace(readout.y+0.011,0.149,aa)*step(0.62,fract(p.y*18.0))*0.46;
	ALBEDO = vec3(0.021,0.036,0.04);
	METALLIC = 0.34;
	ROUGHNESS = 0.31;
	EMISSION = screen * phosphor * (0.036 + 1.19*light*(1.0-smoothstep(0.011,0.048,aa)));
}
