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
uniform float u_time;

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
  float t = u_time * 0.52;
  float motion = smoothstep(0.0, 0.15, abs(t));
  vec2 sway = vec2(0.022 * sin(t * 0.48), 0.018 * (cos(t * 0.39) - 1.0));
  vec2 p = (uv - vec2(0.47, 0.55) - sway) * vec2(1.04, 0.93);
  float depth = length(p);
  float angle = atan(p.y, p.x + 0.0001);
  float wave = 0.5 + 0.5 * sin(angle + depth * (10.4 + 0.45 * sin(t * 0.42)) - t * 0.72);
  float curl = smoothstep(0.36, 0.94, wave) * smoothstep(0.05, 0.32, depth);
  float rim = smoothstep(0.78, 1.0, wave) * smoothstep(0.22, 0.61, depth);
  float outer = smoothstep(0.10, 0.72, depth);
  vec3 floorColor = mix(u_c0, u_c1, outer);
  vec3 current = mix(u_c2, u_c3, curl);
  vec3 gleam = mix(u_c4, u_c5, outer * (0.29 + 0.10 * sin(t * 0.65)));
  return mix(
    mix(floorColor, current, curl * 0.73),
    gleam,
    rim * (0.37 + 0.07 * motion * sin(angle - t * 0.8))
  );
}

float rayNoise(float x) {
  float column = floor(x);
  return mix(
    fract(sin(column * 72.13) * 4375.63),
    fract(sin((column + 1.0) * 72.13) * 4375.63),
    smoothstep(0.0, 1.0, fract(x))
  );
}

vec3 emeraldNight(vec2 uv, vec2 pixel) {
  float t = u_time * 0.48;
  float motion = smoothstep(0.0, 0.15, abs(t));
  float fold = 0.73 - 0.21 * smoothstep(0.02, 0.98, uv.x)
    + (0.05 + 0.018 * motion) * sin(uv.x * 7.0 + t + 0.24)
    + (0.022 + 0.010 * motion) * sin(uv.x * 13.0 - t * 1.15 - 0.65);
  float aboveEdge = fold - uv.y;
  float column = uv.x + aboveEdge * (0.10 - 0.21 * uv.x)
    + 0.028 * sin(t * 0.85 + uv.x * 2.5 * motion);
  float broadRays = rayNoise(column * 29.0 + 6.0 + t * 0.26);
  float fineRays = rayNoise(column * 117.0 + 27.0 - t * 0.42);
  float shimmer = 1.0 + 0.16 * motion * sin(uv.x * 11.0 - t * 1.4 + broadRays * 3.1);
  float rays = (0.18 + broadRays * 0.54 + fineRays * 0.28) * shimmer;
  float reach = (0.062 + 0.125 * broadRays)
    * (1.0 + 0.14 * motion * sin(t * 0.65 + uv.x * 4.0));
  float veil = 0.29 * exp(-abs(aboveEdge - 0.054) * 11.0);
  float curtain = exp(-max(aboveEdge, 0.0) / reach)
    * exp(-pow(max(-aboveEdge, 0.0) / 0.026, 2.0));
  float edgeDistance = (aboveEdge - 0.017) / 0.052;
  float hem = exp(-edgeDistance * edgeDistance);
  float height = clamp(uv.y, 0.0, 1.0);
  vec3 sky = mix(u_c0 * 0.84, u_c0, height);
  sky = mix(sky, u_c1, 0.10 * smoothstep(0.79, 1.06, height));
  vec2 starGrid = pixel / 7.0;
  vec2 cell = floor(starGrid);
  float starSeed = fract(sin(dot(cell, vec2(23.71, 49.31))) * 3853.36);
  vec2 center = vec2(0.24 + fract(starSeed * 113.0) * 0.52,
                     0.24 + fract(starSeed * 43.0) * 0.52);
  float star = smoothstep(0.951, 1.0, starSeed)
    * (1.0 - smoothstep(0.021, 0.107, length(fract(starGrid) - center)));
  float twinkle = 1.0 + 0.35 * motion * sin(t * 1.8 + starSeed * 37.0);
  sky = mix(sky, u_c3, star * 0.27 * twinkle);
  vec3 glow = mix(u_c1, u_c2, 0.28 + 0.27 * broadRays);
  vec3 color = mix(sky, glow, veil + curtain * rays * 0.51);
  return mix(color, u_c3, hem * curtain * rays * 0.25);
}

vec3 inkOrbit(vec2 uv) {
  float t = u_time * 0.48;
  float motion = smoothstep(0.0, 0.15, abs(t));
  vec2 center = vec2(
    0.57 + 0.032 * sin(t * 0.44),
    0.49 + 0.024 * (cos(t * 0.36) - 1.0)
  );
  vec2 p = (uv - center) * vec2(u_size.x / u_size.y, 1.0);
  float angle = atan(p.y, p.x + 0.0001);
  float facing = 0.5 + 0.5 * cos(angle + 1.15 + 0.46 * sin(t * 0.56));
  float sweep = facing * facing;
  float beam = sweep * sweep * sweep * sweep;
  float spread = smoothstep(0.00, 0.27 + 0.04 * motion * sin(t * 0.72), length(p));
  vec3 grey = mix(u_c0, u_c1, sweep * (0.69 + 0.18 * spread));
  return mix(grey, u_c2, beam * (0.15 + 0.19 * spread) * (1.0 + 0.14 * motion * sin(t * 0.85)));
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
    shape = emeraldNight(uv, pixel);
  } else {
    shape = inkOrbit(uv);
  }
  float grain = fract(dot(floor(pixel), vec2(0.75487766, 0.56984029))) - 0.5;
  vec3 color = mix(u_base, shape, u_strength) + grain * u_grain;
  frag_color = vec4(clamp(color, 0.0, 1.0), 1.0);
}
