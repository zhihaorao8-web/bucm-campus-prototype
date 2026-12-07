#include <flutter/runtime_effect.glsl>

// Optical model adapted from 0kzh/glisse (MIT), optics.ts, lens.ts, and
// refraction.ts. Copyright (c) 2026 Kelvin Zhang.
// Rounded-box SDF adapted from bilalgursen/liquid-glass (MIT), engine.ts.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

// The engine supplies the first vec2 and sampler, in physical texture pixels.
uniform vec2 u_size;
uniform vec2 u_logicalSize;
uniform float u_radius;
uniform float u_depth;
uniform float u_refraction;
uniform float u_dispersion;
uniform float u_saturation;
uniform float u_gain;
uniform vec4 u_tint;
uniform vec4 u_rimLight;  // Line width, intensity, glow width, and mode.
uniform float u_zoom;
uniform vec2 u_originPx;
uniform float u_dpr;
uniform sampler2D u_input;
out vec4 frag_color;

vec2 backdropUv(vec2 uv) {
  return clamp(uv, vec2(0.0), vec2(1.0));
}

float rimLighting(vec2 out_, float inside) {
  float lineW = max(u_rimLight.x, 0.001);
  float glowW = max(u_rimLight.z, 0.001);
  float line = clamp(1.0 - inside / lineW, 0.0, 1.0);
  float glow = clamp(1.0 - inside / glowW, 0.0, 1.0);
  float facing = dot(out_, vec2(-0.7071, -0.7071));
  float key = max(facing, 0.0);
  float fill = max(-facing, 0.0);

  if (u_rimLight.w < 0.5) {
    return (0.3 + 0.7 * max(key, 0.6 * fill)) *
           max(line * line, 0.45 * glow * glow);
  }
  if (u_rimLight.w < 1.5) {
    float ay = abs(out_.y);
    float topBottom = ay * ay * ay;
    float along = 1.0 - line;
    float hairline = 1.0 - along * sqrt(along);
    float innerGlow = 0.31 * exp(-inside / 2.1) * glow;
    float catchlight = 0.22 * max(key, 0.5 * fill) * line;
    return topBottom * max(hairline, innerGlow) + catchlight;
  }

  float glint = key * key * key;
  float reflected = fill * fill * fill;
  float rimOffset = (inside / lineW - 0.40) / 0.32;
  float bevelOffset = (inside / glowW - 0.36) / 0.25;
  float rim = exp(-rimOffset * rimOffset);
  float sheen = exp(-bevelOffset * bevelOffset) * glow;
  return rim * (0.55 + 0.30 * glint + 0.15 * reflected) +
         sheen * (0.06 + 0.32 * glint + 0.14 * reflected);
}

void main() {
  // Fragment coordinates and the backdrop sampler share render-target pixels.
  // The lens geometry stays in widget-local logical coordinates.
  vec2 fc = FlutterFragCoord().xy;
  float dpr = max(u_dpr, 0.001);
  vec2 logicalSize = max(u_logicalSize, vec2(1.0));
  vec2 halfSize = max(logicalSize * 0.5, vec2(0.5));
  vec2 centerPx = u_originPx + halfSize * dpr;
  vec2 p = (fc - centerPx) / dpr;
  float shortHalf = min(halfSize.x, halfSize.y);
  float r = min(u_radius, shortHalf);
  vec2 q = abs(p) - halfSize + r;
  float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;

  float turn = clamp(max(r, u_depth), 0.0, shortHalf);
  vec2 roundVec = abs(p) - halfSize + turn;
  vec2 out_;
  if (roundVec.x > 0.0 && roundVec.y > 0.0) {
    out_ = sign(p) * normalize(roundVec);
  } else if (roundVec.x > roundVec.y) {
    out_ = vec2(sign(p.x), 0.0);
  } else {
    out_ = vec2(0.0, sign(p.y));
  }

  float x = clamp(-edge / max(u_depth, 0.001), 0.0, 1.0);
  float pull = u_refraction * (1.0 - sqrt(max(0.0, (2.0 - x) * x)));
  vec2 sampleLogical = p / max(u_zoom, 0.5) - out_ * pull;
  vec2 samplePx = centerPx + sampleLogical * dpr;
  vec2 texSize = max(u_size, vec2(1.0));
  vec2 baseUv = backdropUv(samplePx / texSize);
  vec2 spreadLogical = out_ * pull * u_dispersion;
  vec4 shown;
  if (dot(spreadLogical, spreadLogical) < 0.09) {
    shown = texture(u_input, baseUv);
  } else {
    vec2 spreadUv = (spreadLogical * dpr) / texSize;
    vec4 farPositive = texture(u_input, backdropUv(baseUv + spreadUv));
    vec4 nearPositive = texture(u_input, backdropUv(baseUv + spreadUv * 0.5));
    vec4 center = texture(u_input, baseUv);
    vec4 nearNegative = texture(u_input, backdropUv(baseUv - spreadUv * 0.5));
    vec4 farNegative = texture(u_input, backdropUv(baseUv - spreadUv));
    shown = vec4(
      (farPositive.r + 0.5 * nearPositive.r) / 1.5,
      (0.5 * nearPositive.g + center.g + 0.5 * nearNegative.g) * 0.5,
      (farNegative.b + 0.5 * nearNegative.b) / 1.5,
      (farPositive.a + nearPositive.a + center.a + nearNegative.a + farNegative.a) * 0.2
    );
  }

  shown.rgb = min(shown.rgb * u_gain, vec3(shown.a));
  float grey = dot(shown.rgb, vec3(0.2126, 0.7152, 0.0722));
  shown.rgb = clamp(mix(vec3(grey), shown.rgb, u_saturation),
                    vec3(0.0), vec3(shown.a));
  if (u_tint.a > 0.0) {
    shown = shown * (1.0 - u_tint.a) + vec4(u_tint.rgb * u_tint.a, u_tint.a);
  }
  if (u_rimLight.y > 0.0) {
    float inside = max(0.0, -edge);
    float lit = clamp(u_rimLight.y * rimLighting(out_, inside), 0.0, 1.0);
    shown = shown * (1.0 - lit) + vec4(lit);
  }
  // ClipRRect owns the antialiased edge.
  frag_color = shown;
}
