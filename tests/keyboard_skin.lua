check("skin-is-opt-in-and-keeps-keyboard-actions-and-candidate-strip",function()
    local name="ui/widget/virtualkeyboard"
    local keyboard=package.loaded[name]
    local renderer=package.loaded["ui/widget/imagewidget"]
    local screen=Device.screen
    local isColorEnabled=screen.isColorEnabled
    local function frame(w,h,bg)
        return {background=bg,getSize=function()return {w=w,h=h}end,
            paintTo=function()end,free=function()end}
    end
    local VK={}
    function VK:addKeys()
        self.action=function()return "typed"end
        self.strip={tap=self.action}
        self.key={keyboard=self,[1]=frame(80,42,255)}
        self[1]={frame(320,100,200)}
        self.layout={{self.strip},{self.key}}
        return 42
    end
    package.loaded[name]=VK
    local file,freed
    package.loaded["ui/widget/imagewidget"]={new=function(_,opts)
        file=opts.file
        return {paintTo=function()end,free=function()freed=true end}
    end}
    local Skin=require("moonflow_home.keyboard_skin")
    local original=VK.addKeys
    assert(Skin.install() and VK.addKeys==original)
    saved.keyboard_skin="steel_blue"
    assert(Skin.install() and VK.addKeys~=original)
    local hook=VK.addKeys
    assert(Skin.install() and VK.addKeys==hook)
    for _,color in ipairs{false,true}do
        screen.isColorEnabled=function()return color end
        assert(VK:addKeys()==42)
        assert(VK.strip.tap()=="typed" and VK.layout[1][1]==VK.strip)
        assert(file:match("keyboard_skins/steel%-blue%.jpg$") and not VK.key[1].background)
        local gray,rgb=0,0
        local bb={paintRoundedRect=function()gray=gray+1 end,paintRoundedRectRGB32=function()rgb=rgb+1 end}
        VK.key[1]:paintTo(bb,0,0)
        assert(color and rgb==1 or not color and gray==1)
        VK[1][1]:free()
        assert(freed)
    end
    saved.keyboard_skin="native";file=nil
    VK:addKeys();assert(VK.key[1].background==255 and not file)
    saved.keyboard_skin=nil;Skin.installed=nil
    package.loaded[name]=keyboard
    package.loaded["ui/widget/imagewidget"]=renderer
    screen.isColorEnabled=isColorEnabled
end)
