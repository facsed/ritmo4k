// Forme procedurali della skin integrata (note, corpi delle note lunghe, recettori, cerchi del
// Tamburo), disegnate tutte in UNA draw call con un MultiMesh (vedi src/gameplay/sdf_batch.gd).
//
// Ogni istanza è un quadrato unitario scalato alla forma + un margine per il bagliore.
// Dati per istanza:
//   COLOR            colore della forma (alfa = opacità complessiva)
//   INSTANCE_CUSTOM  x = tipo di forma, y = intensità del bagliore (0..1),
//                    z, w = mezza larghezza / mezza altezza della forma in pixel
// La forma è descritta da una "distanza con segno" (SDF): negativa dentro, positiva fuori.
// Il bordo si sfuma su un pixel usando fwidth() (quanto cambia la distanza da un pixel al
// successivo): niente scalettature a qualsiasi dimensione e su qualsiasi schermo.
// Il bagliore è "analitico": una funzione esponenziale della distanza fuori dalla forma,
// senza texture né passate di sfocatura.
shader_type canvas_item;

// Aggiornati dal gameplay a ogni frame (project.godot, [shader_globals]).
global uniform float beat_pulse;
global uniform float kiai_amount;

// Margine attorno alla forma riservato al bagliore (deve coincidere con SdfBatch.GLOW_PX).
uniform float glow_px = 16.0;
// Tempo dell'animazione in secondi: lo imposta il playfield dal tempo della canzone, così le
// animazioni si fermano in pausa e un frame allo stesso istante è sempre identico (render di prova).
uniform float anim_time = 0.0;

const int SHAPE_NOTE = 0;
const int SHAPE_BODY = 1;
const int SHAPE_RECEPTOR = 2;
const int SHAPE_CIRCLE = 3;
const int SHAPE_RING = 4;
const int SHAPE_CAPSULE = 5;
const int SHAPE_SWELL = 6;
const int SHAPE_DIAMOND = 7;
const int SHAPE_DRUM = 8;
const int SHAPE_RECT = 9;

// Colori del tamburo procedurale (SdfBatch li imposta dalla palette).
uniform vec4 drum_center_colour : source_color = vec4(0.9, 0.3, 0.25, 1.0);
uniform vec4 drum_rim_colour : source_color = vec4(0.25, 0.55, 0.7, 1.0);
uniform vec4 drum_base_colour : source_color = vec4(0.12, 0.14, 0.2, 1.0);

varying vec4 v_custom;
varying vec2 v_local;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	vec2 quad = v_custom.zw * 2.0 + vec2(glow_px * 2.0);
	v_local = (UV - vec2(0.5)) * quad;
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// Copertura 0..1 di una distanza con segno, antialiasing su un pixel.
float cover(float d) {
	float aa = max(fwidth(d), 0.0001);
	return 1.0 - smoothstep(-aa, aa, d);
}

float glow_of(float d, float amount) {
	return exp(-max(d, 0.0) / (glow_px * 0.32)) * amount * step(0.0, d);
}

void fragment() {
	vec4 base = COLOR;
	int shape = int(v_custom.x + 0.5);
	float glow = clamp(v_custom.y, 0.0, 2.0);
	vec2 hs = max(v_custom.zw, vec2(0.5));
	vec2 p = v_local;
	vec3 rgb = base.rgb;
	float alpha = 0.0;
	float d = 0.0;
	float pulse = beat_pulse * (0.6 + 0.4 * kiai_amount);

	if (shape == SHAPE_NOTE) {
		// barretta arrotondata: corpo con sfumatura verticale, filo luminoso in alto, bordo chiaro
		float r = min(hs.x, hs.y) * 0.55;
		d = sd_round_box(p, hs, r);
		float c = cover(d);
		float t = clamp(p.y / hs.y * 0.5 + 0.5, 0.0, 1.0);
		vec3 body = rgb * mix(1.18, 0.62, t);
		float rim = 1.0 - smoothstep(0.0, 2.2, -d);
		float glint = exp(-pow((p.y + hs.y * 0.42) / max(1.0, hs.y * 0.16), 2.0)) * (1.0 - smoothstep(hs.x * 0.55, hs.x * 0.9, abs(p.x)));
		body = mix(body, vec3(1.0), clamp(rim * 0.55 + glint * 0.7, 0.0, 1.0));
		float g = glow_of(d, (0.35 + 0.65 * glow) * (0.55 + 0.45 * pulse));
		rgb = mix(rgb, body, c);
		alpha = max(c, g * 0.55);
	} else if (shape == SHAPE_BODY) {
		// corpo della nota lunga: capsula verticale (estremità semicircolari) di vetro colorato con
		// bordi accesi e "onde" che scorrono verso la linea
		float r = min(hs.x, hs.y);
		d = sd_round_box(p, hs, r);
		float c = cover(d);
		float edge = 1.0 - smoothstep(0.0, 3.0, -d);
		float wave = 0.5 + 0.5 * sin((p.y - anim_time * 260.0) / 9.0);
		float inner = mix(0.28, 0.42, wave * smoothstep(hs.x * 0.9, 0.0, abs(p.x)));
		vec3 body = mix(rgb * 0.75, vec3(1.0), edge * 0.35);
		float a = mix(inner + glow * 0.25, 0.95, edge);
		float g = glow_of(d, glow * 0.8);
		rgb = mix(rgb, body, c);
		alpha = max(c * a, g * 0.5);
	} else if (shape == SHAPE_RECEPTOR) {
		// recettore: cornice sottile, riempimento tenue che si accende quando il tasto è premuto
		float r = min(hs.x, hs.y) * 0.55;
		d = sd_round_box(p, hs, r);
		float ring = cover(abs(d + 1.5) - 1.5);
		float fill = cover(d) * (0.10 + 0.55 * glow + 0.10 * pulse);
		float g = glow_of(d, glow * 0.9 + pulse * 0.25);
		rgb = mix(rgb, vec3(1.0), glow * 0.4);
		alpha = max(max(ring * (0.65 + 0.35 * glow), fill), g * 0.6);
	} else if (shape == SHAPE_CIRCLE || shape == SHAPE_DIAMOND) {
		// nota del Tamburo: anello bianco, disco colorato con sfumatura radiale e riflesso
		float R = hs.x;
		float l = length(p);
		if (shape == SHAPE_DIAMOND) {
			l = (abs(p.x) + abs(p.y)) * 0.80;
		}
		d = l - R;
		float c = cover(d);
		float rim = cover(d + R * 0.13);
		vec3 disc = rgb * mix(1.15, 0.7, clamp(l / R, 0.0, 1.0));
		vec2 hl = p - vec2(-R * 0.32, -R * 0.36);
		float spec = exp(-dot(hl, hl) / (R * R * 0.05)) * 0.55;
		disc = mix(disc, vec3(1.0), spec);
		vec3 col = mix(vec3(0.97), disc, rim);
		float g = glow_of(d, (0.3 + 0.7 * glow) * (0.6 + 0.4 * pulse));
		rgb = mix(rgb, col, c);
		alpha = max(c, g * 0.5);
	} else if (shape == SHAPE_RING) {
		// bersaglio del Tamburo: anello, più spesso e luminoso con glow
		float R = hs.x;
		float w = max(1.5, hs.y);
		d = abs(length(p) - R) - w * 0.5;
		float c = cover(d);
		float g = glow_of(d, glow * 0.8 + pulse * 0.3);
		alpha = max(c, g * 0.5);
	} else if (shape == SHAPE_CAPSULE) {
		// corpo del rullo: capsula con fascia chiara al centro
		d = sd_round_box(p, hs, hs.y);
		float c = cover(d);
		float band = exp(-pow(p.y / max(1.0, hs.y * 0.35), 2.0)) * 0.35;
		vec3 col = mix(rgb * 0.85, vec3(1.0), band + (1.0 - smoothstep(0.0, 2.5, -d)) * 0.4);
		float g = glow_of(d, glow * 0.6);
		rgb = mix(rgb, col, c);
		alpha = max(c, g * 0.45);
	} else if (shape == SHAPE_SWELL) {
		// girandola: disco con tre bracci a spirale che ruotano
		float R = hs.x;
		float l = length(p);
		d = l - R;
		float c = cover(d);
		float ang = atan(p.y, p.x);
		float arms = smoothstep(0.55, 0.9, sin(ang * 3.0 + l / R * 4.0 - anim_time * 5.0));
		float rim = cover(d + R * 0.13);
		vec3 col = mix(vec3(0.97), mix(rgb * 0.8, vec3(1.0), arms * smoothstep(R * 0.15, R * 0.5, l) * 0.7), rim);
		float g = glow_of(d, 0.4 + glow * 0.6);
		rgb = mix(rgb, col, c);
		alpha = max(c, g * 0.5);
	} else if (shape == SHAPE_RECT) {
		// rettangolo pieno (pannelli): nessun arrotondamento, colore piatto
		d = sd_round_box(p, hs, 0.0);
		alpha = cover(d);
	} else if (shape == SHAPE_DRUM) {
		// tamburo: corona esterna (bordo) e disco interno (centro), metà sinistra e destra.
		// COLOR qui non è un colore ma le 4 intensità delle corsie: r = bordo sx, g = centro sx,
		// b = centro dx, a = bordo dx (0 = spento, 1 = appena colpito).
		float R = hs.x;
		float inner = R * 0.62;
		float l = length(p);
		bool left = p.x < 0.0;
		float rim_on = left ? base.r : base.a;
		float centre_on = left ? base.g : base.b;
		float c_out = cover(l - R);
		float c_in = cover(l - inner);
		vec3 rim_col = mix(drum_base_colour.rgb * 1.15, drum_rim_colour.rgb, 0.25 + 0.75 * rim_on);
		vec3 centre_col = mix(drum_base_colour.rgb * 1.4, drum_center_colour.rgb, 0.2 + 0.8 * centre_on);
		vec3 col = mix(rim_col, centre_col, c_in);
		// filetti chiari: bordo esterno, bordo del centro, linea verticale fra le due metà
		float line_out = cover(abs(l - R + 1.0) - 1.0);
		float line_in = cover(abs(l - inner) - 0.75);
		float line_mid = cover(abs(p.x) - 0.75) * c_out;
		col = mix(col, vec3(0.95), max(line_out, max(line_in * 0.7, line_mid * 0.7)));
		rgb = col;
		alpha = c_out;
		base.a = 1.0;
	}
	COLOR = vec4(rgb, clamp(alpha, 0.0, 1.0) * base.a);
}
