#version 440
layout(location = 0) in vec4 at;
layout(location = 1) in vec2 uv;
layout(location = 0) out vec2 part;
layout(std140, binding = 0) uniform buf { mat4 matrix; vec4 crop; vec4 base; vec2 size; float opacity; float radius; float dim; float lit; float shown; };
void main() { part = uv; gl_Position = matrix * at; }
