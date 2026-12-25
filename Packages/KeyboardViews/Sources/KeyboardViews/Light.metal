#include <metal_stdlib>
using namespace metal;

// The light on the keys, drawn over their pictures. Lengths are in points; edges are worked out for each pixel, so they are
// sharp at any size. The structs are the same as in LightDrawing.swift.

struct Board {
    float2 size;
    float scale;
    float radius;
    // How far a key's flat top is inside its outline: side, top, bottom. Last, how far a print's tint goes toward white or black.
    float4 inset;
    float2 printSize;
    float isDark;
    float reach;
};

struct Key {
    float4 frame;
    // Red, green and blue times the amount, and the amount.
    float4 light;
    // What each part takes: gap, sides, top, print.
    float4 shine;
    float size;
    int print;
    float2 unused;
};

struct Point {
    float4 position [[position]];
    float2 at;
    uint key [[flat]];
};

static Point corner(uint vertexID, uint instance, constant Board &board, constant Key *keys, float grow) {
    float4 frame = keys[instance].frame;
    float2 unit = float2(vertexID & 1, vertexID >> 1);
    float2 at = frame.xy - grow + unit * (frame.zw + 2 * grow);
    float2 clip = at / board.size * 2 - 1;
    return {float4(clip.x, -clip.y, 0, 1), at, instance};
}

/// How far a point is outside a rounded box.
static float away(float2 at, float2 middle, float2 half_, float radius) {
    float2 q = abs(at - middle) - half_ + radius;
    return length(max(q, 0)) + min(max(q.x, q.y), 0.0) - radius;
}

/// In the dark, weak light looks muddy, yellow above all: the middle is made brighter and the last of it goes sooner.
static float4 lively(float4 light, float isDark) {
    return light * mix(1.0, smoothstep(0.0, 0.72, light.a) / max(light.a, 0.0001), isDark);
}

/// Breaks up the steps dark colors would show.
static float grain(float2 pixel) { return (fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715)))) - 0.5) / 255; }

// 1. The light in the gaps. Lights add up.

vertex Point gapVertex(uint vertexID [[vertex_id]], uint instance [[instance_id]], constant Board &board [[buffer(0)]],
                       constant Key *keys [[buffer(1)]]) {
    return corner(vertexID, instance, board, keys, keys[instance].light.a > 0 ? board.reach : -1000);
}

fragment float4 gapFragment(Point in [[stage_in]], constant Board &board [[buffer(0)]], constant Key *keys [[buffer(1)]]) {
    Key key = keys[in.key];
    float2 half_ = key.frame.zw / 2;
    float d = max(away(in.at, key.frame.xy + half_, half_, board.radius), 0.0);
    float share = d / board.reach;
    float glow = exp(-share * 3.2) * (1 - smoothstep(0.55, 1.0, share)) * key.shine.x;
    // The gaps keep the color a white key had, or it would stand in fog.
    float4 light = lively(key.light, board.isDark);
    light.rgb -= 0.6 * min3(light.r, light.g, light.b) * board.isDark;
    // iOS cuts off what is outside the keyboard's own view: the glow is gone before that edge, or it would end in a line.
    float edge = -away(in.at, board.size / 2, board.size / 2, board.radius + 4);
    light *= glow * smoothstep(0.0, 5.0, edge);
    // In the dark light only adds, over a light board it has to cover.
    light.a *= mix(0.9, 0.45, board.isDark);
    light.rgb = max(light.rgb + grain(in.position.xy) * min(light.a * 20, 1.0), 0);
    return light;
}

// 2. The keys stand in that light and hide it.

vertex Point keyVertex(uint vertexID [[vertex_id]], uint instance [[instance_id]], constant Board &board [[buffer(0)]],
                       constant Key *keys [[buffer(1)]]) {
    return corner(vertexID, instance, board, keys, 1);
}

/// The frame of a key while it is held down: a little smaller.
static float4 held(Key key) {
    float2 half_ = key.frame.zw / 2;
    return float4(key.frame.xy + half_, half_ * key.size);
}

fragment float4 hideFragment(Point in [[stage_in]], constant Board &board [[buffer(0)]], constant Key *keys [[buffer(1)]]) {
    float4 box = held(keys[in.key]);
    float cover = saturate(0.5 - away(in.at, box.xy, box.zw, board.radius) * board.scale);
    return float4(0, 0, 0, cover);
}

// 3. The light each key takes itself: on its sides, a little on its top, and most in its print.

fragment float4 keyFragment(Point in [[stage_in]], constant Board &board [[buffer(0)]], constant Key *keys [[buffer(1)]],
                            texture2d_array<float> prints [[texture(0)]]) {
    Key key = keys[in.key];
    if (key.light.a <= 0) discard_fragment();
    key.light = lively(key.light, board.isDark);
    float4 box = held(key);
    float cover = saturate(0.5 - away(in.at, box.xy, box.zw, board.radius) * board.scale);

    float2 topMiddle = box.xy + float2(0, (board.inset.y - board.inset.z) / 2) * key.size;
    float2 topHalf = box.zw - float2(board.inset.x, (board.inset.y + board.inset.z) / 2) * key.size;
    float inside = -away(in.at, topMiddle, topHalf, max(board.radius - board.inset.x * 0.8, 2.0));
    float top = saturate(0.5 + inside * board.scale);

    // The sides are brightest at the foot, where the light comes from, and right under the edge of the top.
    float down = saturate((in.at.y - (box.y - box.w)) / (2 * box.w));
    float sides = key.shine.y * mix(0.5, 1.0, smoothstep(0.1, 0.85, down));
    float foot = (in.at.y - (topMiddle.y + topHalf.y)) / max(board.inset.z, 0.1);
    sides *= mix(1.0, 0.84, smoothstep(0.35, 0.75, foot));
    // A little of it comes over the edge of the top.
    float flat_ = key.shine.z + 0.1 * exp(-max(inside, 0.0) / 2.2) * key.shine.y;

    float4 taken = key.light * mix(sides, flat_, top) * cover;
    float ink = 0;
    if (key.print >= 0) {
        constexpr sampler smooth(filter::linear, address::clamp_to_zero);
        float2 place = (in.at - topMiddle) / key.size / board.printSize + 0.5;
        float2 print = prints.sample(smooth, place, key.print).rg;
        ink = print.r;
        float halo = print.g * 0.5 * key.shine.w;
        float4 tint = float4(mix(key.light.rgb, float3(key.light.a * board.isDark), board.inset.w), key.light.a);
        taken = mix(taken + key.light * halo * (1 - ink), tint * key.shine.w, ink);
    }
    // The print is tinted as much as the contrast test says. Elsewhere in the dark light adds more than it covers.
    taken.a *= mix(1.0, mix(0.75, 1.0, ink), board.isDark);
    taken.rgb = max(taken.rgb + grain(in.position.xy) * min(taken.a * 20, 1.0), 0);
    return taken;
}
