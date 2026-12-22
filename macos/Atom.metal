#include <metal_stdlib>
using namespace metal;

// Premultiplied linear layering. Positions are in units of outer-shell radius.
struct Varying {
    float4 position [[position]];
    float2 uv;
    float4 info;
};
constant float tau = 6.28318530718;

vertex Varying atomVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                         constant float4 *u [[buffer(0)]], constant int &pass [[buffer(1)]],
                         constant float4 *points [[buffer(2)]]) {
    const float2 corner = float2((vid & 1u) ? 1 : -1,(vid & 2u) ? 1 : -1);
    const float2 clip = u[0].xy;
    if (pass == 0) return {float4(corner,0,1),corner/clip,float4(0)};
    if (pass == 1) {
        float4 a = u[3+2*iid], b = u[4+2*iid];
        float t = float(vid/2u)*tau/144;
        float3 p = cos(t)*a.xyz + sin(t)*b.xyz;
        float2 v = cos(t)*b.xy - sin(t)*a.xy;
        float2 n = normalize(float2(-v.y,v.x) + 1e-7);
        float across = (vid&1u) ? 1.0 : -1.0;
        float2 projected = p.xy + n * (across*0.054);
        return {float4(projected*clip,0,1),float2(across,t),
                float4(p.z,a.w,b.w,float(iid))};
    }
    float4 pos = points[iid*2];
    float4 info = points[iid*2+1];
    return {float4((pos.xy+corner*pos.w)*clip,0,1),corner,info};
}

float4 premul(float3 rgb, float a) {
    float opacity = saturate(a);
    return float4(saturate(rgb)*opacity,opacity);
}

fragment float4 atomFragment(Varying f [[stage_in]],constant float4 *u [[buffer(0)]],
                             constant int &pass [[buffer(1)]]) {
    const float2 uv = f.uv;
    const float3 tint = u[1].rgb;
    const float light = u[1].w;
    const float3 ice = mix(tint, float3(0.22,0.97,1),0.49);
    const float3 violet = mix(tint,float3(0.44,0.29,1),0.61);
    const float pulse = u[2].y;
    const float focus = u[2].z;
    if (pass == 0) {
        float d = length(uv);
        float gradient = exp(-6.5*d*d);
        float beam = exp(-34*abs(dot(uv,float2(-0.51,0.86)))) * exp(-2.7*d*d);
        float plasma = exp(-7.2*length(uv*float2(0.58,2.3)));
        float ripple = exp(-68*abs(d-(1.12-pulse*0.87)))*pulse;
        float halo = gradient*(0.42+pulse*0.25) + plasma*0.29 + beam*0.34 + ripple*0.37;
        return premul(mix(ice,tint,0.42), halo*mix(1.0,0.48,light));
    }
    if (pass == 1) {
        float depth = f.info.x;
        float count = abs(f.info.y);
        float id = f.info.w;
        float active = focus < 0 || id == focus ? 1.0 : 0.105;
        bool primary = id == u[2].w-1 || id == focus;
        float x = abs(uv.x);
        float aa = min(0.48,fwidth(uv.x)*0.57);
        float width = primary ? 0.090 : 0.058;
        float core = 1-smoothstep(width-aa,width+aa,x);
        float rail = 1-smoothstep(0.032-aa,0.032+aa,abs(uv.x-0.51));
        float tail = fract((f.info.z-uv.y)*f.info.y/tau);
        float strength = 1-smoothstep(0.0,min(0.66,count*0.092),tail);
        float alpha = (0.59+depth*0.43)*(primary ? 1.13 : 0.88);
        float luminous = core*alpha + exp(-x*5)*0.21 + rail*0.21 + strength*exp(-x*3.9)*0.87;
        float3 base = mix(ice,violet,0.44+0.45*cos(id*3.13));
        float3 color = mix(base,float3(0.96,1,1),strength*0.92);
        if (light>0.5) color = mix(tint,violet,0.17+0.16*cos(id*3.1)) * (1.0-strength*0.28);
        return premul(color, luminous * active * smoothstep(0.0,0.3,1-x));
    }

    float r2 = dot(uv,uv);
    if (r2 > 1.0) discard_fragment();
    float r = sqrt(r2);
    float kind = f.info.x;
    float alpha = f.info.y;
    float z = f.info.z;
    if (kind == 0) { // faint particle field
        return premul(mix(tint,ice,0.44),alpha*(1-smoothstep(0.22,1.0,r)));
    }
    if (kind == 1) { // electron, glare and luminous tail tip
        float inner = 1-smoothstep(0.076,0.164,r);
        float fine = exp(-r*5.0)*(1-r);
        float spike = exp(-abs(uv.y)*56.0)*exp(-abs(uv.x)*4.6);
        float3 col = mix(tint,ice,0.42+0.42*z);
        if (light>0.5) {
            return premul(mix(tint,float3(1),inner), (1-smoothstep(0.15,0.26,r)+fine*0.43)*alpha);
        }
        return premul(mix(col,float3(1),inner), (inner+fine*1.42+spike*0.6)*alpha);
    }

    // Shaded spheres for the illustrative core, lit by two soft reflections.
    float3 n = float3(uv,sqrt(max(0.0,1-r2)));
    float3 key = normalize(float3(-0.53,0.72,0.71));
    float bright = saturate(dot(key,n));
    float edge = pow(1.0-n.z,1.7);
    float spec = pow(saturate(dot(n,normalize(key+float3(0,0,1)))),37.0);
    float rim = pow(saturate(dot(n,normalize(float3(0.3,-0.8,0.3)))),6.0);
    float3 metal = kind == 2 ? mix(violet,ice,bright) : mix(ice,float3(0.90,1.0,1.0),0.77);
    float3 base = mix(float3(0.043,0.065,0.23),metal,0.18+0.88*bright);
    base += spec*0.95+edge*ice*0.84+rim*violet*0.90;
    base *= (1.0+z*0.88);
    return premul(base, (1-smoothstep(0.91,1.0,r))*alpha);
}
