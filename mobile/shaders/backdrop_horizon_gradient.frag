#include <flutter/runtime_effect.glsl>

// Single-pass Catmull-Rom OKLab horizon gradient, adapted from uibrik
// HorizonGradient (free component).
// Includes 2D simplex noise by Ian McEwan / Ashima Arts / Stefan Gustavson (MIT)
// and "Hash without Sine" by David Hoskins (MIT).

uniform vec2 u_size;
uniform float u_time;
uniform float u_curve;
uniform float u_reach;
uniform float u_softness;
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

float spline(float a, float b, float c, float d, float s) {
  return 0.5 * (2.0 * b + (c - a) * s + (2.0 * a - 5.0 * b + 4.0 * c - d) * s * s + (3.0 * (b - c) + d - a) * s * s * s);
}

vec3 rampSmooth5(float x) {
  float f = clamp(x, 0.0, 1.0) * 4.0;
  float fi = min(floor(f), 3.0);
  int i = int(fi);
  float s = f - fi;
  vec3 a = stop5(i - 1);
  vec3 b = stop5(i);
  vec3 c = stop5(i + 1);
  vec3 d = stop5(i + 2);
  vec3 lab = vec3(
    spline(a.x, b.x, c.x, d.x, s),
    spline(a.y, b.y, c.y, d.y, s),
    spline(a.z, b.z, c.z, d.z, s)
  );
  float chroma = max(spline(length(a.yz), length(b.yz), length(c.yz), length(d.yz), s), 0.0);
  float len = length(lab.yz);
  if (len > 1e-4) lab.yz *= chroma / len;
  lab.x = clamp(lab.x, 0.0, 1.0);
  return lab;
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
  float t = u_time * 0.42;

  vec2 p = vec2((frag.x / res.x - 0.5) * aspect, 1.0 - frag.y / res.y);
  float k = 1.66 * max(aspect / 1.6, 0.6) / max(u_curve, 0.05);
  vec2 c = vec2(0.17 * sin(t * 0.65), -0.55 + 0.058 * sin(t * 0.95));
  float d = length(vec2((p.x - c.x) / k, p.y - c.y));
  d = mix(d, p.y - c.y, 0.55 * smoothstep(0.8, 1.35, d));
  // 2D simplex undulation: the sample keeps the original horizontal drift and
  // gains height slowly, so the horizon keeps a soft, seamless roll even when
  // u_time is 0.0. Pure 2D sampling replaces the old 3D noise path.
  vec2 nP = p * vec2(1.2, 1.0);
  d += 0.048 * snoise(vec2(nP.x + t * 0.24, nP.y + t * 0.09));
  d -= (u_reach - 1.0) * 0.25;

  float x = clamp((d - 0.66) / max(0.7 * u_softness, 0.05), 0.0, 1.0);
  x = mix(x, x * x * (3.0 - 2.0 * x), 0.5);

  vec3 lab = rampSmooth5(x);
  float rimBand = smoothstep(0.0, 0.28, x) * (1.0 - smoothstep(0.42, 0.78, x));
  float crown = 0.5 + 0.5 * cos(clamp((p.x - c.x * 1.4) * 2.6, -3.14159, 3.14159));
  float crownMotion = smoothstep(0.0, 0.15, abs(t));
  lab.x = clamp(lab.x + 0.028 * rimBand * (crown - 0.45) * crownMotion, 0.0, 1.0);
  vec3 srgb = linearToSrgb(oklabToLinear(lab));
  srgb += (hash12(floor(fc)) - 0.5) * u_grain;
  srgb += (hash12(fc + 17.0) - 0.5) * (1.5 / 255.0);
  frag_color = vec4(clamp(srgb, 0.0, 1.0), 1.0);
}
