#include <flutter/runtime_effect.glsl>

// Independent geometry for the four dark backdrop presets.
uniform vec2 u_size;
uniform vec2 u_shift;
uniform float u_strength;
uniform float u_grain;
uniform vec3 u_c0;
uniform vec3 u_c1;
uniform vec3 u_c2;
uniform vec3 u_c3;
uniform vec3 u_c4;
uniform vec3 u_c5;
uniform float u_shape;
uniform vec3 u_base;

out vec4 frag_color;

vec3 moons(vec2 uv) {
  float aspect = u_size.x / u_size.y;
  vec2 point = vec2(uv.x * aspect, uv.y);
  vec2 center = vec2(-0.095 * aspect, 0.64);
  float radius = min(0.36, 0.74 * aspect);
  float edge = length(point - center) - radius;
  float shadow = length(point - center + vec2(0.058, -0.014)) - radius * 0.93;
  float body = 1.0 - smoothstep(-0.004, 0.003, edge);
  float crescent = body * smoothstep(-0.016, 0.035, shadow);
  float glow = exp(-abs(edge) * 42.0) * smoothstep(-0.12, 0.08, shadow);
  vec3 color = mix(u_c0, u_c0 * 0.60, body * 0.74);
  color = mix(color, u_c1, crescent * 0.23 + glow * 0.25);

  vec2 warmCenter = vec2(0.84 * aspect, 0.17);
  float smallRadius = min(0.048, 0.111 * aspect);
  vec2 disk = (point - warmCenter) / smallRadius;
  float moon = 1.0 - smoothstep(0.93, 1.03, length(disk));
  float light = clamp(0.52 + dot(disk, vec2(-0.36, -0.47)), 0.0, 1.0);
  return mix(color, mix(u_c0, u_c2, light * 0.68), moon * 0.84);
}

vec3 deepSea(vec2 uv) {
  vec2 p = (uv - vec2(0.47, 0.55)) * vec2(1.04, 0.93);
  float depth = length(p);
  float angle = atan(p.y, p.x + 0.0001);
  float wave = 0.5 + 0.5 * sin(angle + depth * 10.4);
  float curl = smoothstep(0.36, 0.94, wave) * smoothstep(0.05, 0.32, depth);
  float rim = smoothstep(0.78, 1.0, wave) * smoothstep(0.22, 0.61, depth);
  float outer = smoothstep(0.10, 0.72, depth);
  vec3 floorColor = mix(u_c0, u_c1, outer);
  vec3 current = mix(u_c2, u_c3, curl);
  vec3 gleam = mix(u_c4, u_c5, outer * 0.29);
  return mix(mix(floorColor, current, curl * 0.73), gleam, rim * 0.37);
}

vec3 inkRings(vec2 uv) {
  float radius = length((uv - vec2(-0.72, 0.59)) * vec2(0.82, 0.66));
  float ring = 0.5 + 0.5 * cos(41.0 * radius + 1.4);
  float shoulder = smoothstep(0.31, 0.96, ring);
  float light = smoothstep(0.06, 1.10, uv.x + 0.19 * uv.y);
  vec3 grey = mix(u_base, u_c2, 0.20 + 0.62 * light);
  grey = mix(grey, u_c1, 0.12 + shoulder * 0.26);
  return mix(grey, u_c0, shoulder * light * 0.10);
}

vec3 inkOrbit(vec2 uv) {
  vec2 p = (uv - vec2(0.57, 0.49)) * vec2(u_size.x / u_size.y, 1.0);
  float angle = atan(p.y, p.x + 0.0001);
  float facing = 0.5 + 0.5 * cos(angle + 1.15);
  float sweep = facing * facing;
  float beam = sweep * sweep * sweep * sweep;
  float spread = smoothstep(0.00, 0.27, length(p));
  vec3 grey = mix(u_c0, u_c1, sweep * (0.69 + 0.18 * spread));
  return mix(grey, u_c2, beam * (0.15 + 0.19 * spread));
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec2 uv = pixel / u_size + u_shift;
  vec3 shape;
  if (u_shape < 0.5) {
    shape = moons(uv);
  } else if (u_shape < 1.5) {
    shape = deepSea(uv);
  } else if (u_shape < 2.5) {
    shape = inkRings(uv);
  } else {
    shape = inkOrbit(uv);
  }
  float grain = fract(dot(floor(pixel), vec2(0.75487766, 0.56984029))) - 0.5;
  vec3 color = mix(u_base, shape, u_strength) + grain * u_grain;
  frag_color = vec4(clamp(color, 0.0, 1.0), 1.0);
}
