#include "CommonVert.hlsl"

texture g_DiffuseTexture:MaterialParameter<string path="texture/Checker.bmp";>;
texture g_NormalTexture:MaterialParameter<string path="texture/Normal.dds";>;
texture g_SpecularTexture:MaterialParameter<string path="texture/Gray.dds";>;
float g_NormalStrength:MaterialParameter=1.0;

sampler DiffuseTextureSampler = sampler_state
{
    Texture = <g_DiffuseTexture>;
    MipFilter = LINEAR;
    MinFilter = LINEAR;
    MagFilter = LINEAR;
    ADDRESSU = WRAP;
    ADDRESSV = WRAP;
	SRGBTEXTURE = TRUE;
};

sampler NormalTextureSampler = sampler_state
{
	Texture = <g_NormalTexture>;
	MipFilter = LINEAR;
	MinFilter = LINEAR;
	MagFilter = LINEAR;
    ADDRESSU = WRAP;
    ADDRESSV = WRAP;
	SRGBTEXTURE = FALSE;
};

sampler SpecularTextureSampler = sampler_state
{
	Texture = <g_SpecularTexture>;
	MipFilter = LINEAR;
	MinFilter = LINEAR;
	MagFilter = LINEAR;
    ADDRESSU = WRAP;
    ADDRESSV = WRAP;
	SRGBTEXTURE = FALSE;
};

struct SHADOW_VS_OUTPUT
{
	float4 Pos				: POSITION;
	float2 Tex0				: TEXCOORD0;
};

SHADOW_VS_OUTPUT ShadowVS( VS_INPUT In )
{
    SHADOW_VS_OUTPUT Output;
	Output.Pos = TransformPos(In);
	Output.Tex0 = Output.Pos.zw;
    return Output;    
}

float4 ShadowPS( SHADOW_VS_OUTPUT In ) : COLOR0
{ 
    return In.Tex0.x / In.Tex0.y;
}

struct NORMAL_VS_OUTPUT
{
	float4 Pos				: SV_Position;
	float4 Color			: COLOR0;
	float2 Tex0				: TEXCOORD0;
	float3 Normal			: NORMAL;
	float3 Tangent			: TEXCOORD1;
	float3 Binormal			: TEXCOORD2;
	float4 PosVS			: TEXCOORD3;
};

NORMAL_VS_OUTPUT NormalVS( VS_INPUT In )
{
	NORMAL_VS_OUTPUT Output;
	float4 PosWS = TransformPosWS(In);
	Output.Pos = mul(PosWS, g_ViewProj);
	Output.Color = TransformColor(In);
	Output.Tex0 = TransformUV(In);
	Output.Normal = mul(TransformNormal(In), (float3x3)g_View);
	Output.Tangent = mul(TransformTangent(In), (float3x3)g_View);
	Output.Binormal = cross(Output.Normal, Output.Tangent);
	Output.PosVS = mul(PosWS, g_View);
	return Output;
}

void NormalPS( 	NORMAL_VS_OUTPUT In,
				out float4 oNormal : COLOR0,
				out float4 oSpecular : COLOR1,
				out float4 oPos : COLOR2 )
{
	// clip(ScreenDoorTransparency(In.Color.w, In.Pos.xy));
	float3x3 m = float3x3(normalize(In.Tangent), normalize(In.Binormal), normalize(In.Normal));
	float3 NormalTS = normalize((tex2D(NormalTextureSampler, In.Tex0).xyz * 2 - 1) * float3(g_NormalStrength, g_NormalStrength, 1));
	oNormal = float4(mul(NormalTS, m), 1);
	float3 Specular = tex2D(SpecularTextureSampler, In.Tex0).xyz;
	oSpecular = float4(Specular, 1);
	oPos = float4(In.PosVS.z, 0, 0, 0);
}

struct OPAQUE_VS_OUTPUT
{
	float4 Pos				: SV_Position;
	float3 Normal			: NORMAL0;
	float4 Color			: COLOR0;
	float2 Tex0				: TEXCOORD0;
	float3 ViewVS			: TEXCOORD1;
	float4 PosWS			: TEXCOORD2;
	float InvScreenDepth	: TEXCOORD3;
	float fogFactor			: TEXCOORD4;
};

OPAQUE_VS_OUTPUT OpaqueVS( VS_INPUT In )
{
    OPAQUE_VS_OUTPUT Output;
	Output.PosWS = TransformPosWS(In);
	Output.Pos = mul(Output.PosWS, g_ViewProj);
	Output.Normal = TransformNormal(In);
	Output.InvScreenDepth = Output.Pos.w / Output.Pos.z;
	Output.Color = TransformColor(In);
    Output.Tex0 = TransformUV(In);
    Output.ViewVS = mul(g_Eye - Output.PosWS.xyz, (float3x3)g_View); // ! dont normalize here
	Output.fogFactor = GetFogFactor(length(Output.ViewVS));
    return Output;    
}

float4 OpaquePS( OPAQUE_VS_OUTPUT In ) : COLOR0
{ 
	// clip(ScreenDoorTransparency(In.Color.w, In.Pos.xy));
    float3 SkyLightDirVS = mul(g_SkyLightDir, (float3x3)g_View);
    float3 NormalVS = tex2D(NormalRTSampler, (In.Pos.xy + 0.5f) / g_ScreenDim).xyz;
    float SkyLightAmount = GetLigthAmount(In.PosWS, normalize(In.Normal), In.InvScreenDepth);
	float NdotL = max(dot(NormalVS, SkyLightDirVS), 0.0f);
    float3 H = normalize(SkyLightDirVS + normalize(In.ViewVS));
    float3 Specular = tex2D(SpecularTextureSampler, In.Tex0).xyz;
	float shininess = exp2(Specular.r * 10.0f) + 1.0f;
	float SkySpecular = pow(max(dot(NormalVS, H), 0.0f), shininess) * (shininess + 8.0) / (8.0 * PI) * Specular.g * smoothstep(0.0f, 0.1f, NdotL);
	float3 Diffuse = tex2D(DiffuseTextureSampler, In.Tex0).xyz * In.Color.xyz;
	float4 ScreenLight = tex2D(LightRTSampler, (In.Pos.xy + 0.5f) / g_ScreenDim);
    float3 fres = Fresnel(NormalVS, normalize(In.ViewVS), 5.0f) * g_AmbientColor.w * g_AmbientColor.xyz;
	float3 Final = (Diffuse * NdotL + SkySpecular) * g_SkyLightColor.xyz * SkyLightAmount + Diffuse * ScreenLight.xyz + ScreenLight.w + fres;
    return float4(lerp(pow(Final * g_SkyLightColor.w, 1.0f / 2.2f), g_FogColor.xyz, In.fogFactor), 1);
}

technique RenderScene
{
    pass PassTypeShadow
    {          
        VertexShader = compile vs_3_0 ShadowVS();
        PixelShader  = compile ps_3_0 ShadowPS(); 
    }
    pass PassTypeNormal
    {          
        VertexShader = compile vs_3_0 NormalVS();
        PixelShader  = compile ps_3_0 NormalPS(); 
    }
    pass PassTypeLight
    {          
    }
	pass PassTypeBackground
	{
	}
    pass PassTypeOpaque
    {          
        VertexShader = compile vs_3_0 OpaqueVS();
        PixelShader  = compile ps_3_0 OpaquePS(); 
    }
    pass PassTypeTransparent
    {          
    }
}
