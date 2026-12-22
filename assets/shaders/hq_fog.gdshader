shader_type canvas_item;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec2 wp;
void vertex() { wp = VERTEX; }
float bic(sampler2D tx, vec2 uv, vec2 px) {
	vec2 p = uv/px - 0.5; vec2 i = floor(p); vec2 f = p - i;
	vec2 w0 = (1.0-f)*(1.0-f)*(1.0-f)/6.0; vec2 w1 = (4.0-6.0*f*f+3.0*f*f*f)/6.0; vec2 w3 = f*f*f/6.0; vec2 w2 = 1.0-w0-w1-w3;
	vec2 g0 = w0+w1; vec2 g1 = w2+w3; vec2 h0 = (i-0.5+w1/g0)*px; vec2 h1 = (i+1.5+w3/g1)*px;
	return (texture(tx, vec2(h0.x,h0.y)).a*g0.x + texture(tx, vec2(h1.x,h0.y)).a*g1.x)*g0.y + (texture(tx, vec2(h0.x,h1.y)).a*g0.x + texture(tx, vec2(h1.x,h1.y)).a*g1.x)*g1.y;
}
void fragment() {
	float n = texture(noise, UV*3.0 + vec2(TIME*0.006,0.0)).g - 0.5;
	float n2 = texture(noise, UV*6.0 - vec2(0.0,TIME*0.008)).r - 0.5;
	float a = bic(TEXTURE, UV, TEXTURE_PIXEL_SIZE);
	float e = a*(1.0-a)*4.0;
	a = clamp(a + (n*0.30+n2*0.2)*e, 0.0, 1.0);
	a = mix(smoothstep(0.08,0.5,a)*0.42, 1.0, smoothstep(0.55,0.96,a));
	vec3 deep = mix(vec3(0.055,0.085,0.17), vec3(0.10,0.15,0.27), clamp(0.5+n+n2,0.0,1.0));
	vec2 q = min(UV, 1.0-UV); float ed = min(q.x,q.y); // melt into the dark outside the map
	float ef = 1.0 - smoothstep(0.004, 0.05, ed + n*0.03);
	a = max(a, ef);
	deep = mix(deep, vec3(0.055,0.085,0.17), 1.0 - smoothstep(0.0,0.05,ed));
	COLOR = vec4(deep, a);
}
