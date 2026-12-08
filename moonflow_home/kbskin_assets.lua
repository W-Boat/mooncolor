-- Loads user-supplied bitmap themes without loading Lua from the theme directory.
local M={}
local aspects={1,1.3,1.7,2.2,3,4.2,6,8.5,12}
local suffixes={"1_0","1_3","1_7","2_2","3_0","4_2","6_0","8_5","12_0"}

local function loadCatalog(root,themes)
    themes=themes or {}
    local file=io.open(root.."themes.tsv","rb")
    if not file then return themes end
    -- Fixed format and bounded read. The manifest contains labels and filenames only.
    local manifest=file:read(16385) or ""
    file:close()
    if #manifest>16384 then return themes end
    for line in manifest:gmatch("[^\r\n]+")do
        local id,label,background,modifier,fg,mod_fg,stickers=line:match(
            "^([a-z0-9_]+)\t([^\t]+)\t(%x+)\t(%x+)\t(%x+)\t(%x+)\t([a-z0-9_,]*)$")
        if id and #background==6 and #modifier==6 and #fg==6 and #mod_fg==6
                and not themes["kbskin_"..id]then
            local key="kbskin_"..id
            themes[key]={id=key,label=label,path=root..id.."/",
                panel=tonumber(background,16),modifier=tonumber(modifier,16),
                active=0xABABAB,key=250,fg=tonumber(fg,16),mod_fg=tonumber(mod_fg,16),stickers={}}
            for sticker in stickers:gmatch("[a-z0-9_]+")do
                table.insert(themes[key].stickers,sticker)
            end
        end
    end
    return themes
end

function M.catalog()
    local Paths=require("moonflow_home.paths")
    local themes=loadCatalog(Paths.getPluginDir().."moonflow_home/keyboard-skins/")
    return loadCatalog(Paths.userRoot().."/keyboard-skins/",themes)
end

local function nearestAspect(w,h)
    local ratio=w/h
    local best,distance=1,math.huge
    for i,aspect in ipairs(aspects)do
        local delta=math.abs(math.log(ratio/aspect))
        if delta<distance then best,distance=i,delta end
    end
    return suffixes[best]
end

local LazyBitmap
local function bitmap(file,w,h,alpha)
    if not LazyBitmap then
        LazyBitmap=require("ui/widget/widget"):extend{}
        function LazyBitmap:getSize() return self.dimen end
        function LazyBitmap:paintTo(bb,x,y)
            if not self.image then
                self.image=require("ui/widget/imagewidget"):new{
                    file=self.file,width=self.dimen.w,height=self.dimen.h,
                    alpha=self.alpha,file_do_cache=true,
                }
            end
            self.image:paintTo(bb,x,y)
        end
        function LazyBitmap:free()
            if self.image then self.image:free();self.image=nil end
        end
    end
    return LazyBitmap:new{file=file,dimen={w=w,h=h},alpha=alpha}
end

local function asset(theme,name)
    theme.files=theme.files or {}
    if theme.files[name]==nil then
        local path=theme.path..name..".png"
        local exists=require("libs/libkoreader-lfs").attributes(path,"mode")=="file"
        theme.files[name]=exists and path or false
    end
    return theme.files[name]
end

local function layer(frame,art)
    art[#art+1]=frame[1]
    art.allow_mirroring=false
    frame[1]=require("ui/widget/overlapgroup"):new(art)
end

function M.backdrop(frame,theme)
    local content=frame[1]
    local file=content and asset(theme,"bg")
    if not file then return end
    local size=content:getSize()
    if size.w>0 and size.h>0 then
        layer(frame,{bitmap(file,size.w,size.h,false)})
    end
end

function M.decorateStrip(kb,frame,theme)
    local first=kb.KEYS and kb.KEYS[1]
    if first and first._ime_bar then return end
    local file=asset(theme,"strip")
    if not (file and frame[1] and frame.dimen and kb.dimen)then return end
    local content=frame[1]
    local size=content:getSize()
    local w,h=size.w,math.floor(size.w/11)
    local screen=require("device").screen
    if h<1 or frame.dimen.h+h>=screen:getHeight()/2 then return end
    frame[1]=require("ui/widget/verticalgroup"):new{
        align="center",allow_mirroring=false,bitmap(file,w,h,true),content,
    }
    local dimensions=frame:getSize()
    frame.dimen.h=dimensions.h
    kb.dimen.h=dimensions.h
end

local function recolor(widget,color,depth)
    if depth==0 then return end
    if widget.text~=nil and widget.face~=nil then widget.fgcolor=color end
    for _,child in ipairs(widget)do recolor(child,color,depth-1)end
end

function M.keycap(key,theme,special,show_stickers,text_color)
    local frame=key[1]
    local content=frame[1]
    if not content then return end
    local size=content:getSize()
    local w,h=math.floor(size.w),math.floor(size.h)
    if w<4 or h<4 then return end
    local file=asset(theme,(special and "mod_" or "key_")..nearestAspect(w,h))
    if not file then return end
    if text_color then recolor(content,text_color,6)end
    local art={bitmap(file,w,h,true)}
    if show_stickers and special and #theme.stickers>0 then
        local label=type(key.label)=="string" and key.label or ""
        local index=(label:byte(-1) or 0)%#theme.stickers+1
        local sticker=asset(theme,"s_"..theme.stickers[index])
        local s=math.floor(math.min(w,h)*.38)
        if sticker and s>0 then
            local icon=bitmap(sticker,s,s,true)
            icon.overlap_offset={math.floor(w*.02),math.floor(h*.03)}
            art[2]=icon
        end
    end
    layer(frame,art)
    frame.background=nil
end

return M
