shader_type spatial;
uniform sampler2D names : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 face;
varying vec2 plate;
varying float show;
varying vec2 pos;
void vertex() {
	float length_m = length(MODEL_MATRIX[0].xyz);
	face = vec2(VERTEX.x*length_m, VERTEX.y);
	plate = VERTEX.xy;
	show = step(0.91,NORMAL.z);
	pos = MODEL_MATRIX[3].xz;
}
void fragment() {
	float ink_id = round(COLOR.a*15.0);
	vec2 label = vec2(0.5 + face.x / 12.0, (ink_id+0.5-face.y)/16.0);
	float fade = 1.0-smoothstep(0.74,2.35,length(fwidth(face)));
	float ink = texture(names,label).r * show * fade;
	vec4 fleck = texture(grit,(face + pos)*vec2(0.43,0.13));
	float stain = texture(grit,face * vec2(0.14,0.074) + pos * 0.51).b;
	float chip = smoothstep(0.669,0.845,fleck.b + 0.29*fleck.a + 0.117*(stain-0.53));
	float edge = smoothstep(0.399-fwidth(plate.y)*0.46,0.434+fwidth(plate.y)*0.46,abs(plate.y));
	vec3 brass = vec3(0.41,0.266,0.127);
	vec3 enamel = mix(pow(COLOR.rgb,vec3(2.2)),brass,edge * 0.813);
	vec3 paint = COLOR.b < 0.55 ? vec3(0.805,0.729,0.548) : vec3(0.023,0.056,0.062);
	vec3 finish = mix(enamel,paint,ink) * (0.53+stain*0.732+fleck.b*0.253);
	ALBEDO = mix(finish,vec3(0.083,0.062,0.047),chip);
	METALLIC = 0.171 + 0.376 * max(edge,chip);
	ROUGHNESS = 0.298 + 0.21*stain + chip * 0.268;
	EMISSION = paint * ink * (mod(ink_id,3.0)<0.5 ? 0.168 : 0.013) * (1.0-chip);
}
