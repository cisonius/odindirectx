cbuffer Camera : register(b0){
    float4x4 model_view_projection;
    float4x4 model;
    float shade_class;
    float3 camera_position;
};

struct VS_INPUT{
    float3 position : POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float  textured : TEXTURED;
    float3 normal   : NORMAL;
};

struct VS_OUTPUT{
    float4 position       : SV_POSITION;
    float4 color          : COLOR;
    float2 texcoord       : TEXCOORD;
    float  textured       : TEXTURED;
    float3 normal         : NORMAL;
    float3 world_position : WORLDPOSITION;
    float  shade_class    : SHADECLASS;
};

VS_OUTPUT main(VS_INPUT input){
    VS_OUTPUT output;

    float4 world_pos = mul(model, float4(input.position, 1.0));

    output.position       = mul(model_view_projection, float4(input.position, 1.0));
    output.color          = input.color;
    output.texcoord       = input.texcoord;
    output.textured       = input.textured;
    output.normal         = normalize(mul((float3x3)model, input.normal));
    output.world_position = world_pos.xyz;
    output.shade_class    = shade_class;

    return output;
}