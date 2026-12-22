shader_type canvas_item;
render_mode unshaded;

// Ombre d'inchiostro, luce diffusa e nucleo caldo dietro il testo, nelle tinte del tema.
uniform vec3 ink = vec3(0.008, 0.014, 0.036);
uniform vec3 mid_tint = vec3(0.20, 0.28, 0.46);
uniform vec3 core_tint = vec3(0.52, 0.43, 0.36);

void fragment() {
	vec2 art_uv = UV;
	#include "res://src/ui/widgets/art_sampling.gdshaderinc"
	float light = dot(art_color.rgb, vec3(0.30, 0.47, 0.23));
	vec3 tint = mix(mid_tint, core_tint, smoothstep(0.46, 0.94, light));
	COLOR.rgb = ink + light * tint * 0.78;
}
