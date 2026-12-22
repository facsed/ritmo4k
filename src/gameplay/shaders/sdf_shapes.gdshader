// Forme procedurali della skin integrata (note, corpi delle note lunghe, recettori),
// disegnate tutte in UNA draw call con un MultiMesh (vedi src/gameplay/sdf_batch.gd).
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
	}
	COLOR = vec4(rgb, clamp(alpha, 0.0, 1.0) * base.a);
}
