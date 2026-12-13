#include "CommonVert.hlsl"

float4 g_ProjParams:MaterialParameter<bool ProjParams=true;>;

struct LIGHT_VS_OUTPUT
{
	float4 Pos				: SV_Position;
	float4 Color			: COLOR0;
	float4 LightVS			: TEXCOORD0;
};

LIGHT_VS_OUTPUT LightVS( VS_INPUT In )
{
	LIGHT_VS_OUTPUT Output;
	float4 PosWS = TransformPosWS(In);
	Output.Pos = mul(PosWS, g_ViewProj);
	Output.Color = TransformColor(In);
	float4 LightWS = TransformLightWS(In);
	Output.LightVS.xyz = mul(float4(LightWS.xyz, 1.0), g_View).xyz;
	Output.LightVS.w = LightWS.w;
	return Output;
}

float4 LightPS( LIGHT_VS_OUTPUT In ) : COLOR0
{ 
	float3 NormalVS = tex2D(NormalRTSampler, (In.Pos.xy + 0.5f) / g_ScreenDim).xyz;
	float3 SpecularVS = tex2D(SpecularRTSampler, (In.Pos.xy + 0.5f) / g_ScreenDim).xyz;
	float3 PosVS = ReconstructPosVS(g_ProjParams.xy, (In.Pos.xy + 0.5f) / g_ScreenDim, tex2D(PositionRTSampler, (In.Pos.xy + 0.5f) / g_ScreenDim).r);
	float3 LightDir = In.LightVS.xyz - PosVS;
	float LightDist = length(LightDir);
	LightDir = LightDir / LightDist;
    float NdotL = max(dot(NormalVS, LightDir), 0.0f);
    float3 ViewVS = normalize(-PosVS);
    float3 H = normalize(LightDir + ViewVS);
	float shininess = exp2(SpecularVS.r * 10.0f) + 1.0f;
    float Specular = pow(max(dot(NormalVS, H), 0.0f), shininess) * (shininess + 8.0) / (8.0 * PI) * In.Color.w * SpecularVS.g * smoothstep(0.0f, 0.1f, NdotL);
    return float4(In.Color.xyz * NdotL, Specular) * (1 - smoothstep(0, In.LightVS.w, LightDist));
}

technique RenderScene
{
    pass PassTypeShadow
    {          
    }
    pass PassTypeNormal
    {          
    }
    pass PassTypeLight
    {          
		VertexShader = compile vs_3_0 LightVS();
		PixelShader  = compile ps_3_0 LightPS();
    }
	pass PassTypeBackground
	{
	}
    pass PassTypeOpaque
    {          
    }
    pass PassTypeTransparent
    {          
    }
}
