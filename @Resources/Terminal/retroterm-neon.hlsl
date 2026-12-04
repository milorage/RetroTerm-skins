// RetroTerm neon shader for Windows Terminal (cyberpunk profile)
// Sharp text with a wider neon bloom, a slight RGB split and light scanlines.
// Used by the "Claude (RetroTerm Cyberpunk)" profile via experimental.pixelShaderPath.
//
// Tweak these:
#define GLOW      0.30   // bloom strength: 0 = none, 0.5 = heavy
#define GLOW_PX   1.5    // bloom radius in pixels
#define SPLIT_PX  0.6    // RGB split (chromatic aberration) in pixels: 0 = off, keep under 1 for readable text
#define SCANLINE  0.12   // scanline darkening: 0 = off, 0.25 = strong
#define VIGNETTE  0.18   // edge darkening: 0 = off

Texture2D shaderTexture;
SamplerState samplerState;

cbuffer PixelShaderSettings {
    float  Time;
    float  Scale;
    float2 Resolution;
    float4 Background;
};

float4 main(float4 pos : SV_POSITION, float2 tex : TEXCOORD) : SV_TARGET
{
    float4 color = shaderTexture.Sample(samplerState, tex);

    // RGB split: red pulled one way, blue the other (green stays put, so glyphs keep their shape)
    float2 split = float2(SPLIT_PX / Resolution.x, 0);
    color.r = max(color.r, shaderTexture.Sample(samplerState, tex - split).r * 0.85);
    color.b = max(color.b, shaderTexture.Sample(samplerState, tex + split).b * 0.85);

    // neon bloom: two rings of neighbors, added on top (never blurs the glyph itself)
    float2 px = GLOW_PX / Resolution;
    float4 near =
        shaderTexture.Sample(samplerState, tex + float2( px.x, 0)) +
        shaderTexture.Sample(samplerState, tex + float2(-px.x, 0)) +
        shaderTexture.Sample(samplerState, tex + float2(0,  px.y)) +
        shaderTexture.Sample(samplerState, tex + float2(0, -px.y)) +
        shaderTexture.Sample(samplerState, tex + float2( px.x,  px.y)) +
        shaderTexture.Sample(samplerState, tex + float2(-px.x,  px.y)) +
        shaderTexture.Sample(samplerState, tex + float2( px.x, -px.y)) +
        shaderTexture.Sample(samplerState, tex + float2(-px.x, -px.y));
    float2 px2 = px * 2.0;
    float4 far =
        shaderTexture.Sample(samplerState, tex + float2( px2.x, 0)) +
        shaderTexture.Sample(samplerState, tex + float2(-px2.x, 0)) +
        shaderTexture.Sample(samplerState, tex + float2(0,  px2.y)) +
        shaderTexture.Sample(samplerState, tex + float2(0, -px2.y));
    float4 halo = near / 8.0 * 0.7 + far / 4.0 * 0.3;
    color.rgb += max(halo.rgb - color.rgb, 0) * GLOW;

    // scanlines: darken every other line (thicker on high-DPI screens)
    float lineH = max(1.0, round(Scale));
    if (fmod(floor(pos.y / lineH), 2.0) == 1.0)
        color.rgb *= (1.0 - SCANLINE);

    // vignette: darken toward the corners
    float2 d = tex - 0.5;
    color.rgb *= 1.0 - VIGNETTE * saturate(dot(d, d) * 2.0);

    return color;
}
