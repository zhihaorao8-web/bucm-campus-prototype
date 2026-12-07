#include <flutter/runtime_effect.glsl>

// Independent wet pigment wash. Coarse flow shapes the stain, and finer
// layers break up pigment and concentrate it along the edge of the wash.
uniform vec2 u_size;
uniform vec2 u_shift;
uniform float u_strength;
uniform float u_grain;
uniform vec3 u_deep;
uniform vec3 u_pigment;
uniform vec3 u_mist;
uniform vec3 u_warmth;
uniform float u_time;
uniform vec3 u_paper;
uniform float u_rotation;

out vec4 frag_color;

float hash(vec2 point) {
  vec2 p = fract(point * vec2(0.127, 0.257));
  p += dot(p, p.yx + 19.19);
  return fract(p.x * p.y);
}

float noise(vec2 point) {
  vec2 cell = floor(point);
  vec2 f = fract(point);
  vec2 t = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash(cell), hash(cell + vec2(1.0, 0.0)), t.x),
    mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), t.x),
    t.y
  );
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec2 uv = pixel / u_size;
  float t = u_time * 0.42;
  vec2 drift = vec2(0.082 * sin(t * 0.82), 0.064 * (cos(t * 0.66) - 1.0));
  vec2 offset = uv - 0.5;
  float turn = sin(u_rotation);
  float axis = cos(u_rotation);
  vec2 paperUv = vec2(axis * offset.x - turn * offset.y,
    turn * offset.x + axis * offset.y) + 0.5 + u_shift;
  vec2 p = paperUv + drift;
  vec2 flow = vec2(
    noise(p * 3.9 + 5.1 + vec2(t * 0.32, -t * 0.21)),
    noise(p * 4.4 - 6.4 + vec2(-t * 0.24, t * 0.29))
  ) - 0.5;
  vec2 stainUv = p + (0.39 + 0.04 * sin(t * 0.70)) * flow;
  float broad = noise(stainUv * vec2(3.7, 4.9) + 21.0 + vec2(t * 0.14, t * 0.09));
  float medium = noise(stainUv * vec2(10.0, 14.0) - 13.0);
  float fine = noise(stainUv * vec2(34.0, 51.0) + 3.0);
  float contour = 0.43 - stainUv.x + 0.17 * sin(stainUv.y * 7.4 + 0.4 + t * 0.68)
    + 0.042 * sin(t * 0.92)
    + 0.41 * (broad - 0.5) + 0.19 * (medium - 0.5) + 0.075 * (fine - 0.5);

  float pale = smoothstep(-0.35, 0.25, contour);
  float pooling = smoothstep(-0.11, 0.53, contour) * (0.57 + 0.43 * broad);
  float wetEdge = smoothstep(-0.16, -0.06, contour)
    * (1.0 - smoothstep(-0.04, 0.11, contour)) * (0.18 + 0.17 * medium);
  float depth = smoothstep(0.16, 0.66, contour) * (0.46 + 0.54 * medium);
  float warm = smoothstep(0.48, 1.03, paperUv.x + 0.12 * broad) * (1.0 - pale);
  vec3 wash = mix(u_paper, u_warmth, warm * 0.31);
  wash = mix(wash, u_mist, pale * 0.89);
  wash = mix(wash, u_pigment, clamp(pooling * 0.82 + wetEdge, 0.0, 1.0));
  wash = mix(wash, u_deep, depth * 0.78);

  // Thin the wash near the title and give the dense timetable more paper.
  float opacity = u_strength * mix(0.71, 1.0, smoothstep(0.03, 0.37, uv.y));
  float grain = hash(floor(pixel)) - 0.5;
  float sediment = (fine - 0.5) * pale * 0.05;
  vec3 color = mix(u_paper, wash, opacity) + sediment + grain * u_grain;
  frag_color = vec4(clamp(color, 0.0, 1.0), 1.0);
}
