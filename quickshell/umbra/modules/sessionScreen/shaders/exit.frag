#version 440
// How the desktop goes when a power button has fired. kind 0 log out: the dark closes in from both sides. 1 sleep: eyes fall shut, a
// moon comes up. 2 restart: a hand of light sweeps the dark once round. 3 shut down: an old screen going off.
// a: the closing, 0..1 (over 1 for the blink). b: what comes after it, 0..1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float kind;
    float a;
    float b;
    float time;
    vec2 size;
    vec4 tone;
};
const float TAU = 6.2831853;
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

void main() {
    // the middle is 0, the screen is 1 high
    vec2 p = (qt_TexCoord0 - 0.5) * vec2(size.x / size.y, 1.0);
    float px = 1.0 / size.y, half_ = 0.5 * size.x / size.y;
    vec3 hot = mix(tone.rgb, vec3(1.0), 0.55);
    float dark = 0.0;
    vec3 glow = vec3(0.0), body = vec3(0.0);
    if (kind < 0.5) {
        float gap = (1.0 - a) * (half_ + 0.02) - 3.0 * px * a, d = abs(p.x) - gap;
        dark = smoothstep(-px, px, d);
        // the light that still falls through lies softly on both sides, thins to a line and shortens until the ring takes it over
        float tall = mix(0.5, 0.0, b * b), v = smoothstep(tall + 0.10, tall - 0.10, abs(p.y));
        float edge = smoothstep(0.0, 0.3, a) * v * (1.0 - smoothstep(0.7, 1.0, b)), far = max(d, 0.0);
        glow += tone.rgb * (0.50 * exp(-far / (0.012 + 0.05 * a * (1.0 - b))) + 0.22 * exp(-far / (0.05 + 0.30 * a * (1.0 - b)))) * edge * dark;
        glow += hot * exp(-d * d / 0.000012) * edge * smoothstep(0.55, 1.0, a);
    } else if (kind < 1.5) {
        float lid = (1.0 - a) * 1.15 * (1.0 - pow(p.x / (half_ * 1.5), 2.0)), d = abs(p.y) - lid;
        float soft = 0.05 + 0.16 * a;
        dark = smoothstep(-soft, 0.0, d);
        dark = max(dark, 0.55 * a);                                // tired eyes see less
        glow += tone.rgb * exp(-abs(d) / 0.05) * 0.22 * a * (1.0 - smoothstep(0.9, 1.0, a)) * dark;
        if (b > 0.0) {
            vec2 g = p * 22.0, c = floor(g); vec2 o = vec2(hash(c), hash(c + 7.0)) * 0.8 + 0.1;
            float pick = step(0.84, hash(c + 3.0)), tw = 0.6 + 0.4 * sin(time * (1.0 + 2.0 * hash(c + 9.0)) + hash(c) * TAU);
            float turn = smoothstep(0.0, 0.35, b - 0.65 * hash(c + 11.0)), big = 0.035 + 0.05 * hash(c + 5.0);     // one after the other
            glow += mix(vec3(1.0), tone.rgb, 0.4 * hash(c + 13.0)) * pick * tw * turn * smoothstep(big, 0.0, length(fract(g) - o)) * smoothstep(0.17, 0.34, length(p - vec2(0.0, -0.03)));
            vec2 m = p - vec2(0.0, -0.03 + 0.20 * (1.0 - b)); float r = 0.115;
            float disc = smoothstep(1.5 * px, -1.5 * px, length(m) - r), bite = smoothstep(-1.5 * px, 1.5 * px, length(m - vec2(0.052, -0.034)) - r * 0.86);
            glow += mix(tone.rgb, vec3(1.0), 0.55 + 0.25 * smoothstep(-r, r, -m.y)) * disc * bite * b;
            glow += tone.rgb * exp(-max(length(m) - r, 0.0) / 0.09) * 0.24 * b * (1.0 - disc);
        }
    } else if (kind < 2.5) {
        float ang = atan(p.x, -p.y); ang = ang < 0.0 ? ang + TAU : ang;
        float r = length(p), hand = a * TAU, d = (ang - hand) * r;  // how far behind (<0) or ahead of the hand
        dark = a >= 1.0 ? 1.0 : smoothstep(px, -px, d);
        float on = smoothstep(0.0, 0.04, a) * (1.0 - smoothstep(0.96, 1.0, a));
        float behind = max(-(ang - hand), 0.0);
        glow += tone.rgb * exp(-behind * 5.0) * step(ang, hand) * 0.45 * on * exp(-r * 0.6);
        glow += hot * (0.8 * exp(-abs(d) / 0.0026) + 0.25 * exp(-abs(d) / 0.02)) * on * smoothstep(0.0, 0.12, r);
        // the same light keeps running round the ring
        float head = mod(hand + time * 3.4, TAU), tail = mod(head - ang, TAU);
        float ring = exp(-abs(r - 96.0 / 1080.0) / 0.0028);
        glow += hot * ring * (step(ang, hand) * 0.35 * (1.0 - b) + exp(-tail * 1.1) * smoothstep(0.0, 0.3, a));
        glow += tone.rgb * exp(-abs(r - 96.0 / 1080.0) / 0.03) * exp(-tail * 1.4) * 0.35 * smoothstep(0.2, 0.9, a);
    } else {
        // the picture is pressed into a line, the line into a point, the point goes out with a last flash
        float tall = max(0.5 * (1.0 - a), 0.0014), wide = half_ * (1.0 - b) + 0.002;
        float dy = abs(p.y) - tall, dx = abs(p.x) - wide;
        float in_ = smoothstep(px, -px, dy) * smoothstep(px, -px, dx), out_ = smoothstep(0.86, 1.0, b);
        dark = 1.0 - in_ * (1.0 - smoothstep(0.7, 1.0, a));
        float white = pow(a, 2.5);
        glow += mix(hot, vec3(1.0), 0.5) * in_ * white * (1.0 - out_);
        float line = exp(-max(dy, 0.0) / (0.004 + 0.05 * a)) * smoothstep(0.02, -0.02, dx);
        glow += tone.rgb * line * 0.7 * a * (1.0 - out_);
        // scan lines while there is still a picture
        dark = max(dark, 0.18 * a * (0.5 + 0.5 * sin(qt_TexCoord0.y * size.y * TAU / 4.0)) * (1.0 - a));
        float flash = smoothstep(0.7, 0.9, b) * (1.0 - smoothstep(0.9, 1.0, b));
        glow += hot * flash * (exp(-length(p) / 0.02) + 0.6 * exp(-abs(p.y) / 0.002) * exp(-abs(p.x) / 0.16));
    }
    glow += body;
    // a little noise, so the soft light has no steps
    glow += (hash(gl_FragCoord.xy) - 0.5) / 255.0 * step(0.004, glow.r + glow.g + glow.b);
    float cover = max(dark, clamp(max(glow.r, max(glow.g, glow.b)), 0.0, 1.0));
    fragColor = vec4(clamp(glow, 0.0, 1.0), cover) * qt_Opacity;
}
