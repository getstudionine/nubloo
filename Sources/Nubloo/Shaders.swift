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
  float4 tint[6];   // three colours for `from`, three for `to`; what each w means is up to the scene
  float4 adjust;    // brightness, colour, dark edges, grain; extra.z is soft focus
  float4 pulse[4];  // twelve bands of the music; then how much shows, the beat, the strength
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
  uv = (uv - 0.5) * 0.965 + 0.5 + float2(sin(t * 0.071), cos(t * 0.053)) * 0.008 * (1 - u.extra.w);
  float2 w = uv * float2(3.2 * wide, 3.2);
  uv += (sin(w.yx * float2(1.9, 2.3) + float2(t * 0.17, 1.4 - t * 0.13)) + 0.5 * sin((w.x + w.y) * float2(2.9, 3.7) + float2(-t * 0.21, t * 0.19))) * 0.0020 * (1 - u.extra.w);   // extra.w: a photo that holds still
  float3 c = detail > 0.5 ? tex.sample(s, uv).rgb : tex.sample(s, uv, level(5.6)).rgb;
  float light = 0.5 + 0.25 * sin(w.x * 2.1 + 1.3 * sin(w.y * 1.7 + t * 0.11) - t * 0.33) + 0.25 * sin(w.y * 2.6 + w.x * 0.8 + t * 0.23);
  float beat = u.music.x * (0.5 + 0.5 * sin(t * 2.1)) * 0.12;
  return c * (mix(0.86 + 0.34 * smoothstep(0.2, 0.8, light), 0.97 + 0.06 * light, u.extra.w) + beat);
}

// The scenes below take three colours: k[0] the top of the sky, k[1] the horizon, k[2] the light.
static float3 heaven(float2 p, float hz, float px, float t, constant float4* k, float detail) {
  float h = clamp((p.y - hz) / (1 - hz), 0.0, 1.0);
  float3 c = mix(k[1].rgb, k[0].rgb, smoothstep(0.0, 0.85, h));
  if (k[0].w > 0 && detail > 0.5) c += float3(0.88, 0.93, 1.0) * stars(p, t, px) * k[0].w * smoothstep(0.05, 0.45, h);
  return c;
}
static float3 disc(float3 c, float2 p, float2 at, float r, float px, float3 light) {
  float l = length(p - at);
  c += light * (0.34 * exp(-l * 3.4) + 0.38 * exp(-l * 11));
  return mix(c, light * 1.12 + 0.06, smoothstep(r + px, r - px, l));
}

// Open water. k[1].w is how rough it is.
static float3 ocean(float2 p, float asp, constant U& u, constant float4* k, float detail) {
  float t = u.res.z, hz = 0.40, px = u.res.w / u.res.y; float2 at = float2(asp * 0.62, hz + 0.17);
  float up = max(p.y, 2 * hz - p.y);
  float3 c = heaven(float2(p.x, up), hz, px, t, k, p.y > hz ? detail : 0);
  if (p.y > hz) {
    c = disc(c, p, at, 0.045, px, k[2].rgb);
    float h = p.y - hz; float2 q = float2(p.x * 0.8 + t * 0.004, h * 5.5 + 2);
    float d = fbm(q + 0.8 * fbm(q * 0.7 + 4, 3), detail > 0.5 ? 5 : 3);
    float a = smoothstep(0.50, 0.80, d) * smoothstep(0.02, 0.16, h) * smoothstep(0.62, 0.25, h);
    return mix(c, mix(k[1].rgb, k[2].rgb, 0.40 + 0.4 * exp(-length(p - at) * 2.5)), a * 0.62);
  }
  float d = hz - p.y, z = 1 / (d + 0.022); float2 w = float2((p.x - asp * 0.5) * z, z);
  float s = noise(w * float2(1.1, 2.6) + float2(t * 0.10, t * 0.55)) * 0.55 + noise(w * float2(2.7, 6.1) + float2(-t * 0.16, t * 0.80)) * 0.30;
  if (detail > 0.5) s += noise(w * float2(6.0, 13.0) + float2(t * 0.3, t * 1.2)) * 0.15 * smoothstep(0.0, 0.12, d); else s += 0.075;
  float rough = 0.55 + k[1].w;
  c = mix(c * 0.74, k[0].rgb * 0.42, smoothstep(0.0, 0.40, d) * 0.75);
  c *= 0.80 + (s - 0.40) * rough;
  c += k[1].rgb * 0.22 * exp(-d * 26);
  float path = exp(-abs(p.x - at.x) / (0.050 + d * 0.62));
  c += k[2].rgb * path * (0.10 + 1.15 * smoothstep(0.50, 0.74, s)) * (0.95 - d * 1.1);
  return c + k[2].rgb * 0.05 * smoothstep(0.62, 0.85, s) * rough;
}

// Sand hills, each with a lit and a shaded side. k[1].w moves the sun.
static float dune(float x, float seed) { return 0.72 * noise(float2(x, seed)) + 0.28 * noise(float2(x * 2.1 + 3, seed + 5)); }
static float3 dunes(float2 p, float asp, constant U& u, constant float4* k, float detail) {
  float t = u.res.z, hz = 0.36, px = u.res.w / u.res.y; float2 at = float2(asp * (0.30 + k[1].w), 0.66);
  float3 c = disc(heaven(p, hz, px, t, k, detail), p, at, 0.052, px, mix(k[2].rgb, float3(1), 0.35));
  for (int i = 0; i < 6; i++) {
    float f = i / 5.0, n = 1.15 - 0.42 * f, x = p.x * n + i * 4.3 + t * 0.0016 * f;
    float top = hz + 0.15 - f * 0.40 + (dune(x, 7.0 * i + 1) - 0.5) * (0.16 + 0.12 * f);
    float in = smoothstep(-0.8 * px, 0.8 * px, top - p.y);
    if (in <= 0) continue;
    float slope = (dune(x + 0.03, 7.0 * i + 1) - dune(x - 0.03, 7.0 * i + 1)) / 0.06, down = top - p.y;
    // The crest line wanders down the face and parts light from shade.
    float crest = noise(float2(x * 1.7 + down * 5, 3.0 * i)) - 0.5 + slope * 0.9 - (at.x - p.x) * 0.05;
    float lit = smoothstep(-0.22, 0.26, crest);
    float3 shade = mix(k[0].rgb * 0.55, k[2].rgb * 0.42, 0.55), sand = mix(shade, k[2].rgb, 0.22 + 0.70 * lit);
    if (detail > 0.5) sand *= 1 + 0.045 * sin((down * 260 + 9 * noise(float2(p.x * 7, down * 20))) * (1.15 - 0.6 * f)) * f;
    sand *= 1 - 0.42 * smoothstep(0.0, 0.34, down);
    sand = mix(sand, k[1].rgb, (1 - f) * 0.62);
    sand += k[2].rgb * 0.20 * exp(-down * 130) * (0.4 + 0.6 * noise(float2(p.x * 6 - t * 0.35, i)));
    c = mix(c, sand, in);
  }
  return c;
}

// Clouds of gas and a planet. k[1].w is the planet's size, 0 for none; k[2].w above 0 gives it a ring.
static float3 space(float2 p, float asp, constant U& u, constant float4* k, float detail) {
  float t = u.res.z, px = u.res.w / u.res.y; float2 q = p * 1.5 + float2(t * 0.003, 0);
  int n = detail > 0.5 ? 6 : 3;
  float2 w = float2(fbm(q + 1.7, n - 1), fbm(q + float2(8.3, 2.8), n - 1));
  float d = fbm(q + 1.9 * w + t * 0.004, n), e = fbm(q * 1.4 - 1.4 * w + 11, n - 1);
  float3 c = k[0].rgb * (0.55 + 0.5 * d);
  c += k[1].rgb * pow(smoothstep(0.34, 0.86, d), 1.5) * 1.15;
  c += k[2].rgb * pow(smoothstep(0.44, 0.92, e), 1.8) * 0.85 * smoothstep(0.25, 0.7, d);
  c *= 0.62 + 0.75 * smoothstep(0.30, 0.62, w.x);
  if (detail > 0.5) c += float3(0.92, 0.95, 1.0) * (stars(p, t, px) + 0.55 * stars(p * 1.7 + 9, t, px * 1.7)) * (1 - 0.5 * smoothstep(0.5, 0.9, d));
  float r = k[1].w; if (r <= 0) return c;
  float2 o = p - float2(asp * 0.67, 0.50), v = o / r; float l = length(v);
  float2 tilt = float2(v.x * 0.94 + v.y * 0.34, (v.y * 0.94 - v.x * 0.34) * 3.6); float ring = length(tilt); bool front = tilt.y < 0;
  float3 band = 0; float ba = 0;
  if (k[2].w > 0) {
    ba = smoothstep(1.32, 1.38, ring) * smoothstep(2.20, 2.12, ring) * (0.45 + 0.55 * noise(float2(ring * 17, 2))) * (1 - 0.85 * smoothstep(0.03, 0.0, abs(ring - 1.80)));
    band = mix(k[1].rgb, k[2].rgb, noise(float2(ring * 6, 5))) * 0.95 + 0.10;
    if (!front) c = mix(c, band, ba * 0.85);
  }
  c += k[2].rgb * 0.30 * exp(-max(l - 1, 0.0) * 6) * smoothstep(1.3, -0.9, v.x + 0.35 * -v.y);
  if (l < 1 + px / r) {
    float3 nn = float3(v, sqrt(max(0.0, 1 - l * l))); float2 s = float2(nn.x * 0.94 + nn.y * 0.34, nn.y * 0.94 - nn.x * 0.34);
    float belt = fbm(float2(s.x * 1.2 + t * 0.012, s.y * 5.5 + 0.7 * fbm(float2(s.x * 2.4 + t * 0.016, s.y * 4), 3)), n);
    float3 g = mix(k[1].rgb * 0.75, k[2].rgb, smoothstep(0.28, 0.72, belt)) * 0.95 + 0.03;
    float lit = smoothstep(-0.18, 0.85, dot(nn, normalize(float3(-0.72, 0.42, 0.42))));
    g = g * (0.025 + 1.05 * lit) + k[2].rgb * pow(1 - nn.z, 3.0) * lit * 0.85;
    c = mix(c, g, smoothstep(1 + px / r, 1 - px / r, l));
  }
  if (front) c = mix(c, band, ba * 0.92);
  return c;
}

// Slow folds of cloth in three colours.
static float fold(float2 p, float t, int n) {
  float2 q = p + 0.55 * sin(p.yx * float2(1.3, 1.7) + float2(t * 0.050, 1.0 - t * 0.041));
  q += 0.30 * sin(q.yx * float2(2.6, 2.1) + float2(2.0 - t * 0.060, t * 0.052));
  return 0.5 + 0.5 * sin(q.x * 2.1 + q.y * 3.3 + 2.4 * fbm(q * 0.65 + 3, n));
}
static float3 silk(float2 p, float asp, constant U& u, constant float4* k, float detail) {
  float t = u.res.z; float2 q = (p - float2(asp * 0.5, 0.5)) * (2.1 + k[1].w); int n = detail > 0.5 ? 3 : 2; float e = 0.012;
  float h = fold(q, t, n), hx = fold(q + float2(e, 0), t, n), hy = fold(q + float2(0, e), t, n);
  float3 nn = normalize(float3((h - hx) / e, (h - hy) / e, 2.3));
  float light = dot(nn, normalize(float3(-0.5, 0.65, 0.6)));
  float other = 0.5 + 0.5 * sin(q.x * 1.2 - q.y * 0.9 + t * 0.03 + h);
  float3 c = mix(k[0].rgb, k[1].rgb, smoothstep(0.05, 0.95, h * 0.6 + other * 0.4));
  c = mix(c, k[2].rgb, smoothstep(0.55, 1.0, other) * smoothstep(0.35, 0.95, h) * 0.85);
  c *= 0.42 + 0.78 * smoothstep(-0.25, 0.95, light);
  c += (k[2].rgb * 0.6 + 0.25) * pow(max(light, 0.0), 14) * 0.34;
  return c * (1 + 0.10 * u.music.x * sin(t * 2.1));
}

// Rows of firs in mist. k[1].w above 0 is falling snow.
static float firs(float2 p, float n, float seed, float base, float tall, float px) {
  float a = 0;
  for (int j = 0; j < 2; j++) {
    float x = p.x * n + seed + j * 0.5, c = floor(x), r = hash(float2(c, seed + 7 * j));
    float top = base + tall * (0.45 + 0.55 * r), down = (top - p.y) / tall, off = abs(fract(x) - 0.5 + (r - 0.5) * 0.25);
    float wide = down * 0.40 * (0.62 + 0.38 * fract(down * (7 + 3 * r))) + 0.012;
    a = max(a, step(0.0, down) * smoothstep(px * n, -px * n, off - wide));
  }
  return a;
}
static float3 pines(float2 p, float asp, constant U& u, constant float4* k, float detail) {
  float t = u.res.z, hz = 0.34, px = u.res.w / u.res.y; float2 at = float2(asp * 0.40, 0.74);
  float3 c = disc(heaven(p, hz, px, t, k, detail), p, at, 0.040, px, k[2].rgb);
  float3 deep = k[0].rgb * 0.20 + float3(0.004, 0.010, 0.012);
  for (int i = 0; i < 6; i++) {
    float f = i / 5.0, land = 0.52 - 0.50 * f + (ridge(p.x * 0.8 + i * 2.9, 5.0 * i + 1, 1.3) - 0.5) * (0.30 - 0.12 * f), tall = 0.055 + 0.19 * f * f + 0.03 * f;
    float in = max(smoothstep(-px, px, land - p.y), p.y < land + tall ? firs(p, 26 - 19 * f, 13.0 * i, land - tall * 0.1, tall, px) : 0.0);
    float3 m = mix(mix(k[1].rgb, k[0].rgb, 0.40), deep, pow(f, 0.62));
    float fog = fbm(float2(p.x * 1.7 + t * (0.010 + 0.008 * f) + i * 3, p.y * 5), detail > 0.5 ? 4 : 2);
    c = mix(c, m, in);
    c = mix(c, mix(k[1].rgb, k[2].rgb, 0.22), clamp((fog - 0.24) * 1.7, 0.0, 1.0) * smoothstep(land + tall * 0.9, land - 0.10, p.y) * (0.72 - 0.62 * f));
  }
  float2 ray = p - at; float beam = noise(float2(atan2(ray.x, -ray.y) * 9, t * 0.05));
  c += k[2].rgb * smoothstep(0.45, 0.95, beam) * 0.22 * exp(-length(ray) * 1.7) * smoothstep(0.0, 0.9, -ray.y / (length(ray) + 1e-4));
  if (k[1].w > 0 && detail > 0.5) for (int j = 0; j < 4; j++) {
    float n = 9 + 8 * j; float2 g = float2(p.x + sin(t * 0.35 + p.y * 3 + j) * 0.025, p.y + t * (0.070 - 0.011 * j)) * n, cell = floor(g);
    float s = smoothstep(0.080 + 0.012 * j, 0.0, length(fract(g) - 0.25 - 0.5 * float2(hash(cell + 3.3), hash(cell + 8.8)))) * step(1 - 0.7 * k[1].w, hash(cell + 13 * j));
    c = mix(c, float3(0.93, 0.95, 1.0), s * (0.85 - 0.14 * j));
  }
  return c;
}

// A skyline over still water, with lights that go on and off.
static float3 town(float2 p, float asp, constant U& u, constant float4* k, float detail) {
  float t = u.res.z, hz = 0.20, px = u.res.w / u.res.y; bool water = p.y < hz; float2 q = p;
  if (water) { float d = hz - p.y; q.y = hz + d * 1.15; q.x += (noise(float2(p.x * 9, d * 120 / (0.3 + d * 4) + t * 0.6)) - 0.5) * (0.010 + d * 0.09); }
  float3 c = disc(heaven(q, hz, px, t, k, water ? 0 : detail), q, float2(asp * 0.70, 0.76), 0.050, px, mix(k[2].rgb, float3(1), 0.30));
  float a = smoothstep(0.50, 0.85, fbm(float2(q.x * 0.9 + t * 0.004, q.y * 3.2), 4)); c = mix(c, mix(k[1].rgb, k[0].rgb, 0.3), a * 0.55);
  for (int i = 0; i < 4; i++) {
    float f = i / 3.0, n = 13 - 5.5 * f, x = q.x * n + 9.7 * i, id = floor(x), fx = fract(x), r = hash(float2(id, 3 + i)), r2 = hash(float2(id, 40 + i));
    float middle = exp(-pow((q.x - asp * (0.36 + 0.1 * i)) / (asp * 0.30), 2.0));
    float tall = hz + (0.07 + 0.34 * r * r * middle + 0.11 * r2) * (1.12 - 0.34 * f), gap = 0.03 + 0.10 * r2;
    if (r > 0.72) tall += 0.030 * step(abs(fx - 0.5), 0.22) + 0.055 * step(abs(fx - 0.5), 0.018 * (1 + f));
    float in = smoothstep(px, -px, q.y - tall) * smoothstep(gap - px * n, gap + px * n, fx) * smoothstep(1 - gap + px * n, 1 - gap - px * n, fx);
    if (in <= 0) continue;
    float3 wall = mix(mix(k[1].rgb, k[0].rgb, 0.45) * 0.72, k[0].rgb * 0.16, 0.25 + 0.75 * f);
    wall = mix(wall, k[1].rgb, 0.30 * exp(-(q.y - hz) * 13) * (1 - 0.6 * f));
    float2 g = float2(fx * (5 + floor(3 * r2)), (q.y - hz) * (92 - 30 * f)), cell = floor(g), m = abs(fract(g) - 0.5);
    float on = step(0.60 + 0.15 * r2, hash(cell + float2(id * 3.1, 17 * i + floor(t * 0.03 + 7 * hash(cell + id)))));
    float3 lamp = mix(k[2].rgb, float3(1.0, 0.86, 0.62), hash(cell + id) * 0.7);
    if (detail > 0.5) wall += lamp * on * step(m.x, 0.30) * step(m.y, 0.27) * (0.28 + 0.60 * f) * step(q.y, tall - 0.012); else wall += lamp * 0.05;
    c = mix(c, wall, in);
  }
  if (water) c = c * (0.66 - 0.9 * (hz - p.y)) + k[1].rgb * 0.10 * exp(-(hz - p.y) * 40);
  return c;
}

// How high the lone peak is at x. The same sum is in Summit.height, which lets a clock stand behind it.
static float peak(float x, float asp) {
  float d = x - asp * 0.5, a = abs(d);
  return 0.25 + 0.36 * exp(-max(a - 0.036, 0.0) * 2.7) + smoothstep(0.03, 0.22, a) * (0.0050 * sin(d * 23 + 1) + 0.0028 * sin(d * 61)) + 0.0035 * cos(d * 88) * smoothstep(0.05, 0.0, a);
}
// A snowy volcano. k[1].w is 0 over a lake, 1 behind a lit shop in the snow.
static float3 summit(float2 p, float asp, constant U& u, constant float4* k, float detail) {
  float t = u.res.z, hz = 0.25, px = u.res.w / u.res.y; bool lake = k[1].w < 0.5, water = lake && p.y < hz; float2 q = p;
  if (water) { float d = hz - p.y; q.y = hz + d * 1.25; q.x += (noise(float2(p.x * 8, d * 110 / (0.3 + d * 4) + t * 0.5)) - 0.5) * (0.006 + d * 0.10); }
  float3 c = heaven(q, hz, px, t, k, water ? 0 : detail);
  float2 s = float2(q.x * 0.7 + t * 0.004, q.y * 4.2); float cl = smoothstep(0.46, 0.86, fbm(s + 0.7 * fbm(s * 0.8 + 3, 3), detail > 0.5 ? 5 : 3));
  c = mix(c, mix(k[1].rgb, k[2].rgb, 0.25), cl * 0.50 * smoothstep(0.95, 0.35, q.y));
  float top = peak(q.x, asp), in = smoothstep(px, -px, q.y - top);
  if (in > 0) {
    float d = q.x - asp * 0.5, down = 0.63 - q.y, ang = d / (down + 0.05);
    float gully = noise(float2(ang * 11, down * 3.0)) * 0.6 + noise(float2(ang * 27, down * 7.0 + 4)) * 0.4;
    float line = 0.145 + 0.17 * (gully - 0.35) + 0.05 * noise(float2(q.x * 14, 2));
    float snow = smoothstep(line + 0.035, line - 0.035, down) * smoothstep(0.24, 0.42, gully + 0.24 * smoothstep(0.12, 0.0, down));
    float lit = clamp(0.62 - ang * 0.55 + (gully - 0.5) * 0.9, 0.0, 1.0);
    float3 rock = mix(k[0].rgb * 0.34, mix(k[0].rgb, k[1].rgb, 0.45) * 0.62, 0.25 + 0.5 * gully);
    float3 white = mix(mix(k[0].rgb, k[1].rgb, 0.5) * 0.95, k[2].rgb, 0.18 + 0.72 * lit);
    float3 m = mix(rock, white, snow);
    m = mix(m, mix(k[0].rgb, k[1].rgb, 0.55) * 0.62, smoothstep(0.42, 0.27, q.y) * 0.72);
    c = mix(c, m, in);
  }
  float3 dark = k[0].rgb * 0.16 + 0.004;
  float side = abs(q.x / asp - 0.5) * 2, hill = hz + 0.012 + 0.17 * smoothstep(0.42, 1.05, side) * (0.55 + 0.6 * noise(float2(q.x * 2.3, 8))) + 0.012 * noise(float2(q.x * 46, 3));
  c = mix(c, dark * 1.5, smoothstep(px, -px, q.y - hill));
  if (detail > 0.5 || water) {   // houses along the shore
    float2 g = float2(q.x * 60, (q.y - hz) * 95); float2 cell = floor(g); float r = hash(cell + 4.0);
    if (q.y > hz && cell.y < 3 && r > 0.80) c += mix(float3(1.0, 0.62, 0.28), float3(1.0, 0.9, 0.7), hash(cell + 9)) * smoothstep(0.32, 0.05, length(fract(g) - 0.5)) * (0.6 + 0.4 * sin(t * 0.5 + r * 90)) * (lake ? 1.0 : 0.35);
  }
  if (water) { c = c * (0.62 - 0.9 * (hz - p.y)) + k[1].rgb * 0.05 * exp(-(hz - p.y) * 50); return c; }
  if (lake) return c;

  // The snowfield, its firs, and a tea hut with its lamps lit.
  float land = 0.150 + 0.030 * sin(p.x * 1.9 + 0.6) + 0.010 * noise(float2(p.x * 4, 1)); float2 h = p - float2(asp * 0.73, 0.118);
  c = mix(c, dark * 1.7, max(firs(p, 9, 3, land - 0.01, 0.115, px), firs(p + float2(0.4, 0), 6, 21, land - 0.02, 0.155, px)) * smoothstep(0.25, 0.60, side));
  float glow = exp(-length(h * float2(1.0, 1.9)) * 5.0);
  float3 ground = mix(k[0].rgb * 0.62, k[1].rgb, 0.34) * (0.72 + 0.32 * noise(float2(p.x * 5, p.y * 30)));
  c = mix(c, ground + float3(1.0, 0.62, 0.28) * glow * 0.80, smoothstep(px, -px, p.y - land));
  float e = abs(h.x), eave = 0.082 + 0.030 * smoothstep(0.02, 0.17, e) * smoothstep(0.17, 0.10, e) + 0.085 * smoothstep(0.17, 0.0, e);
  if (h.y > 0 && e < 0.112 && h.y < 0.092) {                                       // paper screens in a dark frame
    float2 g = float2((h.x + 0.112) / 0.224 * 6, h.y / 0.092 * 3), f = abs(fract(g) - 0.5);
    c = f.x < 0.44 && f.y < 0.45 && h.y > 0.006 ? mix(float3(1.0, 0.66, 0.30), float3(1.0, 0.88, 0.62), h.y / 0.092) * (0.90 + 0.12 * noise(float2(floor(g.x), t * 0.4))) : dark * 1.5;
  }
  if (e < 0.17 && h.y > 0.082 && h.y < eave + px) c = mix(c, mix(mix(k[0].rgb, k[1].rgb, 0.65), k[2].rgb, 0.45 + 0.4 * smoothstep(0.02, -0.02, eave - h.y - 0.022)), smoothstep(px, -px, h.y - eave));
  if (e < 0.166 && h.y > 0.078 && h.y < 0.088) c = dark * 1.4;
  for (int i = 0; i < 5; i++) {                                                     // a string of lamps down the path
    float2 q = h - float2(-0.20 - 0.115 * i, 0.012 - 0.004 * i + 0.003 * sin(t * 0.8 + i * 2)); float l = length(q * float2(1.0, 0.8));
    c += float3(1.0, 0.52, 0.20) * (0.20 * exp(-l * 34)); c = mix(c, float3(1.0, 0.84, 0.56), smoothstep(0.0080 + px, 0.0080 - px, l));
  }
  if (detail > 0.5) for (int j = 0; j < 3; j++) {
    float n = 12 + 9 * j; float2 g = float2(p.x + sin(t * 0.3 + p.y * 3 + j) * 0.02, p.y + t * (0.040 - 0.008 * j)) * n, cell = floor(g);
    c = mix(c, float3(0.92, 0.95, 1.0), smoothstep(0.075, 0.0, length(fract(g) - 0.25 - 0.5 * float2(hash(cell + 3.3), hash(cell + 8.8)))) * step(0.72, hash(cell + 13 * j)) * (0.75 - 0.15 * j));
  }
  return c;
}

// A town in printer's ink: flat shapes, dots for shades, and beams that turn slowly. k[0] ink, k[1] the colour, k[2] paper.
static float dots(float2 p, float shade, float n) {
  float2 q = float2x2(0.7071, 0.7071, -0.7071, 0.7071) * p * n; float l = length(fract(q) - 0.5), r = 0.74 * sqrt(clamp(shade, 0.0, 1.0));
  return smoothstep(r + 0.05, r - 0.05, l);
}
static float3 inkcity(float2 p, float asp, constant U& u, constant float4* k, float detail) {
  float t = u.res.z, px = u.res.w / u.res.y; float2 at = float2(asp * 0.66, 0.60), d = p - at; float l = length(d);
  float ray = 0.5 + 0.5 * sin(atan2(d.y, d.x) * 14 + t * 0.03);
  float3 c = mix(k[1].rgb, k[1].rgb * 0.72, smoothstep(0.47, 0.53, ray));
  float shade = clamp(0.95 - p.y * 0.55 - 0.45 * exp(-l * 2.2) + 0.10 * sin(t * 0.10 + p.x * 2), 0.0, 1.0);
  c = mix(c, k[0].rgb, detail > 0.5 ? dots(p + float2(t * 0.0015, 0), shade * 0.72, 62) : shade * 0.60);
  if (l < 0.215 + px) {
    float3 m = mix(k[2].rgb, k[1].rgb, detail > 0.5 ? dots(p, clamp(dot(d, float2(1.7, -1.7)) + 0.10, 0.0, 0.8), 74) : 0.2);
    c = mix(c, m, smoothstep(0.215 + px, 0.215 - px, l));
  }
  c = mix(c, k[0].rgb, smoothstep(0.006 + px, 0.006 - px, abs(l - 0.219)));
  for (int i = 0; i < 3; i++) {
    float f = i / 2.0, n = 11 - 3.4 * i, x = p.x * n + 5.3 * i + t * 0.0025 * (i + 1), id = floor(x), fx = fract(x), r = hash(float2(id, 60 + i)), r2 = hash(float2(id, 80 + i));
    float tall = (0.43 - 0.13 * f) * (0.55 + 0.75 * r) + (0.5 - fx) * 0.05 * step(0.6, r2);
    if (r > 0.70) tall += 0.07 * step(abs(fx - 0.5), 0.03 * (1 + f));
    if (p.y > tall + 0.006) continue;
    float3 face = mix(k[1].rgb * 0.50, k[0].rgb, 0.25 + 0.75 * f);
    if (i < 2 && detail > 0.5) face = mix(face, k[0].rgb, dots(p, 0.25 + 0.75 * fx * (0.6 + 0.4 * p.y / tall), 74) * 0.85);
    float2 g = float2(fx * 5, p.y * (52 - 12 * i)), cell = floor(g), m = abs(fract(g) - 0.5);
    float on = step(0.74, hash(cell + float2(id * 5.1, 9 * i + floor(t * 0.025 + 5 * hash(cell + id)))));
    if (detail > 0.5 && cell.x > 0 && cell.x < 4) face = mix(face, k[2].rgb, on * step(m.x, 0.32) * step(m.y, 0.30) * step(p.y, tall - 0.03));
    float edge = min(tall - p.y, min(fx, 1 - fx) / n);
    c = mix(face, i == 2 ? k[0].rgb : k[0].rgb * 0.8, smoothstep(0.005 + px, 0.005 - px, edge));
  }
  return c;
}

static float3 one(int which, texture2d<float> tex, float2 p, float asp, constant U& u, constant float4* k, float detail) {
  switch (which) {
    case 2: return picture(tex, p, asp, u, detail);
    case 3: return ocean(p, asp, u, k, detail);
    case 4: return dunes(p, asp, u, k, detail);
    case 5: return space(p, asp, u, k, detail);
    case 6: return silk(p, asp, u, k, detail);
    case 7: return pines(p, asp, u, k, detail);
    case 8: return town(p, asp, u, k, detail);
    case 9: return summit(p, asp, u, k, detail);
    case 10: return inkcity(p, asp, u, k, detail);
  }
  return which == 0 ? sky(p, asp, u, detail) : aurora(p, asp, u, detail);
}
static float3 scene(texture2d<float> a, texture2d<float> b, float2 p, float asp, constant U& u, float detail) {
  if (u.scene.z >= 1) return one(int(u.scene.y), b, p, asp, u, u.tint + 3, detail);
  return mix(one(int(u.scene.x), a, p, asp, u, u.tint, detail), one(int(u.scene.y), b, p, asp, u, u.tint + 3, detail), smoothstep(0.0, 1.0, u.scene.z));
}

// Pulse: curtains of light along the bottom edge. The bass is in the middle and the treble at the sides.
static float band(constant U& u, float f) {
  f = clamp(f, 0.0, 11.0); int i = int(f), j = min(i + 1, 11); float s = f - i; s = s * s * (3 - 2 * s);
  return mix(u.pulse[i / 4][i % 4], u.pulse[j / 4][j % 4], s);
}
static float3 pulse(float2 p, float asp, constant U& u, float detail) {
  float show = u.pulse[3].x; if (show < 0.004) return float3(0);
  float t = u.res.z, beat = u.pulse[3].y, power = u.pulse[3].z, side = abs(p.x / asp - 0.5) * 2; float3 hue = u.music.yzw, c = float3(0);
  for (int i = 0; i < 3; i++) {
    float k = i, x = p.x * (2.2 + k * 0.9) + k * 11, sway = (noise(float2(x + t * (0.10 + 0.05 * k), k * 7)) - 0.5) * (0.20 + 0.06 * k);
    float level = band(u, clamp(side + sway, 0.0, 1.0) * 11), tall = (0.030 + 0.30 * level * (1 - 0.20 * k) * (0.60 + 0.80 * noise(float2(x * 1.7 - t * 0.16, 3 + k)))) * power;
    float y = p.y / tall, ray = 0.62 + 0.38 * noise(float2(p.x * (46 - 9 * k) + sin(p.y * 5 + t * 0.4 + k) * 0.9, t * 0.35 + k * 5));
    float edge = (y - 1) * tall * 95, body = exp(-y * 1.9) * mix(0.8, ray, detail), crest = exp(-edge * edge) * (0.25 + 0.75 * level);
    float3 shade = i == 0 ? hue : i == 1 ? mix(hue, hue.gbr, 0.28) : mix(hue, float3(1.0, 0.95, 0.90), 0.42);
    c += shade * (body * (0.10 + 0.26 * level) + smoothstep(1.0, 0.55, y) * smoothstep(0.0, 0.9, y) * ray * 0.20 * level + crest * 0.42 * detail) * (1 - 0.18 * k);
  }
  c += hue * beat * 0.13 * exp(-p.y * 3.5) * power;
  if (detail > 0.5) for (int j = 0; j < 2; j++) {                                    // sparks carried up by the treble
    float n = 17 + 9 * j; float2 g = float2(p.x + 0.012 * sin(p.y * 14 + t + j), p.y - t * (0.050 + 0.022 * j)) * n, id = floor(g); float h = hash(id + 31.0 * j); if (h < 0.80) continue;
    float l = length(fract(g) - 0.25 - 0.5 * float2(hash(id + 2.7), hash(id + 6.1)));
    c += mix(hue, float3(1.0), 0.5) * smoothstep(0.075, 0.0, l) * band(u, 7 + 4 * hash(id + 4.0)) * exp(-p.y * 3.4) * power;
  }
  return c * show;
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
      float3 a = scene(ta, tb, p + off, asp, u, 0) + pulse(p + off, asp, u, 0);
      float l = dot(a, float3(0.3, 0.55, 0.15));
      a = mix(float3(l), a, 1.25);
      // White words must stay readable, so bright glass is held down and dark glass is lifted a little.
      a = a * mix(1.0, 0.60, smoothstep(0.12, 0.65, l)) + 0.030 + 0.05 * edge;
      a += 0.05 * smoothstep(0.0, 1.0, -d.y / half2.y);
      c = a; done = true; break;
    }
    shadow = max(shadow, 0.20 * exp(-max(0.0, length(max(abs(d - float2(0, 7)) - half2 + r, 0.0)) - r) / 14));
  }
  if (!done) c = (scene(ta, tb, p, asp, u, 1 - u.extra.z) * (1 + 0.07 * u.pulse[3].x * u.pulse[3].y * u.pulse[3].z) + pulse(p, asp, u, 1)) * (1 - shadow);
  c = c / (1 + max(0.0, max(c.r, max(c.g, c.b)) - 0.85) * 0.55);
  c = max(mix(float3(dot(c, float3(0.3, 0.55, 0.15))), c, u.adjust.y), 0.0) * u.adjust.x;
  c *= 1 - u.adjust.z * 0.62 * smoothstep(0.30, 0.95, length(px / u.res.xy - 0.5) * 1.25);
  c += (hash(px + fract(u.res.z) * 61) - 0.5) * (1.0 / 160 + 0.075 * u.adjust.w);   // hides the steps in dark gradients
  return float4(saturate(c), 1);
}
"""
