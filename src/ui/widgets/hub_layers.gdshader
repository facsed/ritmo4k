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

// Tavola a livelli: ogni parte si muove per conto suo e si ricompone qui, in un solo passaggio.
// Le misure sono in punti della tavola, 1344 x 756; TEXTURE è il fondo.
uniform sampler2D details : filter_linear_mipmap;  // catena, cristallo, schegge, fiore
uniform sampler2D hair : filter_linear_mipmap;
uniform sampler2D body : filter_linear_mipmap;
uniform sampler2D hands : filter_linear_mipmap;
uniform sampler2D lids : filter_linear_mipmap;
uniform float blink = 0.0;  // 1 = occhi chiusi

const vec2 BOARD = vec2(1344.0, 756.0);

// Lettura di un livello ritagliato; fuori dal ritaglio è trasparente. Il livello di dettaglio è
// calcolato una volta sola: i salti tra una parte e l'altra non lasciano righe.
vec4 layer(sampler2D tex, vec2 p, vec2 from, vec2 extent_px, float lod) {
	p.x = BOARD.x - abs(BOARD.x - abs(p.x));
	p.y = clamp(p.y, 0.5, BOARD.y - 0.5);
	vec2 uv = (p - from) / extent_px;
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	vec4 c = textureLod(tex, uv, lod);
	c.a *= inside.x * inside.y;
	return c;
}

vec2 turn(vec2 p, vec2 pivot, float angle) {
	vec2 d = p - pivot;
	return pivot + vec2(d.x + angle * d.y, d.y - angle * d.x);
}

vec3 over(vec3 under, vec4 c) {
	return mix(under, c.rgb, c.a);
}

// La testa gira sul collo; `amount` dice quanto un punto le appartiene.
vec2 head(vec2 p, float amount) {
	float angle = 0.013 * sin(clock * 0.6) + 0.007 * sin(clock * 0.37 + 1.0) + 0.016 * look.x;
	vec2 moved = turn(p, vec2(805.0, 560.0), angle) - vec2(9.0, 7.0) * look;
	moved.y -= 2.5 * sin(clock * 1.25 - 0.6);
	return mix(p, moved, amount);
}

void fragment() {
	vec2 at = (UV - origin) / extent;
	float outside = max(-at.x, at.x - 1.0);
	vec2 p = at * BOARD;
	float lod = max(0.0, log2(max(length(dFdx(p)), length(dFdy(p))) * 2.0) - 0.5);

	// Inquadratura che respira: serve anche a tenere i bordi dei livelli fuori dallo schermo.
	vec2 focus = vec2(820.0, 340.0);
	p = focus + (p - focus) / mix(1.0, 1.055 + 0.007 * sin(clock * 0.42) + 0.012 * beat, motion);
	vec2 drift = vec2(6.0, 2.5) * vec2(sin(clock * 0.23), cos(clock * 0.31));

	// Fondo.
	vec2 far = p - motion * (look * vec2(5.0, 3.0) + drift);
	vec2 far_uv = vec2(1.0 - abs(1.0 - abs(far.x / BOARD.x)), clamp(far.y / BOARD.y, 0.001, 0.999));
	vec3 rgb = textureLod(TEXTURE, far_uv, lod).rgb;
	float light = dot(rgb, vec3(0.30, 0.59, 0.11));
	vec2 n = far / BOARD * vec2(5.0, 3.0);
	float cloud = sin(n.x + clock * 0.33 + 1.6 * sin(n.y * 1.3 - clock * 0.21)) * sin(n.y * 1.7 - clock * 0.27 + 1.3 * sin(n.x * 0.8 + clock * 0.17));
	rgb += glow * glow * motion * (0.06 * beat + 0.13 * max(cloud, 0.0)) * (1.0 - smoothstep(0.10, 0.42, light));
	// La luna pulsa piano, di più sui bassi.
	float moon = zone(far, vec2(966.0, 122.0), vec2(330.0));
	rgb *= 1.0 + motion * moon * (0.08 + 0.08 * sin(clock * 0.8) + 0.30 * beat);

	// Dettagli sospesi: la catena oscilla dall'alto, il cristallo galleggia, le schegge vagano.
	vec2 d = p - motion * (look * vec2(11.0, 7.0) + drift);
	float gem = 0.0;
	if (d.x > 368.0 && d.x < 545.0 && d.y < 345.0) {
		d = turn(d, vec2(452.0, -30.0), motion * (0.050 * sin(clock * 1.1 - d.y * 0.005) + 0.030 * look.x));
	} else if (d.x > 1035.0 && d.x < 1225.0 && d.y > 175.0 && d.y < 385.0) {
		gem = 1.0;
		d = turn(d, vec2(1130.0, 280.0), motion * 0.070 * sin(clock * 0.75));
		d -= motion * vec2(4.0 * cos(clock * 0.8), 9.0 * sin(clock * 1.15));
	} else {
		d -= motion * vec2(6.0 * sin(clock * 0.5 + d.x * 0.006), 11.0 * sin(clock * 0.7 + d.x * 0.005 + d.y * 0.006));
	}
	vec4 c = layer(details, d, vec2(0.0), BOARD, lod);
	// Il fiore sta nella stessa immagine ma va davanti a tutto.
	bool bloom_spot = d.x > 610.0 && d.x < 805.0 && d.y > 432.0;
	c.a *= bloom_spot ? 0.0 : 1.0;
	c.rgb *= 1.0 + gem * motion * (0.25 + 0.25 * sin(clock * 1.9) + 0.70 * beat);
	rgb = over(rgb, c);
	if (gem > 0.0) {
		rgb += glow * glow * motion * zone(d, vec2(1132.0, 280.0), vec2(95.0)) * (0.06 + 0.05 * sin(clock * 1.9) + 0.22 * beat);
	}

	// Figura: respiro e sguardo in comune, poi ogni parte aggiunge il suo.
	vec2 torso = p - motion * (look * vec2(14.0, 9.0) + drift * 0.6 + vec2(0.0, 2.6 * sin(clock * 1.25)));

	// Capelli: la chioma segue la testa, le ciocche ondeggiano di più verso le punte.
	vec2 h = head(torso, motion * (1.0 - smoothstep(500.0, 640.0, torso.y)));
	float left = smoothstep(620.0, 90.0, h.x) * smoothstep(330.0, 470.0, h.y);
	float right = smoothstep(1010.0, 1330.0, h.x) * smoothstep(320.0, 440.0, h.y);
	float locks = smoothstep(430.0, 660.0, h.y) * smoothstep(540.0, 640.0, h.x) * smoothstep(1090.0, 990.0, h.x);
	float tips = smoothstep(190.0, 290.0, length((h - vec2(825.0, 270.0)) * vec2(1.0, 0.95))) * (1.0 - smoothstep(470.0, 560.0, h.y));
	vec2 sway = vec2(7.0, 15.0) * left * (sin(clock * 1.25 + h.x * 0.009 + h.y * 0.006) + 0.4 * sin(clock * 2.1 + h.x * 0.019));
	sway += vec2(7.0, 13.0) * right * (sin(clock * 1.25 - h.x * 0.010 + h.y * 0.007) + 0.4 * sin(clock * 2.0 - h.x * 0.018));
	sway += vec2(6.5, 1.0) * locks * sin(clock * 1.6 - h.y * 0.017);
	sway += vec2(2.6, 1.6) * tips * sin(clock * 1.9 + h.y * 0.030 + h.x * 0.012);
	h -= motion * sway;
	c = layer(hair, h, vec2(0.0, 30.0), vec2(1344.0, 726.0), lod);
	bool front = h.y < 505.0 ? (h.x > 535.0 && h.x < 1112.0) : (h.x > 622.0 && h.x < mix(1003.0, 978.0, smoothstep(545.0, 575.0, h.y)));
	if (!front) {
		rgb = over(rgb, c);
	}

	// Corpo e volto. Le iridi seguono appena lo sguardo.
	float mine = (1.0 - smoothstep(500.0, 620.0, torso.y)) * mix(1.0, 1.0 - smoothstep(120.0, 185.0, abs(torso.x - 818.0)), smoothstep(370.0, 440.0, torso.y));
	vec2 b = head(torso, motion * mine);
	vec2 gaze = look * vec2(3.2, 1.6) * (zone(b, vec2(750.0, 367.0), vec2(30.0, 26.0)) + zone(b, vec2(907.0, 387.0), vec2(30.0, 26.0)));
	vec4 skin = layer(body, b - motion * gaze, vec2(535.0, 0.0), vec2(600.0, 756.0), lod);
	float eyes = zone(b, vec2(750.0, 367.0), vec2(38.0, 34.0)) + zone(b, vec2(907.0, 387.0), vec2(38.0, 34.0));
	skin.rgb *= 1.0 + motion * eyes * (0.10 + 0.10 * sin(clock * 2.2) + 0.25 * beat) * (1.0 - blink);
	rgb = over(rgb, skin);
	if (blink > 0.0) {
		c = layer(lids, b, vec2(670.0, 320.0), vec2(315.0, 124.0), lod);
		// La palpebra scende: si scopre dall'alto. L'occhio destro sta venti punti più in basso.
		float edge = mix(322.0, 436.0, blink) + (b.x > 828.0 ? 20.0 : 0.0);
		c.a *= smoothstep(-5.0, 5.0, edge - b.y);
		rgb = over(rgb, c);
	}

	// Mani: ruotano dalla spalla e si tendono verso chi guarda.
	vec2 m = torso;
	if (m.x < 815.0) {
		float reach = smoothstep(620.0, 380.0, m.x);
		m -= motion * reach * (look * vec2(16.0, 10.0) + vec2(0.0, 3.0 * sin(clock * 1.6 + m.x * 0.020) * reach));
		m = turn(m, vec2(640.0, 480.0), motion * (0.036 * sin(clock * 0.95 + 0.8) + 0.014 * sin(clock * 0.53)));
	} else {
		float reach = smoothstep(1010.0, 1240.0, m.x);
		m -= motion * reach * (look * vec2(16.0, 10.0) + vec2(0.0, 3.0 * sin(clock * 1.6 - m.x * 0.020) * reach));
		m = turn(m, vec2(990.0, 535.0), motion * (0.036 * sin(clock * 0.95 + 2.4) + 0.014 * sin(clock * 0.61)));
	}
	rgb = over(rgb, layer(hands, m, vec2(320.0, 290.0), vec2(1004.0, 346.0), lod));

	if (front) {
		rgb = over(rgb, layer(hair, h, vec2(0.0, 30.0), vec2(1344.0, 726.0), lod));
	}

	vec2 f = vec2(700.0, 530.0) + (torso - vec2(700.0, 530.0)) / (1.0 + motion * (0.012 * sin(clock * 1.25) + 0.030 * beat));
	f = turn(f, vec2(700.0, 530.0), motion * 0.030 * sin(clock * 0.9 + 0.5));
	if (f.x > 612.0 && f.x < 803.0 && f.y > 434.0 && f.y < 700.0) {
		c = layer(details, f, vec2(0.0), BOARD, lod);
		c.rgb *= 1.0 + motion * (0.14 + 0.14 * sin(clock * 1.4 + 1.0) + 0.45 * beat);
		rgb = over(rgb, c);
	}

	// Riflesso che attraversa la scena ogni nove secondi.
	float band = ((p.x / BOARD.x) + (p.y / BOARD.y) * 0.35 - fract(clock / 9.0) * 2.6 + 0.4) / 0.09;
	rgb += rgb * glow * motion * 0.22 * (1.0 - 0.75 * dot(rgb, vec3(0.30, 0.59, 0.11))) * exp(-band * band);

	// Chiusura: lati, velatura dietro il menu, buio in basso, bordi sui bassi.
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
