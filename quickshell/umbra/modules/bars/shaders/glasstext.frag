#version 440
// Text made of the same clear glass: the picture behind it is bent by the slope of each stroke.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 origin;
    vec2 screen;
    float bend;
    float depth;        // px the rounding of a stroke reaches in
    float milk;         // 0..1 white in the glass, for reading it on a dark or busy picture
};
layout(binding = 1) uniform sampler2D backdrop;
layout(binding = 2) uniform sampler2D mask;

float m(vec2 uv) { return texture(mask, uv).a; }

void main() {
    vec2 uv = qt_TexCoord0;
    float a = m(uv);
    if (a < 0.004) { fragColor = vec4(0.0); return; }
    // the slope of the glass: coverage around this point, near and far
    vec2 wide = vec2(0.0), fine = vec2(0.0);
    for (int i = 0; i < 16; i++) {
        float t = 0.3927 * float(i);
        vec2 o = vec2(cos(t), sin(t));
        wide += o * (m(uv + o * depth / size) + m(uv + o * depth * 0.55 / size));
        fine += o * m(uv + o * 1.6 / size);
    }
    wide /= 16.0; fine /= 16.0;
    vec2 at = (origin + uv * size + wide * bend) / screen;
    vec2 ca = wide * 5.0 / screen;
    vec3 b = vec3(texture(backdrop, clamp(at + ca, 0.001, 0.999)).r, texture(backdrop, clamp(at, 0.001, 0.999)).g, texture(backdrop, clamp(at - ca, 0.001, 0.999)).b);
    b = mix(b, vec3(1.0), milk);
    vec2 L = normalize(vec2(-0.45, -0.9));
    float f = dot(-fine, L), w = dot(-wide, L);
    float light = clamp(max(f, 0.0) * 1.9 + max(-f, 0.0) * 0.9 + max(w, 0.0) * 0.45, 0.0, 0.95);
    b = mix(b, vec3(1.0), light);
    b *= 1.0 - 0.28 * clamp(-w, 0.0, 1.0);
    fragColor = vec4(b, 1.0) * a * qt_Opacity;
}
