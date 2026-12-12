-- Complete Tiny Critter settings, expressed with Moon Sheet/Input components.
local M={}
local O=require("moonflow_home.options")
local Settings=require("moonflow_home.vendor.settings")
local Assets=require("moonflow_home.vendor.assets")
local Store=require("moonflow_home.store")
local _=require("moonflow_home.l10n")
local icons={
    ["角色"]="pets",["气泡样式"]="chat_bubble",["你的称呼"]="badge",
    ["左侧装饰"]="chair",["右侧装饰"]="chair",["台词来源"]="source",
    ["对事件作出反应"]="sentiment_satisfied",["角色位置"]="pin_drop",["整体对齐"]="format_align_center",
    ["发言加粗"]="format_bold",["副文加粗"]="format_bold",
    ["每日阅读分钟数（0 关闭）"]="schedule",["年度读完本数（0 关闭）"]="library_books",
    ["跟随月读年度目标"]="flag",["在 Moonflow 菜单显示伴侣"]="dashboard",
    ["面板角色位置"]="pin_drop",["面板整体对齐"]="format_align_center",
    ["素材、台词与引言目录"]="folder",["重新扫描素材"]="refresh",
    ["打开阅读副驾驶"]="assistant",["启用 AI 话题"]="auto_awesome",["后台准备话题"]="schedule",
}
local function sheet(title,items)return require("ui.themes.widgets.sheet"):new{title=_(title),items=items}:show()end
local function decorationSide(side,changed)
    local ids=Settings.decorIds(side)
    local function show()
        local items={}
        local function commit()Settings.setDecorIds(side,ids);changed();show()end
        for index,id in ipairs(ids)do local i=index
            items[#items+1]={text=string.format("%d · %s",i,id),callback=function()
                local choices={{text="移除",callback=function()table.remove(ids,i);commit()end}}
                if i>1 then choices[#choices+1]={text="向前移动",callback=function()ids[i],ids[i-1]=ids[i-1],ids[i];commit()end}end
                if i<#ids then choices[#choices+1]={text="向后移动",callback=function()ids[i],ids[i+1]=ids[i+1],ids[i];commit()end}end
                sheet("排列装饰",choices)
            end}
        end
        items[#items+1]={text="添加装饰（每侧最多 2 个）",enabled=#ids<2,callback=function()
            local choices={}
            for _,entry in ipairs(Assets.decorList())do local current=entry
                local present=false;for _,id in ipairs(ids)do if id==entry.id then present=true end end
                choices[#choices+1]={text=current.name.." · "..current.anchor,enabled=not present,callback=function()
                    if #ids<2 then ids[#ids+1]=current.id;commit()end
                end}
            end
            sheet("选择装饰",choices)
        end}
        return sheet(side=="left"and "左侧装饰"or "右侧装饰",items)
    end
    return show()
end
function M.sections(desktop,changed)
    changed=changed or function()
        local C=require("moonflow_home.companion");C.shown=nil;C.notify(true)
    end
    local function refresh()
        changed()
        if desktop and not desktop.closed and desktop.settings_overlay then desktop.settings_overlay:updateView()end
    end
    local Row=require("ui.themes.widgets.row")
    local function action(title,subtitle,status,callback)
        return function(width)return Row.widget{width=width,title=_(title),icon=icons[title],subtitle=subtitle and _(subtitle),status=status,callback=callback}end
    end
    local function boolean(title,get,set)
        return function(width)return Row.widget{width=width,title=_(title),icon=icons[title] or "chat",toggle=get(),callback=function()
            set(not get())
            refresh()
        end}end
    end
    local function choice(title,values,get,set)
        return function(width)
            local choices=type(values)=="function"and values()or values
            local items={}
            for _idx,item in ipairs(choices)do items[#items+1]={value=item[1],text=_(item[2])}end
            return require("moonflow_home.choice").row{width=width,title=_(title),icon=icons[title],items=items,current=get(),on_select=function(value)
                set(value)
                refresh()
            end}
        end
    end
    local function localChoice(title,key,values)return choice(title,values,function()return O.get(key)end,function(v)O.set(key,v)end)end
    local function fontChoice(title,key)
        return function(width)
            local Fonts=require("moonflow_home.fonts")
            local current=O.get(key)
            return Row.widget{width=width,title=_(title),icon="text_fields",kind="nav",
                status=Fonts.label(current),status_on=true,callback=function()
                    Fonts.pick(_(title),O.get(key),function(value)
                        if O.set(key,value)then refresh()end
                    end)
                end}
        end
    end
    local function number(title,key,min,max,suffix)
        return function(width)
            return Row.widget{width=width,title=_(title),icon=icons[title] or "format_size",status=O.get(key)..(suffix or ""),status_on=true,
                callback=function()
                    O.number(_(title),key,min,max,refresh,suffix)
                end}
        end
    end
    local sections={
        {title="伴侣 · 角色与气泡",rows={
            function(width)
                local id=Settings.pick()
                return Row.widget{width=width,title=_("角色"),icon=icons["角色"],kind="nav",
                    status=Assets.name(id),status_on=true,callback=function()
                        local items={}
                        Assets.relist()
                        for _,entry in ipairs(Assets.list())do
                            items[#items+1]={value=entry.id,text=entry.name}
                        end
                        require("ui.themes.widgets.list"):new{title=_("角色"),items=items,current=Settings.pick(),
                            centered=true,on_select=function(value)
                                if value and value~=Settings.pick()then Settings.setPick(value);refresh()end
                            end}:show()
                    end}
            end,
            choice("气泡样式",{{"pixel","像素（原版）"},{"smooth","圆滑（原版）"}},Settings.bubbleStyle,Settings.setBubbleStyle),
            action("你的称呼","会用于伴侣台词",Settings.userName()or "未设置",function()
                require("ui.themes.widgets.input"):new{title="你的称呼（最多 20 个字）",fields={{text=Settings.userName()or ""}},
                    validate=function(s)return select(2,s:gsub("[^\128-\191]",""))<=20 end,
                    callback=function(s)Settings.setUserName(s);refresh()end}:show()
            end),
            action("左侧装饰","每侧最多 2 个；支持添加、移除和排序",table.concat(Settings.decorIds("left")," · "),function()decorationSide("left",refresh)end),
            action("右侧装饰","墙面 / 顶悬 / 落地随素材目录决定",table.concat(Settings.decorIds("right")," · "),function()decorationSide("right",refresh)end),
        }},
        {title="伴侣 · 台词来源与反应",rows={
            choice("台词来源",{{"builtin","内置"},{"both","内置＋自定义"},{"custom","仅自定义"}},Settings.source,Settings.setSource),
            boolean("对事件作出反应",Settings.reactionsOn,Settings.setReactions),
        }},
        {title="伴侣 · 台词话题",rows={}},
        {title="伴侣 · 首页布局",rows={
            localChoice("角色位置","critter_side",{{"left","左侧"},{"right","右侧"}}),
            localChoice("整体对齐","critter_align",{{"left","左对齐"},{"center","居中"},{"right","右对齐"}}),
            number("整体缩放","critter_scale",50,200,"%"),
        }},
        {title="伴侣 · 发言字体",rows={
            fontChoice("发言字体","critter_font"),
            number("发言字号","critter_text_size",50,200,"%"),
            boolean("发言加粗",function()return O.get("critter_text_bold")end,function(v)O.set("critter_text_bold",v)end),
            fontChoice("副文字体","critter_detail_font"),
            number("副文大小","critter_detail_size",50,200,"%"),
            boolean("副文加粗",function()return O.get("critter_detail_bold")end,function(v)O.set("critter_detail_bold",v)end),
        }},
        {title="伴侣 · 阅读目标",rows={
            number("每日阅读分钟数（0 关闭）","critter_goal",0,1440," 分钟"),
            number("年度读完本数（0 关闭）","critter_annual_goal",0,10000," 本"),
            boolean("跟随月读年度目标",function()return O.get("critter_moon_goal")end,function(v)O.set("critter_moon_goal",v)end),
        }},
        {title="伴侣 · 快捷面板",rows={
            boolean("在 Moonflow 菜单显示伴侣",function()return O.get("critter_panel")end,function(v)O.set("critter_panel",v)end),
            localChoice("面板角色位置","critter_panel_side",{{"left","左侧"},{"right","右侧"}}),
            localChoice("面板整体对齐","critter_panel_align",{{"left","左对齐"},{"center","居中"},{"right","右对齐"}}),
            number("面板缩放","critter_panel_scale",50,200,"%"),
        }},
        {title="伴侣 · 自定义素材",rows={
            action("素材、台词与引言目录",nil,nil,M.paths),
            action("重新扫描素材",nil,nil,function()Assets.rescan();changed()end),
        }},
    }
    for _,cat in ipairs(require("moonflow_home.vendor.phrases").CATEGORIES)do local id=cat.id
        sections[3].rows[#sections[3].rows+1]=boolean(cat.label(),function()return Settings.categoryOn(id)end,function(v)Settings.setCategory(id,v)end)
    end
    sections[#sections+1]={title="伴侣 · 阅读副驾驶",rows={
        action("打开阅读副驾驶","续读、摘录、目标和阅读工具",nil,function()
            require("moonflow_home.copilot").open({desktop=desktop})
        end),
    }}
    sections[#sections+1]={title="伴侣 · AI 话题",rows={
        boolean("启用 AI 话题",function()return O.get("critter_ai")end,function(v)
            O.set("critter_ai",v)
            if not v then
                local ai=package.loaded["moonflow_home.reading_ai"];if ai then ai.cancelVisible()end
            end
        end),
        boolean("后台准备话题",function()return O.get("critter_ai_auto")end,function(v)O.set("critter_ai_auto",v)end),
    }}
    for _idx,section in ipairs(sections)do section.title=_(section.title)end
    return sections
end
function M.open(desktop,changed)
    if not desktop then desktop=require("desktop.pages.setting").host(nil)end
    require("desktop.pages.setting.overlay").push(desktop,{id="feature:ext.moonflow:companion",title="moonflow · 读书伴侣",
        sections=function()return M.sections(desktop,changed)end})
end
function M.paths()
    Assets.ensureUserDir()
    local quotes=require("moonflow_home.quotes").directory()
    require("util").makePath(quotes)
    require("ui.themes.widgets.sheet"):new{title="自定义素材",items={{widget=function(width)
        return require("ui.themes.widgets.text").box("body",
            "角色："..Assets.userDir().."\n装饰："..Assets.userDecorDir().."\n台词："..Assets.phrasesFile()
            .."\n引言："..quotes.."/*.lua\n\nPNG / SVG；装饰子目录 wall、ceiling 分别为墙面和顶悬。"
            .." .moon/moonflow 目录随月读整库备份。完整文件格式见插件 README。",width,{max_lines=16})
    end}}}:show()
end
return M
