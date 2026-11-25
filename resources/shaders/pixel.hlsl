struct PS_INPUT {
    float4 position : SV_POSITION;
    float4 color : COLOR;
    float2 texcoord : TEXCOORD;
    float textured : TEXTURED;
};

Texture2D image_texture : register(t0);
SamplerState image_sampler : register(s0);

float4 main(PS_INPUT input) : SV_TARGET {
    if (input.textured > 0.5) {
        return image_texture.Sample(image_sampler, input.texcoord) * input.color;
    }
    return input.color;
}
