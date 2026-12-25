shader_type canvas_item;

// Spettro del lettore: tutte le barre in un solo riquadro. MusicPlayerCard aggiorna solo i livelli.
const int BANDS = 32;
uniform float levels[32];
uniform vec2 box = vec2(100.0, 37.0);  // misura del riquadro
uniform float count = 16.0;            // barre
uniform float unit = 1.0;
uniform float cursor = 0.0;            // posizione nel brano (px)
uniform float fade = 1.0;
uniform vec4 played;
uniform vec4 ahead;

void fragment() {
	vec2 p = UV * box;
	float t = (floor(UV.x * count) + 0.5) / count;
	float band = t * float(BANDS - 1);
	int k = min(int(band), BANDS - 2);
	float tall = (2.0 + 33.0 * mix(levels[k], levels[k + 1], band - float(k))) * unit;
	float middle = t * box.x;
	// Bordi morbidi un pixel dello schermo, come le linee smussate.
	float px = max(fwidth(p.y), 0.001);
	float inside = clamp((1.5 * unit - abs(p.x - middle)) / px + 0.5, 0.0, 1.0);
	inside *= clamp((p.y - (box.y - unit - tall)) / px + 0.5, 0.0, 1.0);
	inside *= clamp((box.y - unit - p.y) / px + 0.5, 0.0, 1.0);
	vec4 ink = mix(played, ahead, smoothstep(cursor - fade, cursor + fade, middle));
	COLOR = vec4(ink.rgb, ink.a * inside * COLOR.a);
}
