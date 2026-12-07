#include <flutter/runtime_effect.glsl>

// Single-pass domain-warped gradient with film grain, adapted from uibrik
// GrainGradient (free component).
// Includes 2D simplex noise by Ian McEwan / Ashima Arts / Stefan Gustavson (MIT)
// and "Hash without Sine" by David Hoskins (MIT).

uniform vec2 u_size;
uniform float u_time;
uniform float u_scale;
uniform float u_warp;
uniform float u_sheen;
uniform float u_angle;
uniform float u_sweep;
uniform float u_vignette;
uniform float u_grain;
uniform vec3 u_c0;
uniform vec3 u_c1;
uniform vec3 u_c2;
uniform vec3 u_c3;
uniform vec3 u_c4;

out vec4 frag_color;

float hash12(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

vec2 mod289(vec2 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec3 mod289(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec3 permute(vec3 x) { return mod289(((x * 34.0) + 1.0) * x); }

float snoise(vec2 v) {
  const vec4 C = vec4(0.211324865405187, 0.366025403784439,
                      -0.577350269189626, 0.024390243902439);
  vec2 i = floor(v + dot(v, C.yy));
  vec2 x0 = v - i + dot(i, C.xx);
  vec2 i1 = x0.x > x0.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
  vec4 x12 = x0.xyxy + C.xxzz;
  x12.xy -= i1;
  i = mod289(i);
  vec3 p = permute(permute(i.y + vec3(0.0, i1.y, 1.0))
                            + i.x + vec3(0.0, i1.x, 1.0));
  vec3 m = max(0.5 - vec3(dot(x0, x0), dot(x12.xy, x12.xy),
                          dot(x12.zw, x12.zw)), 0.0);
  m *= m;
  m *= m;

  // Three simplex corners with gradients mapped to a diamond.
  vec3 x = 2.0 * fract(p * C.www) - 1.0;
  vec3 h = abs(x) - 0.5;
  vec3 a = x - floor(x + 0.5);
  m *= 1.79284291400159 - 0.85373472095314 * (a * a + h * h);
  vec3 gradient = a * vec3(x0.x, x12.x, x12.z)
                + h * vec3(x0.y, x12.y, x12.w);
  return 130.0 * dot(m, gradient);
}

vec3 stop5(int i) {
  if (i <= 0) return u_c0;
  if (i == 1) return u_c1;
  if (i == 2) return u_c2;
  if (i == 3) return u_c3;
  return u_c4;
}

vec3 paletteRamp5(float x) {
  float f = clamp(x, 0.0, 1.0) * 4.0;
  float fi = min(floor(f), 3.0);
  int i = int(fi);
  return mix(stop5(i), stop5(i + 1), smoothstep(0.0, 1.0, f - fi));
}

vec3 oklabToLinear(vec3 c) {
  float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
  float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
  float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
  l = l * l * l;
  m = m * m * m;
  s = s * s * s;
  return vec3(
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
  );
}

vec3 linearToSrgb(vec3 c) {
  c = clamp(c, 0.0, 1.0);
  return mix(
    c * 12.92,
    1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055,
    step(0.0031308, c)
  );
}

void main() {
  vec2 res = max(u_size, vec2(1.0));
  vec2 fc = FlutterFragCoord().xy;
  vec2 frag = vec2(fc.x, res.y - fc.y);
  float aspect = res.x / res.y;
  vec2 uv = frag / res;
  vec2 p = (uv - 0.5) * vec2(aspect, 1.0) * (0.75 / max(u_scale, 0.05));
  float t = u_time * 0.24;
  float a = radians(u_angle);
  vec2 dir = vec2(cos(a), sin(a));
  vec2 ortho = vec2(-dir.y, dir.x);
  // Advect two low-frequency warp fields in different directions.
  vec2 qPos = p + (dir * 0.26 + ortho * 0.32) * t;
  vec2 q = 0.55 * vec2(snoise(qPos), snoise(qPos + vec2(5.2, 1.3)));
  float warp = 0.85 * u_warp;
  vec2 rPos = p + (ortho * 0.43 - dir * 0.12) * t + warp * q;
  vec2 r = 0.55 * vec2(
    snoise(rPos + vec2(1.7, 9.2)), snoise(rPos + vec2(8.3, 2.8)));
  vec2 field = p + warp * r - (dir * 0.15 + ortho * 0.20) * t;
  // Retain finer folds in the final field while keeping the warps broad.
  float f = 0.50 * snoise(field)
          + 0.20 * snoise(field * 1.9 + vec2(1.7, 9.2));

  float sweep = dot(uv - 0.5, dir) + 0.055 * sin(t * 0.85);
  vec3 lab = paletteRamp5(0.5 + f * 0.88 + sweep * u_sweep);
  lab.x += u_sheen * 0.12 * (smoothstep(0.05, 0.52, length(r)) - 0.4);
  lab.x *= 1.0 - 0.36 * u_vignette * dot(uv - 0.5, uv - 0.5);

  vec3 srgb = linearToSrgb(oklabToLinear(lab));
  srgb += (hash12(floor(fc)) - 0.5) * u_grain;
  srgb += (hash12(fc + 17.0) - 0.5) * (1.5 / 255.0);
  frag_color = vec4(clamp(srgb, 0.0, 1.0), 1.0);
}
