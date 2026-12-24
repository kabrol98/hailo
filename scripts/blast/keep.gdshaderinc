// The tone mapper bleaches a colour pushed much past 1, and what burst is told by
// its colour. Everything a blast gives off goes through here: no channel past
// `keep`, and the others in proportion, so that the hue stays.
uniform float keep = 1.5;

// The engine lays its fog over all of a thin card alike, up to the hard edge where
// it is thrown away, so that a puff in the light of its own blast is a flat pale
// cutout. These take none: what stands `away` metres off in a haze this thick is
// that much fainter instead, and the haze behind it shows.
uniform float haze = 0.0;

float through(float away) {
	return exp(-haze*away);
}

vec3 kept(vec3 light) {
	return light*min(1.0,keep/max(max(light.r,light.g),max(light.b,1e-4)));
}
