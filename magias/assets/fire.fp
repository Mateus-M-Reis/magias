#version 140

in highp vec4 var_position;
in mediump vec2 var_uv;
in mediump vec3 var_normal;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 tint;
    mediump vec4 params;
};

uniform fragment_inputs
{
    vec4 time;
};

float hash(vec2 p)
{
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p)
{
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
        f.y);
}

float fbm(vec2 p)
{
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++)
    {
        v += a * noise(p);
        p *= 2.0;
        a *= 0.5;
    }
    return v;
}

void main()
{
    vec2 p = var_uv * 2.0 - 1.0;
    float r = length(p);
    float radial = smoothstep(0.98, 0.15, r);
    float n = fbm(var_uv * vec2(4.0, 5.0) + vec2(time.x * 0.4, -time.x * 1.6));
    float fire = clamp(radial * (0.55 + 0.75 * n), 0.0, 1.4);
    vec3 hot = mix(tint.rgb, vec3(1.0, 0.85, 0.35), pow(n, 2.0));
    float alpha = fire * tint.a * params.x;
    out_fragColor = vec4(hot * alpha, alpha);
}
