shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }

// Distanza dal bordo arrotondato di un pulsante inclinato.
// La sfumatura esterna conserva il bagliore ma non la tavola di sfondo.
float key_mask(vec2 p, vec2 center, vec2 half_size, float radius) {
	vec2 d = p - center;
	d.x += 0.32 * d.y;
	vec2 q = abs(d) - half_size + vec2(radius);
	float edge = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
	return 1.0 - smoothstep(1.0, 9.0, edge);
}

void fragment() {
	vec2 art_uv = UV;
	#include "res://src/ui/widgets/art_sampling.gdshaderinc"
	COLOR = art_color * tint;
	vec2 p = UV * vec2(460.0, 452.0);
	float opacity;
	if (p.y < 206.0) {
		// Isola lettere, stelle e sottotitolo dai pigmenti scuri del ritaglio.
		float brightness = max(COLOR.r, max(COLOR.g, COLOR.b));
		float bounds = smoothstep(34.0, 56.0, p.y) * (1.0 - smoothstep(176.0, 196.0, p.y));
		bounds *= smoothstep(28.0, 39.0, p.x) * (1.0 - smoothstep(442.0, 455.0, p.x));
		opacity = bounds * smoothstep(0.16, 0.39, brightness);
	} else if (p.y < 305.0) {
		opacity = key_mask(p, vec2(235.0, 258.0), vec2(195.5, 40.5), 14.0);
	} else if (p.y < 376.0) {
		opacity = key_mask(p, vec2(222.0, 338.0), vec2(175.0, 29.0), 7.0);
	} else {
		opacity = key_mask(p, vec2(216.5, 413.0), vec2(169.5, 29.0), 7.0);
	}
	COLOR.a *= opacity;
}
