#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The bath and whatever is lying in it. One pass, because the surface bends
// the light coming off the paper: refraction has to know about the print.

uniform vec2 uSize;
uniform float uTime;
uniform float uDevelop; // 0 blank paper, ~0.55 full silver image, 1 colour
uniform float uPaper;   // 0 negative, 1 photographic paper
uniform float uPresent;
uniform vec4 uPrint;    // centre x, y, width, height
uniform float uRot;
uniform vec2 uSlosh;
uniform vec4 uR0;       // ripples: x, y, age, strength
uniform vec4 uR1;
uniform vec4 uR2;
uniform vec4 uR3;
uniform vec4 uR4;
uniform vec4 uR5;
uniform sampler2D uPhoto;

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
  return noise(p) * 0.55 + noise(p * 2.1 + 7.3) * 0.29 + noise(p * 4.3 + 1.7) * 0.16;
}

float ring(vec2 p, vec4 r) {
  if (r.w <= 0.0) return 0.0;
  float d = distance(p, r.xy) - r.z * 135.0;
  return r.w * sin(d * 0.19) * exp(-d * d / 900.0) * exp(-r.z * 1.7);
}

float surface(vec2 p) {
  float h = ring(p, uR0) + ring(p, uR1) + ring(p, uR2)
          + ring(p, uR3) + ring(p, uR4) + ring(p, uR5);
  float t = uTime;
  h += 0.09 * sin(p.x * 0.035 + t * 1.1) + 0.08 * sin(p.y * 0.045 - t * 0.9 + p.x * 0.012);
  vec2 c = p - uSize * 0.5;
  // The wave that runs wall to wall when the tray is rocked.
  h += uSlosh.x * 1.5 * sin(c.x * 0.021) + uSlosh.y * 1.5 * sin(c.y * 0.026);
  h += length(uSlosh) * 0.5 * sin(c.x * 0.07 + c.y * 0.04 + t * 6.0);
  return h;
}

vec3 sheet(vec2 q, out float cover) {
  float s = sin(-uRot), c = cos(-uRot);
  vec2 l = q - uPrint.xy;
  l = vec2(c * l.x - s * l.y, s * l.x + c * l.y);
  vec2 b = abs(l) - uPrint.zw * 0.5;
  float edge = max(b.x, b.y);
  cover = uPresent * smoothstep(0.7, -0.7, edge);
  if (cover <= 0.0) return vec3(0.0);

  float inset = uPrint.z * 0.04;
  float image = smoothstep(0.4, -0.4, edge + inset);
  vec2 uv = l / (uPrint.zw - 2.0 * inset) + 0.5;
  vec3 photo = texture(uPhoto, clamp(uv, 0.002, 0.998)).rgb;
  float luma = dot(photo, vec3(0.299, 0.587, 0.114));

  vec3 base = vec3(0.98, 0.62, 0.38);
  vec3 negative = mix(base, base - vec3(0.82, 0.55, 0.34) * photo, image);
  vec3 white = vec3(0.955, 0.95, 0.935);

  // Shadows hold the most exposed silver, so they arrive first. Noise keeps
  // the developer from working evenly across the sheet.
  float patchy = fbm(l * 0.021 + 3.0);
  float silver = clamp(uDevelop / 0.55 * 2.35 - luma * 0.95 - patchy * 0.4, 0.0, 1.0);
  silver = silver * silver * (3.0 - 2.0 * silver);
  vec3 mono = mix(white, vec3(pow(luma, 1.12)), silver);

  // Colour then soaks out from the middle with a ragged wet edge.
  float reach = length(l / uPrint.zw) * 1.35 + fbm(l * 0.03 - 9.0) * 0.75;
  float dye = clamp((uDevelop - 0.55) / 0.45 * 2.3 - reach, 0.0, 1.0);
  dye = smoothstep(0.0, 0.55, dye);
  vec3 colour = mix(mono, photo, dye);
  float front = dye * (1.0 - dye) * 4.0;
  colour = mix(colour, photo * 1.25, front * 0.35);

  vec3 developed = mix(white, colour, image);
  return mix(negative, developed, smoothstep(0.0, 1.0, uPaper));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  const float e = 1.5;
  float h = surface(p);
  vec2 g = vec2(surface(p + vec2(e, 0)) - h, surface(p + vec2(0, e)) - h) / e;
  vec2 q = p + g * 30.0;

  // Enamel floor, shaded towards the walls where the liquid is in shadow.
  vec2 w = min(q, uSize - q);
  float wall = smoothstep(0.0, 46.0, min(w.x, w.y));
  float pool = 1.0 - smoothstep(0.1, 1.05, length((q - uSize * vec2(0.42, 0.36)) / uSize));
  vec3 floorCol = mix(vec3(0.44, 0.50, 0.52), vec3(0.62, 0.68, 0.685), wall);
  floorCol *= 0.80 + 0.36 * pool;

  float s = sin(-uRot), c = cos(-uRot);
  vec2 l = q - uPrint.xy - vec2(3.0, 6.0);
  l = vec2(c * l.x - s * l.y, s * l.x + c * l.y);
  vec2 b = abs(l) - uPrint.zw * 0.5;
  float shade = smoothstep(9.0, -7.0, max(b.x, b.y)) * uPresent;
  floorCol *= 1.0 - 0.42 * shade;

  float cover;
  vec3 paper = sheet(q, cover);
  vec3 col = mix(floorCol, paper, cover);

  // Light focused through the crests onto whatever is below.
  float curve = surface(p + vec2(6, 0)) + surface(p - vec2(6, 0))
              + surface(p + vec2(0, 6)) + surface(p - vec2(0, 6)) - 4.0 * h;
  col *= 1.0 + clamp(-curve * 0.55, -0.16, 0.34);
  col *= vec3(0.965, 0.985, 0.975);

  // The lamp, reflected.
  vec3 n = normalize(vec3(-g * 9.0, 1.0));
  float spec = pow(max(dot(n, normalize(vec3(-0.34, -0.52, 1.0))), 0.0), 60.0);
  float glare = smoothstep(0.35, 1.0, noise(vec2(p.x * 0.006 + n.x * 2.2, p.y * 0.012 + n.y * 2.2 + 4.0)));
  col += spec * 0.55 + glare * 0.10;

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
