#version 440
// The equaliser's lightning: three strands from knob to knob. Each is a chain of short straight pieces, held at the knobs
// and always on its way to somewhere new.
// Build: qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o bolt.frag.qsb bolt.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float head;         // how far it has come, 0 to 9
    float gone;         // 0 there, 1 faded away
    float clock;
    vec2 size;
    vec4 tint;
    vec4 knobsA;        // the knobs' heights in pixels
    vec4 knobsB;
    vec4 knobsC;
};

const float PIECES = 5.0;

float knob(float i) {
    int k = int(clamp(i, 0.0, 9.0) + 0.5);
    vec4 four = k < 4 ? knobsA : k < 8 ? knobsB : knobsC;
    int r = k < 4 ? k : k < 8 ? k - 4 : k - 8;
    return r == 0 ? four.x : r == 1 ? four.y : r == 2 ? four.z : four.w;
}
vec2 dice(float a, float b) { return fract(sin(vec2(a * 12.71 + b * 31.17, a * 26.95 + b * 18.33)) * 4375.85) * 2.0 - 1.0; }

// joint n of a strand: on the straight line between two knobs, thrown aside by up to `wild` pixels
vec2 joint(float n, float strand, float wild) {
    float at = n / PIECES, i = floor(at + 0.001), part = at - i;
    vec2 p = vec2((at + 0.5) * size.x / 10.0, mix(knob(i), knob(i + 1.0), part));
    float loose = part < 0.01 ? 0.0 : 1.0;
    float when = clock * 5.5 + strand * 0.37, seed = n + strand * 57.0;
    return p + mix(dice(seed, floor(when)), dice(seed, floor(when) + 1.0), fract(when)) * vec2(0.55, 1.2) * wild * loose;
}
float strand(vec2 p, float which, float wild, float thick) {
    float last = head * PIECES, mid = floor((p.x / size.x * 10.0 - 0.5) * PIECES), near = 1e4;
    for (int k = -3; k <= 3; k++) {
        float n = mid + float(k);
        if (n < 0.0 || n >= last || n >= 9.0 * PIECES) continue;
        vec2 a = joint(n, which, wild), b = mix(a, joint(n + 1.0, which, wild), min(1.0, last - n)), ab = b - a;
        near = min(near, length(p - a - ab * clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0)));
    }
    return 1.0 - smoothstep(thick - 0.6, thick + 0.6, near);
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    float wide = strand(p, 2.0, 13.0, 4.6) * 0.36, bright = strand(p, 1.0, 11.0, 2.9) * 0.72, core = strand(p, 0.0, 1.3, 1.25);
    vec4 c = vec4(tint.rgb, 1.0) * wide;
    c = mix(c, vec4(mix(tint.rgb, vec3(1.0), 0.28), 1.0), bright);
    c = mix(c, vec4(1.0), core);
    fragColor = c * (1.0 - gone) * qt_Opacity;
}
