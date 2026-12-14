shader_type spatial;

// Opaque, local metric mapping. Centre the service lane on the doors,
// regardless of the size or location of the station's floor slab.
uniform sampler2D plate : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patina : filter_linear_mipmap, repeat_enable;
uniform vec3 enamel : source_color = vec3(0.46, 0.50, 0.51);
uniform vec3 marking : source_color = vec3(0.98, 0.66, 0.20);
uniform bool exterior = false;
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
	vec3 n = local_normal + vec3(relief.x, 0.0, relief.y);
	// Remove the box scale before rotating tangent detail to the camera.
	mat3 basis = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	NORMAL = normalize(mat3(VIEW_MATRIX) * basis * n);
}
