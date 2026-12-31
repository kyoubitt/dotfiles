#version 440
// One slanted slice of the wallpaper picker: the picture upright inside a leaning, rounded outline.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;          // of this item, which has room for the lean on both sides
    vec2 full;          // the size the picture is cropped to: that of the slice in the middle
    float lean;         // how much the top is further right than the bottom, px
    float radius;
    float ratio;        // the picture's width / height
    float has;          // 0 no picture yet, 1 there
    float dark;
    float open;         // 1 in the middle: shade under the name and a line round it
    vec4 ground;
    vec4 line;
};
layout(binding = 1) uniform sampler2D picture;

void main() {
    vec2 p = qt_TexCoord0 * size - size * 0.5;
    vec2 q = vec2(p.x + lean * (p.y / size.y), p.y);         // upright again
    vec2 h = vec2(size.x - lean, size.y) * 0.5 - 0.5;
    float r = min(radius, h.x);
    vec2 e = abs(q) - h + r;
    float d = (min(max(e.x, e.y), 0.0) + length(max(e, 0.0)) - r);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    if (cover <= 0.0) { fragColor = vec4(0.0); return; }
    float want = full.x / full.y;
    vec2 crop = ratio > want ? vec2(want / ratio, 1.0) : vec2(1.0, ratio / want);
    vec3 c = mix(ground.rgb, texture(picture, p / full * crop + 0.5).rgb, has);
    c *= 1.0 - dark;
    c *= 1.0 - 0.75 * open * smoothstep(0.58, 1.0, qt_TexCoord0.y);
    c = mix(c, line.rgb, open * clamp(d + 3.5, 0.0, 1.0));
    fragColor = vec4(c, 1.0) * cover * qt_Opacity;
}
