shader_type canvas_item;
// Recolore chaque province selon son propriétaire et ajoute la surbrillance.
// idx_tex : canal R = indice de province + 1 (assets/map/provinces.png).
// pal_tex : ligne 0 = couleur d'origine, 1 = couleur affichée, 2 = surbrillance (a = force),
// 3 = hachures (a = force) : province disputée, lisible sans la couleur.

uniform sampler2D idx_tex : filter_nearest;
uniform sampler2D pal_tex : filter_nearest;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	int id = int(round(texture(idx_tex, UV).r * 255.0));
	if (id > 0) {
		vec3 base = texelFetch(pal_tex, ivec2(id, 0), 0).rgb;
		// k : part de la couleur d'origine dans un pixel mêlé au noir des bordures
		float k = clamp(dot(c.rgb, base) / max(dot(base, base), 0.001), 0.0, 1.0);
		if (distance(c.rgb, base * k) < 0.04) {
			vec4 hi = texelFetch(pal_tex, ivec2(id, 2), 0);
			c.rgb = mix(texelFetch(pal_tex, ivec2(id, 1), 0).rgb, hi.rgb, hi.a) * k;
			vec4 hatch = texelFetch(pal_tex, ivec2(id, 3), 0);
			if (hatch.a > 0.0) {
				vec2 px = UV / TEXTURE_PIXEL_SIZE;   // pixels de la carte : les hachures suivent le zoom
				float stripe = step(0.62, fract((px.x + px.y) / 22.0));
				c.rgb = mix(c.rgb, hatch.rgb, hatch.a * stripe);
			}
		}
	}
	COLOR = c;
}
