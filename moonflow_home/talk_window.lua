-- Keep anchored dialogue inside its existing slot. Use a native sheet when it does not fit.
local Original=require("moonflow_home.vendor.talk_window")
local Theme=require("ui.themes")
local UI=require("ui/uimanager")
local M={}
local DialogueSheet

function M.close(owner)
    local fallback=M.fallback
    if fallback and(not owner or fallback.owner==owner)then fallback.window:close()end
    Original.close(owner)
end
function M.open(opts)
    M.close()
    if require("ui.exit_windows").exiting then return nil end
    local owner=opts.owner
    local desktop=owner and owner.ctx and owner.ctx.desktop
    local hosted=owner and owner.home and desktop and type(desktop.updateView)=="function"and not owner.panel
    local function openSheet()
        local items={}
        if opts.opener then
            items[1]={widget=function(width)
                return require("ui.themes.widgets.text").box("body",opts.opener,width,{
                    max_lines=4,face=opts.faces and opts.faces.message,bold=opts.faces and opts.faces.message_bold,
                })
            end}
        end
        local function add(entry)
            if entry then items[#items+1]={text=entry.text,callback=function()
                require("moonflow_home.store").transaction(entry.on_pick)
            end}end
        end
        for _,entry in ipairs(opts.options)do add(entry)end
        add(opts.extra)
        add(opts.other)
        if not DialogueSheet then
            local Sheet=require("ui.themes.widgets.sheet")
            DialogueSheet=Sheet:extend{modal=true,swipe_dismiss="off"}
            function DialogueSheet:init()
                -- Keep the window transparent so only its panel needs refresh.
                self.covers_fullscreen=true
                Sheet.init(self)
                self.covers_fullscreen=false
            end
            function DialogueSheet:refreshRegion()
                local size=self[1]:getSize()
                return require("ui/geometry"):new{x=self.panel_x,y=self.panel_y,w=size.w,h=size.h}
            end
            function DialogueSheet:close()
                if self.closed then return end
                self.closed=true
                UI:close(self,"ui",self:refreshRegion())
            end
        end
        local sheet=DialogueSheet:new{items=items,close_callback=opts.on_close}
        M.fallback={owner=owner,window=sheet}
        local after=sheet.close_callback
        sheet.close_callback=function()
            if M.fallback and M.fallback.window==sheet then M.fallback=nil end
            if after then after()end
        end
        UI:show(sheet,"ui",sheet:refreshRegion())
        return sheet
    end
    local t=Theme.current()
    if opts.anchor.w < Theme.px(t.control.height*2+t.space.sm)then return openSheet()end
    local prepared_layout
    if hosted then
        local slot=owner.slot and owner.slot.painted
        if not slot then return openSheet()end
        opts.flow_below=true
        prepared_layout=Original.layout(opts)
        if prepared_layout.panel_y+prepared_layout.panel_h>slot.y+slot.h then
            Original.freeLayout(prepared_layout)
            return openSheet()
        end
    end
    local function restore()
        if not owner or not opts.opener then return end
        owner.conversation_open=false
        if owner.bubble then owner.bubble.suppress=false;owner:dirty()end
    end
    if owner and opts.opener then
        owner.conversation_open=true
        if owner.bubble then owner.bubble.suppress=true;owner:dirty()end
    end
    local on_close=opts.on_close
    opts.on_close=function()
        restore()
        if on_close then on_close()end
    end
    local ok, popup = pcall(Original.open, opts, prepared_layout)
    if not ok then restore();error(popup, 0) end
    if not popup then restore()end
    return popup
end
return setmetatable(M,{__index=function(_,key)return Original[key]end})
