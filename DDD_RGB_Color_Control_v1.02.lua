-- DDD RGB Color Control v1.02
local obs = obslua
local source_info = {}
local controls = {
 {'red','Red gain (%)',0,200,1,100,100},
 {'green','Green gain (%)',0,200,1,100,100},
 {'blue','Blue gain (%)',0,200,1,100,100},
 {'brightness','Brightness',-100,100,1,0,100},
 {'contrast','Contrast (%)',0,200,1,100,100},
 {'hue','Hue (degrees)',-180,180,1,0,57.295779513},
 {'saturation','Saturation (%)',0,200,1,100,100},
 {'sharpness','Sharpness (%)',0,100,1,0,100},
 {'gamma','Gamma',0.1,3,0.01,1,1},
 {'temperature','White balance (cool / warm)',-100,100,1,0,100},
 {'tint','Tint (green / magenta)',-100,100,1,0,100},
 {'exposure','Exposure compensation (EV)',-2,2,0.05,0,1}
}
local shader = [[
uniform float4x4 ViewProj;
uniform texture2d image;
uniform float red;
uniform float green;
uniform float blue;
uniform float brightness;
uniform float contrast;
uniform float hue;
uniform float saturation;
uniform float sharpness;
uniform float gamma;
uniform float temperature;
uniform float tint;
uniform float exposure;
uniform float texel_x;
uniform float texel_y;
sampler_state textureSampler { Filter = Linear; AddressU = Clamp; AddressV = Clamp; };
struct VertData { float4 pos : POSITION; float2 uv : TEXCOORD0; };
VertData VSDefault(VertData v) { v.pos = mul(float4(v.pos.xyz, 1.0), ViewProj); return v; }
float4 PSRGB(VertData v) : TARGET {
    float4 c = image.Sample(textureSampler, v.uv);
    float3 rgb = c.rgb;
    if (sharpness > 0.0) {
        float3 neighbors = image.Sample(textureSampler,v.uv+float2(texel_x,0.0)).rgb;
        neighbors += image.Sample(textureSampler,v.uv-float2(texel_x,0.0)).rgb;
        neighbors += image.Sample(textureSampler,v.uv+float2(0.0,texel_y)).rgb;
        neighbors += image.Sample(textureSampler,v.uv-float2(0.0,texel_y)).rgb;
        rgb += sharpness * (rgb-neighbors*0.25);
    }
    rgb *= float3(red,green,blue);
    rgb *= float3(1.0+temperature*0.5,1.0-tint*0.4,1.0-temperature*0.5);
    rgb *= exp2(exposure);
    rgb = (rgb-0.5)*contrast+0.5+brightness;
    if (abs(hue)>0.00001) {
        float3 axis = float3(0.577350269,0.577350269,0.577350269);
        rgb = rgb*cos(hue)+cross(axis,rgb)*sin(hue)+axis*dot(axis,rgb)*(1.0-cos(hue));
    }
    float lum = dot(rgb,float3(0.2126,0.7152,0.0722));
    rgb = lerp(float3(lum,lum,lum),rgb,saturation);
    c.rgb = saturate(pow(max(rgb,float3(0.0,0.0,0.0)),float3(1.0/gamma,1.0/gamma,1.0/gamma)));
    return c;
}
technique Draw { pass { vertex_shader = VSDefault(v); pixel_shader = PSRGB(v); } }
]]
source_info.id = 'ddd_rgb_color_control_v102'
source_info.type = obs.OBS_SOURCE_TYPE_FILTER
source_info.output_flags = obs.OBS_SOURCE_VIDEO
source_info.get_name = function() return 'DDD RGB Color Control' end
source_info.get_width = function(data)
    local target = obs.obs_filter_get_target(data.source)
    return target ~= nil and obs.obs_source_get_base_width(target) or 0
end
source_info.get_height = function(data)
    local target = obs.obs_filter_get_target(data.source)
    return target ~= nil and obs.obs_source_get_base_height(target) or 0
end
source_info.get_defaults = function(settings)
    for _, c in ipairs(controls) do obs.obs_data_set_default_double(settings,c[1],c[6]) end
end
source_info.get_properties = function(data)
    local p = obs.obs_properties_create()
    for _, c in ipairs(controls) do
        obs.obs_properties_add_float_slider(p,c[1],c[2],c[3],c[4],c[5])
    end
    return p
end
source_info.update = function(data,settings)
    data.neutral = true
    for _, c in ipairs(controls) do
        local v = math.max(c[3],math.min(c[4],obs.obs_data_get_double(settings,c[1])))
        data[c[1]] = v/c[7]
        if math.abs(v-c[6])>0.000001 then data.neutral=false end
    end
end
source_info.create = function(settings,source)
    local data = {source=source,params={}}
    obs.obs_enter_graphics()
    data.effect = obs.gs_effect_create(shader,nil,nil)
    if data.effect ~= nil then
        for _, c in ipairs(controls) do data.params[c[1]]=obs.gs_effect_get_param_by_name(data.effect,c[1]) end
        for _, k in ipairs({'texel_x','texel_y'}) do data.params[k]=obs.gs_effect_get_param_by_name(data.effect,k) end
    end
    obs.obs_leave_graphics()
    if data.effect == nil then obs.script_log(obs.LOG_ERROR,'DDD RGB v1.02: shader compilation failed'); return nil end
    source_info.update(data,settings)
    return data
end
source_info.destroy = function(data)
    if data.effect ~= nil then
        obs.obs_enter_graphics()
        obs.gs_effect_destroy(data.effect)
        obs.obs_leave_graphics()
        data.effect=nil
    end
end
source_info.video_render = function(data,effect)
    if data.effect == nil or data.neutral then obs.obs_source_skip_video_filter(data.source); return end
    local width = source_info.get_width(data)
    local height = source_info.get_height(data)
    if width <= 0 or height <= 0 then obs.obs_source_skip_video_filter(data.source); return end
    if not obs.obs_source_process_filter_begin(data.source,obs.GS_RGBA,obs.OBS_NO_DIRECT_RENDERING) then return end
    for _, c in ipairs(controls) do obs.gs_effect_set_float(data.params[c[1]],data[c[1]]) end
    obs.gs_effect_set_float(data.params.texel_x,1/width)
    obs.gs_effect_set_float(data.params.texel_y,1/height)
    obs.obs_source_process_filter_end(data.source,data.effect,width,height)
end
function script_description()
    return '<h2>DDD RGB Color Control v1.02</h2><p>Independent RGB gain, brightness, contrast, hue, saturation, sharpness, gamma, white balance, tint and exposure compensation. All adjustments are software effects.</p><p>DDD Projects | dddprojects.com</p>'
end
function script_load(settings)
    obs.obs_register_source(source_info)
end
