#include <flutter/runtime_effect.glsl>

// Independent four-field mesh inspired by the Wisteria haze palette.
uniform vec2 u_size;
uniform vec2 u_shift;
uniform float u_strength;
uniform float u_grain;
uniform vec3 u_pearl;
uniform vec3 u_wisteria;
uniform vec3 u_blush;
uniform vec3 u_sky;
uniform float u_time;

out vec4 frag_color;

float field(vec2 point, vec2 center, vec2 spread) {
  vec2 delta = (point - center) / spread;
  return exp(-dot(delta, delta));
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec2 point = pixel / u_size + u_shift;
  float t = u_time * 0.45;
  vec2 pearlPos = vec2(0.15, 0.66) + vec2(0.08 * sin(t * 0.80), 0.07 * (cos(t * 0.65) - 1.0));
  vec2 skyPos = vec2(0.12, 0.08) + vec2(0.12 * sin(t * 0.92), 0.06 * sin(t * 0.73));
  vec2 wisteriaPos = vec2(0.95, 0.24) + vec2(-0.12 * sin(t * 0.85), 0.11 * sin(t * 0.68));
  vec2 blushPos = vec2(0.87, 0.90) + vec2(-0.10 * sin(t * 0.76), -0.09 * sin(t * 0.96));
  float pearl = (1.25 + 0.16 * sin(t * 0.70))
    * field(point, pearlPos, vec2(0.61, 0.58) * (1.0 + 0.08 * sin(t * 0.62)));
  float sky = (1.0 + 0.22 * sin(t * 0.88))
    * field(point, skyPos, vec2(0.58, 0.36) * (1.0 + 0.11 * (cos(t * 0.77) - 1.0)));
  float wisteria = (1.0 + 0.24 * sin(t * 0.95))
    * field(point, wisteriaPos, vec2(0.53, 0.42) * (1.0 + 0.12 * sin(t * 0.81)));
  float blush = (1.0 + 0.22 * sin(t * 0.74))
    * field(point, blushPos, vec2(0.49, 0.35) * (1.0 + 0.10 * (cos(t * 0.90) - 1.0)));
  vec3 mesh = (pearl * u_pearl + sky * u_sky + wisteria * u_wisteria
    + blush * u_blush) / (pearl + sky + wisteria + blush);
  // Static luminance grain also reduces banding in the broad transitions.
  float grain = fract(dot(floor(pixel), vec2(0.75487766, 0.56984029))) - 0.5;
  vec3 color = mix(u_pearl, mesh, u_strength) + grain * u_grain;
  frag_color = vec4(clamp(color, 0.0, 1.0), 1.0);
}
