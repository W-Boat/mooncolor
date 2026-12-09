local M={}
M.characters={{"suey","小猫 Suey"},{"chonk","猫王 Chonk"},{"tulu","触手 Tulu"},
    {"frankie","科学怪人 Frankie"},{"vlad","吸血鬼 Vlad"},{"sholmes","侦探 Sholmes"},
    {"argos","小狗 Argos"},{"hazel","女巫 Hazel"}}
M.modes={
    {"calendar","日历方格","每天一格，颜色深浅表示阅读量"},
    {"hours","星期 × 时段","按星期和小时查看常读时段"},
    {"bars","小时柱图","按小时比较阅读时长"},
}
local defaults={role_chat=false,bookends_managed=false,story_clock_external=false,reflow_embed_styles=true,reflow_ask_chapters=true,ime_clean_style="native",ime_key_radius=0,critter="suey",critter_side="left",critter_goal=15,critter_annual_goal=12,critter_align="center",critter_scale=100,
    critter_font="pixel",critter_detail_font="pixel",critter_text_size=100,critter_detail_size=100,critter_text_bold=true,critter_detail_bold=false,
    critter_panel=false,critter_panel_side="left",critter_panel_align="center",critter_panel_scale=100,
    critter_ai=false,critter_ai_auto=false,critter_ai_day="",critter_moon_goal=false,
    heatmap_mode="calendar",heatmap_weeks=12,heatmap_scale=100,heatmap_legend=true}
local allowed={ime_clean_style={native=true,white=true,theme=true},critter_side={left=true,right=true},critter_align={left=true,center=true,right=true},
    critter_panel_side={left=true,right=true},critter_panel_align={left=true,center=true,right=true},
    heatmap_mode={calendar=true,hours=true,bars=true}}
local ranges={ime_key_radius={0,16},critter_goal={0,1440},critter_annual_goal={0,10000},critter_scale={50,200},critter_panel_scale={50,200},
    critter_text_size={50,200},critter_detail_size={50,200},heatmap_weeks={6,26},heatmap_scale={50,100}}
local function valid(key,value)
    if defaults[key]==nil or type(value)~=type(defaults[key])then return false end
    if allowed[key]and not allowed[key][value]then return false end
    if key=="heatmap_weeks"and value==4 then return true end
    if ranges[key]then local range=ranges[key];return value==value and value==math.floor(value)and value>=range[1]and value<=range[2]end
    if key=="critter"or key=="critter_font"or key=="critter_detail_font"then return value~=""and #value<=512 end
    return true
end
function M.get(key)
    local source=require("utils.settings").getSource("ext.moonflow")
    local v=source[key]
    if not valid(key,v)then
        if key=="ime_key_radius"and source.ime_clean_style=="white"then return 4 end
        return defaults[key]
    end
    return v
end
function M.set(key,value)
    if not valid(key,value)then return false end
    if M.get(key)==value then return false end
    local S=require("utils.settings");S.getSource("ext.moonflow")[key]=value;S.saveSource("ext.moonflow")
    return true
end
function M.spin(title,value,min,max,suffix,callback)
    return require("ui.themes.widgets.spin"):new{title=title,
        fields={{value=value,min=min,max=max,step=1,format=function(n)return n..(suffix or "")end}},
        callback=callback}:show()
end
function M.number(title,key,min,max,changed,suffix)
    return M.spin(title,M.get(key),min,max,suffix,function(value)
        if M.set(key,value)and changed then changed()end
    end)
end
return M
