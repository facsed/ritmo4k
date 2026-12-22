// Ricostruzione Catmull-Rom a cinque campioni bilineari, senza i piccoli
// contributi diagonali. Compensa il peso omesso per mantenere le tinte piatte.
vec4 art_color;
{
	vec2 pixel = TEXTURE_PIXEL_SIZE;
	vec2 footprint = fwidth(art_uv) / pixel;
	if (min(footprint.x, footprint.y) >= 0.99) {
		// Mezzo livello in meno: con le mipmap i tratti del disegno restano incisi.
		art_color = texture(TEXTURE, art_uv, -0.5);
	} else {
		vec2 p = art_uv / pixel - 0.5;
		vec2 f = fract(p);
		vec2 a = -0.5 * f * (1.0-f) * (1.0-f);
		vec2 d = -0.5 * f * f * (1.0-f);
		vec2 bc = 1.0 - a - d;
		vec2 c = f * (0.5 + f * (2.0 - 1.5*f));
		vec2 base = floor(p) + 0.5;
		vec2 mid = (base + c / bc) * pixel;
		vec2 lo = (base - 1.0) * pixel;
		vec2 hi = (base + 2.0) * pixel;
		vec4 result = texture(TEXTURE, mid) * bc.x * bc.y;
		result += (texture(TEXTURE, vec2(lo.x, mid.y)) * a.x + texture(TEXTURE, vec2(hi.x, mid.y)) * d.x) * bc.y;
		result += (texture(TEXTURE, vec2(mid.x, lo.y)) * a.y + texture(TEXTURE, vec2(mid.x, hi.y)) * d.y) * bc.x;
		art_color = clamp(result / (1.0 - (a.x+d.x)*(a.y+d.y)), 0.0, 1.0);
	}
}
