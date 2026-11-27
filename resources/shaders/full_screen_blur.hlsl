struct PS_INPUT {
    float4 position : SV_POSITION;
    float4 color : COLOR;
    float2 texcoord : TEXCOORD;
    float textured : TEXTURED;
};

Texture2D image_texture : register(t0);
SamplerState image_sampler : register(s0);

// Gaussian standard deviation in source-image pixels. Increase for a wider blur.
static const float BLUR_SIGMA = 10.0;
static const int BLUR_RADIUS = 10;
// Spreads the kernel's samples farther apart without increasing their count.
static const float BLUR_SAMPLE_SPACING = 1.0;
// Multiplies only the blurred background color. 1.0 is full brightness; 0.0 is black.
static const float BACKGROUND_BRIGHTNESS = 0.8;

float4 main(PS_INPUT input) : SV_TARGET {
    uint width, height;
    image_texture.GetDimensions(width, height);
    float2 texel = 1.0 / float2(width, height);

    float4 color = 0.0;
    float total_weight = 0.0;
    for (int y = -BLUR_RADIUS; y <= BLUR_RADIUS; y++) {
        for (int x = -BLUR_RADIUS; x <= BLUR_RADIUS; x++) {
            float2 offset = float2(x, y);
            float weight = exp(-dot(offset, offset) / (2.0 * BLUR_SIGMA * BLUR_SIGMA));
            color += image_texture.Sample(image_sampler, input.texcoord + offset * texel * BLUR_SAMPLE_SPACING) * weight;
            total_weight += weight;
        }
    }
    return color / total_weight * input.color * BACKGROUND_BRIGHTNESS;
}
