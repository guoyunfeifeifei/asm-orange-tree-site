// Procedural material library for ORANGEA.
// All botanical geometry arrives from x86-64 assembly; these GLSL patches add
// surface detail, subsurface light, wind motion and micro-relief in real time.

export const GLSL_NOISE = /* glsl */`
float hash12(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float hash13(vec3 p3){ p3 = fract(p3 * 0.1031); p3 += dot(p3, p3.zyx + 31.32); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec3 p){
  vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
  float a = hash13(i), b = hash13(i + vec3(1.0,0.0,0.0)), c = hash13(i + vec3(0.0,1.0,0.0)), d = hash13(i + vec3(1.0,1.0,0.0));
  float e = hash13(i + vec3(0.0,0.0,1.0)), g = hash13(i + vec3(1.0,0.0,1.0)), h = hash13(i + vec3(0.0,1.0,1.0)), k = hash13(i + vec3(1.0,1.0,1.0));
  return mix(mix(mix(a,b,f.x), mix(c,d,f.x), f.y), mix(mix(e,g,f.x), mix(h,k,f.x), f.y), f.z);
}
float fbm2o(vec3 p){ return 0.65 * vnoise(p) + 0.35 * vnoise(p * 2.03 + vec3(13.1, 5.3, 2.9)); }
float fbm3(vec3 p){ float s = 0.0, a = 0.5; for(int i = 0; i < 3; i++){ s += a * vnoise(p); p = p * 2.03 + vec3(17.1, 3.7, 9.2); a *= 0.5; } return s; }
`;

const VERT_DECL = /* glsl */`
attribute vec2 aUv;
attribute vec3 aTint;
attribute vec4 aAux;
uniform float uTime;
uniform float uWind;
varying vec2 vTUv;
varying vec3 vTTint;
varying vec4 vTAux;
varying vec3 vWPos;
varying vec3 vWNormal;
`;

const FRAG_DECL = /* glsl */`
uniform float uTime;
uniform float uWind;
varying vec2 vTUv;
varying vec3 vTTint;
varying vec4 vTAux;
varying vec3 vWPos;
varying vec3 vWNormal;
`;

// Screen-space derivative bump (Mikkelsen / Arkano22 style) driven by an
// already-evaluated procedural height field. Cheap and resolution independent.
const FRAG_HELPERS = /* glsl */`
vec3 bumpNormalFromHeight(vec3 N, vec3 posView, float h, float strength){
  vec3 sx = dFdx(posView);
  vec3 sy = dFdy(posView);
  vec3 r1 = cross(sy, N);
  vec3 r2 = cross(N, sx);
  float det = dot(sx, r1);
  float sgn = det < 0.0 ? -1.0 : 1.0;
  vec3 grad = sgn * (dFdx(h) * r1 + dFdy(h) * r2);
  return normalize(abs(det) * N - strength * grad);
}

float rindHeight(vec2 uv, float seed){
  const float NU = 84.0;
  const float NV = 50.0;
  vec2 p = vec2(uv.x * NU, uv.y * NV) + vec2(seed * 13.7, seed * 7.1);
  vec2 cell = floor(p);
  vec2 f = fract(p);
  float best = 9.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 g = vec2(float(i), float(j));
      vec2 ci = cell + g;
      ci.x = mod(ci.x, NU);
      float h1 = hash12(ci + seed * 17.3);
      float h2 = hash12(ci + seed * 29.1 + 7.7);
      vec2 c = g + 0.5 + 0.62 * (vec2(h1, h2) - 0.5);
      vec2 d = f - c;
      float dist = length(d);
      best = min(best, dist);
    }
  }
  float s = clamp(best / 0.40, 0.0, 1.0);
  float pit = 1.0 - s;
  pit = pit * pit * (3.0 - 2.0 * pit);
  float rim = smoothstep(0.22, 0.30, s) * (1.0 - smoothstep(0.30, 0.46, s));
  return 0.945 + 0.055 * s + 0.018 * rim - 0.11 * pit;
}

`;

const COMMON_UNIFORMS = () => ({ uTime: { value: 0 }, uWind: { value: 1 } });

function install(shader, shared) {
  shader.uniforms.uTime = shared.uTime;
  shader.uniforms.uWind = shared.uWind;
}

function patchVertex(src, windCode, withCommon = false) {
  let out = src.replace('#include <common>', '#include <common>\n' + VERT_DECL);
  out = out.replace('#include <begin_vertex>', '#include <begin_vertex>\n' +
    'vTUv = aUv; vTTint = aTint; vTAux = aAux;\n' + (windCode || ''));
  out = out.replace('#include <project_vertex>', '#include <project_vertex>\n' +
    'vWPos = (modelMatrix * vec4(transformed, 1.0)).xyz;\n' +
    'vWNormal = normalize(mat3(modelMatrix) * objectNormal);');
  return out;
}

function patchFragment(src, chunks, extraHelpers = '') {
  let out = src.replace('#include <common>', '#include <common>\n' + FRAG_DECL + GLSL_NOISE + FRAG_HELPERS + extraHelpers);
  for (const [anchor, code] of chunks) {
    if (!out.includes(anchor)) console.warn('[orangEA] shader anchor missing:', anchor);
    if (anchor === '#include <roughnessmap_fragment>') out = out.replace(anchor, code);
    else out = out.replace(anchor, anchor + '\n' + code);
  }
  return out;
}

// -----------------------------------------------------------------------------
//  Wind snippets (vertex, object space == world space for the tree at origin)
// -----------------------------------------------------------------------------
const WIND_LEAF = /* glsl */`
{
  float ph = aAux.x;
  float flex = aAux.w;
  float s1 = sin(uTime * 1.75 + ph + position.y * 1.6) * 0.55 + sin(uTime * 3.05 + ph * 1.7) * 0.30;
  float s2 = cos(uTime * 1.35 + ph * 0.7 + position.x * 1.2) * 0.65 + sin(uTime * 2.5 + ph * 2.2) * 0.25;
  float s3 = sin(uTime * 2.7 + ph * 2.3 + position.z * 1.4);
  transformed.xz += vec2(s1, s2) * 0.026 * flex * uWind;
  transformed.y += s3 * 0.011 * flex * uWind;
}
`;

const WIND_BLOSSOM = /* glsl */`
{
  float ph = aAux.x;
  float flex = aAux.y * aAux.w;
  float s1 = sin(uTime * 2.4 + ph * 2.1 + position.x * 5.2) * 0.6 + sin(uTime * 4.1 + ph) * 0.35;
  float s2 = cos(uTime * 2.1 + ph * 1.3 + position.z * 4.6) * 0.7;
  transformed.xz += vec2(s1, s2) * 0.018 * flex * uWind;
  transformed.y += sin(uTime * 3.7 + ph * 1.9) * 0.007 * flex * uWind;
}
`;

const WIND_TURF = /* glsl */`
{
  float ph = aAux.x;
  float hgt = clamp(aUv.y, 0.0, 1.0);
  float h2 = hgt * hgt;
  float gust = sin(uTime * 1.45 + position.x * 0.72 + position.z * 0.58) * 0.55 + 0.35 * sin(uTime * 0.9 + ph * 0.25 + position.x * 0.2);
  float flut = sin(uTime * 2.9 + ph * 2.4 + position.x * 2.3 + position.z * 1.9) * 0.55 + 0.25 * sin(uTime * 5.1 + ph);
  float stiff = 0.55 + 0.45 * aAux.y;
  transformed.x += (gust + flut * 0.55) * 0.115 * (0.55 + 0.65 * stiff) * uWind * h2;
  transformed.z += (cos(uTime * 1.7 + ph * 0.9 + position.x * 1.1) * 0.45 + flut * 0.3) * 0.085 * stiff * uWind * h2;
  transformed.y -= (0.6 + 0.4 * sin(uTime * 2.3 + ph * 2.0)) * 0.016 * uWind * h2 * (0.5 + stiff);
}
`;

// -----------------------------------------------------------------------------
//  WOOD — fluted bark, ridges, moss & lichen film, green young twigs
// -----------------------------------------------------------------------------
const WOOD_COLOR = /* glsl */`
float wSeed = vTAux.z;
float wOld = clamp(vTAux.x, 0.0, 1.0);
float wMoss = clamp(vTAux.y, 0.0, 1.0);
float wA = vTUv.x * 6.2831853;
vec2 wCirc = vec2(cos(wA), sin(wA));
vec3 wq = vec3(wCirc * 2.0, vTUv.y * 1.55 + wSeed * 7.0);
vec3 wq2 = wq * 1.45;
wq2.xy = wCirc * 2.9;
float wWarp = vnoise(wq2 * 1.15 + 4.3);
wq2 += vec3(wCirc, 0.0) * (wWarp - 0.5) * 1.25;
float wn1 = fbm3(wq2 * vec3(2.35, 2.35, 0.84));
float wn2 = fbm3(wq2 * vec3(5.7, 5.7, 1.7) + 9.1);
float wRidge = 1.0 - abs(2.0 * wn1 - 1.0);
float wFine = 1.0 - abs(2.0 * wn2 - 1.0);
float woodH = wn1 * 0.52 + wn2 * 0.18 + wRidge * 0.22 + wFine * 0.08;
float wOldF = smoothstep(0.10, 0.55, wOld);
vec3 wDeep = vec3(0.055, 0.040, 0.032);
vec3 wMid = vec3(0.210, 0.150, 0.104);
vec3 wHigh = vec3(0.505, 0.410, 0.305);
vec3 wBark = mix(wDeep, wMid, smoothstep(0.22, 0.60, wn1 * 0.6 + wRidge * 0.4));
wBark = mix(wBark, wHigh, smoothstep(0.55, 0.90, wRidge) * 0.55 + smoothstep(0.62, 0.92, wFine) * 0.24);
vec3 wYoung = mix(vec3(0.150, 0.155, 0.080), vec3(0.300, 0.280, 0.180), wn2 * 0.75 + 0.12);
vec3 wCol = mix(wYoung, wBark, wOldF);
wCol *= vTTint * 2.15;
// little pale lenticels on young bark
float wLent = smoothstep(0.44, 0.66, vnoise(vec3(wq2.x * 4.2, wq2.y * 4.2, wq2.z * 9.5 + 5.0)));
wCol = mix(wCol, wCol * 1.14 + vec3(0.025, 0.020, 0.012), wLent * (1.0 - wOldF) * 0.34);
// moss film creeping up from the collar and over roots
float wMossN = fbm2o(vec3(wCirc * 2.6, vTUv.y * 2.1) + 12.7);
float wMossAmt = smoothstep(0.34, 0.72, wMossN) * smoothstep(0.05, 0.70, wMoss);
wCol = mix(wCol, vec3(0.085, 0.120, 0.034) * (0.7 + 0.7 * wMossN), wMossAmt * 0.92);
// pale lichen rosettes on old bark
float wLichN = fbm2o(wq2 * vec3(3.4, 3.4, 1.8) + 21.0);
float wLich = smoothstep(0.67, 0.78, wLichN) * (0.25 + 0.75 * wMoss) * wOldF;
wCol = mix(wCol, vec3(0.42, 0.44, 0.35), wLich * 0.55);
diffuseColor.rgb = wCol;
float woodRough = mix(0.95, 0.64, smoothstep(0.35, 0.85, wRidge) * wOldF) + wMossAmt * 0.05 - wLich * 0.08;
woodRough = clamp(woodRough, 0.42, 1.0);
float woodBump = woodH * wOldF + (wn2 * 0.5 + 0.25) * (1.0 - wOldF) * 0.5;
`;

const WOOD_NORMAL = /* glsl */`
normal = bumpNormalFromHeight(normal, vViewPosition, woodBump, 1.35);
`;

const WOOD_ROUGH = 'float roughnessFactor = woodRough;';

// -----------------------------------------------------------------------------
//  LEAF — glossy citrus foliage with veins, mottling, chlorotic specks, SSS
// -----------------------------------------------------------------------------
const LEAF_COLOR = /* glsl */`
float lPhase = vTAux.x;
float lAge = clamp(vTAux.y, 0.0, 1.0);
float lShade = clamp(vTAux.z, 0.0, 1.0);
float lFlex = vTAux.w;
float lFallen = 1.0 - smoothstep(0.05, 0.32, lFlex);
float lAcross = abs(vTUv.x * 2.0 - 1.0);
float lAlong = vTUv.y;
vec3 lBase = vTTint;
float lMid = exp(-lAcross * lAcross / 0.0017);
float lVeinPhase = lAlong * 7.6 - lAcross * 3.2 + 0.16 * sin(lAlong * 17.0 + lPhase);
float lVeinLine = abs(fract(lVeinPhase) - 0.5);
float lLateral = (1.0 - smoothstep(0.0, 0.085, lVeinLine)) * smoothstep(0.05, 0.24, lAcross) * (1.0 - smoothstep(0.72, 1.0, lAcross));
float lSecond = (1.0 - smoothstep(0.0, 0.12, lVeinLine)) * (1.0 - lLateral) * 0.35;
float lCells = vnoise(vec3(lAlong * 13.0 + lPhase * 1.3, vTUv.x * 8.0, lPhase * 2.3));
float lMott = fbm3(vec3(lAlong * 3.1 + lPhase * 1.6, vTUv.x * 2.4, lPhase * 1.1));
vec3 lCol = lBase;
lCol *= 0.86 + 0.25 * lMott + 0.10 * lCells;
vec3 lVeinCol = lCol * 1.42 + vec3(0.042, 0.056, 0.012);
lCol = mix(lCol, lVeinCol, clamp(lMid * 0.64 + lLateral * 0.22 + lSecond * 0.11, 0.0, 1.0));
float lEdge = smoothstep(0.72, 1.0, lAcross);
lCol = mix(lCol, lCol * vec3(1.14, 1.07, 0.80) + vec3(0.010, 0.012, 0.0), lEdge * 0.24);
float lSpeck = smoothstep(0.70, 0.86, vnoise(vec3(vTUv * vec2(6.0, 10.0) + lPhase * 1.7, lPhase)));
lCol = mix(lCol, vec3(0.42, 0.38, 0.085), lSpeck * 0.11 * (1.0 - lFallen));
float lDepth = mix(0.44, 1.0, smoothstep(0.30, 0.95, lShade));
lCol *= lDepth;
lCol = mix(lCol, lCol * vec3(1.14, 0.96, 0.72), lFallen * 0.55);
diffuseColor.rgb = lCol * 2.50;
float leafRough = mix(0.335 + lAge * 0.10 + 0.04 * (lCells - 0.5) + 0.05 * lLateral, 0.84, lFallen);
leafRough = clamp(leafRough, 0.24, 0.95);
float leafBump = lMid * 0.85 + lLateral * 0.42 + lCells * 0.10 + sin(lAlong * 25.0 + lPhase * 3.0) * 0.035;
`;

const LEAF_NORMAL = /* glsl */`
normal = bumpNormalFromHeight(normal, vViewPosition, leafBump, 0.018);
`;

const LEAF_ROUGH = 'float roughnessFactor = leafRough;';

const LEAF_LIGHT = /* glsl */`
{
  vec3 lL = directionalLights[0].direction;
  vec3 lV = normalize(vViewPosition);
  float lBack = max(-dot(lV, lL), 0.0);
  float lTrans = pow(lBack, 1.75);
  vec3 lTransCol = lCol * vec3(1.05, 1.30, 0.46) * (0.56 + 0.44 * (1.0 - lAge));
  reflectedLight.directDiffuse += lTransCol * lTrans * (0.95 - 0.6 * lFallen) * (0.45 + 0.55 * lShade) * 1.55;
}
`;

// -----------------------------------------------------------------------------
//  FRUIT — oil-gland dimpled rind, blush, shoulder green, warm translucency
// -----------------------------------------------------------------------------
const FRUIT_COLOR = /* glsl */`
vec2 fUv = vTUv;
float fSeed = vTAux.x;
float fVar = clamp(vTAux.y, 0.0, 1.0);
float fRipe = clamp(vTAux.z, 0.0, 1.0);
float fRind = rindHeight(vec2(fUv.x + fSeed * 0.37, fUv.y), fSeed);
float fPorePatch = smoothstep(0.32, 0.72, fbm3(vec3(fUv.x * 5.0 + fSeed * 11.0, fUv.y * 3.5, fSeed * 5.0)));
float fDimple = clamp(1.0 - fRind, 0.0, 1.0) * 1.55 * (0.22 + 0.78 * fPorePatch);
float fMicro = vnoise(vec3(fUv.x * 72.0 + fSeed * 9.0, fUv.y * 48.0, fSeed * 13.0));
float fn1 = fbm3(vec3(fUv.x * 4.6 + fSeed * 19.0, fUv.y * 3.2 + fSeed * 7.0, fSeed * 11.0));
float fn2 = vnoise(vec3(fUv.x * 13.0 + fSeed * 5.0, fUv.y * 8.5, fSeed * 31.0));
float fn3 = fbm3(vec3(fUv.x * 9.0 + fSeed * 3.0, fUv.y * 5.5, fSeed * 23.0 + 4.0));
vec3 fCol = vTTint;
vec3 fDeep = vec3(0.74, 0.155, 0.018);
vec3 fRed  = vec3(0.86, 0.24, 0.030);
vec3 fGold = vec3(0.97, 0.47, 0.065);
fCol = mix(fCol, fDeep, smoothstep(0.42, 0.72, fn1) * 0.42 * fRipe);
fCol = mix(fCol, fRed, smoothstep(0.50, 0.78, fn3) * 0.36 * fRipe);
fCol = mix(fCol, fGold, smoothstep(0.66, 0.90, fn2) * 0.055);
float fTop = smoothstep(0.28, 0.02, fUv.y);
float fBot = smoothstep(0.86, 0.99, fUv.y);
float fGreen = (1.0 - fRipe) * 0.82;
fCol = mix(fCol, vec3(0.68, 0.52, 0.14), fTop * (fGreen + 0.08));
fCol = mix(fCol, vec3(0.48, 0.40, 0.10), fBot * fGreen * 0.60);
fCol *= 1.0 - 0.11 * fBot;
fCol *= 1.0 - 0.045 * fDimple;
fCol *= 0.93 + 0.11 * fMicro + 0.08 * (fn2 - 0.5);
fCol = mix(fCol, vec3(0.46, 0.31, 0.05), smoothstep(0.74, 0.92, fn2) * fGreen * 0.25);
diffuseColor.rgb = fCol * 1.0;
float fruitRough = 0.25 + 0.09 * fn1 + 0.08 * fDimple + 0.10 * (1.0 - fRipe) + 0.03 * (fMicro - 0.5);
fruitRough = clamp(fruitRough, 0.14, 0.70);
float fruitBump = fRind + 0.022 * fn2 + 0.03 * fMicro;
`;

const FRUIT_NORMAL = /* glsl */`
normal = bumpNormalFromHeight(normal, vViewPosition, fruitBump, 0.55);
`;

const FRUIT_ROUGH = 'float roughnessFactor = fruitRough;';

const FRUIT_LIGHT = /* glsl */`
{
  vec3 fL = directionalLights[0].direction;
  vec3 fV = normalize(vViewPosition);
  float fBack = max(-dot(fV, fL), 0.0);
  reflectedLight.directDiffuse += vec3(0.55, 0.12, 0.015) * pow(fBack, 2.4) * (0.45 + 0.55 * fRipe) * 0.34;
}
`;

// -----------------------------------------------------------------------------
//  BLOSSOM / BUD / WILDFLOWER — waxy translucent petals, matte golden stamens
// -----------------------------------------------------------------------------
const BLOSSOM_COLOR = /* glsl */`
float bWax = step(0.5, vTAux.y);
float bPhase = vTAux.x;
float bStreak = vnoise(vec3(vTUv.x * 11.0 + bPhase * 1.7, vTUv.y * 3.4, bPhase * 2.1));
float bCells = vnoise(vec3(vTUv.x * 22.0, vTUv.y * 14.0 + bPhase, bPhase * 3.0));
vec3 bCol = vTTint;
bCol *= 0.955 + 0.075 * bStreak;
float bBase = smoothstep(0.33, 0.0, vTUv.y) * smoothstep(0.80, 0.35, vTUv.x) * bWax;
bCol = mix(bCol, vec3(0.80, 0.78, 0.44), bBase * 0.15);
vec3 bWaxCol = bCol * 1.37;
vec3 bMatteCol = bCol * 1.55;
vec3 bFinal = mix(bMatteCol, bWaxCol, bWax);
diffuseColor.rgb = bFinal;
float blossomRough = mix(0.72, 0.38 + 0.035 * bStreak + 0.025 * (bCells - 0.5), bWax);
blossomRough = clamp(blossomRough, 0.18, 0.92);
float blossomBump = bStreak * 0.45 + bCells * 0.14;
`;

const BLOSSOM_NORMAL = /* glsl */`
normal = bumpNormalFromHeight(normal, vViewPosition, blossomBump, 0.045);
`;

const BLOSSOM_ROUGH = 'float roughnessFactor = blossomRough;';

const BLOSSOM_LIGHT = /* glsl */`
{
  vec3 bL = directionalLights[0].direction;
  vec3 bV = normalize(vViewPosition);
  float bBack = max(-dot(bV, bL), 0.0);
  reflectedLight.directDiffuse += vTTint * vec3(1.20, 1.04, 0.72) * pow(bBack, 1.6) * bWax * (0.7 + 0.5 * bStreak) * 1.05;
}
`;

// -----------------------------------------------------------------------------
//  TURF — curved blades with base AO, tip warmth, dry-straw variation, SSS
// -----------------------------------------------------------------------------
const TURF_COLOR = /* glsl */`
float gPhase = vTAux.x;
float gDry = clamp(vTAux.z, 0.0, 1.0);
float gH = clamp(vTUv.y, 0.0, 1.0);
float gStreak = vnoise(vec3(vTUv.x * 4.0 + gPhase, gH * 1.7 + gPhase * 3.0, gPhase * 2.0));
float gTwist = vnoise(vec3(vTUv.x * 2.0, gH * 4.0, gPhase));
vec3 gCol = vTTint * (0.72 + 0.52 * gStreak);
gCol *= mix(0.46, 1.0, smoothstep(0.0, 0.42, gH));
gCol = mix(gCol, gCol * vec3(1.14, 1.05, 0.86), smoothstep(0.45, 1.0, gH) * 0.5);
diffuseColor.rgb = gCol * 1.58;
float turfRough = mix(0.62, 0.82, gDry) + 0.07 * (gStreak - 0.5);
turfRough = clamp(turfRough, 0.35, 0.95);
float turfBump = gStreak * 0.5 + gTwist * 0.2;
`;

const TURF_NORMAL = /* glsl */`
normal = bumpNormalFromHeight(normal, vViewPosition, turfBump, 0.035);
`;

const TURF_ROUGH = 'float roughnessFactor = turfRough;';

const TURF_LIGHT = /* glsl */`
{
  vec3 gL = directionalLights[0].direction;
  vec3 gV = normalize(vViewPosition);
  float gBack = max(-dot(gV, gL), 0.0);
  reflectedLight.directDiffuse += vTTint * vec3(1.05, 1.15, 0.45) * pow(gBack, 1.7) * (1.0 - 0.55 * gDry) * (0.55 + 0.45 * gH) * 1.15;
}
`;

// -----------------------------------------------------------------------------
//  GROUND — sun-dried Mediterranean meadow, dark soil ring, leaf-litter zone
// -----------------------------------------------------------------------------
const GROUND_COLOR = /* glsl */`
vec2 gx = vWPos.xz;
float gr = length(gx - vec2(0.05, 0.0));
float gnA = fbm3(vec3(gx.x * 0.16, 0.0, gx.y * 0.16));
float gnB = fbm3(vec3(gx.x * 0.55 + 13.0, 3.0, gx.y * 0.55 - 5.0));
float gnC = vnoise(vec3(gx.x * 2.2, 1.0, gx.y * 2.2));
vec3 gBase = vec3(0.585, 0.545, 0.485);
vec3 gLightC = vec3(0.642, 0.610, 0.556);
vec3 gDarkC = vec3(0.520, 0.482, 0.426);
vec3 gCol = mix(gBase, gLightC, smoothstep(0.34, 0.76, gnA));
gCol = mix(gCol, gDarkC, smoothstep(0.54, 0.86, gnB) * 0.22);
gCol *= 0.955 + 0.065 * gnB + 0.03 * gnC;
gCol *= 0.90 + 0.10 * smoothstep(0.8, 3.6, gr);
diffuseColor.rgb = gCol;
float groundRough = 0.97 - 0.04 * gnC;
float groundBump = gnB * 0.26 + gnC * 0.08;
`;

const GROUND_NORMAL = /* glsl */`
normal = bumpNormalFromHeight(normal, vViewPosition, groundBump, 0.12);
`;

const GROUND_ROUGH = 'float roughnessFactor = groundRough;';

// =============================================================================
//  MATERIAL FACTORIES
// =============================================================================
import * as THREE from 'three';

export function createSharedUniforms() {
  return COMMON_UNIFORMS();
}

function standard(shared, opts, key) {
  const m = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.9, metalness: 0.0, ...opts });
  m.onBeforeCompile = (shader) => { install(shader, shared); key.patch(shader); };
  m.customProgramCacheKey = () => key.name;
  return m;
}

export function createBotanicalMaterials(shared) {
  // WOOD
  const wood = standard(shared, { roughness: 0.9, metalness: 0.0 }, {
    name: 'oranga-wood-1',
    patch(sh) {
      sh.vertexShader = patchVertex(sh.vertexShader, '');
      sh.fragmentShader = patchFragment(sh.fragmentShader, [
        ['#include <color_fragment>', WOOD_COLOR],
        ['#include <roughnessmap_fragment>', WOOD_ROUGH],
        ['#include <normal_fragment_begin>', WOOD_NORMAL],
      ]);
    },
  });
  wood.side = THREE.FrontSide;

  // LEAF + CALYX
  const leaf = standard(shared, { roughness: 0.4, metalness: 0.0, side: THREE.DoubleSide, shadowSide: THREE.FrontSide }, {
    name: 'oranga-leaf-1',
    patch(sh) {
      sh.vertexShader = patchVertex(sh.vertexShader, WIND_LEAF);
      sh.fragmentShader = patchFragment(sh.fragmentShader, [
        ['#include <color_fragment>', LEAF_COLOR],
        ['#include <roughnessmap_fragment>', LEAF_ROUGH],
        ['#include <lights_fragment_end>', LEAF_LIGHT],
      ]);
    },
  });

  // FRUIT
  const fruit = standard(shared, { roughness: 0.35, metalness: 0.0 }, {
    name: 'oranga-fruit-1',
    patch(sh) {
      sh.vertexShader = patchVertex(sh.vertexShader, '');
      sh.fragmentShader = patchFragment(sh.fragmentShader, [
        ['#include <color_fragment>', FRUIT_COLOR],
        ['#include <roughnessmap_fragment>', FRUIT_ROUGH],
        ['#include <normal_fragment_begin>', FRUIT_NORMAL],
        ['#include <lights_fragment_end>', FRUIT_LIGHT],
      ]);
    },
  });

  // BLOSSOM / BUD / WILDFLOWER
  const blossom = standard(shared, { roughness: 0.42, metalness: 0.0, side: THREE.DoubleSide, shadowSide: THREE.FrontSide }, {
    name: 'oranga-blossom-1',
    patch(sh) {
      sh.vertexShader = patchVertex(sh.vertexShader, WIND_BLOSSOM);
      sh.fragmentShader = patchFragment(sh.fragmentShader, [
        ['#include <color_fragment>', BLOSSOM_COLOR],
        ['#include <roughnessmap_fragment>', BLOSSOM_ROUGH],
        ['#include <lights_fragment_end>', BLOSSOM_LIGHT],
      ]);
    },
  });

  // TURF
  const turf = standard(shared, { roughness: 0.7, metalness: 0.0, side: THREE.DoubleSide, shadowSide: THREE.DoubleSide }, {
    name: 'oranga-turf-1',
    patch(sh) {
      sh.vertexShader = patchVertex(sh.vertexShader, WIND_TURF);
      sh.fragmentShader = patchFragment(sh.fragmentShader, [
        ['#include <color_fragment>', TURF_COLOR],
        ['#include <roughnessmap_fragment>', TURF_ROUGH],
        ['#include <normal_fragment_begin>', TURF_NORMAL],
        ['#include <lights_fragment_end>', TURF_LIGHT],
      ]);
    },
  });

  // GROUND
  const ground = standard(shared, { roughness: 0.95, metalness: 0.0 }, {
    name: 'oranga-ground-1',
    patch(sh) {
      sh.vertexShader = patchVertex(sh.vertexShader, '');
      sh.fragmentShader = patchFragment(sh.fragmentShader, [
        ['#include <color_fragment>', GROUND_COLOR],
        ['#include <roughnessmap_fragment>', GROUND_ROUGH],
        ['#include <normal_fragment_begin>', GROUND_NORMAL],
      ]);
    },
  });

  return { wood, leaf, fruit, blossom, ground };
}
