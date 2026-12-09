Texture2D scene_texture : register(t0);
Texture2D history_texture : register(t1);
SamplerState scene_sampler : register(s0);

cbuffer TemporalSettings : register(b0){
    float history_weight;
    float history_valid;
};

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
    // A very light scanline finish keeps the enlarged pixels from feeling flat.
    float scanline = (fmod(floor(input.position.y), 2.0) < 1.0) ? 0.97 : 1.0;
    return float4(color * scanline, 1.0);
}
