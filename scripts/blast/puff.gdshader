shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled, diffuse_lambert_wrap, vertex_lighting, fog_disabled;
// Fire, smoke and dust, which meet the ground.
#define SOFT
#include "res://scripts/blast/puff.gdshaderinc"
