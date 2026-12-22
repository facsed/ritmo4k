shader_type canvas_item;

// Metallo chiaro dall'alto al basso sulle lettere del titolo.
uniform vec3 top = vec3(1.0);
uniform vec3 bottom = vec3(0.6);
uniform float height = 100.0;
varying float level;

void vertex() {
	level = VERTEX.y / height;
}

void fragment() {
	COLOR.rgb *= mix(top, bottom, smoothstep(0.30, 0.86, level));
}
