// What is drawn on the ground reaches higher than the terrain: a lake's ice, the
// Brood Mother's nest, grass. The film is seen through anything up to this many
// metres above it, by moving it along the line of sight, which leaves its picture
// where it was. So it also lies over the feet of what stands in it, no higher. With
// what shot.gd lifts it by, that is Shot.COVER.
uniform float over = 0.23;

vec3 pulled(vec3 world, vec3 camera) {
	float above = camera.y-world.y;
	return above > 0.05 ? mix(world,camera,min(over/above,0.6)) : world;
}
