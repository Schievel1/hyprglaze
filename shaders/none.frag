#version 300 es
precision highp float;

uniform vec3 iResolution;
uniform vec3 iPaletteBg;

out vec4 fragColor;

void main() {
    vec2 uv = gl_FragCoord.xy / iResolution.xy;
    vec3 col = iPaletteBg;
    fragColor = hyprglazeColor(vec3(0.0), col, 0.0);
}
