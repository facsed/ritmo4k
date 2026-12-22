shader_type canvas_item;

// Metallo chiaro dall'alto al basso sulle lettere del titolo, con un riflesso che le percorre.
uniform vec3 top = vec3(1.0);
uniform vec3 bottom = vec3(0.6);
uniform float height = 100.0;
uniform float shine = -1.0;  // posizione del riflesso, in altezze del titolo; negativa = spento
varying float level;
varying float along;

void vertex() {
	level = VERTEX.y / height;
	along = VERTEX.x / height;
}

void fragment() {
	COLOR.rgb *= mix(top, bottom, smoothstep(0.30, 0.86, level));
	float band = (along + level * 0.4 - shine) / 0.22;
	COLOR.rgb += COLOR.rgb * 0.75 * exp(-band * band);
}
