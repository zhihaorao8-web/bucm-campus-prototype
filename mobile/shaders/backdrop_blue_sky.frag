#include <flutter/runtime_effect.glsl>

// Independent cloud layer on a four-tone daytime sky.
uniform vec2 u_size;
uniform vec2 u_shift;
uniform float u_strength;
uniform float u_grain;
uniform vec3 u_cloud;
uniform vec3 u_haze;
uniform vec3 u_blue;
uniform vec3 u_horizon;
uniform float u_time;

out vec4 frag_color;

float hash(vec2 point) {
  vec2 p = fract(point * vec2(0.127, 0.257));
  p += dot(p, p.yx + 19.19);
  return fract(p.x * p.y);
}

float cloudNoise(vec2 point) {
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
  vec2 flow = uv + u_shift + vec2(u_time * 0.006, 0.0);
  vec2 clouds = vec2(flow.x * 4.5 + flow.y * 1.8, flow.y * 5.4);
  float mass = cloudNoise(clouds + 17.0);
  float folds = cloudNoise(clouds * 2.3 - 6.3);
  float fringe = cloudNoise(clouds * 5.4 + 8.0);
  float billows = 0.61 * mass + 0.28 * folds + 0.11 * fringe;
  float bank = 0.31 + 0.21 * flow.x + 0.048 * sin(5.8 * flow.x);
  float envelope = 1.0 - smoothstep(0.04, 0.36, abs(flow.y - bank));
  float cloud = smoothstep(0.39, 0.67, billows + envelope * 0.29) * envelope;
  float tier = smoothstep(0.10, 0.72, flow.y + 0.10 * flow.x);
  vec3 sky = mix(u_haze, mix(u_blue, u_horizon, tier), tier);
  vec3 mist = mix(u_haze, u_cloud, 0.62 + 0.33 * folds);
  vec3 color = mix(sky, mist, clamp(cloud * 1.22, 0.0, 1.0));
  color = mix(u_cloud, color, u_strength);
  color += (hash(floor(pixel)) - 0.5) * u_grain;
  frag_color = vec4(clamp(color, 0.0, 1.0), 1.0);
}
