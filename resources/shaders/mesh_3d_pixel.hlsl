Texture2D base_color_texture : register(t0);
SamplerState base_color_sampler : register(s0);

struct PS_INPUT{
    float4 position : SV_POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float textured  : TEXTURED;
    float3 normal   : NORMAL;
    float shade_class : SHADECLASS;
};

static const float BAYER_4X4[16] = {
    0, 8, 2, 10,
    12, 4, 14, 6,
    3, 11, 1, 9,
    15, 7, 13, 5,
};

float4 main(PS_INPUT input) : SV_TARGET{
    float4 texel = float4(1, 1, 1, 1);

    if (input.textured > 0.5){
        texel = base_color_texture.Sample(
            base_color_sampler,
            input.texcoord
        );
    }

    // Base-color PNGs are sRGB, but this renderer's texture format is UNORM.
    // Decode them before lighting and encode again for the UNORM back buffer.
    float3 texel_linear = input.textured > 0.5
        ? pow(max(texel.rgb, 0.0), 2.2)
        : texel.rgb;
    float3 base_color = input.color.rgb * texel_linear;
    float3 light_direction = normalize(float3(-0.5, 0.8, -0.6));
    float3 normal = normalize(input.normal);
    float lambert = saturate(dot(normal, light_direction));
    if (lambert < 0.7){
        int2 dither_pixel = int2(floor(input.position.xy)) & 3;
        int dither_index = dither_pixel.y * 4 + dither_pixel.x;
        float dither = (BAYER_4X4[dither_index] + 0.5) / 16.0 - 0.5;
        lambert = saturate(lambert + dither * 0.12);
    }
    float3 toon_light = lambert < 0.28 ? float3(0.42, 0.48, 0.68) :
                        lambert < 0.62 ? float3(0.70, 0.78, 0.92) :
                                         float3(1.0, 1.0, 1.0);

    float3 lit_color = base_color;
    if (input.shade_class < 0.5 || input.shade_class > 2.5){
        lit_color *= toon_light;
    }

    float3 output_color = pow(max(lit_color, 0.0), 1.0 / 2.2);
    // Five-bit color steps echo hand-placed pixel-art palettes.
    output_color = floor(saturate(output_color) * 31.0 + 0.5) / 31.0;

    return float4(output_color, input.color.a * texel.a);
}
