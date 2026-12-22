shader_type spatial;

// Opaque, local metric mapping. Centre the service lane on the doors,
// regardless of the size or location of the station's floor slab.
uniform sampler2D plate : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patina : filter_linear_mipmap, repeat_enable;
uniform vec3 enamel : source_color = vec3(0.46, 0.50, 0.51);
uniform vec3 marking : source_color = vec3(0.98, 0.66, 0.20);
uniform bool exterior = false;
uniform bool field_worn = false;
uniform bool west_door = true;
uniform sampler2D tracks : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 residue : source_color = vec3(0.369, 0.242, 0.164);
uniform float slurry = 0.23;
uniform vec4 desk = vec4(0.0);
uniform vec4 stores = vec4(0.0);
varying vec2 pos;
varying vec2 half_size;
varying vec3 local_normal;
void vertex() {
	half_size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz)) * 0.5;
	pos = VERTEX.xz * half_size * 2.0;
	local_normal = NORMAL;
}

// Filter long thin markings when looking along the floor.
float stripe(float d, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(d));
}

// Falloff from the contact edge of a rectangular furnishing, in metres.
float footprint(vec4 bounds) {
	vec2 uv = abs(pos-bounds.xy) - bounds.zw;
	return step(0.01, bounds.z) * (1.0 - smoothstep(0.0,0.31,length(max(uv,vec2(0)))));
}

void fragment() {
	vec2 uv = pos * 0.5 + vec2(0.5, 0.0);
	vec4 tile = texture(plate, uv);
	float fine = texture(patina, pos * 0.68).r;
	float stain = texture(patina, pos * 0.116).r;
	float top = max(local_normal.y, 0.0);
	vec2 edge = half_size - abs(pos);
	float rim = min(edge.x, edge.y);
	float aa = max(0.001, fwidth(pos.x) * 0.6);
	float lane = abs(pos.x) - 1.2;
	float track = stripe(lane, 0.16, aa);
	float paint = stripe(lane - 0.112, 0.012, aa) + stripe(lane + 0.112, 0.028, aa);
	// Rubber tread with milled ribs, interrupted at each panel joint.
	float tread = stripe(fract(pos.y * 13.0) - 0.5, 0.23, max(0.02, fwidth(pos.y) * 8.0));
	tread *= stripe(lane, 0.071, aa) * (1.0 - smoothstep(0.015, 0.065, fwidth(pos.y)));
	if (exterior) {
		// The landing pad has its own painted guidance lines.
		paint = 0.0;
		track = 0.0;
		tread = 0.0;
	}
	float wear = smoothstep(0.28, 0.52, fine + (tile.b - 0.5) * 1.5);
	float metal = max(tile.a, track * 0.45);
	float panel = textureLod(patina, floor(uv) * 0.129, 2.0).r;
	vec3 body = enamel * (0.66 + 0.68 * panel);
	body *= mix(1.0, 0.52, smoothstep(1.0, 1.04, abs(pos.x)) * (exterior ? 0.0 : 1.0));
	body = mix(body, vec3(0.047, 0.061, 0.069), track * 0.95);
	body = mix(body, vec3(0.17, 0.20, 0.21), tread * 0.72);
	body = mix(body, marking, paint * wear);
	body = mix(body, vec3(0.15, 0.17, 0.18), tile.a);
	float shade = 0.66 + stain * 0.52 + (fine - 0.5) * 0.34;
	float cavity = smoothstep(0.08, 0.48, tile.b);
	ALBEDO = mix(vec3(0.06,0.07,0.08), body * tile.b * 2.0 * shade, top);
	ROUGHNESS = clamp(0.58 + 0.47 * (fine - 0.5) + 0.29 * (stain - 0.5) - metal * 0.22, 0.29, 0.87);
	METALLIC = 0.17 + metal * 0.6;
	AO = (0.44 + 0.56 * cavity) * mix(0.52, 1.0, smoothstep(0.0, 0.85, rim));
	AO_LIGHT_AFFECT = 0.6;
	vec2 relief = (tile.rg * 2.0 - 1.0) * top;
	if (field_worn) {
		// Transfer mud across the seams, from the front and through side doors.
		// The second pair turns in from two different sides of the room.
		vec2 front = vec2(pos.x, half_size.y - pos.y);
		vec2 side = vec2(pos.y * sign(pos.x), edge.x);
		vec2 sole = texture(tracks, front * 0.25 + vec2(0.5, 0.0)).rg;
		vec2 crossing = texture(tracks, side * 0.25 + vec2(0.5, 0.0)).rg;
		float open_side = float(west_door || pos.x > 0.0);
		sole = max(sole, crossing * open_side * 0.88);
		float abrasion = texture(patina, pos * vec2(0.048, 0.065)).r;
		float toe = length(front * vec2(1.36, 0.82));
		float drift = min(toe, length(side * vec2(1.46, 0.97)) + (1.0-open_side)*8.0);
		float drag = 1.0 - smoothstep(0.11, 2.97, drift);
		float edge_dust = 1.0 - smoothstep(0.24, 1.05, rim);
		// Hold the coarse stain together even when the grit mips out.
		float smudge = abrasion*0.78 + stain*0.18 + fine*0.04 - 0.5;
		float grit = smoothstep(-0.09, 0.125, smudge + drag*0.22 - 0.185) * drag;
		float film = (1.0-smoothstep(-0.017,0.019,smudge - 0.149*drag + 0.10))*drag;
		float dust = clamp(grit*0.65 + film*0.29 + edge_dust*(0.37 + smudge),0.0,0.96) * top;
		ALBEDO = mix(ALBEDO, residue * (0.61 + 0.66*smudge + tile.b*0.68), dust);
		ALBEDO = mix(ALBEDO, residue * (0.34 + tile.b*0.33 + max(slurry - 0.38, 0.0)*2.28), smoothstep(0.012, 0.447, sole.r)*top);
		float damp = max(film, smoothstep(0.014,0.324,sole.g));
		ROUGHNESS = mix(ROUGHNESS, slurry + (fine-0.5)*0.074, max(damp,dust));
		METALLIC *= 1.0 - max(sole.g, dust);
		relief *= 1.0 - 0.84*damp;
		float contact = max(footprint(desk),footprint(stores));
		AO *= 1.0 - contact * 0.84;
		ALBEDO *= 1.0 - contact * 0.33;
	}

	vec3 n = local_normal + vec3(relief.x, 0.0, relief.y);
	// Remove the box scale before rotating tangent detail to the camera.
	mat3 basis = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	NORMAL = normalize(mat3(VIEW_MATRIX) * basis * n);
}
