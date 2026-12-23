#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// Soapstone worktop. Drawn once into a texture at startup.

uniform vec2 uSize;
out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
             mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
  float a = 0.5, s = 0.0;
  for (int i = 0; i < 5; i++) {
    s += a * noise(p);
    p = mat2(1.6, 1.2, -1.2, 1.6) * p;
    a *= 0.5;
  }
  return s;
}

// The dried ring a wet beaker leaves behind.
float stain(vec2 p, vec2 c, float r) {
  float d = abs(distance(p, c) - r + 3.0 * noise(p * 0.05));
  return smoothstep(2.6, 0.0, d) * (0.35 + 0.65 * noise(p * 0.03 + c));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 warp = vec2(fbm(p * 0.006), fbm(p * 0.006 + 5.2));
  float cloud = fbm(p * 0.009 + warp * 2.4);
  // Long, sparse seams running one way, as they do in quarried stone.
  vec2 grain = vec2(p.x * 0.0016 + p.y * 0.0011, p.y * 0.0042 - p.x * 0.0021);
  float vein = 1.0 - abs(2.0 * fbm(grain + warp * 0.22 + 11.0) - 0.98);
  vein = pow(vein, 44.0) * noise(p * 0.012);
  vec3 col = mix(vec3(0.185, 0.225, 0.225), vec3(0.315, 0.36, 0.35), cloud);
  col += vein * vec3(0.075, 0.085, 0.08);
  col += (hash(floor(p * 2.0)) - 0.5) * 0.028;
  float rings = stain(p, vec2(352.0, 462.0), 40.0) + stain(p, vec2(30.0, 40.0), 52.0)
              + stain(p, vec2(330.0, uSize.y - 60.0), 46.0);
  col += rings * 0.05;
  fragColor = vec4(col, 1.0);
}
