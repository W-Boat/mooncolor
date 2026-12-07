-- Complete Tiny Critter settings, expressed with Moon Sheet/Input components.
local M={}
local O=require("moonflow_home.options")
local Settings=require("moonflow_home.vendor.settings")
local Assets=require("moonflow_home.vendor.assets")
local Store=require("moonflow_home.store")
local function sheet(title,items)return require("ui.themes.widgets.sheet"):new{title=title,items=items}:show()end
local function choose(title,values,get,set,changed)
    local items={}
    for _,value in ipairs(values)do local v=value[1]
        items[#items+1]={text=(get()==v and "✓ "or "")..value[2],callback=function()set(v);changed()end}
    end
    return sheet(title,items)
end
local function numeric(title,key,min,max,changed)
    return require("ui.themes.widgets.input"):new{title=title,fields={{text=tostring(O.get(key)),input_type="number"}},
        validate=function(text)local n=tonumber(text);return n and n==math.floor(n)and n>=min and n<=max end,
        callback=function(text)if O.set(key,tonumber(text))then changed()end end}:show()
end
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
        local C=require("moonflow_home.companion");C.shown=nil;C.notify()
        if desktop then desktop:updateView()end
    end
    local Row=require("ui.themes.widgets.row")
    local function action(title,subtitle,status,callback)
        return function(width)return Row.widget{width=width,title=title,subtitle=subtitle,status=status,callback=callback}end
    end
    local function boolean(title,get,set)
        return function(width)return Row.widget{width=width,title=title,toggle=get(),callback=function()set(not get());changed()end}end
    end
    local function choice(title,values,get,set)
        return function(width)
            local choices=type(values)=="function"and values()or values
            local status=tostring(get()or "")
            for _,v in ipairs(choices)do if v[1]==get()then status=v[2]end end
            return Row.widget{width=width,title=title,status=status,callback=function()choose(title,choices,get,set,changed)end}
        end
    end
    local function localChoice(title,key,values)return choice(title,values,function()return O.get(key)end,function(v)O.set(key,v)end)end
    local function number(title,key,min,max,suffix)
        return action(title,nil,tostring(O.get(key))..(suffix or ""),function()numeric(title,key,min,max,changed)end)
    end
    local sections={
        {title="伴侣 · 角色与气泡",rows={
            choice("角色",function()
                Assets.ensureUserDir();Assets.relist();local values={}
                for _,entry in ipairs(Assets.list())do values[#values+1]={entry.id,entry.name}end;return values
            end,Settings.pick,Settings.setPick),
            choice("气泡样式",{{"pixel","像素（原版）"},{"smooth","圆滑（原版）"}},Settings.bubbleStyle,Settings.setBubbleStyle),
            action("你的称呼","会用于伴侣台词",Settings.userName()or "未设置",function()
                require("ui.themes.widgets.input"):new{title="你的称呼（最多 20 个字）",fields={{text=Settings.userName()or ""}},
                    validate=function(s)return select(2,s:gsub("[^\128-\191]",""))<=20 end,
                    callback=function(s)Settings.setUserName(s);changed()end}:show()
            end),
            action("左侧装饰","每侧最多 2 个；支持添加、移除和排序",table.concat(Settings.decorIds("left")," · "),function()decorationSide("left",changed)end),
            action("右侧装饰","墙面 / 顶悬 / 落地随素材目录决定",table.concat(Settings.decorIds("right")," · "),function()decorationSide("right",changed)end),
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
        {title="伴侣 · 文字",rows={
            localChoice("主文字体","critter_font",require("moonflow_home.fonts").choices),
            localChoice("副文字体","critter_detail_font",require("moonflow_home.fonts").choices),
            number("主文大小","critter_text_size",50,200,"%"),number("副文大小","critter_detail_size",50,200,"%"),
            boolean("主文加粗",function()return O.get("critter_text_bold")end,function(v)O.set("critter_text_bold",v)end),
            boolean("副文加粗",function()return O.get("critter_detail_bold")end,function(v)O.set("critter_detail_bold",v)end),
        }},
        {title="伴侣 · 阅读目标",rows={
            number("每日阅读分钟数（0 关闭）","critter_goal",0,1440," 分钟"),
            number("年度读完本数（0 关闭）","critter_annual_goal",0,10000," 本"),
        }},
        {title="伴侣 · 快捷面板",rows={
            boolean("在快捷面板显示伴侣",function()return O.get("critter_panel")end,function(v)O.set("critter_panel",v);require("moonflow_home.panel").attach(v)end),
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
    sections[#sections+1]={title="伴侣 · 月读 AI 阅读联动",rows={
        boolean("启用 AI 读书对话",function()return O.get("critter_ai")end,function(v)
            O.set("critter_ai",v)
            if not v then
                local ai=package.loaded["moonflow_home.reading_ai"];if ai then ai.cancel()end
            end
        end),
        boolean("回到首页时生成读书提问",function()return O.get("critter_ai_auto")end,function(v)O.set("critter_ai_auto",v)end),
        function(width)
            local explanation="使用月读「智能」中的 AI 服务。自动模式在阅读位置变化后生成提问，发送已读片段和已有章节摘要。"
            if Row.note then return Row.note(width,explanation) end
            return require("ui.themes.widgets.text").box("caption",explanation,width)
        end,
    }}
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
            .."\n引言："..quotes.."/*.lua\n\nPNG / SVG；装饰子目录 wall、ceiling 分别为墙面和顶悬。完整文件格式见插件 README。",width,{max_lines=16})
    end}}}:show()
end
return M
