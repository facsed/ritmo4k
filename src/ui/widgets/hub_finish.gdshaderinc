// Chiusura comune delle tavole: lati, velatura dietro il menu, buio in basso, bordi sui bassi.
{
	rgb = mix(rgb, night, 0.92 * smoothstep(-0.03, 0.09, outside));
	// Velatura dietro il menu: i testi restano leggibili su ciocche e nebulose chiare.
	if (shade_x > 0.0) {
		rgb = mix(rgb, night, 0.42 * (1.0 - smoothstep(shade_x * 0.72, shade_x * 1.12, UV.x)));
	}
	rgb = mix(rgb, night, smoothstep(fade.x, fade.y, UV.y));
	// Il colpo dei bassi illumina i bordi dello schermo.
	vec2 edge = abs(UV - 0.5) * 2.0;
	rgb += glow * motion * beat * 0.12 * smoothstep(0.55, 1.0, max(edge.x, edge.y));
}
