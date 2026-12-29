// Sastrugi across the ice shelf, with a scoured blue crust in the hollows.
#include "res://scripts/environment/shore.gdshaderinc"
// Each entry holds the start in XZ, a unit axis, length and odometer.
uniform int road_count = 0;
uniform vec4 road[28];
uniform vec2 span[28];
// Zones: bare rock's tone, and how much rime and blown snow clings to it.
uniform vec3 rock_tone = vec3(1.0);
uniform float rime = 0.0;

void ground_finish(vec3 world, vec3 geom, vec2 paint, vec2 layers, inout vec3 base, inout vec3 relief, inout float rough) {
	vec2 p = world.xz;
	vec2 d = spindrift(p);
	vec4 drift = wind_slab(p,d);
	vec4 crystals = texture(powder, p * 0.567 - d * 0.086);
	vec4 frost = texture(brine, (p + d) * 0.137);
	float wall = 1.0 - smoothstep(0.57,0.89,geom.y);
	float scrub = smoothstep(0.08,0.99,paint.y + d.x * 0.35);
	float pressed = smoothstep(0.1,0.93,paint.x + 0.24 * d.y);
	float bank = smoothstep(-0.24,0.37,d.x - dot(geom.xz,WIND) * 1.21 + 0.2 * (drift.b - 0.5));
	float hard = max(scrub,pressed * 0.83 + 0.13 * bank);
	vec3 blue = vec3(0.23,0.371,0.472);
	vec3 powder_color = mix(vec3(0.59,0.68,0.763),vec3(0.913,0.943,0.96),bank);
	float value = 0.76 + 0.46 * drift.b + (crystals.b - 0.5) * 0.31;
	powder_color *= value;
	vec3 pressed_color = mix(vec3(0.41,0.53,0.623),blue, scrub * 0.83);
	pressed_color *= 0.81 + crystals.b * 0.32 + 0.31 * frost.a;
	vec3 snow = mix(powder_color,pressed_color,hard);
	base = mix(base,snow,(1.0 - wall) * (0.63 + 0.18 * scrub));
	base *= 1.0 + (drift.b - 0.5) * (0.26 - hard * 0.21);
	if (rime > 0.0 && wall > 0.0) {
		base *= mix(vec3(1.0),rock_tone,wall);
		// blown snow lodges along the bedding and in the hollows
		vec4 seam = texture(powder,vec2(world.x + world.z,world.y * 1.5 + 0.31 * world.x) * 0.027);
		vec4 fleck = texture(powder,vec2(world.x - world.z,world.y * 1.6) * 0.11);
		float lodged = smoothstep(0.5,0.74,seam.b * 0.5 + fleck.b * 0.48 + (geom.y - 0.35) * 0.55);
		base = mix(base,powder_color * 0.93,lodged * wall * rime);
		rough = mix(rough,0.9,lodged * wall * rime);
	}
	vec2 slope = WIND * (drift.r-0.5) + ACROSS * (drift.g-0.5);
	relief.xy *= mix(0.48,0.94,wall);
	relief.xy += (slope * (1.37 - hard) + (crystals.rg-0.5) * 0.54) * (1.0 - wall);
	relief.xy += (frost.rg - 0.5) * scrub * 0.46;
	rough = mix(mix(0.94,0.74,drift.a), 0.56 - scrub * 0.17 + frost.a * 0.23, hard);

	float edge_lake = length((p - basin.xy) / basin.zw);
	float lip_ice = 1.0 - smoothstep(1.01,1.28,edge_lake + d.x * 0.098);
	// Remove the steep bank's own tilt where it meets the level ice.
	vec2 glacier_slope = vec2(0.0);
	shore(d,drift,crystals,lip_ice,base,glacier_slope,rough);
	relief = mix(relief,vec3(-geom.xz,1.0),lip_ice);
	relief.xy += glacier_slope * geom.y;

	scour(p,d,drift,base,rough);

	// Filter each cleat before the track as a whole shrinks to a pixel.
	// Take derivatives here, outside the nearest-segment search.
	float px = max(length(dFdx(p)),length(dFdy(p)));
	if (road_count > 0 && paint.x > 0.2 && geom.y > 0.78) {
		float near2 = 9.0;
		vec2 track = vec2(10.0);
		vec2 axis = WIND;
		for (int k = 0; k < road_count; ++k) {
			vec2 delta = p - road[k].xy;
			vec2 along = road[k].zw;
			float u = clamp(dot(delta,along),0.0,span[k].x);
			vec2 off = delta - along * u;
			if (dot(off,off) < near2) {
				near2 = dot(off,off);
				axis = along;
				track = vec2(dot(off,vec2(-axis.y,axis.x)),span[k].y + u);
			}
		}
		float drift_line = 0.065 * sin(track.y * 0.628) + 0.11 * sin(track.y * 0.31);
		float cross_track = track.x + drift_line + (crystals.b - 0.5) * 0.079;
		// The snowcat tread is 0.75 m wide with centres 2.30 m apart.
		float edge = abs(cross_track) - 1.15;
		float dist = abs(edge);
		float width = min(0.31,0.04 + px * 0.47);
		float wear = smoothstep(0.25,0.79,paint.x) * (1.0 - smoothstep(2.56,4.0,near2));
		// Old snow drifts over the grooves in intermittent streamers.
		wear *= clamp(0.88 + 0.46 * d.x - 0.46 * bank * drift.a,0.25,1.0);
		float lane = wear * (1.0 - smoothstep(0.34 - width,0.39 + width,dist));
		float lip = wear * (1.0 - smoothstep(0.014,0.101 + width,abs(dist - 0.419)));
		float phase = (track.y + 0.17 * abs(edge) + d.y * 0.032) * 4.4;
		float cw = min(0.35,0.058 + px * 2.6);
		float fine = 1.0 - smoothstep(0.024,0.15,px);
		float cleat = mix(0.47,1.0 - smoothstep(0.12,0.18 + cw,abs(fract(phase)-0.5)),fine);
		base = mix(base,vec3(0.183,0.252,0.314) * (0.72 + 0.6 * crystals.b),lane * (0.53 + cleat * 0.39));
		base *= 1.0 + lip * 0.34;
		relief.xy += vec2(-axis.y,axis.x) * sign(edge * cross_track) * (lip * 0.37 - lane * smoothstep(0.26,0.39,dist) * 0.39);
		relief.xy += axis * sin(phase * TAU) * lane * fine * 0.24;
		rough = mix(rough, 0.38 + cleat * 0.16,lane);
	}
}
