shader_type canvas_item;

void fragment() {
    vec4 col = texture(TEXTURE, UV);
    // Discard pure green background (0,255,0) - the tileset's transparent color
    // Also discard true transparency
    if (col.a < 0.1) discard;
    if (col.r < 0.05 && col.g > 0.95 && col.b < 0.05) discard;
    COLOR = col;
}
