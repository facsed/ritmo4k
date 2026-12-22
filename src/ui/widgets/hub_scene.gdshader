shader_type canvas_item;
render_mode unshaded;

// Tavola della home. Il rettangolo copre tutto lo schermo; `origin` ed `extent` dicono dove cade
// la tavola (in frazioni dello schermo, da HomeComposition).
uniform vec2 origin = vec2(0.0);
uniform vec2 extent = vec2(1.0);
uniform vec2 fade = vec2(0.85, 1.05);
uniform float shade_x = 0.3;
uniform vec3 night = vec3(0.04);

// Movimento: tutto a zero quando le animazioni sono spente. Il tempo arriva da HubBackdrop.
uniform float motion : hint_range(0.0, 1.0) = 0.0;
uniform float clock = 0.0;
uniform vec2 look = vec2(0.0);  // mouse o inclinazione del telefono, da -1 a 1
uniform float beat = 0.0;       // colpo dei bassi, da 0 a 1
uniform vec3 glow = vec3(0.7, 0.6, 1.0);

// Zona morbida attorno a un punto della tavola: 1 al centro, 0 sul bordo.
float zone(vec2 p, vec2 centre, vec2 radius) {
	return smoothstep(1.0, 0.0, length((p - centre) / radius));
}

// Dove leggere la tavola: inquadratura che respira, profondità, capelli, catene, cristallo.
vec2 moved(vec2 p) {
	vec2 focus = vec2(0.61, 0.45);
	float zoom = 1.045 + 0.006 * sin(clock * 0.42) + 0.010 * beat;
	vec2 q = focus + (p - focus) / mix(1.0, zoom, motion);

	float body = zone(q, vec2(0.62, 0.52), vec2(0.34, 0.75));
	float left_hand = zone(q, vec2(0.31, 0.58), vec2(0.17, 0.30));
	float right_hand = zone(q, vec2(0.92, 0.62), vec2(0.15, 0.32));
	float hands = max(left_hand, right_hand);
	vec2 d = look * (0.004 + 0.006 * body + 0.010 * hands);
	d += vec2(sin(clock * 0.23), cos(clock * 0.31)) * vec2(0.0045, 0.0035);

	// Respiro del corpo e mani sospese, fuori fase tra loro.
	d.y += 0.0030 * body * sin(clock * 1.25);
	d.y += 0.0060 * left_hand * sin(clock * 0.95 + 0.8);
	d.y += 0.0060 * right_hand * sin(clock * 0.95 + 2.6);

	// Ciocche: un'onda che corre verso le punte.
	float locks = zone(q, vec2(0.16, 0.86), vec2(0.36, 0.40)) + zone(q, vec2(0.95, 0.82), vec2(0.24, 0.42));
	float sides = zone(q, vec2(0.44, 0.50), vec2(0.09, 0.28)) + zone(q, vec2(0.79, 0.50), vec2(0.09, 0.30));
	float wave = sin(clock * 1.5 - q.x * 13.0 + q.y * 8.0) + 0.5 * sin(clock * 2.3 + q.x * 21.0);
	d += vec2(0.0035, 0.0085) * locks * wave;
	d += vec2(0.0038, 0.0012) * sides * sin(clock * 1.7 + q.y * 14.0);

	// Catene appese: oscillano di più in basso. Il cristallo galleggia.
	d.x += 0.0110 * zone(q, vec2(0.355, 0.24), vec2(0.075, 0.27)) * sin(clock * 1.1 + q.y * 5.0);
	float gem = zone(q, vec2(0.845, 0.37), vec2(0.085, 0.17));
	d += vec2(0.0030 * cos(clock * 0.8), 0.0090 * sin(clock * 1.15)) * gem;
	return q - d * motion;
}

void fragment() {
	vec2 uv = moved((UV - origin) / extent);
	// Fuori dai lati la scena prosegue a specchio e si spegne: nessun bordo netto.
	float outside = max(-uv.x, uv.x - 1.0);
	uv.x = 1.0 - abs(1.0 - abs(uv.x));
	uv.y = clamp(uv.y, 0.001, 0.999);
	vec2 art_uv = uv;
	#include "res://src/ui/widgets/art_sampling.gdshaderinc"
	vec3 rgb = art_color.rgb;

	if (motion > 0.0) {
		float light = dot(rgb, vec3(0.30, 0.59, 0.11));
		// Nebulosa viva: solo sul cielo scuro, non su pelle e capelli.
		vec2 n = uv * vec2(5.0, 3.0);
		float cloud = sin(n.x + clock * 0.33 + 1.6 * sin(n.y * 1.3 - clock * 0.21)) * sin(n.y * 1.7 - clock * 0.27 + 1.3 * sin(n.x * 0.8 + clock * 0.17));
		// Al quadrato la tinta è più satura: il cielo si colora senza ingrigire.
		rgb += glow * glow * motion * (0.06 * beat + 0.13 * max(cloud, 0.0)) * (1.0 - smoothstep(0.10, 0.42, light));
		// Fiore, cristallo e occhi si accendono; i bassi li spingono.
		float gem = zone(uv, vec2(0.845, 0.37), vec2(0.075, 0.15)) * (0.5 + 0.5 * sin(clock * 1.9));
		float flower = zone(uv, vec2(0.523, 0.70), vec2(0.07, 0.12)) * (0.5 + 0.5 * sin(clock * 1.4 + 1.0));
		float eyes = zone(uv, vec2(0.557, 0.485), vec2(0.028, 0.05)) + zone(uv, vec2(0.675, 0.515), vec2(0.028, 0.05));
		rgb *= 1.0 + motion * (0.22 * (gem + flower) + 0.30 * beat * (gem + flower) + eyes * (0.10 + 0.10 * sin(clock * 2.2)));
		// Riflesso che attraversa la scena ogni nove secondi.
		float band = (uv.x + uv.y * 0.35 - fract(clock / 9.0) * 2.6 + 0.4) / 0.09;
		rgb += rgb * glow * motion * 0.30 * (1.0 - 0.75 * light) * exp(-band * band);
	}

	rgb = mix(rgb, night, 0.92 * smoothstep(-0.03, 0.09, outside));
	// Velatura dietro il menu: i testi restano leggibili su ciocche e nebulose chiare.
	if (shade_x > 0.0) {
		rgb = mix(rgb, night, 0.42 * (1.0 - smoothstep(shade_x * 0.72, shade_x * 1.12, UV.x)));
	}
	rgb = mix(rgb, night, smoothstep(fade.x, fade.y, UV.y));
	// Il colpo dei bassi illumina i bordi dello schermo.
	vec2 edge = abs(UV - 0.5) * 2.0;
	rgb += glow * motion * beat * 0.12 * smoothstep(0.55, 1.0, max(edge.x, edge.y));
	COLOR = vec4(rgb, COLOR.a);
}
