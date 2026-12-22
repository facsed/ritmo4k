shader_type canvas_item;
render_mode unshaded;

// Tavola della home. Il rettangolo copre tutto lo schermo; `origin` ed `extent` dicono dove cade
// la tavola (in frazioni dello schermo, da HomeComposition).
uniform vec2 origin = vec2(0.0);
uniform vec2 extent = vec2(1.0);
uniform vec2 fade = vec2(0.85, 1.05);
uniform float shade_x = 0.3;
uniform vec3 night = vec3(0.04);

void fragment() {
	vec2 uv = (UV - origin) / extent;
	// Fuori dai lati la scena prosegue a specchio e si spegne: nessun bordo netto.
	float outside = max(-uv.x, uv.x - 1.0);
	uv.x = 1.0 - abs(1.0 - abs(uv.x));
	uv.y = clamp(uv.y, 0.001, 0.999);
	vec2 art_uv = uv;
	#include "res://src/ui/widgets/art_sampling.gdshaderinc"
	vec3 rgb = art_color.rgb;
	rgb = mix(rgb, night, 0.92 * smoothstep(-0.03, 0.09, outside));
	// Velatura dietro il menu: i testi restano leggibili su ciocche e nebulose chiare.
	if (shade_x > 0.0) {
		rgb = mix(rgb, night, 0.42 * (1.0 - smoothstep(shade_x * 0.72, shade_x * 1.12, UV.x)));
	}
	COLOR = vec4(mix(rgb, night, smoothstep(fade.x, fade.y, UV.y)), COLOR.a);
}
