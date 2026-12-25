#version 140

// Сгорание: картинка распадается по шуму, по краю бежит жар. Альфа узла 1 → 0 — ход сгорания.
in mediump vec2 var_texcoord0;
in mediump vec4 var_color;

out vec4 out_fragColor;

uniform mediump sampler2D texture_sampler;

highp float hash(highp vec2 p)
{
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

highp float noise(highp vec2 p)
{
    highp vec2 i = floor(p);
    highp vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main()
{
    mediump vec4 t = texture(texture_sampler, var_texcoord0);
    highp vec2 p = gl_FragCoord.xy;
    highp float n = noise(p * 0.055) * 0.65 + noise(p * 0.16) * 0.35;
    highp float a = var_color.a * 1.12;
    if (n > a) discard;
    mediump float edge = smoothstep(a - 0.12, a, n) * step(var_color.a, 0.995);
    mediump vec3 fire = mix(vec3(1.0, 0.36, 0.06), vec3(1.0, 0.86, 0.36), edge);
    out_fragColor = vec4(mix(t.rgb * var_color.rgb, fire * t.a, edge), t.a);
}
