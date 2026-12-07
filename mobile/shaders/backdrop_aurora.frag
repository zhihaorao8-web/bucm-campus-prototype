#include <flutter/runtime_effect.glsl>

// Single-pass aurora curtains adapted from uibrik Aurora (free component, PLAIN mode).
// Includes 2D simplex noise by Ian McEwan / Ashima Arts / Stefan Gustavson (MIT)
// and "Hash without Sine" by David Hoskins (MIT).

uniform vec2 u_size;
uniform float u_time;
uniform float u_dark;
uniform float u_intensity;
uniform float u_height;
uniform float u_spread;
uniform float u_wave;
uniform float u_stretch;
uniform float u_grain;
uniform vec3 u_bg;
uniform vec3 u_c0;
uniform vec3 u_c1;
uniform vec3 u_c2;
uniform vec3 u_c3;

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

vec3 auroraStop(int i) {
  if (i <= 0) return u_c0;
  if (i == 1) return u_c1;
  if (i == 2) return u_c2;
  return u_c3;
}

vec3 paletteLoop4(float x) {
  float f = fract(x) * 4.0;
  int i = int(floor(f));
  int j = i + 1 >= 4 ? 0 : i + 1;
  return mix(auroraStop(i), auroraStop(j), smoothstep(0.0, 1.0, fract(f)));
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
  vec2 uv = frag / res;
  float x = frag.x / res.y;
  float t = u_time * 0.26;
  float xs = x / max(u_stretch, 0.05);

  vec2 waveTime = vec2(t * 0.9, t * 1.45);
  vec2 detailTime = vec2(t * 1.1, t * 0.9);
  float baseHue = xs * 0.16 + t * 0.32;

  vec3 bg = oklabToLinear(u_bg);
  vec3 glow = vec3(0.0);
  vec3 ink = bg;

  for (int i = 0; i < 3; i++) {
    float fi = float(i);
    float driftSign = i == 1 ? -0.75 : 1.0;
    float xp = xs + t * (0.24 - 0.05 * fi) * driftSign;
    vec2 layer = fi * vec2(3.1, 2.7);
    float y0 = u_height - 0.07 * fi + u_wave * (
      0.135 * snoise(vec2(xp * 0.8, waveTime.x) + layer)
      + 0.052 * snoise(vec2(xp * 2.1, waveTime.y) + layer + vec2(5.2, 7.3)));
    float fold = 0.50 + 0.50 * snoise(
      vec2(xp * 1.15, detailTime.x) + layer + vec2(13.1, 3.4));
    float strength = fold * (1.0 - 0.18 * fi);
    float hue = baseHue + fi * 0.33 + 0.10 * snoise(
      vec2(xp * 0.7, detailTime.y) + layer + vec2(1.9, 14.3));

    float d = uv.y - y0;
    float reach = max(u_spread * (0.75 + 0.3 * fi), 0.02);
    float a = exp(d > 0.0 ? -d / reach : -d * d * 90.0) * strength;

    vec3 light = oklabToLinear(paletteLoop4(hue));
    glow += light * a;
    ink = mix(ink, light, clamp(a * u_intensity * 0.9, 0.0, 1.0));
  }

  glow *= u_intensity * 0.7;
  vec3 linearCol = mix(ink, bg + glow, u_dark);
  vec3 srgb = linearToSrgb(linearCol);
  srgb += (hash12(floor(fc)) - 0.5) * u_grain;
  srgb += (hash12(fc + 17.0) - 0.5) * (1.5 / 255.0);
  frag_color = vec4(clamp(srgb, 0.0, 1.0), 1.0);
}
