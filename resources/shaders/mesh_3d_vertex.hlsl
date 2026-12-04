cbuffer Camera : register(b0){
    float4x4 view_projection;
};

struct VS_INPUT{
    float3 position : POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float  textured : TEXTURED;
};

struct VS_OUTPUT{
    float4 position : SV_POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float  textured : TEXTURED;
};

VS_OUTPUT main(VS_INPUT input){
    VS_OUTPUT output;

    output.position = mul(view_projection, float4(input.position, 1.0));
    output.color = input.color;
    output.texcoord = input.texcoord;
    output.textured = input.textured;

    return output;
}