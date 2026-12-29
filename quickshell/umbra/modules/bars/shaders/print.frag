#version 440
// A fingerprint made of fine lines, for the reader: a light wanders over it while it waits, a band sweeps down it when a
// finger is read, it fills from the middle when it is right and tears for a moment when it is wrong.
// Build: qsb --qt6 -o print.frag.qsb print.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 ink;           // the lines at rest
    vec4 tone;          // what lights them
    vec4 bad;           // a try that is gone
    vec4 a;             // time, sweep 0..1 (0 and 1: none), right 0..1, torn 1..0
    vec4 b;             // saved so far 0..1, how lit it is altogether, size of the print, how alive 0..1
    vec4 c;             // tries gone, tries allowed, how visible those marks are, left glowing 0..1
};

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float soft(vec2 p) {
    return sin(p.x * 3.1 + 1.3) * cos(p.y * 2.7 - 0.6) + 0.5 * sin(p.x * 5.3 - p.y * 4.1 + 2.1);
}

void main() {
    float m = min(itemSize.x, itemSize.y);
    vec2 q = (qt_TexCoord0 * itemSize - itemSize * 0.5) / m;
    vec2 p = q / b.z;                                          // the print reaches from -1 to 1 up and down
    float px = 1.0 / (m * b.z);

    // torn: rows slip sideways
    float row = floor((p.y + 1.0) * 6.0);
    p.x += a.w * (hash(row) - 0.5) * 0.55;

    // ridges: arches round a core, running out downwards, bent a little so no two are alike
    vec2 g = p - vec2(0.02, 0.06);
    g.x += 0.10 * g.y * g.y * sign(g.y) + 0.035 * soft(g * 1.6);
    g.y += 0.045 * soft(g.yx * 1.5 + 3.0);
    float down = max(g.y, 0.0);
    float f = length(vec2(g.x * (1.0 + 0.10 * down), g.y < 0.0 ? g.y * 0.86 : down * 0.16));
    float n = 6.5, w = f * n;
    float id = floor(w), off = abs(fract(w) - 0.5) / n;        // how far from the middle of its ridge
    float wide = 0.034;
    float line = smoothstep(wide + px * 0.9, wide - px * 0.9, off);
    // small gaps, as real ones have
    float side = g.x < 0.0 ? -1.0 : 1.0, along = g.y < 0.0 ? atan(-g.y, abs(g.x)) : -g.y * 2.0;     // up the arch, then down the leg
    float cut = hash(id * 3.7 + side) * 2.6 - 1.7;
    line *= smoothstep(0.0, px * 3.0, abs(along - cut) - 0.05 / max(f, 0.15) * 0.45);
    float shape = length(p / vec2(0.80, 1.0));
    line *= smoothstep(1.0, 0.93, shape);

    // the light on it
    float t = a.x;
    vec2 at = vec2(sin(t * 0.83) * 0.55, cos(t * 0.61) * 0.7);
    float wander = exp(-dot(p - at, p - at) * 4.5) * b.w;
    float sweeping = a.y > 0.0 && a.y < 1.0 ? 1.0 : 0.0;
    float bandY = -1.25 + 2.5 * a.y;
    float band = exp(-pow((p.y - bandY) * 7.0, 2.0)) * sweeping;
    float passed = max(smoothstep(0.03, -0.03, p.y - bandY) * sweeping, c.w);
    float saved = smoothstep(0.02, -0.02, (1.0 - p.y) * 0.5 - b.x) * step(0.001, b.x);
    float right = smoothstep(a.z * 1.25, a.z * 1.25 - 0.2, shape) * step(0.001, a.z);

    float lit = clamp(max(max(saved, right), max(passed * 0.85, a.w)) + wander * 0.8, 0.0, 1.0);
    vec3 col = mix(ink.rgb, tone.rgb, lit);
    col = mix(col, vec3(1.0), clamp(band * 0.8 + wander * 0.25 + right * 0.15, 0.0, 1.0));
    float alpha = line * clamp(0.42 + 0.58 * max(lit, band), 0.0, 1.0) * b.y;
    vec4 o = vec4(col * alpha, alpha);

    // the band itself and a breath of light round what is lit
    float air = smoothstep(1.15, 0.6, shape) * (band * 0.34 + passed * 0.05 + right * 0.10 + wander * 0.05) * b.y;
    o += vec4(tone.rgb * air, air) * (1.0 - o.a);

    // the tries, as marks under the ring
    if (c.z > 0.0) {
        float th = atan(q.x, q.y), gap = 0.20, i = floor(th / gap + c.y * 0.5);
        if (i >= 0.0 && i < c.y) {
            float mid = (i + 0.5 - c.y * 0.5) * gap, r = 0.445;
            vec2 e = vec2(sin(mid), cos(mid)) * r, dir = vec2(cos(mid), -sin(mid));
            vec2 z = q - e;
            float d = length(z - dir * clamp(dot(z, dir), -0.022, 0.022)) - 0.009;
            float s = smoothstep(1.0 / m, -1.0 / m, d) * c.z;
            float gone = step(i + 0.5, c.x);
            vec4 k = gone > 0.5 ? vec4(bad.rgb, 1.0) : vec4(ink.rgb, 1.0) * 0.4;
            o = k * s + o * (1.0 - s * k.a);
        }
    }
    fragColor = o * qt_Opacity;
}
