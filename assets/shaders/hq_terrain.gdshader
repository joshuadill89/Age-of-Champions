shader_type canvas_item;
uniform sampler2D fields : filter_linear, repeat_disable; // from hq_ground_bake
uniform sampler2D grass : filter_linear_mipmap, repeat_enable, source_color;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec2 area_pos;
uniform vec2 area_size;
uniform vec2 map_size = vec2(80.0);
uniform vec3 outside : source_color = vec3(0.055,0.085,0.17); // HQArt.NAVY
// map themes (Faction.gd); the defaults are the green map
uniform vec3 light_col = vec3(1.0);
uniform vec3 grass_col = vec3(-1.0); // a theme's ground colour; negative = the grass as painted
uniform vec3 dirt_col = vec3(1.0);
uniform vec3 sand_col = vec3(1.0);
uniform vec3 water_a_col = vec3(0.36,0.86,0.88);
uniform vec3 water_b_col = vec3(0.13,0.56,0.86);
uniform vec3 water_c_col = vec3(0.08,0.42,0.76);
uniform float lava = 0.0;
varying vec2 wp;
void vertex() { wp = VERTEX; }
void fragment() {
	vec3 m = texture(fields, (wp - area_pos) / area_size).rgb;
	float w = m.r * 1.25;
	vec3 g = texture(grass, wp/vec2(560.0,430.0)).rgb;
	if (grass_col.r >= 0.0) g = grass_col * (0.25 + 1.6 * dot(g, vec3(0.3,0.59,0.11)));
	float big = m.b;
	g *= mix(vec3(0.90,0.95,0.94), vec3(1.07,1.03,0.94), smoothstep(0.3,0.7,big));
	float gr = texture(noise, wp/vec2(90.0,60.0)).b;
	vec3 dirt = mix(vec3(0.70,0.52,0.30), vec3(0.84,0.66,0.40), gr) * dirt_col;
	g = mix(g, g*vec3(0.80,0.80,0.62), smoothstep(0.28,0.46,m.g)*(1.0-smoothstep(0.46,0.52,m.g)));
	g = mix(g, dirt, smoothstep(0.44,0.52,m.g));
	// beach
	float sand = smoothstep(0.20,0.235,w);
	vec3 sc = mix(vec3(0.93,0.80,0.52), vec3(1.0,0.90,0.64), gr) * sand_col;
	g = mix(g, g*vec3(0.72,0.80,0.62), smoothstep(0.13,0.21,w)*(1.0-sand));
	g = mix(g, sc, sand);
	g = mix(g, sc*vec3(0.80,0.74,0.66), smoothstep(0.30,0.36,w));
	if (w > 0.35) { // water: only where there is some
		float t = TIME;
		float edge = 0.365 + 0.012*sin(t*1.3 + big*30.0);
		float wa = smoothstep(edge, edge+0.012, w);
		vec3 c = mix(water_a_col, water_b_col, smoothstep(0.38,0.80,w));
		c = mix(c, water_c_col, smoothstep(0.75,1.05,w));
		float c1 = textureLod(noise, wp/vec2(420.0,240.0) + vec2(t*0.012,t*0.008), 0.0).g;
		float c2 = textureLod(noise, wp/vec2(480.0,270.0) - vec2(t*0.010,-t*0.011), 0.0).g;
		float ca = 1.0 - smoothstep(0.0,0.075,abs(c1-c2));
		c += ca*ca*mix(vec3(0.10,0.15,0.13), vec3(0.45,0.42,0.12), lava)*(0.35+0.65*smoothstep(0.42,0.7,w));
		float foam = 1.0 - smoothstep(edge+0.012, edge+0.045, w + (c1-0.5)*0.05);
		float r2 = edge + 0.09 + 0.02*sin(t*1.3+1.6);
		foam = max(foam, 0.45*(1.0-smoothstep(0.004,0.016,abs(w-r2+(c2-0.5)*0.07))));
		c = mix(c, mix(vec3(1.0), vec3(1.0,0.93,0.55), lava), foam*0.92);
		g = mix(g, c, wa);
	}
	// past the last tiles the ground melts into the dark outside the map (D-054: never on the map itself)
	vec2 t = vec2(wp.y/34.0 + wp.x/64.0, wp.y/34.0 - wp.x/64.0);
	vec2 past = max(-0.5 - t, t - map_size);
	float d = max(past.x, past.y);
	g = mix(g * light_col, outside, smoothstep(0.0, 1.0, d * (0.35 + 0.4*big)));
	COLOR = vec4(g, 1.0);
}
