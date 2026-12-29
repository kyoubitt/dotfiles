#version 440
// Umbra's clear glass: a rounded pane. With a `backdrop` picture it bends that picture along its rim like a thick lens;
// without one it is only the tint and the light on the rim, and the compositor supplies what is behind it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 tint;          // premultiplied, as Qt hands colours over
    vec2 size;
    vec2 origin;        // where the pane is on the backdrop
    vec2 screen;        // the backdrop's size
    float radius;
    float bend;         // px the picture is pulled in at the rim
    float bevel;        // px over which it straightens out
    float frost;        // px of softness
    float rim;          // 0..1 light on the edge
    float lined;        // 0 a pane, 1 a lens with a line of light all round
    float refracts;     // 1 with a backdrop
};
layout(binding = 1) uniform sampler2D backdrop;

vec3 look(vec2 p) {
    vec2 uv = clamp((origin + p) / screen, 0.001, 0.999);
    if (frost < 0.05) return texture(backdrop, uv).rgb;
    vec3 c = texture(backdrop, uv).rgb * 2.0;
    vec2 q = frost / screen;
    for (int i = 0; i < 8; i++) {
        float a = 0.7854 * float(i);
        vec2 o = vec2(cos(a), sin(a)) * q;
        c += texture(backdrop, clamp(uv + o, 0.001, 0.999)).rgb + texture(backdrop, clamp(uv + o * 0.5, 0.001, 0.999)).rgb;
    }
    return c / 18.0;
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 h = size * 0.5;
    float r = min(radius, min(h.x, h.y));
    vec2 c = p - h;
    vec2 q = abs(c) - h + r;
    float d = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
    float cover = clamp(0.5 - d, 0.0, 1.0);
    if (cover <= 0.0) { fragColor = vec4(0.0); return; }
    vec2 s = vec2(c.x < 0.0 ? -1.0 : 1.0, c.y < 0.0 ? -1.0 : 1.0);
    vec2 n = (q.x > 0.0 && q.y > 0.0) ? normalize(q) * s : (q.x > q.y ? vec2(s.x, 0.0) : vec2(0.0, s.y));

    float edge = 1.0 - clamp(-d / max(bevel, 1.0), 0.0, 1.0);
    float lens = edge * edge * edge;

    // light from the upper left; the far side catches a little of it on the way out
    float facing = dot(n, normalize(vec2(-0.45, -0.9)));
    float lit = facing > 0.0 ? 0.30 + 0.70 * facing * facing : 0.18 + 0.42 * facing * facing;
    float line = smoothstep(-2.0, -0.9, d);
    // a pane has no outline, only a little light where its upper edge turns; `lined` brings the line back for a lens
    float light = rim * (line * mix(0.16 * pow(max(facing, 0.0), 2.0), lit * 0.5, lined) + lens * 0.05 * max(facing, 0.0));
    // a faint sheen over the top of the pane
    light += rim * 0.035 * smoothstep(0.55, 0.0, p.y / size.y);

    vec4 col;
    if (refracts > 0.5) {
        vec2 o = -n * lens * bend;
        vec3 b = vec3(look(p + o * 0.92).r, look(p + o).g, look(p + o * 1.08).b);
        col = vec4(b * (1.0 - tint.a) + tint.rgb, 1.0);
    } else col = tint;
    col = col * (1.0 - light) + vec4(light);
    fragColor = col * cover * qt_Opacity;
}
