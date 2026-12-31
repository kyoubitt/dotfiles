#version 440
// Umbra's clear glass, hanging from a screen edge: far corners are round, near ones flare out into the edge like a drop
// leaving a surface. A sheet can be drawn in two windows (a bar tab and the popup under it): both know the whole shape.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 tint;          // premultiplied, as Qt hands colours over
    vec2 size;          // this item
    vec2 body;          // the whole sheet: along the edge, away from it
    vec2 start;         // where this item begins on the sheet
    vec2 corners;       // 1: the sheet starts (x) or ends (y) in a screen corner
    float side;         // 0 top, 1 bottom, 2 left, 3 right
    float radius;
    float flare;
    float bevel;
    float rim;
    vec4 glow;          // premultiplied: a light laid over the glass
    float glowDeep;     // how far from the edge it reaches
    vec2 origin;        // where this item is on the screen
    vec2 screen;
    float brings;       // 1: it brings the softened wallpaper itself, 0: the compositor shows what is behind
};
layout(binding = 1) uniform sampler2D backdrop;

float join(float a, float b, float r) {
    vec2 u = max(vec2(r - a, r - b), vec2(0.0));
    return max(r, min(a, b)) - length(u);
}
float shape(vec2 q) {
    float far = 4000.0;
    vec2 lo = vec2(corners.x > 0.5 ? -far : 0.0, -far);
    vec2 hi = vec2(corners.y > 0.5 ? body.x + far : body.x, body.y);
    vec2 h = (hi - lo) * 0.5, e = abs(q - (lo + hi) * 0.5) - h + radius;
    float d = min(max(e.x, e.y), 0.0) + length(max(e, vec2(0.0))) - radius;
    d = join(d, q.y + 1.0, flare);
    if (corners.x > 0.5) d = join(d, q.x + 1.0, flare);
    if (corners.y > 0.5) d = join(d, body.x + 1.0 - q.x, flare);
    return d;
}
// item pixels to (along, away)
vec2 place(vec2 p) {
    if (side < 0.5) return start + p;
    if (side < 1.5) return start + vec2(p.x, size.y - p.y);
    if (side < 2.5) return start + vec2(p.y, p.x);
    return start + vec2(p.y, size.x - p.x);
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 at = place(p);
    float d = shape(at);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    if (cover <= 0.0) { fragColor = vec4(0.0); return; }
    vec2 n = vec2(shape(place(p + vec2(0.5, 0.0))) - shape(place(p - vec2(0.5, 0.0))), shape(place(p + vec2(0.0, 0.5))) - shape(place(p - vec2(0.0, 0.5))));
    n /= max(length(n), 0.0001);
    float edge = 1.0 - clamp(-d / max(bevel, 1.0), 0.0, 1.0);
    // no outline: only the glass is a touch lighter where it turns
    float facing = dot(n, normalize(vec2(-0.45, -0.9)));
    float light = rim * edge * edge * edge * 0.02 * max(facing, 0.0);
    // above the usual (1, clear glass 1.25) light falls on it from above
    light += max(rim - 1.3, 0.0) * 0.035 * smoothstep(0.6, 0.0, at.y / body.y);
    vec4 lamp = glow * (1.0 - smoothstep(glowDeep, glowDeep * 1.8, at.y));
    vec4 glass = tint * (1.0 - lamp.a) + lamp;
    if (brings > 0.5) glass = vec4(texture(backdrop, clamp((origin + p) / screen, 0.001, 0.999)).rgb * (1.0 - glass.a) + glass.rgb, 1.0);
    fragColor = (glass * (1.0 - light) + vec4(light)) * cover * qt_Opacity;
}
