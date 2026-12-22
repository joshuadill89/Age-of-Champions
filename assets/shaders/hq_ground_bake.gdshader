shader_type canvas_item;
// Drawn once per game: R water (x0.8), G bare earth, B broad light/dark variation.
uniform sampler2D mask : filter_linear, repeat_disable; // R water, G bare earth; one texel per tile
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec2 map_size = vec2(50.0);
uniform vec2 area_pos;
uniform vec2 area_size;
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
	vec2 wp = area_pos + UV * area_size;
	vec2 m = fld(wp);
	COLOR = vec4(m.r * 0.8, m.g, texture(noise, wp/1700.0).r, 1.0);
}
