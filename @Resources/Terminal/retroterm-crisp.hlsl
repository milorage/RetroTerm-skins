// RetroTerm crisp CRT shader for Windows Terminal
// Sharp text, a faint phosphor halo and light scanlines.
// Used by the "Claude (RetroTerm)" profiles via experimental.pixelShaderPath.
//
// Tweak these:
#define GLOW      0.12   // halo strength: 0 = none, 0.25 = noticeable (the built-in retro effect is far stronger)
#define GLOW_PX   1.0    // halo radius in pixels (keep 1-2 for crisp text)
#define SCANLINE  0.10   // scanline darkening: 0 = off, 0.25 = strong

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

    // faint halo: average of the 8 neighbors, added on top (never blurs the glyph itself)
    float2 px = GLOW_PX / Resolution;
    float4 halo =
        shaderTexture.Sample(samplerState, tex + float2( px.x, 0)) +
        shaderTexture.Sample(samplerState, tex + float2(-px.x, 0)) +
        shaderTexture.Sample(samplerState, tex + float2(0,  px.y)) +
        shaderTexture.Sample(samplerState, tex + float2(0, -px.y)) +
        shaderTexture.Sample(samplerState, tex + float2( px.x,  px.y)) +
        shaderTexture.Sample(samplerState, tex + float2(-px.x,  px.y)) +
        shaderTexture.Sample(samplerState, tex + float2( px.x, -px.y)) +
        shaderTexture.Sample(samplerState, tex + float2(-px.x, -px.y));
    halo /= 8.0;
    color.rgb += max(halo.rgb - color.rgb, 0) * GLOW;

    // scanlines: darken every other line (thicker on high-DPI screens)
    float lineH = max(1.0, round(Scale));
    if (fmod(floor(pos.y / lineH), 2.0) == 1.0)
        color.rgb *= (1.0 - SCANLINE);

    return color;
}
