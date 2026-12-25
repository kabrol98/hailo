// Offline surface shader. Rasterize Blender's rest-space coordinates and
// tangent basis into a shared glTF atlas. No dependencies beyond C++17/zlib.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <thread>
#include <vector>
#include <zlib.h>

namespace {
using namespace std;
using Byte = uint8_t;
struct V {
    float x, y, z;
    V operator+(V v) const { return {x + v.x, y + v.y, z + v.z}; }
    V operator-(V v) const { return {x - v.x, y - v.y, z - v.z}; }
    V operator*(float s) const { return {s * x, s * y, s * z}; }
    V operator*(V v) const { return {x * v.x, y * v.y, z * v.z}; }
};
float dot(V a, V b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}
V cross(V a, V b) {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
V unit(V a) {
    return a * (1.f / sqrtf(max(1e-20f, dot(a, a))));
}
template <typename T> T mix(T a, T b, float t) {
    return a + (b - a) * t;
}
float sat(float t) {
    return clamp(t, 0.f, 1.f);
}
float curve(float t) {
    return t * t * (3 - 2 * t);
}
float smooth(float a, float b, float t) {
    return curve(sat((t - a) / (b - a)));
}
float sq(float x) {
    return x * x;
}
float gauss(float x) {
    return expf(-x * x);
}
float patch(V p, V center, V radii) {
    V d = p - center;
    return expf(-sq(d.x / radii.x) - sq(d.y / radii.y) - sq(d.z / radii.z));
}

uint32_t hash3(int x, int y, int z) {
    uint32_t n = x * 0x8da6b343u ^ y * 0xd8163841u ^ z * 0xcb1ab31fu;
    n ^= n >> 16;
    n *= 0x7feb352du;
    n ^= n >> 15;
    n *= 0x846ca68bu;
    return n ^ (n >> 16);
}
float rand01(int x, int y, int z) {
    return float(hash3(x, y, z) >> 8) * (1.f / 16777216.f);
}
float noise(V p) {
    int x = int(floorf(p.x)), y = int(floorf(p.y)), z = int(floorf(p.z));
    float u = curve(p.x - x), v = curve(p.y - y), w = curve(p.z - z);
    auto plane = [&](int k) {
        return mix(mix(rand01(x, y, k), rand01(x + 1, y, k), u),
                   mix(rand01(x, y + 1, k), rand01(x + 1, y + 1, k), u), v);
    };
    return 2.f * mix(plane(z), plane(z + 1), w) - 1.f;
}
float grain(V p) {
    return noise(p) + .49f * noise(p * 2.09f) + .23f * noise(p * 4.13f) + .1f * noise(p * 8.41f);
}
struct Cell {
    float center, edge, id;
};
Cell cells(V p) {
    int x = int(floorf(p.x)), y = int(floorf(p.y)), z = int(floorf(p.z));
    float first = 10, second = 10, id = 0;
    for (int i = x - 1; i <= x + 1; i++)
        for (int j = y - 1; j <= y + 1; j++)
            for (int k = z - 1; k <= z + 1; k++) {
                uint32_t bits = hash3(i, j, k);
                auto jitter = [](uint32_t a) { return .09f + .82f * (a & 1023) / 1023.f; };
                V delta = {p.x - i - jitter(bits), p.y - j - jitter(bits >> 10),
                           p.z - k - jitter(bits >> 20)};
                float d = dot(delta, delta);
                if (d < first) {
                    second = first;
                    first = d;
                    id = jitter(bits >> 10);
                } else
                    second = min(d, second);
            }
    return {sqrtf(first), sqrtf(second) - sqrtf(first), id};
}

// Matches Finish in forms.py. Grain coordinates travel with the individual
// part, so ivory striations follow a curved tusk and plate edges wear first.
enum Finish {
    Hide,
    Shell,
    Ivory,
    Nail,
    Lip,
    Gum,
    Throat,
    Iris,
    Brass,
    Steel,
    Dark,
    Amber,
    Ridge,
    Sole,
    Lumen
};
struct Surface {
    V color;
    float rough, metal, height;
};
struct Sample {
    V p, n, g;
    float ao, bend;
};
Surface skin(Sample s) {
    V p = s.p, side = {p.x, fabsf(p.y), p.z};
    float x = p.x, y = side.y, z = p.z;
    V q = p + V{noise(p * 19), noise(p * 24), noise(p * 15)} * .009f;
    float cloud = grain(q * 8), spots = grain(q * 29), ripple = noise(p * 138), grit = noise(p * 386);
    float torso = smooth(.22f, .145f, y) * smooth(.43f, .58f, z);
    float inner = smooth(.32f, .18f, y) * smooth(-.2f, -.75f, s.n.z);
    float chin = smooth(.39f, .60f, x) * smooth(.802f, .746f, z);
    float belly = sat(torso * smooth(.764f, .66f, z - .147f * x + .036f * cloud) + inner * .53f + chin * .5f);
    float tips = smooth(.33f, .055f, z + .026f * spots);
    float brow = patch(side, {.542f, .162f, .876f}, {.106f, .085f, .067f});
    float flank = smooth(.17f, .36f, y);
    // Dorsal striping flows down the outside of the limbs, fading at the
    // medial surfaces. The dark rims pick up copper flecks on the leading edge.
    float thigh = smooth(.05f, -.13f, x);
    float flow = mix(z - .31f * x, z - .54f * x + .15f * y, thigh);
    float bands = sinf(77 * flow + 17 * y + 2.62f * cloud + 1.34f * spots + .32f * ripple);
    float pattern = smooth(.21f, .36f, y) * smooth(.11f, .31f, z) * smooth(.98f, .8f, z);
    float bars = smooth(.39f, .86f, bands + .42f * spots + .15f * ripple) * pattern;
    float copper = smooth(.6f, 1.f, -bands + .35f * spots) * pattern;
    float shade = smooth(.25f, .91f, .72f * cloud + .65f * spots + .21f * bands + .17f * ripple);
    float bloom = smooth(.07f, .86f, spots - cloud * .29f + .18f * grit);
    V color = mix(V{.088f, .026f, .02f}, V{.25f, .077f, .041f}, sat(.64f + .46f * cloud - .2f * bands));
    color = mix(color, {.034f, .019f, .023f}, shade * (.72f + .23f * flank));
    color = mix(color, {.031f, .024f, .033f}, bars * .57f);
    color = mix(color, {.317f, .114f, .046f}, copper * .28f);
    color = mix(color, {.346f, .202f, .117f}, belly * .86f);
    // A narrow patch of exposed amber under the throat leads into a
    // dark lateral band running through all three eyes.
    float throat = patch(side, {.258f, .116f, .699f}, {.208f, .104f, .1f});
    color = mix(color, {.31f, .167f, .072f}, throat * .48f);
    float eyeLine = z + .284f * x - .997f + .008f * spots;
    float mask = patch(side, {.531f, .173f, .858f}, {.178f, .079f, .101f});
    color = mix(color, {.042f, .014f, .019f}, mask * gauss(eyeLine / .035f) * .9f);
    color = mix(color, {.052f, .021f, .019f}, tips * .69f);
    float knuckle = patch(side, {.521f, .409f, .11f}, {.08f, .113f, .056f});
    float pad = knuckle * smooth(.05f, -.68f, s.n.x + .18f * spots);
    color = mix(color, {.159f, .081f, .038f}, pad * .82f);
    color = mix(color, {.065f, .018f, .02f}, brow * .5f);
    // Freckled snout, an old nick crossing the right brow, and tiny sensory
    // pits along the upper lip. Keep the underside free of dorsal stripes.
    float nose = patch(side, {.671f, .059f, .825f}, {.057f, .162f, .047f});
    float muzzle = smooth(.552f, .667f, x) * smooth(.848f, .796f, z);
    color = mix(color, {.093f, .046f, .027f}, nose * (.48f + .41f * spots));
    float pits = 0;
    for (int i = 0; i < 6; i++) {
        float v = float(i);
        float r = .0042f - .00038f * v;
        float pit = patch(side,
                          {.637f + .023f * sinf(2.6f * v) + .011f * v, .097f - .012f * v,
                           .789f + .003f * sinf(2 * v) + .002f * v},
                          {.027f, r, .0034f});
        pits += pit;
    }
    pits *= muzzle;
    color = color * (1 - .7f * pits);
    float rash = patch(side, {.552f, .182f, .779f}, {.034f, .048f, .018f});
    color = mix(color, {.089f, .019f, .014f}, rash * .72f);
    // Small compressed scales around joints and membranes sit in larger
    // irregular fields of pigment. Lobes break up into pores on the underside.
    V scales = p * V{146, 158, 157} + V{noise(q * 51), noise(q * 43), noise(q * 72)} * .29f;
    Cell c = cells(scales);
    float seam = 1 - smooth(.012f, .15f, c.edge);
    float peak = 1 - smooth(.04f, .65f, c.center);
    float grainy = noise(p * 592);
    float freckle =
        smooth(.63f, .79f, c.id) * smooth(.08f, .38f, c.edge) * smooth(.03f, .43f, spots + .37f * ripple);
    Cell shields = cells((q + V{noise(p * 23), 0, 0} * .005f) * V{46, 48, 59});
    float bead = smooth(.52f, .83f, shields.id) * smooth(.28f, .54f, y + .14f * cloud);
    float scale = bead * smooth(.02f, .19f, shields.edge);
    float pore = smooth(.44f, .82f, grit + .2f * ripple);
    color = color * (.94f + .25f * ripple + .13f * grit + .31f * (c.id - .5f) - .18f * seam + .15f * bloom -
                     .19f * pore);
    color = color + V{.21f, .13f, .053f} * (freckle * (1 - belly * .64f));
    color = mix(color, {.07f, .046f, .042f}, .32f * scale);
    color = color + V{.31f, .175f, .061f} * (bead * gauss((shields.edge - .091f) / .048f) * .26f);
    // Broken dark bars run from the withers down the outside of the forelimb.
    // A warm rim survives in the gaps where the hide stretches over the deltoid.
    float mantle = patch(side, {.145f, .32f, .79f}, {.18f, .175f, .29f});
    float bar = sinf(69.f * x - 24.f * z + 3.2f * cloud + .65f * ripple);
    color = mix(color, {.032f, .018f, .017f}, .77f * mantle * smooth(.03f, .56f, bar));
    color = color + V{.092f, .051f, .019f} * (mantle * gauss((bar + .24f) / .21f));
    // Lines radiate out of flexion points. Warp before evaluating so they
    // follow the skin around the elbow, knee, collar, heel and knuckles.
    float pleat = 0;
    auto wrinkles = [&](V center, V radius, float axis, float scale) {
        float mask = patch(side, center, radius);
        if (mask < .005f)
            return;
        float a = axis * scale + cloud * 2.3f + spots * 1.28f + .32f * ripple;
        pleat += mask * (.62f * cosf(a) - .32f * cosf(2 * a) + .21f * cosf(3.26f * a));
    };
    wrinkles({.308f, .115f, .744f}, {.14f, .14f, .14f}, x - .58f * z + .37f * y, 398);
    wrinkles({.45f, .17f, .851f}, {.105f, .057f, .064f}, x + .71f * z, 461);
    wrinkles({-.119f, .15f, .736f}, {.14f, .18f, .128f}, x + .36f * z, 280);
    wrinkles({.118f, .402f, .514f}, {.072f, .087f, .071f}, z - .53f * x, 418);
    wrinkles({-.11f, .26f, .435f}, {.085f, .115f, .062f}, z - .34f * x, 470);
    wrinkles({.442f, .402f, .239f}, {.065f, .115f, .078f}, z - .86f * x, 520);
    wrinkles({.501f, .401f, .116f}, {.1f, .123f, .061f}, z - .16f * x, 695);
    wrinkles({-.42f, .273f, .25f}, {.072f, .07f, .073f}, z + .38f * x, 475);
    // Fine longitudinal ridges break up the larger scale fields over
    // extensors. The lining of the throat stays softer and more translucent.
    float fiber = 0;
    auto tendon = [&](V center, V radius, float axis) {
        float mask = patch(side, center, radius);
        float flow = axis * 754 + cloud * 4 + 2.2f * spots + .46f * ripple;
        fiber += mask * (.58f * cosf(flow) + .42f * cosf(1.38f * flow + cloud));
    };
    tendon({.236f, .465f, .411f}, {.137f, .076f, .106f}, .692f * x + z);
    tendon({.157f, .396f, .747f}, {.103f, .078f, .147f}, x - .21f * z);
    tendon({-.21f, .345f, .604f}, {.16f, .067f, .114f}, .782f * x + z);
    tendon({-.375f, .297f, .189f}, {.046f, .08f, .078f}, x + .61f * z);
    // Paired healed lacerations only on the near-side deltoid.
    float scar = p.y < 0 ? gauss((x + .46f * z - 1.003f + .0022f * spots + .001f * ripple) / .0028f) *
                               patch(side, {.594f, .154f, .884f}, {.038f, .052f, .043f})
                         : 0;
    if (p.y < -.25f && z > .52f) {
        float incision = x + .45f * z - .513f + .002f * ripple + .003f * spots;
        scar +=
            gauss((z - .752f) / .097f) * (gauss(incision / .004f) + .7f * gauss((incision - .025f) / .0027f));
    }
    color = mix(color, {.307f, .185f, .136f}, scar * .88f);
    // Give exposed tendons pale parallel striae, with a warm, darker
    // channel along the insertions across the elbow and heel.
    color = mix(color, {.334f, .169f, .093f}, sat(fiber * .265f));
    color = mix(color, {.072f, .026f, .016f}, sat(-fiber * .235f));
    color = color * (1 + .318f * pleat + .071f * fiber + .62f * clamp(s.bend, -1.f, .7f));
    float h = -.0012f * pits + .00062f * fiber + .00142f * pleat + .00134f * scar + .00051f * ripple +
              .00018f * grit + .00011f * grainy + .00123f * scale;
    h += (.00086f * peak - .00053f * seam + .00025f * c.id - .00028f * pore) * (1 - .46f * belly);
    float rough =
        .507f + .064f * cloud - .075f * peak + .072f * seam + .053f * grit - .064f * brow - .092f * scale;
    return {color, rough, 0, h * .64f};
}

Surface shell(Sample s, int region) {
    float t = s.g.x, u = s.g.y;
    V p = s.p;
    float mottling = grain(p * 17), patina = grain(p * 60), speck = noise(p * 344);
    // Shell sheets store a positive edge mask. Tubular roots instead use
    // sine/cosine around a loft. The latter should not carry a gilt stripe.
    float edge = region == Shell ? sat(s.g.z) : 0;
    float growth = t * 97 + u * 4 + noise(p * 47) * .8f;
    float ring = sq(sq(sq(.5f + .5f * cosf(growth))));
    float wear = smooth(.29f, .97f, edge + .33f * patina + .25f * speck + .24f * mottling);
    Cell splits = cells(p * 17 + V{.6f, 0, .4f} * patina * .07f);
    float crack = (1 - smooth(.006f, .029f, splits.edge)) * smooth(-.2f, .63f, mottling + .62f * edge);
    float scratches = 0;
    for (int i = 0; i < 4; i++) {
        float a = p.x * (1 + i * .11f) + p.y * (.56f - i * .24f) + p.z * (.39f + i * .12f);
        scratches +=
            gauss(sinf(a * 41 + .08f * patina) / .065f) * smooth(.13f, .9f, noise(p * 31 + V{2.f * i, 1, 0}));
    }
    V color = mix(V{.014f, .04f, .042f}, V{.037f, .121f, .102f}, sat(.6f + .6f * mottling + .22f * patina));
    color = mix(color, {.156f, .086f, .044f},
                .79f * smooth(.39f, 1.04f, .65f * patina + speck * .43f - .28f * mottling));
    color = mix(color, {.408f, .26f, .105f}, sat(wear + .75f * scratches));
    color = color * (1 + .25f * patina + .22f * speck - .48f * crack - .18f * ring);
    float h = .00051f * patina + .00019f * speck - .00083f * crack - .00028f * ring - .00083f * scratches;
    return {color, .478f - .132f * wear + .078f * speck + .073f * patina, .11f + .14f * wear, h};
}

// The default palette is Shearjaw. Its pigment is registered to the
// quadruped's anatomy. The other species supply their own skin fields.
int palette = 0;
#include "../thorn/pigments.h"

Surface coat(Sample s, int region) {
    if (palette && region == Hide)
        return cutis(s);
    if (region == Hide)
        return skin(s);
    if (region == Shell || region == Ridge)
        return shell(s, region);
    V p = s.p, g = s.g;
    float t = g.x, cloud = grain(p * 31), speck = noise(p * 367);
    if (region == Ivory || region == Nail) {
        float a = atan2f(g.z, g.y);
        float lines = .47f * noise({g.y * 26, g.z * 26, t * 4}) + .36f * noise({g.y * 59, g.z * 59, t * 6}) +
                      .17f * cosf(36 * a + cloud);
        float growth = gauss((t - .39f - .018f * cloud) * 84) + .42f * gauss((t - .438f) * 157);
        growth += .42f * gauss((t - .549f - .044f * sinf(a * 2)) * 86);
        float flake =
            gauss((t - .67f - .012f * cloud - .13f * sinf(a + .96f)) * 144) * smooth(-.54f, .36f, lines);
        float k = smooth(.158f, .69f, t + .18f * lines + .062f * cloud);
        V color = region == Ivory ? mix(V{.121f, .046f, .018f}, V{.704f, .579f, .426f}, k)
                                  : mix(V{.037f, .013f, .009f}, V{.323f, .213f, .123f}, k);
        color = color * (.97f + .58f * lines + .175f * speck + .165f * cloud - .57f * growth - .65f * flake);
        return {color, .36f + .11f * lines - .105f * k, 0,
                .0005f * lines - .00028f * growth + .00012f * speck - .00042f * flake};
    }
    if (region == Iris) {
        float r = sqrtf(sq(g.x) + sq(g.y));
        float angle = atan2f(g.y, g.x);
        float fiber = noise({cosf(angle) * 29, sinf(angle) * 29, r * 5}) +
                      .32f * noise({cosf(angle) * 70, sinf(angle) * 70, r * 6});
        float iris = smooth(.64f, .46f, r) * smooth(.05f, .3f, g.z);
        float pupil = smooth(.82f, 1.12f, sq(g.x / .176f) + sq(g.y / .39f));
        V molten = mix(V{.292f, .05f, .004f}, V{.96f, .386f, .014f}, sat(.32f + .57f * fiber + g.y * -.39f));
        molten = molten * (.72f + .38f * fiber + .17f * cosf(r * 32));
        V color = mix(V{.008f, .002f, .001f}, molten, iris * pupil);
        return {color, .117f, 0, 0};
    }
    if (region == Brass || region == Steel) {
        float gash = smooth(.32f, .89f, cloud + .51f * speck);
        float lathe = noise({s.p.x * 1200, 4 * s.p.y, 4 * s.p.z});
        V coat = region == Brass ? V{.43f, .201f, .055f} : V{.083f, .073f, .063f};
        V color = mix(coat, {.034f, .042f, .038f}, gash * .85f);
        color = color * (.91f + .16f * speck + .13f * lathe);
        return {color, .315f + .12f * gash + .067f * speck, .93f - .43f * gash,
                .000092f * lathe + .00012f * speck};
    }
    if (region == Dark)
        return {{.005f, .003f, .002f}, .35f, 0, .0001f * speck};
    if (region == Lumen) {
        float k = smooth(.04f, .32f, min(t, 1 - t) + .095f * cloud + .067f * speck);
        V glow = mix(V{.064f, .024f, .009f}, V{.866f, .218f, .012f}, k);
        return {glow * (.78f + .27f * cloud + .21f * speck), .29f, .04f, .00017f * speck};
    }
    if (region == Amber)
        return {{.953f, .227f, .008f}, .17f, .03f, 0};
    V color = region == Gum      ? V{.211f, .047f, .044f}
              : region == Throat ? V{.052f, .006f, .012f}
              : region == Lip    ? V{.081f, .027f, .021f}
                                 : V{.067f, .033f, .026f};
    float folds = sin(310 * p.x + 148 * p.z + cloud * 4);
    float moist = region == Gum || region == Throat ? .19f : region == Lip ? .412f : .436f;
    return {color * (1 + .46f * cloud + .18f * speck + .105f * folds), moist + .076f * cloud + .046f * speck,
            0, .00036f * folds + .00032f * speck};
}

struct Corner {
    V p;
    float u, v;
    V n, t;
    float sign;
    V g;
    float ao, bend, id;
};
static_assert(sizeof(Corner) == 18 * sizeof(float));
struct Triangle {
    Corner a, b, c;
};
struct Pixel {
    int tri = -1;
    float b, c;
};
struct RGB {
    Byte r, g, b;
};
static_assert(sizeof(RGB) == 3);
Byte byte(float t) {
    return Byte(sat(t) * 255 + .5f);
}
float srgb(float x) {
    return x <= .0031308f ? 12.92f * x : 1.055f * powf(x, 1.f / 2.4f) - .055f;
}
RGB albedo(V c) {
    return {byte(srgb(c.x)), byte(srgb(c.y)), byte(srgb(c.z))};
}

void u32(ostream &f, uint32_t n) {
    for (int k = 24; k >= 0; k -= 8)
        f.put(char(n >> k));
}
void chunk(ostream &f, const char *tag, const Byte *p, int n) {
    u32(f, n);
    f.write(tag, 4);
    if (n)
        f.write(reinterpret_cast<const char *>(p), n);
    auto crc = crc32(0, reinterpret_cast<const Byte *>(tag), 4);
    u32(f, n ? crc32(crc, p, n) : crc);
}
void png(const char *filename, const vector<RGB> &pixels, int size) {
    ofstream f(filename, ios::binary);
    f.exceptions(ios::badbit | ios::failbit);
    f.write("\x89PNG\r\n\x1a\n", 8);
    Byte header[13] = {0, 0, Byte(size >> 8), Byte(size), 0, 0, Byte(size >> 8), Byte(size), 8, 2};
    chunk(f, "IHDR", header, 13);
    vector<Byte> filtered(size * (3 * size + 1));
    for (int y = 0; y < size; y++) {
        const Byte *src = reinterpret_cast<const Byte *>(&pixels[(size - y - 1) * size]);
        Byte *row = &filtered[y * (3 * size + 1)];
        *row++ = 1;
        for (int i = 0; i < 3 * size; i++)
            row[i] = src[i] - (i >= 3 ? src[i - 3] : 0);
    }
    uLongf n = compressBound(filtered.size());
    vector<Byte> encoded(n);
    if (compress2(encoded.data(), &n, filtered.data(), filtered.size(), 3) != Z_OK)
        throw runtime_error("Could not compress image");
    chunk(f, "IDAT", encoded.data(), int(n));
    chunk(f, "IEND", nullptr, 0);
}

template <class Fn> void parallel(int count, Fn work) {
    const unsigned threads = clamp(thread::hardware_concurrency(), 1u, 10u);
    vector<thread> pool;
    for (unsigned i = 0; i < threads; i++)
        pool.emplace_back([&, i]() {
            for (int j = int(i); j < count; j += int(threads))
                work(j);
        });
    for (auto &t : pool)
        t.join();
}

// Gradient of the height in the local tangent frame, including UV skew.
// Use the actual triangle parameterization to continue horn grooves across seams.
V gradient(const Triangle &tri, Sample s, V tangent, V bitangent, int finish, float step) {
    if (finish == Iris || finish == Amber)
        return {0, 0, 1};
    V e1 = tri.b.p - tri.a.p, e2 = tri.c.p - tri.a.p, n = cross(e1, e2);
    float area2 = max(dot(n, n), 1e-20f);
    auto slope = [&](V axis) {
        float u = dot(cross(axis, e2), n) / area2;
        float v = dot(cross(e1, axis), n) / area2;
        V local = (tri.b.g - tri.a.g) * u + (tri.c.g - tri.a.g) * v;
        auto heightAt = [&](float t) {
            Sample q = s;
            q.p = s.p + axis * t;
            q.g = s.g + local * t;
            return coat(q, finish).height;
        };
        return clamp((heightAt(-step) - heightAt(step)) / (2 * step), -1.75f, 1.75f);
    };
    return unit({slope(tangent), slope(bitangent), 1});
}

void bake(int size) {
    ifstream file("surface.bin", ios::binary | ios::ate);
    auto length = file.tellg();
    if (length <= 0 || length % sizeof(Triangle) != 0)
        throw runtime_error("Malformed projection file");
    vector<Triangle> tris(length / sizeof(Triangle));
    file.seekg(0);
    file.read(reinterpret_cast<char *>(tris.data()), length);
    const int count = size * size;
    vector<Pixel> pixels(count);
    int hits = 0, collisions = 0;
    for (int k = 0; k < int(tris.size()); k++) {
        const auto &[a, b, c] = tris[k];
        int x0 = max(0, int(min({a.u, b.u, c.u}) * size)),
            x1 = min(size - 1, int(max({a.u, b.u, c.u}) * size));
        int y0 = max(0, int(min({a.v, b.v, c.v}) * size)),
            y1 = min(size - 1, int(max({a.v, b.v, c.v}) * size));
        double x = b.u - a.u, y = b.v - a.v, z = c.u - a.u, w = c.v - a.v;
        double det = x * w - y * z;
        if (fabs(det) < 1e-16)
            continue;
        for (int j = y0; j <= y1; ++j)
            for (int i = x0; i <= x1; ++i) {
                double u = (i + .5) / size - a.u, v = (j + .5) / size - a.v;
                double B = (u * w - v * z) / det, C = (x * v - y * u) / det;
                if (B < 0 || C < 0 || B + C > 1)
                    continue;
                Pixel &px = pixels[j * size + i];
                if (px.tri >= 0 && min({B, C, 1 - B - C}) > 1e-6)
                    ++collisions;
                px = {k, float(B), float(C)};
                ++hits;
            }
    }
    cout << "Atlas " << size << " coverage " << 100.f * hits / count << "% overlaps " << collisions << endl;
    if (collisions > 0 || hits < count / 9)
        throw runtime_error("Check UV packing");
    vector<RGB> base(count), orm(count, {255, 128, 0}), normal(count, {128, 128, 255});
    vector<Byte> valid(count);
    parallel(size, [&](int y) {
        for (int i = y * size; i < (y + 1) * size; i++) {
            Pixel px = pixels[i];
            if (px.tri < 0)
                continue;
            const Triangle &tri = tris[px.tri];
            const auto &[a, b, c] = tri;
            auto blend = [&](const auto &x, const auto &y, const auto &z) {
                return x * (1 - px.b - px.c) + y * px.b + z * px.c;
            };
            Sample s{blend(a.p, b.p, c.p), unit(blend(a.n, b.n, c.n)), blend(a.g, b.g, c.g),
                     blend(a.ao, b.ao, c.ao), blend(a.bend, b.bend, c.bend)};
            int finish = int(a.id + .5f);
            Surface coat0 = coat(s, finish);
            if (palette)
                glaze(coat0, s, finish);
            float occ = finish == Iris || finish == Amber ? 1 : sat(s.ao);
            base[i] = albedo(coat0.color * (.42f + .58f * occ));
            orm[i] = {byte(.22f + .78f * occ), byte(clamp(coat0.rough, .1f, .89f)), byte(coat0.metal)};
            V tangent = unit(blend(a.t, b.t, c.t));
            V bitangent = unit(cross(s.n, tangent)) * a.sign;
            V g = gradient(tri, s, tangent, bitangent, finish, .00044f);
            normal[i] = {byte(.5f + .5f * g.x), byte(.5f + .5f * g.y), byte(.5f + .5f * g.z)};
            valid[i] = 1;
        }
    });
    // Grow island boundaries in lockstep. Never read another thread's write.
    for (int pass = 0; pass < max(5, size / 360); pass++) {
        vector<Byte> next = valid;
        parallel(size, [&](int y) {
            for (int x = 0; x < size; x++) {
                int i = y * size + x;
                if (valid[i])
                    continue;
                for (int j : {i - size, i + size, x > 0 ? i - 1 : i, x + 1 < size ? i + 1 : i}) {
                    if (j < 0 || j >= count || !valid[j])
                        continue;
                    base[i] = base[j];
                    orm[i] = orm[j];
                    normal[i] = normal[j];
                    next[i] = 1;
                    break;
                }
            }
        });
        valid.swap(next);
    }
    png("albedo.png", base, size);
    png("normal.png", normal, size);
    png("orm.png", orm, size);
}
} // namespace

int main(int argc, char **argv) {
    if (argc != 2 && argc != 3)
        return 1;
    int size = std::stoi(argv[1]);
    palette = argc == 3 ? std::stoi(argv[2]) : 0;
    if (palette < 0 || palette > int(sizeof(live) / sizeof(live[0])))
        return 1;
    if (size < 512 || size > 8192)
        return 1;
    try {
        bake(size);
    } catch (const std::exception &e) {
        std::cerr << e.what() << std::endl;
        return 1;
    }
}
