shader_type canvas_item;

uniform float aspect = 1.77778;

void fragment() {
	// Un'unica tavola, senza giunzioni. Su tablet l'acqua prosegue sotto il lettore.
	float ratio = aspect * (941.0 / 1672.0);
	// In verticale si stringe sulla figura e la tavola sfuma nel buio prima del riflesso.
	float tall = step(aspect, 1.0);
	float span = mix(clamp(ratio, 0.86, 1.0), clamp(ratio * 1.83, 0.5, 1.0), tall);
	vec2 extent = vec2(span, span / ratio);
	vec2 uv = UV * extent + max(vec2(0.0), 1.0 - extent) * vec2(mix(0.47, 0.95, tall), mix(0.12, 0.0, tall));
	float edge = smoothstep(mix(0.90, 0.78, tall), mix(1.05, 1.0, tall), uv.y);
	uv.y = 1.0 - abs(1.0 - uv.y);
	vec2 art_uv = uv;
	#include "res://src/ui/widgets/art_sampling.gdshaderinc"
	vec3 rgb = art_color.rgb;
	float light = dot(rgb, vec3(0.2126,0.7152,0.0722));
	rgb = mix(vec3(light), rgb, 0.72);
	float menu = (1.0 - smoothstep(0.19, 0.46, UV.x)) * (1.0 - tall);
	rgb *= 1.0 - 0.38 * menu;
	// Lo spazio sotto il lettore non deve mostrare frammenti della figura.
	rgb *= 1.0 - 0.40 * smoothstep(0.72, 0.91, UV.y);
	rgb = mix(rgb, vec3(0.014,0.019,0.048), smoothstep(0.85, 0.975, UV.y));
	COLOR = vec4(mix(rgb, vec3(0.014,0.019,0.048), edge * mix(0.88, 1.0, tall)), 1.0);
}
