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

out vec4 frag_color;

float field(vec2 point, vec2 center, vec2 spread) {
  vec2 delta = (point - center) / spread;
  return exp(-dot(delta, delta));
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec2 point = pixel / u_size + u_shift;
  float pearl = 1.25 * field(point, vec2(0.15, 0.66), vec2(0.61, 0.58));
  float sky = field(point, vec2(0.12, 0.08), vec2(0.58, 0.36));
  float wisteria = field(point, vec2(0.95, 0.24), vec2(0.53, 0.42));
  float blush = field(point, vec2(0.87, 0.90), vec2(0.49, 0.35));
  vec3 mesh = (pearl * u_pearl + sky * u_sky + wisteria * u_wisteria
    + blush * u_blush) / (pearl + sky + wisteria + blush);
  // Static luminance grain also reduces banding in the broad transitions.
  float grain = fract(dot(floor(pixel), vec2(0.75487766, 0.56984029))) - 0.5;
  vec3 color = mix(u_pearl, mesh, u_strength) + grain * u_grain;
  frag_color = vec4(clamp(color, 0.0, 1.0), 1.0);
}
