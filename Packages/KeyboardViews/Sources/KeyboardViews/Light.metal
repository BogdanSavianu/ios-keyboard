#include <metal_stdlib>
using namespace metal;

// The light on the keys, drawn over their pictures. Lengths are in points; edges are worked out for each pixel, so they are
// sharp at any size. The structs are the same as in LightDrawing.swift.

struct Board {
    float2 size;
    float scale;
    // How much less round a key's top is than its outline.
    float cut;
    // How far a key's flat top is inside its outline: side, top, bottom. Last, how far a print's tint goes toward white or black.
    float4 inset;
    float2 printSize;
    float isDark;
    float reach;
    // 1 for the ring: its light is as bright as it was asked to be, for the long fade, and in the dark it covers the keys' gray.
    float even;
    float plateRadius;
    // What the keys stand on: its middle, and half its size.
    float4 plate;
    // How far an artisan key's picture goes on around it, as shares of its height: beside, above, below. Last, how far it goes down.
    float4 room;
};

struct Key {
    float4 frame;
    // Red, green and blue times the amount, and the amount.
    float4 light;
    // What each part takes: gap, sides, top, print.
    float4 shine;
    // How much smaller the key is while it is held down, on each side.
    float down;
    int print;
    // Where the print's middle is, from the middle of the flat top.
    float2 place;
    float radius;
    // Whether it is an artisan key, or less than 0.
    int figure;
};

struct Point {
    float4 position [[position]];
    float2 at;
    uint key [[flat]];
};

/// - Parameter isThere: whether anything of this key is drawn here.
static Point corner(uint vertexID, uint instance, constant Board &board, constant Key *keys, float grow, bool isThere) {
    if (!isThere) return {float4(0, 0, 0, 1), 0, instance};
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
static float4 lively(float4 light, constant Board &board) {
    return light * mix(1.0, smoothstep(0.0, 0.72, light.a) / max(light.a, 0.0001), board.isDark * (1 - board.even));
}

/// Breaks up the steps dark colors would show.
static float grain(float2 pixel) { return (fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715)))) - 0.5) / 255; }

// 0. The light in the holes of the case, under all others, and a breath of it on the metal around them. Which holes there are is the same
// in Holes.swift.

struct Holes {
    // The case, how round it is, and whether it is dark.
    float2 size;
    float radius;
    float isDark;
    // The net of lamps: how far apart they are, and how many.
    float2 step;
    int2 count;
    // From hole to hole and from row to row, how large they are, and whether there are any above the keys.
    float2 pitch;
    float hole;
    float isOpenAbove;
    // A volume is shown above the keys: up to where, and how much of it is seen yet. Last, the first row.
    float4 level;
    // The metal left at the case's edge, and around the plate.
    float2 rims;
};

vertex Point holeVertex(uint vertexID [[vertex_id]], constant Board &board [[buffer(0)]]) {
    float2 unit = float2(vertexID & 1, vertexID >> 1);
    return {float4(unit.x * 2 - 1, 1 - unit.y * 2, 0, 1), unit * board.size, 0};
}

static float4 lampLight(float2 at, constant Holes &holes, constant float4 *lamps) {
    float2 place = clamp(at / holes.step, float2(0), float2(holes.count) - 1.001);
    int2 cell = int2(place);
    float2 share = place - float2(cell);
    constant float4 *first = lamps + cell.y * holes.count.x + cell.x;
    return mix(mix(first[0], first[1], share.x), mix(first[holes.count.x], first[holes.count.x + 1], share.x), share.y);
}

fragment float4 holeFragment(Point in [[stage_in]], constant Board &board [[buffer(0)]], constant Holes &holes [[buffer(1)]],
                             constant float4 *lamps [[buffer(2)]]) {
    float2 half_ = holes.size / 2;
    if (away(in.at, half_, half_, holes.radius) > 0 || away(in.at, board.plate.xy, board.plate.zw, board.plateRadius) < 0) discard_fragment();
    // The nearest hole is in the row above or the one below.
    float2 middle = 0;
    float near = 100;
    int above = int(floor((in.at.y - holes.level.w) / holes.pitch.y));
    for (int row = above; row <= above + 1; row++) {
        float from = half_.x + (row & 1) * holes.pitch.x / 2;
        float2 one = float2(from + round((in.at.x - from) / holes.pitch.x) * holes.pitch.x, holes.level.w + row * holes.pitch.y);
        float d = distance(one, in.at);
        if (d < near) { near = d; middle = one; }
    }
    float top = board.plate.y - board.plate.w;
    float isThere = away(middle, half_, half_, holes.radius) < -holes.rims.x
        && away(middle, board.plate.xy, board.plate.zw, board.plateRadius) > holes.rims.y && (holes.isOpenAbove > 0 || middle.y > top);
    float4 light = lampLight(middle, holes, lamps);
    // A volume ends at one hole, not at one lamp, and its colors stay above the keys.
    float inside = middle.y < top ? step(middle.x, holes.level.x) : smoothstep(top + holes.step.y, top + 2 * holes.step.y, middle.y);
    float on = mix(1.0, inside, holes.level.y);
    light *= on;
    // Weak light would be mud in dark holes, and hardly there in bright ones.
    light *= mix(1.7, smoothstep(0.0, 0.5, light.a) / max(light.a, 0.0001), holes.isDark);
    light /= max(light.a, 1.0);
    light.rgb *= mix(1.0, 1.25, holes.isDark);
    float cover = saturate(0.5 - (near - holes.hole) * board.scale) * isThere;
    // What comes out lies on the metal.
    float4 around = lampLight(in.at, holes, lamps) * 0.11 * on * (holes.isOpenAbove > 0 || in.at.y > top ? 1 : 0);
    around.a *= mix(1.0, 0.4, holes.isDark);
    float4 taken = mix(around, light, cover);
    taken.rgb = max(taken.rgb + grain(in.position.xy) * min(taken.a * 20, 1.0), 0);
    return taken;
}

// 1. The light in the gaps. Lights add up.

/// How round the light's corners are at the plate's edge, in points.
constant float rounding = 9.0;

vertex Point gapVertex(uint vertexID [[vertex_id]], uint instance [[instance_id]], constant Board &board [[buffer(0)]],
                       constant Key *keys [[buffer(1)]]) {
    return corner(vertexID, instance, board, keys, board.reach, keys[instance].light.a > 0);
}

fragment float4 gapFragment(Point in [[stage_in]], constant Board &board [[buffer(0)]], constant Key *keys [[buffer(1)]]) {
    Key key = keys[in.key];
    float2 half_ = key.frame.zw / 2;
    // Where the plate's edge cuts the light, its corners are round: close to the edge the light gets narrower.
    float2 rim = board.plate.zw - abs(in.at - board.plate.xy);
    float2 rest = clamp(rounding - rim, 0.0, rounding);
    float2 narrower = rounding - sqrt(rounding * rounding - rest * rest);
    float2 q = abs(in.at - key.frame.xy - half_) - half_ + key.radius + narrower.yx;
    float d = max(length(max(q, 0)) - key.radius, 0.0);
    float share = d / board.reach;
    // The ring's light is in the gaps more than on the keys, as in the reference: there it is one band, on the rims it is boxes.
    float haze = board.even * board.isDark;
    float glow = exp(-share * mix(3.0, 2.7, haze)) * (1 - smoothstep(0.5, 1.0, share)) * key.shine.x;
    // The gaps keep the color a white key had, or it would stand in fog.
    float4 light = lively(key.light, board);
    light.rgb -= mix(0.6, 0.95, haze) * min3(light.r, light.g, light.b) * board.isDark;
    // The light is on the plate and ends with it, or it would run into the suggestions and what is beside the keyboard.
    light *= glow * saturate(0.5 - away(in.at, board.plate.xy, board.plate.zw, board.plateRadius) * board.scale);
    // In the dark light only adds, over a light board it has to cover.
    light.a *= mix(0.9, 0.45, board.isDark);
    light.rgb = max(light.rgb + grain(in.position.xy) * min(light.a * 20, 1.0), 0);
    return light;
}

// 2. The keys stand in that light and hide it.

vertex Point keyVertex(uint vertexID [[vertex_id]], uint instance [[instance_id]], constant Board &board [[buffer(0)]],
                       constant Key *keys [[buffer(1)]]) {
    // An artisan key has a shape of its own.
    return corner(vertexID, instance, board, keys, 1, keys[instance].figure < 0);
}

/// The frame of a key while it is held down: smaller by as much for a wide key as for a letter.
static float4 held(Key key) {
    float2 half_ = key.frame.zw / 2;
    return float4(key.frame.xy + half_, half_ - key.down);
}

fragment float4 hideFragment(Point in [[stage_in]], constant Board &board [[buffer(0)]], constant Key *keys [[buffer(1)]]) {
    Key key = keys[in.key];
    float4 box = held(key);
    float cover = saturate(0.5 - away(in.at, box.xy, box.zw, key.radius) * board.scale);
    return float4(0, 0, 0, cover);
}

// 3. The light each key takes itself: on its sides, a little on its top, and most in its print.

fragment float4 keyFragment(Point in [[stage_in]], constant Board &board [[buffer(0)]], constant Key *keys [[buffer(1)]],
                            texture2d_array<float> prints [[texture(0)]]) {
    Key key = keys[in.key];
    if (key.light.a <= 0) discard_fragment();
    key.light = lively(key.light, board);
    // White light is the key that was pressed. On dark keys it also lifts the top a little; on light keys, where white
    // would not show, it is a quiet gray instead.
    // Not on see-through keys: their tops take much of the light already, and the print would fade.
    float whiteness = pow(saturate(min3(key.light.r, key.light.g, key.light.b) / max(key.light.a, 0.0001)), 2.0)
        * (1 - saturate(key.shine.z * 3));
    key.light.rgb = mix(key.light.rgb, float3(key.light.a * 0.55), whiteness * (1 - board.isDark));
    float4 box = held(key);
    float cover = saturate(0.5 - away(in.at, box.xy, box.zw, key.radius) * board.scale);

    float2 size = box.zw / (key.frame.zw / 2);
    float2 topMiddle = box.xy + float2(0, (board.inset.y - board.inset.z) / 2) * size;
    float2 topHalf = box.zw - float2(board.inset.x, (board.inset.y + board.inset.z) / 2) * size;
    float inside = -away(in.at, topMiddle, topHalf, max(key.radius - board.cut, 2.0));
    float top = saturate(0.5 + inside * board.scale);

    // The sides are brightest at the foot, where the light comes from, and right under the edge of the top.
    float down = saturate((in.at.y - (box.y - box.w)) / (2 * box.w));
    float sides = key.shine.y * mix(0.5, 1.0, smoothstep(0.1, 0.85, down));
    float foot = (in.at.y - (topMiddle.y + topHalf.y)) / max(board.inset.z, 0.1);
    sides *= mix(1.0, 0.84, smoothstep(0.35, 0.75, foot));
    // A little of it comes over the edge of the top.
    float flat_ = key.shine.z + 0.1 * exp(-max(inside, 0.0) / 2.2) * key.shine.y + 0.05 * whiteness * board.isDark;

    float4 taken = key.light * mix(sides, flat_, top) * cover;
    float ink = 0;
    if (key.print >= 0) {
        constexpr sampler smooth(filter::linear, address::clamp_to_zero);
        float2 place = ((in.at - topMiddle) / size - key.place) / board.printSize + 0.5;
        float2 print = prints.sample(smooth, place, key.print).rg;
        ink = print.r;
        float halo = print.g * 0.5 * key.shine.w;
        float4 tint = float4(mix(key.light.rgb, float3(key.light.a * board.isDark), board.inset.w), key.light.a);
        taken = mix(taken + key.light * halo * (1 - ink), tint * key.shine.w, ink);
    }
    // The print is tinted as much as the contrast test says. Elsewhere in the dark light adds more than it covers.
    // Not for the ring: the gray of the keys' sides would come through and wash its colors out.
    taken.a = min(taken.a * mix(1.0, mix(mix(0.75, 1.5, board.even), 1.0, ink), board.isDark), 1.0);
    taken.rgb = max(taken.rgb + grain(in.position.xy) * min(taken.a * 20, 1.0), 0);
    return taken;
}

// 4. Artisan keys stand in front of all that. Each hides what is behind its shape, and light lies on it: most where it is bright, and near its foot.

struct FigurePoint {
    float4 position [[position]];
    // 0 to 1 over the picture.
    float2 place;
    uint key [[flat]];
};

vertex FigurePoint figureVertex(uint vertexID [[vertex_id]], uint instance [[instance_id]], constant Board &board [[buffer(0)]],
                                constant Key *keys [[buffer(1)]]) {
    Key key = keys[instance];
    if (key.figure < 0) return {float4(0, 0, 0, 1), 0, instance};
    float2 unit = float2(vertexID & 1, vertexID >> 1);
    float2 from = key.frame.xy - board.room.xy * key.frame.w;
    float2 to = key.frame.xy + key.frame.zw + board.room.xz * key.frame.w;
    float2 clip = (mix(from, to, unit) + float2(0, key.down * board.room.w)) / board.size * 2 - 1;
    return {float4(clip.x, -clip.y, 0, 1), unit, instance};
}

constexpr sampler figureSampler(filter::linear, address::clamp_to_edge);

fragment float4 hideFigureFragment(FigurePoint in [[stage_in]], texture2d<float> figure [[texture(0)]]) {
    return float4(0, 0, 0, figure.sample(figureSampler, in.place).g);
}

fragment float4 figureFragment(FigurePoint in [[stage_in]], constant Board &board [[buffer(0)]], constant Key *keys [[buffer(1)]],
                               texture2d<float> figure [[texture(0)]]) {
    Key key = keys[in.key];
    if (key.light.a <= 0) discard_fragment();
    float bright = figure.sample(figureSampler, in.place).r;
    // Its own colors stay: light only adds to them.
    float4 taken = key.light * bright * mix(key.shine.z, key.shine.y, smoothstep(0.35, 0.85, in.place.y));
    taken.a *= 0.35;
    taken.rgb = max(taken.rgb + grain(in.position.xy) * min(taken.a * 20, 1.0), 0);
    return taken;
}
