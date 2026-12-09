Texture2D scene_texture : register(t0);
Texture2D history_texture : register(t1);
SamplerState scene_sampler : register(s0);

cbuffer TemporalSettings : register(b0){
    float history_weight;
    float history_valid;
};

// Kept look: 2x render scale, pixel grid, contrast, neon bloom, scanlines, and dithered mesh shadows.
static const float GRID_BASE_BRIGHTNESS = 0.92;
static const float GRID_HIGHLIGHT_STRENGTH = 0.14;
static const float SCENE_CONTRAST = 1.12;
static const float BLOOM_THRESHOLD = 0.72;
static const float BLOOM_STRENGTH = 0.42;

struct PS_INPUT{
    float4 position : SV_POSITION;
    float2 texcoord : TEXCOORD;
};

float4 main(PS_INPUT input) : SV_TARGET{
    float3 color = scene_texture.Sample(scene_sampler, input.texcoord).rgb;
    if (history_valid > 0.5){
        float3 previous = history_texture.Sample(scene_sampler, input.texcoord).rgb;
        color = lerp(color, previous, history_weight);
    }
    color = saturate((color - 0.5) * SCENE_CONTRAST + 0.5);

    color *= GRID_BASE_BRIGHTNESS;
    uint source_width, source_height;
    scene_texture.GetDimensions(source_width, source_height);
    float2 pixel_position = input.texcoord * float2(source_width, source_height);
    float2 pixel_edge = min(frac(pixel_position), 1.0 - frac(pixel_position));
    float2 grid_width = max(fwidth(pixel_position) * 0.7, float2(0.001, 0.001));
    float2 grid_axis = 1.0 - smoothstep(0.0, grid_width, pixel_edge);
    float grid_line = saturate(max(grid_axis.x, grid_axis.y));
    color = lerp(color, float3(0.80, 0.94, 1.0), grid_line * GRID_HIGHLIGHT_STRENGTH);

    float2 texel = 1.0 / float2(source_width, source_height);
    float3 glow = 0.0;
    glow += max(scene_texture.Sample(scene_sampler, input.texcoord + float2(texel.x, 0.0)).rgb - BLOOM_THRESHOLD, 0.0);
    glow += max(scene_texture.Sample(scene_sampler, input.texcoord - float2(texel.x, 0.0)).rgb - BLOOM_THRESHOLD, 0.0);
    glow += max(scene_texture.Sample(scene_sampler, input.texcoord + float2(0.0, texel.y)).rgb - BLOOM_THRESHOLD, 0.0);
    glow += max(scene_texture.Sample(scene_sampler, input.texcoord - float2(0.0, texel.y)).rgb - BLOOM_THRESHOLD, 0.0);
    color = saturate(color + glow * (BLOOM_STRENGTH * 0.25));

    float scanline = (fmod(floor(input.position.y), 2.0) < 1.0) ? 0.97 : 1.0;
    return float4(color * scanline, 1.0);
}
