#version 440
// One card of Alt+Tab: a window with round corners, turned away. The edge is worked out on the screen, so it stays smooth
// at any angle; the picture is the mean of nine points inside each pixel, so small ones do not flicker.
layout(location = 0) in vec2 part;
layout(location = 0) out vec4 color;
layout(std140, binding = 0) uniform buf { mat4 matrix; vec4 crop; vec4 base; vec2 size; float opacity; float radius; float dim; float lit; float shown; };
layout(binding = 1) uniform sampler2D picture;
void main() {
    vec2 p = clamp(part, 0.0, 1.0), dx = dFdx(part) / 3.0, dy = dFdy(part) / 3.0;
    vec4 sum = vec4(0.0);
    for (int i = -1; i <= 1; i++) for (int k = -1; k <= 1; k++) sum += texture(picture, crop.xy + clamp(p + dx * float(i) + dy * float(k), 0.0, 1.0) * crop.zw);
    sum *= shown / 9.0;
    vec3 c = sum.rgb + base.rgb * (1.0 - sum.a);
    // light falls on the near side of a turned card, the far side lies in shade. lit: below 0 it is turned the other way
    float far = lit < 0.0 ? 1.0 - p.x : p.x, turned = abs(lit);
    c = mix(c, vec3(1.0), turned * 0.10 * (1.0 - smoothstep(0.0, 0.4, far)));
    c *= 1.0 - turned * 0.35 * smoothstep(0.3, 1.0, far);
    c *= 1.0 - dim;
    c += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 160.0;      // no steps in the shade
    vec2 e = abs(part * size - size * 0.5) - size * 0.5 + radius;
    float d = min(max(e.x, e.y), 0.0) + length(max(e, vec2(0.0))) - radius;
    float a = clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0) * opacity;
    color = vec4(c * a, a);
}
