// The colour of whatever is alive in the walls, by place: the Hulk's ribs,
// seams and veins are green over the hatchery's pools, violet round the spine,
// pale in the cleft, and only burn near the heart (hulk.gd PLACES).
uniform int place_count = 0;
uniform vec4 places[6];       // x, z, how far it holds, how far it reaches
uniform vec3 place_glow[6];

vec3 place_light(vec2 p, vec3 elsewhere) {
	vec3 c = elsewhere;
	for (int i = 0; i < place_count; i++) {
		c = mix(place_glow[i], c, smoothstep(places[i].z, places[i].w, distance(p, places[i].xy)));
	}
	return c;
}
