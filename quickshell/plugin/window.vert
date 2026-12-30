#version 440
layout(location = 0) in vec4 at;
layout(location = 1) in vec2 uv;
layout(location = 0) out vec2 tex;
layout(location = 1) out vec2 spot;
layout(std140, binding = 0) uniform buf { mat4 matrix; vec4 crop; vec2 size; vec2 texel; float opacity; float radius; };
void main() { tex = crop.xy + uv * crop.zw; spot = uv * size; gl_Position = matrix * at; }
