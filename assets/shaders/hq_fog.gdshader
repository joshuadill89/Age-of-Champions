shader_type canvas_item;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
void fragment() {
	vec2 h = TEXTURE_PIXEL_SIZE * 0.5; // four smooth reads round the tile steps off
	float a = 0.25 * (texture(TEXTURE, UV + h).a + texture(TEXTURE, UV - h).a + texture(TEXTURE, UV + vec2(h.x, -h.y)).a + texture(TEXTURE, UV + vec2(-h.x, h.y)).a);
	vec2 q = min(UV, 1.0-UV); float ed = min(q.x,q.y); // melt into the dark outside the map
	vec4 o = vec4(0.0);
	if (a > 0.004 || ed < 0.07) { // nothing to do where the player can see
		vec2 nn = textureLod(noise, UV*4.0 + vec2(TIME*0.006,-TIME*0.004), 0.0).rg - 0.5;
		float e = a*(1.0-a)*4.0;
		a = clamp(a + (nn.y*0.30+nn.x*0.2)*e, 0.0, 1.0);
		a = mix(smoothstep(0.08,0.5,a)*0.42, 1.0, smoothstep(0.55,0.96,a));
		vec3 deep = mix(vec3(0.055,0.085,0.17), vec3(0.10,0.15,0.27), clamp(0.5+nn.x+nn.y,0.0,1.0));
		float ef = 1.0 - smoothstep(0.004, 0.05, ed + nn.y*0.03);
		a = max(a, ef);
		deep = mix(deep, vec3(0.055,0.085,0.17), 1.0 - smoothstep(0.0,0.05,ed));
		o = vec4(deep, a);
	}
	COLOR = o;
}
