#version 140

// Magias cube fragment shader: tinted, lightly shaded, no texture required.

in highp vec4 var_position;
in mediump vec3 var_normal;
in mediump vec4 var_light;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 tint;
};

void main()
{
    vec3 n = normalize(var_normal);
    vec3 to_light = var_light.xyz - var_position.xyz;
    float dist = length(to_light);
    vec3 l = dist > 0.0001 ? to_light / dist : vec3(0.0, 1.0, 0.0);
    float diffuse = max(dot(n, l), 0.0);
    vec3 color = tint.rgb * (0.35 + 0.65 * diffuse);
    out_fragColor = vec4(color, tint.a);
}
