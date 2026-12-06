cbuffer Camera : register(b0){
    float4x4 view_projection;
    float4x4 model;
    float4 shade_params; // material class, camera XYZ
};

struct VS_INPUT{
    float3 position : POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float  textured : TEXTURED;
    float3 normal   : NORMAL;
};

struct VS_OUTPUT{
    float4 position : SV_POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float  textured : TEXTURED;
    float3 normal   : NORMAL;
    float  shade_class : SHADECLASS;
    float3 view_direction : VIEWDIR;
};

VS_OUTPUT main(VS_INPUT input){
    VS_OUTPUT output;

    output.position = mul(view_projection, float4(input.position, 1.0));
    output.color = input.color;
    output.texcoord = input.texcoord;
    output.textured = input.textured;
    output.normal = normalize(mul((float3x3)model, input.normal));
    output.shade_class = shade_params.x;
    float3 world_position = mul(model, float4(input.position, 1.0)).xyz;
    output.view_direction = shade_params.yzw - world_position;

    return output;
}
