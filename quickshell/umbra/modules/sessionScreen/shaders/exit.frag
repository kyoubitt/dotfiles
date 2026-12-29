#version 440
// How the desktop goes when a power button has fired. kind 0 log out: two doors slide shut. 1 sleep: eyes fall shut, a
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
        // light falls through the gap onto the door edges, and stays as a line until it, too, goes out
        float tall = mix(0.5, 0.0, b), v = smoothstep(tall + 0.02, tall - 0.06, abs(p.y));
        float edge = smoothstep(0.0, 0.25, a) * v * (1.0 - smoothstep(0.75, 1.0, b));
        glow += tone.rgb * exp(-max(d, 0.0) / (0.02 + 0.10 * a * (1.0 - b))) * 0.55 * edge * dark;
        glow += hot * exp(-abs(d) / 0.0022) * edge;
        // four panels in each door, only just there
        vec2 q = vec2(fract(max(d, 0.0) / 0.42), fract((p.y + 0.5) / 0.5)), k = abs(q - 0.5);
        float frame = smoothstep(0.015, 0.0, abs(max(k.x * 0.42, k.y * 0.5) - 0.185));
        body += tone.rgb * frame * 0.10 * exp(-max(d, 0.0) / 0.5) * edge * dark;
    } else if (kind < 1.5) {
        float lid = (1.0 - a) * 1.15 * (1.0 - pow(p.x / (half_ * 1.5), 2.0)), d = abs(p.y) - lid;
        float soft = 0.02 + 0.10 * a;
        dark = smoothstep(-soft, 0.0, d);
        dark = max(dark, 0.55 * a);                                // tired eyes see less
        glow += tone.rgb * exp(-abs(d) / 0.012) * 0.45 * a * (1.0 - smoothstep(0.9, 1.0, a)) * dark;
        if (b > 0.0) {
            vec2 g = p * 26.0, c = floor(g); vec2 o = vec2(hash(c), hash(c + 7.0)) * 0.8 + 0.1;
            float pick = step(0.86, hash(c + 3.0)), tw = 0.55 + 0.45 * sin(time * (1.0 + 2.0 * hash(c + 9.0)) + hash(c) * TAU);
            glow += vec3(0.95) * pick * tw * smoothstep(0.075, 0.0, length(fract(g) - o)) * b * smoothstep(0.12, 0.3, length(p));
            vec2 m = p - vec2(0.0, 0.16 * (1.0 - b)); float r = 0.085;
            float disc = smoothstep(px, -px, length(m) - r), bite = smoothstep(-px, px, length(m - vec2(0.038, -0.026)) - r * 0.86);
            glow += mix(tone.rgb, vec3(1.0), 0.6) * disc * bite * b;
            glow += tone.rgb * exp(-max(length(m) - r, 0.0) / 0.06) * 0.28 * b * (1.0 - disc);
        }
    } else if (kind < 2.5) {
        float ang = atan(p.x, -p.y); ang = ang < 0.0 ? ang + TAU : ang;
        float r = length(p), hand = a * TAU, d = (ang - hand) * r;  // how far behind (<0) or ahead of the hand
        dark = a >= 1.0 ? 1.0 : smoothstep(px, -px, d);
        float on = smoothstep(0.0, 0.04, a) * (1.0 - smoothstep(0.96, 1.0, a));
        float behind = max(-(ang - hand), 0.0);
        glow += tone.rgb * exp(-behind * 5.0) * step(ang, hand) * 0.45 * on * exp(-r * 0.6);
        glow += hot * exp(-abs(d) / 0.0022) * on;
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
        dark = max(dark, 0.35 * a * step(0.5, fract(qt_TexCoord0.y * size.y / 4.0)) * (1.0 - a));
        float flash = smoothstep(0.7, 0.9, b) * (1.0 - smoothstep(0.9, 1.0, b));
        glow += hot * flash * (exp(-length(p) / 0.02) + 0.6 * exp(-abs(p.y) / 0.002) * exp(-abs(p.x) / 0.16));
    }
    glow += body;
    // a little noise, so the soft light has no steps
    glow += (hash(gl_FragCoord.xy) - 0.5) / 255.0 * step(0.004, glow.r + glow.g + glow.b);
    float cover = max(dark, clamp(max(glow.r, max(glow.g, glow.b)), 0.0, 1.0));
    fragColor = vec4(clamp(glow, 0.0, 1.0), cover) * qt_Opacity;
}
