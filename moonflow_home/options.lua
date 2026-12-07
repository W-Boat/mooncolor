local M={}
M.characters={{"suey","小猫 Suey"},{"chonk","猫王 Chonk"},{"tulu","触手 Tulu"},
    {"frankie","科学怪人 Frankie"},{"vlad","吸血鬼 Vlad"},{"sholmes","侦探 Sholmes"},
    {"argos","小狗 Argos"},{"hazel","女巫 Hazel"}}
M.modes={{"calendar","SimpleUI 日历方格"},{"hours","SimpleUI 星期 × 时段"},{"bars","SimpleUI 小时柱图"}}
local defaults={critter="suey",critter_side="left",critter_goal=15,heatmap_mode="calendar",heatmap_weeks=12,heatmap_legend=true}
local allowed={critter={},critter_side={left=true,right=true},critter_goal={[10]=true,[15]=true,[20]=true,[30]=true},
    heatmap_mode={calendar=true,hours=true,bars=true},heatmap_weeks={[4]=true,[8]=true,[12]=true,[26]=true}}
for _,c in ipairs(M.characters)do allowed.critter[c[1]]=true end
function M.get(key)
    local v=require("utils.settings").getSource("ext.mooncolor")[key]
    if type(v)~=type(defaults[key])or(allowed[key]and not allowed[key][v])then return defaults[key]end
    return v
end
function M.set(key,value)
    if defaults[key]==nil or type(value)~=type(defaults[key])or(allowed[key]and not allowed[key][value])then return false end
    if M.get(key)==value then return false end
    local S=require("utils.settings");S.getSource("ext.mooncolor")[key]=value;S.saveSource("ext.mooncolor")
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
return M
