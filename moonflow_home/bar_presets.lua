local M={}
local function slot(id,align,row)return {id=id,align=align,row=row}end
local presets={
    {"章节与时间",{slot("chapter","left"),slot("clock","right")},{slot("page","right"),slot("percent","left")}},
    {"居中时钟",{slot("clock","center")},{slot("remaining","left"),slot("percent","right")}},
    {"经典书页",{slot("chapter","center")},{slot("title","left"),slot("page","right"),slot("progress_bar","center","down")}},
    {"两端信息",{slot("title","left"),slot("chapter_idx","right")},{slot("page","left"),slot("battery","right")}},
    {"章节页码",{slot("chapter","center")},{slot("chapter_page","center"),slot("remaining","right")}},
    {"时间与电量",{slot("clock","left"),slot("battery","right")},{slot("progress_bar","left"),slot("percent","right")}},
    {"进度优先",{slot("chapter_idx","left"),slot("percent","right")},{slot("progress_bar","center"),slot("page","right")}},
    {"纯页码",{},{slot("page","center")}},
    {"阅读信息",{slot("chapter","left"),slot("clock","center"),slot("battery","right")},
        {slot("page","left"),slot("remaining","right"),slot("progress_bar","center","down")}},
}

function M.apply(index,which,ui)
    local preset=presets[index]
    if not preset or (which~="top" and which~="bottom" and which~="both")then return false end
    local Layout=require("features.bars.layout")
    if which~="bottom" then Layout.set("top",preset[2])end
    if which~="top" then Layout.set("bottom",preset[3])end
    if ui and ui.document then
        local Bars=require("features.bars")
        if which~="bottom" then Bars.syncTopMargin(ui)end
        if which~="top" then Bars.syncBottomHeight(ui)end
        if ui.dialog then require("ui/uimanager"):setDirty(ui.dialog,"ui")end
    end
    return true
end

function M.open(ui,desktop)
    local Layout=require("features.bars.layout")
    local draft={index=1,which="both"}
    local choices={}
    for index,preset in ipairs(presets)do choices[index]={value=index,text=preset[1]}end
    local scopes={{value="both",text="页眉和页脚"},{value="top",text="仅页眉"},{value="bottom",text="仅页脚"}}
    local Settings=require("ui.themes.widgets.settings")
    Settings:new{title="阅读栏预设",items=function()
        return {{title="预设",icon="view_agenda",items=choices,current=draft.index,
            on_select=function(value)draft.index=value end},
            {title="应用范围",icon="vertical_align_center",items=scopes,current=draft.which,
                on_select=function(value)draft.which=value end},
            {title="页眉替代系统栏",icon="vertical_align_top",toggle=true,checked=Layout.replace("top"),callback=function()
                Layout.setReplace("top",not Layout.replace("top"))
                if ui and ui.dialog then require("ui/uimanager"):setDirty(ui.dialog,"ui")end
            end},
            {title="页脚替代系统栏",icon="vertical_align_bottom",toggle=true,checked=Layout.replace("bottom"),callback=function()
                Layout.setReplace("bottom",not Layout.replace("bottom"))
                if ui and ui.dialog then require("ui/uimanager"):setDirty(ui.dialog,"ui")end
            end}}
    end,buttons=function(page)
        return {{text="取消",callback=function()page:close()end},
            {text="应用",variant="primary",callback=function()
                page:close()
                require("desktop.pages.setting.overlay").closeAll(desktop)
                M.apply(draft.index,draft.which,ui)
            end}}
    end}:show()
end

return M
