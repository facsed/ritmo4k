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

