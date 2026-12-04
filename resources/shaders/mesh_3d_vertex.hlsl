cbuffer Camera : register(b0){
    float4x4 view_projection;
};

struct VS_INPUT
{
    float3 position : POSITION;
    float4 color    : COLOR;
};

struct VS_OUTPUT
{
    float4 position : SV_POSITION;
    float4 color    : COLOR;
};

VS_OUTPUT main(VS_INPUT input)
{
    VS_OUTPUT output;

    // Converts the vertex from world space through the camera
    // into clip space, where Direct3D can rasterize it.
    output.position = mul(view_projection, float4(input.position, 1.0));

    output.color = input.color;

    return output;
}
