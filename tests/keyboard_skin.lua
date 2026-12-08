check("skin-is-opt-in-and-keeps-keyboard-actions-and-candidate-strip",function()
    local name="ui/widget/virtualkeyboard"
    local keyboard=package.loaded[name]
    local renderer=package.loaded["ui/widget/imagewidget"]
    local screen=Device.screen
    local isColorEnabled=screen.isColorEnabled
    local lightGray=BB.COLOR_LIGHT_GRAY
    BB.COLOR_LIGHT_GRAY=200
    local function paint()end
    local function frame(w,h,bg)
        return {background=bg,bordersize=0,dimen={w=w,h=h},getSize=function()return {w=w,h=h}end,
            paintTo=paint,free=function()end}
    end
    local VK={}
    function VK:addKeys()
        self.action=function()return "typed"end
        self.strip={tap=self.action,cells={},dimen={w=320,h=20},paintTo=paint}
        self.key={keyboard=self,key="a",label="a",callback=self.action,flash_keyboard=true,[1]=frame(80,42,255)}
        self.modifier={keyboard=self,key=" ",flash_keyboard=true,[1]=frame(80,42,255)}
        self.activeKey={keyboard=self,label="Shift",flash_keyboard=true,[1]=frame(80,42,BB.COLOR_LIGHT_GRAY)}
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
    saved.keyboard_skin="steel_blue"
    assert(Skin.install() and VK.addKeys==original) -- Legacy skin must not re-enable itself.
    saved.keyboard_skin_v2="steel_blue"
    assert(Skin.install() and VK.addKeys~=original)
    local hook=VK.addKeys
    assert(Skin.install() and VK.addKeys==hook)
    local seen={}
    for _,theme in ipairs{"steel_blue","paper","pine","sand","plum"}do
        saved.keyboard_skin_v2=theme
        for _,color in ipairs{false,true}do
            screen.isColorEnabled=function()return color end
            assert(VK:addKeys()==42)
            assert(VK.strip.tap()=="typed" and VK.layout[1][1]==VK.strip)
            assert(VK.strip.paintTo==paint and VK[1][1].paintTo==paint)
            for _,key in ipairs(VK.layout[2])do
                assert(key.flash_keyboard==false and key[1].paintTo==paint and key[1].bordersize==0)
            end
            assert(VK.key.callback==VK.action and VK.key.callback()=="typed")
            local ink=VK.key[1].background
            assert(BB.isColor8(ink) and ink>=249)
            assert(ink~=VK.modifier[1].background and VK.modifier[1].background~=VK.activeKey[1].background)
            local panel=VK[1][1].background
            if color and theme~="paper"then
                assert(not BB.isColor8(panel));assert(not seen[tostring(panel)])
                seen[tostring(panel)]=true
            else
                assert(BB.isColor8(panel) and ink>panel)
            end
        end
    end
    local reader_settings=G_reader_settings
    G_reader_settings={isTrue=function(_,key)return key=="kbskin_enabled"end}
    VK._kbskin_hooked=true
    saved.keyboard_skin_v2="steel_blue"
    VK:addKeys();assert(VK.key[1].background==255 and VK[1][1].background==200 and VK.key.flash_keyboard)
    VK._kbskin_hooked=nil
    G_reader_settings=reader_settings
    saved.keyboard_skin_v2="native"
    VK:addKeys();assert(VK.key[1].background==255 and VK[1][1].background==200 and VK.key.flash_keyboard)
    saved.keyboard_skin=nil;saved.keyboard_skin_v2=nil;Skin.installed=nil
    package.loaded[name]=keyboard
    package.loaded["ui/widget/imagewidget"]=renderer
    screen.isColorEnabled=isColorEnabled
    BB.COLOR_LIGHT_GRAY=lightGray
end)
