check("skin-is-opt-in-and-keeps-keyboard-actions-and-candidate-strip",function()
    local name="ui/widget/virtualkeyboard"
    local keyboard=package.loaded[name]
    local renderer=package.loaded["ui/widget/imagewidget"]
    local screen=Device.screen
    local isColorEnabled=screen.isColorEnabled
    local lightGray=BB.COLOR_LIGHT_GRAY
    BB.COLOR_LIGHT_GRAY=200
    local function frame(w,h,bg)
        return {background=bg,bordersize=0,dimen={w=w,h=h},getSize=function()return {w=w,h=h}end,
            paintTo=function()end,free=function()end}
    end
    local VK={}
    function VK:addKeys()
        self.action=function()return "typed"end
        self.strip={tap=self.action,cells={},dimen={w=320,h=20},paintTo=function()end}
        self.key={keyboard=self,[1]=frame(80,42,255)}
        self.modifier={keyboard=self,key="Shift",[1]=frame(80,42,255)}
        self.activeKey={keyboard=self,key="Shift",[1]=frame(80,42,BB.COLOR_LIGHT_GRAY)}
        self[1]={frame(320,100,200)}
        self.KEYS={{_ime_bar=true},{}}
        self.layout={{self.strip},{self.key,self.modifier,self.activeKey}}
        return 42
    end
    package.loaded[name]=VK
    package.loaded["ui/widget/imagewidget"]={new=function(_,opts)
        error("flat keyboard skins must not load images")
    end}
    local Skin=require("moonflow_home.keyboard_skin")
    local original=VK.addKeys
    assert(Skin.install() and VK.addKeys==original)
    saved.keyboard_skin="steel_blue"
    assert(Skin.install() and VK.addKeys~=original)
    local hook=VK.addKeys
    assert(Skin.install() and VK.addKeys==hook)
    local seen={}
    for _,theme in ipairs{"steel_blue","paper","pine","sand","plum"}do
        saved.keyboard_skin=theme
        for _,color in ipairs{false,true}do
            screen.isColorEnabled=function()return color end
            assert(VK:addKeys()==42)
            assert(VK.strip.tap()=="typed" and VK.layout[1][1]==VK.strip)
            assert(VK.key[1].radius>0 and VK.key[1].color==VK[1][1].color)
            local painted
            VK.strip:paintTo({paintBorder=function(_,x,y,w,h,t,c)
                painted=x==0 and y==0 and w==320 and h==20 and t==1 and c==VK[1][1].color
            end},0,0)
            assert(painted)
            local borders=0
            VK.key[1]:paintTo({paintBorder=function(_,x,y,w,h,t,c)
                borders=borders+1
                if borders==1 then
                    assert(x==0 and y==0 and w==80 and h==42 and t==1 and c==VK[1][1].color)
                end
            end},0,0)
            assert(borders==((theme=="paper" or theme=="sand")and 2 or 1))
            local ink=VK.key[1].background
            assert(ink~=VK.modifier[1].background and VK.modifier[1].background~=VK.activeKey[1].background)
            if color and theme~="paper"then
                assert(not BB.isColor8(ink));assert(not seen[tostring(ink)])
                seen[tostring(ink)]=true
            else
                assert(BB.isColor8(ink) and ink==255 and VK[1][1].background==208)
            end
        end
    end
    saved.keyboard_skin="native"
    VK:addKeys();assert(VK.key[1].background==255 and VK[1][1].background==200)
    saved.keyboard_skin=nil;Skin.installed=nil
    package.loaded[name]=keyboard
    package.loaded["ui/widget/imagewidget"]=renderer
    screen.isColorEnabled=isColorEnabled
    BB.COLOR_LIGHT_GRAY=lightGray
end)
