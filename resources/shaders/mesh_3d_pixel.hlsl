Texture2D base_color_texture : register(t0);
SamplerState base_color_sampler : register(s0);

struct PS_INPUT{
    float4 position : SV_POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float textured  : TEXTURED;
};

float4 main(PS_INPUT input) : SV_TARGET{
    float4 texel = float4(1, 1, 1, 1);

    if (input.textured > 0.5){
        texel = base_color_texture.Sample(
            base_color_sampler,
            input.texcoord
        );
    }

    return input.color * texel;
}