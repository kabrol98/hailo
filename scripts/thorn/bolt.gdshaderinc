// The hull every bolt is traced in, and how large a bolt is drawn: shared by
// plasma.gdshader, arc.gdshader and pod.gdshader. The mesh (shot.gd, "bolt") is only loose, and
// its far side is drawn so that the eye may be inside it. Everything seen is traced
// in head radii: the head sits at the origin and flies down -Z.
// x: length of the tail in head radii, y: seed, z: 1 for a seed pod, which is only ever seen far off
instance uniform vec3 form = vec3(12.0, 0.0, 0.0);
// Where it was fired. The tail never reaches back past it, and the film spreads
// out of the heart over the first metre.
instance uniform vec3 origin;
// A far head is drawn larger than it is, on its way to this many pixels across,
// but never all the way: a bolt that comes at you has to be seen to grow.
uniform float least = 16.0;
// How much of its light shows in the air (shot.gd)
uniform float haze = 1.0;

varying vec3 at;
varying flat vec3 eye;
// x: tail in head radii, y: size of a pixel in head radii, z: how far the light
// in the air goes
varying flat vec3 reach;
varying flat float swell;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float unit = length(MODEL_MATRIX[0].xyz);
	float pixel = 2.0*distance(centre,CAMERA_POSITION_WORLD)/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
	float want = 0.5*least*(1.0+1.8*form.z)*pixel/unit;
	swell = clamp(pow(max(want,1.0),mix(0.62,1.0,form.z)),1.0,3.6);
	float flown = distance(centre,origin);
	swell *= mix(0.35,1.0,max(smoothstep(-0.1,1.1,flown),form.z));
	float tail = clamp(flown/(unit*swell),0.6,form.x);
	float grain = pixel/(unit*swell);
	float span = mix(2.3,3.6,smoothstep(0.03,0.10,grain));
	// in your face there is no air round it to see, and the hull fills the screen
	span *= mix(0.72,1.0,max(smoothstep(0.003,0.015,grain),form.z));
	// the front of the hull is a ball round the light. Behind it, z is only the
	// number of the ring
	if (VERTEX.z > 0.0) {
		float ring = VERTEX.z;
		float r = max(0.87*span,1.6);
		float z = 0.5*span;
		if (ring > 1.5) { r = max(0.45*span,1.6); z = 0.9*span; }
		if (ring > 2.5) { r = 1.35; z = max(tail+1.0,0.95*span); }
		if (ring > 3.5) { r = 0.0; z += 0.03; }
		VERTEX = vec3(VERTEX.xy*r,z);
	} else {
		VERTEX *= vec3(vec2(max(span,1.6)),span);
	}
	at = VERTEX;
	VERTEX *= swell;
	eye = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.0)).xyz/swell;
	reach = vec3(tail,grain,span);
}
