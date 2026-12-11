#version 460 core

#include <flutter/runtime_effect.glsl>

// Paper-grain fill for pencil and crayon strokes.
//
// The grain is fixed to the page, not the screen, so it never swims when
// the view pans or the raster is retaken: device = page * uMap.x + uMap.yz.

uniform vec4 uColor;     // straight-alpha RGBA, 0..1
uniform vec3 uMap;       // page-to-device scale, then device offset x, y
uniform float uGrain;    // grain cell size in page units
uniform float uTooth;    // noise level where ink starts to take
uniform float uContrast; // half-width of the take-up ramp; small = hard gaps
uniform float uFloor;    // ink left in the paper's valleys (0..1)
uniform float uCoarse;   // weight of the coarse paper tooth (0..1)

out vec4 fragColor;

// Sine-free hash (Dave Hoskins), stable at large coordinates.
float hash(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  float a = hash(i);
  float b = hash(i + vec2(1.0, 0.0));
  float c = hash(i + vec2(0.0, 1.0));
  float d = hash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void main() {
  vec2 page = (FlutterFragCoord().xy - uMap.yz) / uMap.x;
  // Wrapping keeps float precision far from the page origin.
  vec2 g = mod(page / uGrain, 4096.0);
  // Fine fibres, a coarser paper tooth and a little speckle.
  float fine = 0.75 * noise(g * vec2(1.0, 1.6)) + 0.25 * noise(g * 2.3 + 5.0);
  float n = mix(fine, noise(g * 0.37 + 17.0), uCoarse);
  float take = smoothstep(uTooth - uContrast, uTooth + uContrast, n);
  float a = uColor.a * mix(uFloor, 1.0, take);
  fragColor = vec4(uColor.rgb * a, a);
}
