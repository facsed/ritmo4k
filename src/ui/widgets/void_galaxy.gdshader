shader_type canvas_item;
render_mode unshaded;

// Ombre d'inchiostro, luce fredda diffusa e nucleo caldo dietro il testo.
void fragment() {
	vec2 art_uv = UV;
	#include "res://src/ui/widgets/art_sampling.gdshaderinc"
	float light = dot(art_color.rgb, vec3(0.30, 0.47, 0.23));
	vec3 ink = vec3(0.008, 0.014, 0.036);
	vec3 blue = vec3(0.20, 0.28, 0.46);
	vec3 champagne = vec3(0.52, 0.43, 0.36);
	vec3 tint = mix(blue, champagne, smoothstep(0.46, 0.94, light));
	COLOR.rgb = ink + light * tint * 0.78;
}
