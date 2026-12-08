-- DDD RGB Color Control v1.01
local obs = obslua
local source_info = {}
local shader = [[
uniform float4x4 ViewProj;
uniform texture2d image;
uniform float red_gain;
uniform float green_gain;
uniform float blue_gain;
sampler_state textureSampler { Filter = Linear; AddressU = Clamp; AddressV = Clamp; };
struct VertData { float4 pos : POSITION; float2 uv : TEXCOORD0; };
VertData VSDefault(VertData v) { v.pos = mul(float4(v.pos.xyz, 1.0), ViewProj); return v; }
float4 PSRGB(VertData v) : TARGET {
    float4 c = image.Sample(textureSampler, v.uv);
    c.rgb = saturate(c.rgb * float3(red_gain, green_gain, blue_gain));
    return c;
}
technique Draw { pass { vertex_shader = VSDefault(v); pixel_shader = PSRGB(v); } }
]]
source_info.id = 'ddd_rgb_color_control_v101'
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
    for _, key in ipairs({'red','green','blue'}) do obs.obs_data_set_default_int(settings,key,100) end
end
source_info.get_properties = function(data)
    local p = obs.obs_properties_create()
    for _, key in ipairs({'red','green','blue'}) do
        local prop = obs.obs_properties_add_int_slider(p,key,key:sub(1,1):upper()..key:sub(2)..' gain (%)',0,200,1)
    end
    return p
end
source_info.update = function(data, settings)
    for _, key in ipairs({'red','green','blue'}) do data[key] = obs.obs_data_get_int(settings,key)/100.0 end
end
source_info.create = function(settings, source)
    local data = {source=source}
    obs.obs_enter_graphics()
    data.effect = obs.gs_effect_create(shader,nil,nil)
    if data.effect ~= nil then
        for _, key in ipairs({'red','green','blue'}) do data[key..'_param'] = obs.gs_effect_get_param_by_name(data.effect,key..'_gain') end
    end
    obs.obs_leave_graphics()
    if data.effect == nil then obs.script_log(obs.LOG_ERROR,'DDD RGB: shader compilation failed'); return nil end
    source_info.update(data,settings)
    return data
end
source_info.destroy = function(data)
    if data.effect ~= nil then
        obs.obs_enter_graphics()
        obs.gs_effect_destroy(data.effect)
        obs.obs_leave_graphics()
        data.effect = nil
    end
end
source_info.video_render = function(data, effect)
    if data.effect == nil or (data.red == 1 and data.green == 1 and data.blue == 1) then obs.obs_source_skip_video_filter(data.source); return end
    local width = source_info.get_width(data)
    local height = source_info.get_height(data)
    if width <= 0 or height <= 0 then
        obs.obs_source_skip_video_filter(data.source)
        return
    end
    if not obs.obs_source_process_filter_begin(data.source,obs.GS_RGBA,obs.OBS_NO_DIRECT_RENDERING) then return end
    for _, key in ipairs({'red','green','blue'}) do obs.gs_effect_set_float(data[key..'_param'],data[key]) end
    obs.obs_source_process_filter_end(data.source,data.effect,width,height)
end
function script_description()
    return '<h2>DDD RGB Color Control v1.01</h2><p>Independent red, green and blue gain (0–200%). Add DDD RGB Color Control under your camera Effect Filters.</p><p>DDD Projects | dddprojects.com</p>'
end
function script_load(settings)
    obs.obs_register_source(source_info)
end
