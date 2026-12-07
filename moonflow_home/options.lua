local M={}
M.characters={{"suey","小猫 Suey"},{"chonk","猫王 Chonk"},{"tulu","触手 Tulu"},
    {"frankie","科学怪人 Frankie"},{"vlad","吸血鬼 Vlad"},{"sholmes","侦探 Sholmes"},
    {"argos","小狗 Argos"},{"hazel","女巫 Hazel"}}
M.modes={{"calendar","SimpleUI 日历方格"},{"hours","SimpleUI 星期 × 时段"},{"bars","SimpleUI 小时柱图"}}
local defaults={critter="suey",critter_side="left",critter_goal=15,critter_annual_goal=12,critter_align="center",critter_scale=100,
    critter_font="pixel",critter_detail_font="pixel",critter_text_size=100,critter_detail_size=100,critter_text_bold=true,critter_detail_bold=false,
    critter_panel=false,critter_panel_side="left",critter_panel_align="center",critter_panel_scale=100,
    critter_ai=false,critter_ai_auto=false,critter_ai_day="",critter_moon_goal=false,
    heatmap_mode="calendar",heatmap_weeks=12,heatmap_scale=100,heatmap_legend=true}
local allowed={critter_side={left=true,right=true},critter_align={left=true,center=true,right=true},
    critter_panel_side={left=true,right=true},critter_panel_align={left=true,center=true,right=true},
    heatmap_mode={calendar=true,hours=true,bars=true}}
local ranges={critter_goal={0,1440},critter_annual_goal={0,10000},critter_scale={50,200},critter_panel_scale={50,200},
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
    local v=require("utils.settings").getSource("ext.moonflow")[key]
    if not valid(key,v)then return defaults[key]end
    return v
end
function M.set(key,value)
    if not valid(key,value)then return false end
    if M.get(key)==value then return false end
    local S=require("utils.settings");S.getSource("ext.moonflow")[key]=value;S.saveSource("ext.moonflow")
    return true
end
function M.choose(title,key,choices,changed)
    local items={}
    for _,choice in ipairs(choices)do local value=choice[1]
        items[#items+1]={text=(M.get(key)==value and "✓ "or "")..choice[2],callback=function()
            if M.set(key,value)and changed then changed()end
        end}
    end
    require("ui.themes.widgets.sheet"):new{title=title,items=items}:show()
end
function M.number(title,key,min,max,changed)
    return require("ui.themes.widgets.input"):new{title=title,
        fields={{text=tostring(M.get(key)),input_type="number"}},
        validate=function(text)
            local n=tonumber(text)
            return n and n==math.floor(n)and n>=min and n<=max
        end,
        callback=function(text)if M.set(key,tonumber(text))and changed then changed()end end,
    }:show()
end
return M
