#version 440
// The music as soft hills of light along the bottom of the screen: sixteen notes, joined by a smooth line.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 tone;
    vec4 l0;
    vec4 l1;
    vec4 l2;
    vec4 l3;
};

float note(int i) {
    i = clamp(i, 0, 15);
    vec4 v = i < 4 ? l0 : i < 8 ? l1 : i < 12 ? l2 : l3;
    return v[i - (i / 4) * 4];
}
// a cubic B-spline: it never overshoots, so the hill has no corners
float hill(float x) {
    float u = x * 15.0;
    int i = int(floor(u));
    float t = u - float(i), t2 = t * t, t3 = t2 * t;
    return (note(i - 1) * (1.0 - 3.0 * t + 3.0 * t2 - t3) + note(i) * (4.0 - 6.0 * t2 + 3.0 * t3) + note(i + 1) * (1.0 + 3.0 * t + 3.0 * t2 - 3.0 * t3) + note(i + 2) * t3) / 6.0;
}
// how high it stands at a place: the low notes at both sides, the high ones in the middle, and down to nothing at the very edges
float top(float across, float foot) {
    float side = min(across, 1.0 - across) * 2.0;
    float loud = pow(max(0.0, hill(max(0.0, side - 0.1) / 0.9)), 0.75) * mix(1.28, 0.47, smoothstep(0.55, 1.0, side));      // calmer in the middle
    return min(0.96, loud) * min(1.0, side / foot);
}
void main() {
    float up = 1.0 - qt_TexCoord0.y, px = 1.0 / itemSize.y;
    float front = top(qt_TexCoord0.x, 0.125), back = top(qt_TexCoord0.x, 0.27) * 0.93;
    float a = 0.60 * smoothstep(front + px, front - px, up) * (0.72 + 0.28 * up / max(front, 0.001));
    a += (1.0 - a) * 0.16 * smoothstep(back + px, back - px, up);
    a += (1.0 - a) * 0.45 * smoothstep(2.0 * px, 0.0, abs(up - front));
    a *= smoothstep(0.0, 0.01, front) * tone.a * qt_Opacity;
    fragColor = vec4(mix(tone.rgb, vec3(1.0), 0.12) * a, a);
}
