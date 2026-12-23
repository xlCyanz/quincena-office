// Colores de un personaje: la hoja trae en su canal rojo el índice de cada pixel en la paleta del aspecto (0 = vacío).
// Las tablas salen de data/sprites.json (characters.palettes y shared_colors). Al alejar la cámara promedia los
// pixeles que caen en uno de pantalla; al acercarla quedan nítidos.
shader_type canvas_item;

uniform sampler2D palette : filter_nearest, repeat_disable;
// Ancho mínimo de una hoja: la sombra y los globos, que se dibujan en el mismo nodo, son más chicos y van tal cual.
uniform float sheet_width = 2048.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	if (size.x < sheet_width) {
		COLOR = texture(TEXTURE, UV) * tint;
	} else {
		vec2 at = UV * size;
		vec2 span = fwidth(at);
		int taps = int(clamp(ceil(max(span.x, span.y) - 0.05), 1.0, 4.0));
		vec4 sum = vec4(0.0);
		for (int y = 0; y < taps; y++) {
			for (int x = 0; x < taps; x++) {
				vec2 offset = ((vec2(float(x), float(y)) + 0.5) / float(taps) - 0.5) * span;
				ivec2 cell = ivec2(clamp(floor(at + offset), vec2(0.0), size - 1.0));
				int index = int(texelFetch(TEXTURE, cell, 0).r * 255.0 + 0.5);
				if (index > 0) {
					sum += vec4(texelFetch(palette, ivec2(index, 0), 0).rgb, 1.0);
				}
			}
		}
		vec3 rgb = sum.a > 0.0 ? sum.rgb / sum.a : vec3(0.0);
		COLOR = vec4(rgb, sum.a / float(taps * taps)) * tint;
	}
}
