#version 440
// Looking for devices: soft waves running out from the bubble and a light that sweeps round it (OrbitPanel).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 tone;
    vec2 size;
    float ball;         // the bubble's radius
    float sweep;        // where the light is, radians, clockwise from the right
    float wave;         // 0..1, one wave's way out
};
const float TAU = 6.2831853;

void main() {
    vec2 p = qt_TexCoord0 * size - size * 0.5;
    float r = length(p);
    // it reaches the short sides and is gone before the corners
    vec2 e = p / (size * 0.5);
    float inside = smoothstep(0.0, 1.5, r - ball + 1.0);
    float away = (1.0 - smoothstep(0.35, 1.0, length(e))) * inside;
    float span = size.x * 0.5 - ball;

    float light = 0.0;
    for (int i = 0; i < 3; i++) {
        float k = fract(wave + float(i) / 3.0);
        float d = r - ball - k * span;                        // ahead of the crest it is dark, behind it trails off
        float crest = smoothstep(7.0, 0.0, d) * smoothstep(-64.0, 0.0, d);
        light += crest * (1.0 - k) * (1.0 - k) * 0.30;
    }
    float behind = mod(sweep - atan(p.y, p.x), TAU);         // how long ago the light was here
    light += pow(max(0.0, 1.0 - behind / 1.75), 2.2) * 0.42 * smoothstep(0.0, 0.03, behind);
    // too soft a slope would show steps
    float grain = (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 180.0;
    float a = clamp(light * away + grain * away, 0.0, 1.0) * tone.a;
    fragColor = vec4(tone.rgb, 1.0) * a * qt_Opacity;
}
