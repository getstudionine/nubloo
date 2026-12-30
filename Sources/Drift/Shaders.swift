/// The scenes. Compiled when the app starts (about a third of a second), so no Metal tools are needed to build.
/// Positions: x from 0 to the screen's width/height ratio, y from 0 at the bottom to 1 at the top.
/// `detail` is 1 for the picture itself and 0 behind glass, where fine things are left out, which looks like frost.
let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct U {
  float4 res;      // width, height in pixels, seconds, pixels per point
  float4 zenith, middle, horizon, sunColour;   // zenith.w is night
  float4 sun;      // x, y, elevation in degrees, 1 if the sun is drawn
  float4 moon;     // x, y, phase, brightness
  float4 weather;  // cloud, rain, snow, fog
  float4 music;    // how much, then its colour
  float4 scene;    // from, to, how far, number of glass panels
  float4 extra;    // wind, cloud drift
  float4 glass[16]; // x, y, width, height in points from the top left
  float4 corner[4]; // how round each one is, four to a row
};

static float hash(float2 p) { float3 q = fract(float3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
static float noise(float2 p) {
  float2 i = floor(p), f = p - i; f = f * f * (3 - 2 * f);
  return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
}
static float fbm(float2 p, int n) {
  float v = 0, a = 0.5; float2x2 m = float2x2(1.6, 1.2, -1.2, 1.6);
  for (int i = 0; i < n; i++) { v += a * noise(p); p = m * p + 3.1; a *= 0.5; }
  return v;
}

static float stars(float2 p, float t, float px) {
  float s = 0;
  for (int k = 0; k < 2; k++) {
    float n = k ? 95 : 42; float2 g = p * n + 17.0 * k, c = floor(g);
    float h = hash(c + 5.3);
    if (h > (k ? 0.90 : 0.95)) {
      float2 o = 0.25 + 0.5 * float2(hash(c + 1.7), hash(c + 9.1));
      float r = length(fract(g) - o) / n;
      float tw = 0.75 + 0.25 * sin(t * (0.6 + 2 * hash(c)) + h * 900);
      float size = (k ? 0.85 : 1.25) * px;
      s += tw * (k ? 0.45 : 0.95) * exp(-r * r / (size * size));
    }
  }
  return s;
}

// A ridge line: how high the hills of a layer are at x.
static float ridge(float x, float seed, float rough) {
  return 0.62 * noise(float2(x * rough, seed)) + 0.26 * noise(float2(x * rough * 2.7, seed + 7)) + 0.12 * noise(float2(x * rough * 7.1, seed + 13));
}

static float3 moonlight(float3 c, float2 p, constant U& u, float clear) {
  float2 d = p - u.moon.xy; float r = 0.030, l = length(d);
  c += float3(0.55, 0.65, 0.90) * u.moon.w * clear * (0.20 * exp(-l * 9) + 0.09 * exp(-l * 3));
  if (l < r * 1.1) {
    float2 q = d / r; float z = sqrt(max(0.0, 1 - dot(q, q)));
    float a = u.moon.z * 6.2831853;
    float lit = smoothstep(-0.05, 0.18, dot(float3(q, z), float3(sin(a), 0, -cos(a))));
    float sea = 0.80 + 0.20 * smoothstep(0.35, 0.6, fbm(q * 1.7 + 4, 3));
    c = mix(c, c + float3(1.0, 0.97, 0.90) * sea * (lit * 0.95 + 0.015), smoothstep(1.0, 0.94, length(q)) * u.moon.w * clear);
  }
  return c;
}

static float3 sky(float2 p, float asp, constant U& u, float detail) {
  float t = u.res.z, night = u.zenith.w, hz = 0.15, px = u.res.w / u.res.y;
  float h = clamp((p.y - hz) / (1 - hz), 0.0, 1.0);
  float3 c = h < 0.38 ? mix(u.horizon.rgb, u.middle.rgb, smoothstep(0.0, 1.0, h / 0.38)) : mix(u.middle.rgb, u.zenith.rgb, smoothstep(0.0, 1.0, (h - 0.38) / 0.62));
  float cloud = u.weather.x, clear = 1 - 0.85 * smoothstep(0.55, 1.0, cloud);

  float2 toSun = u.sun.xy - p; float ds = length(toSun);
  float low = smoothstep(16.0, 0.0, abs(u.sun.z));
  c += u.sunColour.rgb * u.sun.w * clear * (0.30 * exp(-ds * 3.2) + 0.32 * exp(-ds * 10));
  c += u.sunColour.rgb * low * (1 - night) * clear * 0.16 * exp(-abs(p.x - u.sun.x) * 1.5) * exp(-h * 5);
  c += u.sunColour.rgb * u.sun.w * clear * smoothstep(0.031, 0.027, ds) * 1.1;

  if (night > 0.01) {
    float2 b = p - float2(asp * 0.5, 0.55); float band = b.y * 0.80 - b.x * 0.46;
    float milky = exp(-band * band * 26) * fbm(p * 3.4, detail > 0.5 ? 5 : 2);
    c += float3(0.10, 0.11, 0.19) * milky * night * clear * smoothstep(0.05, 0.5, h);
    if (detail > 0.5) c += float3(0.88, 0.93, 1.0) * stars(p, t, px) * night * clear * smoothstep(0.02, 0.35, h);
    c = moonlight(c, p, u, clear);
  }

  if (cloud > 0.02) {
    float persp = 1 / (h + 0.32);
    float2 q = float2((p.x - asp * 0.5) * persp * 1.05, persp * 1.9) + float2(u.extra.y, 0);
    int n = detail > 0.5 ? 6 : 3;
    float2 warp = float2(fbm(q * 0.9 + t * 0.004, 2), fbm(q * 0.9 + 5.2, 2)) * 0.9;
    float d = fbm(q + warp, n);
    float edge = mix(0.80, 0.24, pow(cloud, 0.75));
    float a = smoothstep(edge, edge + 0.26, d) * smoothstep(0.0, 0.14, h);
    float2 dir = normalize(toSun + 1e-4) * float2(1, -1) * 0.16;
    float shade = clamp(0.55 + (d - fbm(q + warp + dir, min(n, 4))) * 3.2, 0.0, 1.0);
    float3 dark = mix(u.middle.rgb, u.horizon.rgb, 0.35) * mix(0.66, 0.60, night);
    float3 bright = mix(mix(u.horizon.rgb, float3(1), 0.45 * (1 - night)), u.sunColour.rgb, 0.30 + 0.35 * low) * mix(1.04, 0.62, night);
    float3 cc = mix(dark, bright, shade) + u.sunColour.rgb * u.sun.w * 0.25 * exp(-ds * 4) * (1 - a * 0.6);
    c = mix(c, cc, a * mix(0.90, 0.72, night));
  }

  // Four ranges of hills, each nearer one darker and less lost in the haze.
  float3 haze = mix(u.horizon.rgb, u.middle.rgb, 0.30);
  float3 deep = u.zenith.rgb * mix(0.20, 0.34, night) + float3(0.010, 0.016, 0.026);
  for (int i = 0; i < 4; i++) {
    float f = i / 3.0;
    float top = hz + 0.125 - f * 0.150 + (ridge(p.x + i * 3.7, 11.0 * i + 2, 1.7 + f * 0.9) - 0.5) * (0.17 - 0.05 * f);
    float in = smoothstep(-0.8 * px, 0.8 * px, top - p.y);
    if (in > 0) {
      float3 m = mix(haze * 0.80, deep, 0.24 + 0.72 * f);
      float mist = smoothstep(0.0, 0.13, top - p.y);
      m = mix(m, haze, mist * (0.40 - 0.30 * f));
      m += u.sunColour.rgb * (1 - night) * 0.12 * exp(-max(0.0, top - p.y) * 60) * exp(-abs(p.x - u.sun.x) * 2) * clear;
      c = mix(c, m, in);
    }
  }

  if (u.weather.w > 0) {
    float f = fbm(float2(p.x * 1.6 + t * 0.012, p.y * 3.5), 3);
    c = mix(c, haze * 0.95, u.weather.w * clamp(0.88 - p.y * 0.65 + (f - 0.5) * 0.5, 0.0, 0.93));
  }
  if (detail > 0.5 && u.weather.y > 0) {
    float slant = 0.06 + u.extra.x * 0.0035;
    for (int k = 0; k < 3; k++) {
      float n = 70 + 45 * k; float x = (p.x + p.y * slant) * n; float col = floor(x);
      float y = p.y * (2.2 + k) + t * (3.4 + 0.8 * k) * (0.8 + 0.4 * hash(float2(col, k)));
      float r = hash(float2(col, floor(y) + 31 * k));
      float s = smoothstep(0.34, 0.0, abs(fract(x) - 0.5)) * smoothstep(0.62, 1.0, fract(y)) * step(1 - 0.42 * u.weather.y, r);
      c += (haze * 0.5 + 0.10) * s * (0.32 - 0.07 * k);
    }
  }
  if (detail > 0.5 && u.weather.z > 0) {
    for (int k = 0; k < 4; k++) {
      float n = 9 + 8 * k; float2 g = float2(p.x + sin(t * 0.35 + p.y * 3 + k) * 0.025 + t * 0.0012 * u.extra.x, p.y + t * (0.075 - 0.012 * k)) * n;
      float2 cell = floor(g); float r = hash(cell + 13 * k);
      float2 o = 0.25 + 0.5 * float2(hash(cell + 3.3), hash(cell + 8.8));
      float s = smoothstep(0.075 + 0.012 * k, 0.0, length(fract(g) - o)) * step(1 - 0.75 * u.weather.z, r);
      c = mix(c, haze * 0.4 + 0.62, s * (0.85 - 0.14 * k));
    }
  }
  return c;
}

// Light curtains: a ray goes up through thin layers of air, each showing the same folded lines a little higher.
static float3 curtains(float3 rd, float t, constant U& u, float2 seed, int steps) {
  float3 sum = 0; float run = 0;
  float jitter = steps > 12 ? hash(seed * u.res.y) : 0.5;
  float2 far = rd.xz / rd.y;
  float patch = smoothstep(0.22, 0.62, noise(far * 0.42 + float2(3.1, t * 0.012)));
  float blush = smoothstep(0.45, 0.85, noise(far * 0.30 + 20 + t * 0.006));
  if (patch < 0.004) return 0;
  for (int i = 0; i < steps; i++) {
    float f = (i + jitter) / steps;
    float2 q = far * (0.90 + 1.15 * f); q.x += t * 0.010;
    float2 w = q + 0.85 * sin(q.yx * float2(0.95, 0.70) + float2(t * 0.021, 1.3 - t * 0.017)) + 0.24 * sin(q.yx * 2.7 + float2(4.0, t * 0.05));
    float line = 1 - abs(2 * noise(float2(w.x * 0.34 + w.y * 0.10, w.y * 0.82)) - 1);
    line *= line; line *= line; line *= line;
    float rays = noise(float2(w.x * 7.5 + t * 0.12, w.y * 0.8));
    run = mix(run, line * (0.18 + 1.5 * rays * rays), 0.6);
    float3 hue = f < 0.35 ? mix(float3(0.12, 0.98, 0.50), float3(0.08, 0.72, 0.74), f / 0.35) : mix(float3(0.08, 0.72, 0.74), float3(0.56, 0.22, 0.98), min(1.0, (f - 0.35) / 0.4));
    hue = mix(hue, float3(1.0, 0.26, 0.52), 0.55 * blush * f);
    hue = mix(hue, u.music.yzw * mix(1.15, 0.85, f), u.music.x * 0.80);
    sum += hue * run * exp(-f * 1.7) * smoothstep(0.0, 0.06, f + 0.01);
  }
  return sum * patch * exp(-length(far) * 0.10) * (30.0 / steps);
}

static float3 aurora(float2 p, float asp, constant U& u, float detail) {
  float t = u.res.z, hz = 0.24, px = u.res.w / u.res.y; bool water = p.y < hz; float2 q = p; float dim = 1;
  if (water) {
    float d = hz - p.y;
    float wave = (noise(float2(p.x * 7, d * 95 / (0.25 + d * 3.5) + t * 0.45)) - 0.5) * 0.10 * smoothstep(0.0, 0.10, d) + (noise(float2(p.x * 3 - t * 0.05, d * 40)) - 0.5) * 0.02;
    q.y = hz + d * 1.35 + wave * 0.6; q.x += wave * 0.12; dim = 0.62 - 0.9 * d;
  }
  float h = max(0.0, q.y - hz);
  float3 c = mix(float3(0.030, 0.070, 0.115), float3(0.006, 0.012, 0.040), smoothstep(0.0, 0.70, h));
  if (detail > 0.5) c += float3(0.85, 0.93, 1.0) * stars(q, t, px) * smoothstep(0.02, 0.30, h) * (water ? 0.35 : 0.9);
  float beat = u.music.x * (0.5 + 0.5 * sin(t * 2.1)) * 0.22;
  float3 rd = normalize(float3(q.x - asp * 0.5, h * 0.95 + 0.085, 1.05));
  float3 a = curtains(rd, t, u, p, detail > 0.5 && !water ? 17 : 13);
  c += a * (0.25 + beat) * smoothstep(0.0, 0.10, h);
  c += float3(0.03, 0.17, 0.12) * exp(-h * 6) * (0.75 + 0.5 * noise(float2(q.x * 1.3 + t * 0.02, 3)));

  for (int i = 0; i < 2; i++) {
    float top = hz + 0.012 + (0.085 - 0.035 * i) * ridge(q.x + i * 5.1, 3.0 + 9 * i, 2.3 + 1.6 * i) * (1.0 + 0.5 * i) ;
    float in = smoothstep(-0.9 * px, 0.9 * px, top - q.y);
    float3 m = mix(float3(0.016, 0.042, 0.055), float3(0.005, 0.012, 0.018), float(i));
    c = mix(c, m, in);
  }
  c *= dim;
  if (water) c += float3(0.02, 0.09, 0.07) * exp(-(hz - p.y) * 60) * 0.7;
  return c;
}

// The user's own picture, filling the screen. It floats a little, ripples like something under water, and light moves over
// its bright parts. Behind glass a small copy of it is read, which is a blur.
static float3 picture(texture2d<float> tex, float2 p, float asp, constant U& u, float detail) {
  constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
  float t = u.res.z, wide = float(tex.get_width()) / tex.get_height();
  float2 uv = float2(p.x / asp, 1 - p.y);
  if (wide > asp) uv.x = (uv.x - 0.62) * asp / wide + 0.62; else uv.y = (uv.y - 0.5) * wide / asp + 0.5;
  uv = (uv - 0.5) * 0.965 + 0.5 + float2(sin(t * 0.071), cos(t * 0.053)) * 0.008;
  float2 w = uv * float2(3.2 * wide, 3.2);
  uv += (sin(w.yx * float2(1.9, 2.3) + float2(t * 0.17, 1.4 - t * 0.13)) + 0.5 * sin((w.x + w.y) * float2(2.9, 3.7) + float2(-t * 0.21, t * 0.19))) * 0.0020;
  float3 c = detail > 0.5 ? tex.sample(s, uv).rgb : tex.sample(s, uv, level(5.6)).rgb;
  float light = 0.5 + 0.25 * sin(w.x * 2.1 + 1.3 * sin(w.y * 1.7 + t * 0.11) - t * 0.33) + 0.25 * sin(w.y * 2.6 + w.x * 0.8 + t * 0.23);
  float beat = u.music.x * (0.5 + 0.5 * sin(t * 2.1)) * 0.12;
  return c * (0.86 + 0.34 * smoothstep(0.2, 0.8, light) + beat);
}

static float3 one(int which, texture2d<float> tex, float2 p, float asp, constant U& u, float detail) {
  if (which == 2) return picture(tex, p, asp, u, detail);
  return which == 0 ? sky(p, asp, u, detail) : aurora(p, asp, u, detail);
}
static float3 scene(texture2d<float> a, texture2d<float> b, float2 p, float asp, constant U& u, float detail) {
  if (u.scene.z >= 1) return one(int(u.scene.y), b, p, asp, u, detail);
  return mix(one(int(u.scene.x), a, p, asp, u, detail), one(int(u.scene.y), b, p, asp, u, detail), smoothstep(0.0, 1.0, u.scene.z));
}

struct V { float4 position [[position]]; };
vertex V vmain(uint i [[vertex_id]]) { return { float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1) }; }

fragment float4 fmain(V in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> ta [[texture(0)]], texture2d<float> tb [[texture(1)]]) {
  float2 px = in.position.xy; float asp = u.res.x / u.res.y;
  float2 p = float2(px.x, u.res.y - px.y) / u.res.y;
  float2 pt = px / u.res.w; float3 c; bool done = false; float shadow = 0;
  for (int i = 0; i < int(u.scene.w); i++) {
    float4 g = u.glass[i]; float2 half2 = g.zw * 0.5, d = pt - (g.xy + half2); float r = u.corner[i / 4][i % 4];
    float2 k = abs(d) - half2 + r;
    float sd = length(max(k, 0.0)) + min(max(k.x, k.y), 0.0) - r;
    if (sd < 0) {
      // The edge bends what is behind it like thick glass; the middle is only frosted.
      float edge = pow(clamp(1 + sd / 20, 0.0, 1.0), 2.2);
      float2 n = normalize(d / half2 + 1e-4);
      float2 off = -n * edge * 34 * u.res.w / u.res.y; off.y = -off.y;
      float3 a = scene(ta, tb, p + off, asp, u, 0);
      float l = dot(a, float3(0.3, 0.55, 0.15));
      a = mix(float3(l), a, 1.25);
      // White words must stay readable, so bright glass is held down and dark glass is lifted a little.
      a = a * mix(1.0, 0.60, smoothstep(0.12, 0.65, l)) + 0.030 + 0.05 * edge;
      a += 0.05 * smoothstep(0.0, 1.0, -d.y / half2.y);
      c = a; done = true; break;
    }
    shadow = max(shadow, 0.20 * exp(-max(0.0, length(max(abs(d - float2(0, 7)) - half2 + r, 0.0)) - r) / 14));
  }
  if (!done) c = scene(ta, tb, p, asp, u, 1) * (1 - shadow);
  c = c / (1 + max(0.0, max(c.r, max(c.g, c.b)) - 0.85) * 0.55);
  c += (hash(px + fract(u.res.z) * 61) - 0.5) / 160;   // hides the steps in dark gradients
  return float4(saturate(c), 1);
}
"""
