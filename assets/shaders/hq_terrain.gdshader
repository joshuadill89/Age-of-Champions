shader_type canvas_item;
uniform sampler2D mask : filter_linear, repeat_disable; // R water, G bare earth; one texel per tile
uniform sampler2D grass : filter_linear_mipmap, repeat_enable, source_color;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec2 map_size = vec2(50.0);
varying vec2 wp;
void vertex() { wp = VERTEX; }
vec2 bic(vec2 t) { // smooth (B-spline) read of the tile mask
	vec2 p = t + 0.5 - 0.5; vec2 i = floor(p); vec2 f = p - i;
	vec2 w0 = (1.0-f)*(1.0-f)*(1.0-f)/6.0; vec2 w1 = (4.0-6.0*f*f+3.0*f*f*f)/6.0; vec2 w3 = f*f*f/6.0; vec2 w2 = 1.0-w0-w1-w3;
	vec2 g0 = w0+w1; vec2 g1 = w2+w3; vec2 h0 = (i-0.5+w1/g0)/map_size; vec2 h1 = (i+1.5+w3/g1)/map_size;
	return (texture(mask, vec2(h0.x,h0.y)).rg*g0.x + texture(mask, vec2(h1.x,h0.y)).rg*g1.x)*g0.y
	     + (texture(mask, vec2(h0.x,h1.y)).rg*g0.x + texture(mask, vec2(h1.x,h1.y)).rg*g1.x)*g1.y;
}
vec2 fld(vec2 p) {
	vec2 t = vec2(p.x/32.0 + p.y/17.0, p.y/17.0 - p.x/32.0) * 0.5;
	float n = texture(noise, p/vec2(520.0,300.0)).g - 0.5;
	float n2 = texture(noise, p/vec2(210.0,130.0)).b - 0.5;
	return bic(t) + vec2(n*0.16 + n2*0.05, n*0.35 + n2*0.12);
}
void fragment() {
	vec2 m = fld(wp);
	float w = m.r;
	vec3 g = texture(grass, wp/vec2(560.0,430.0)).rgb;
	float big = texture(noise, wp/1700.0).r;
	g *= mix(vec3(0.90,0.95,0.94), vec3(1.07,1.03,0.94), smoothstep(0.3,0.7,big));
	float gr = texture(noise, wp/vec2(90.0,60.0)).b;
	vec3 dirt = mix(vec3(0.70,0.52,0.30), vec3(0.84,0.66,0.40), gr);
	g = mix(g, g*vec3(0.80,0.80,0.62), smoothstep(0.28,0.46,m.g)*(1.0-smoothstep(0.46,0.52,m.g)));
	g = mix(g, dirt, smoothstep(0.44,0.52,m.g));
	// beach
	float sand = smoothstep(0.20,0.235,w);
	vec3 sc = mix(vec3(0.93,0.80,0.52), vec3(1.0,0.90,0.64), gr);
	g = mix(g, g*vec3(0.72,0.80,0.62), smoothstep(0.13,0.21,w)*(1.0-sand));
	g = mix(g, sc, sand);
	g = mix(g, sc*vec3(0.80,0.74,0.66), smoothstep(0.30,0.36,w));
	// water
	float t = TIME;
	float edge = 0.365 + 0.012*sin(t*1.3 + texture(noise, wp/700.0).r*14.0);
	float wa = smoothstep(edge, edge+0.012, w);
	vec3 c = mix(vec3(0.36,0.86,0.88), vec3(0.13,0.56,0.86), smoothstep(0.38,0.80,w));
	c = mix(c, vec3(0.08,0.42,0.76), smoothstep(0.75,1.05,w));
	float c1 = texture(noise, wp/vec2(420.0,240.0) + vec2(t*0.012,t*0.008)).g;
	float c2 = texture(noise, wp/vec2(480.0,270.0) - vec2(t*0.010,-t*0.011)).g;
	float ca = 1.0 - smoothstep(0.0,0.075,abs(c1-c2));
	c += ca*ca*vec3(0.10,0.15,0.13)*(0.35+0.65*smoothstep(0.42,0.7,w));
	float foam = 1.0 - smoothstep(edge+0.012, edge+0.045, w + (c1-0.5)*0.05);
	float r2 = edge + 0.09 + 0.02*sin(t*1.3+1.6);
	foam = max(foam, 0.45*(1.0-smoothstep(0.004,0.016,abs(w-r2+(c2-0.5)*0.07))));
	c = mix(c, vec3(1.0), foam*0.92);
	COLOR = vec4(mix(g, c, wa), 1.0);
}
