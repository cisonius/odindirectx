Texture2D base_color_texture : register(t0);
SamplerState base_color_sampler : register(s0);

struct PS_INPUT{
    float4 position : SV_POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float textured  : TEXTURED;
    float3 normal   : NORMAL;
    float shade_class : SHADECLASS;
    float3 view_direction : VIEWDIR;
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
    float half_lambert = saturate(dot(normal, light_direction) * 0.5 + 0.5);
    float band = smoothstep(0.38, 0.58, half_lambert);
    float3 shadow_tint = float3(0.60, 0.65, 0.82);
    float3 toon_light = lerp(shadow_tint, float3(1.0, 1.0, 1.0), band);

    float3 lit_color = base_color;
    if (input.shade_class < 0.5){
        lit_color *= toon_light;
    } else if (input.shade_class < 1.5){
        lit_color *= float3(0.72, 0.70, 0.68);
    } else if (input.shade_class > 2.5){
        float3 view_direction = normalize(input.view_direction);
        float3 half_vector = normalize(light_direction + view_direction);
        float sheen = pow(saturate(dot(normal, half_vector)), 18.0) * 0.22;
        lit_color = lit_color * toon_light + float3(0.20, 0.16, 0.30) * sheen;
    }

    float3 output_color = pow(max(lit_color, 0.0), 1.0 / 2.2);

    return float4(output_color, input.color.a * texel.a);
}
