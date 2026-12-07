local Theme=require("ui.themes")
return setmetatable({faceHeight=function(face)return face.size end},{__index=function(_,key)
    if key=="COLOR"then local c=Theme.current().color;return {
        surface=Theme.color(c.page),text_primary=Theme.color(c.ink),text_dim=Theme.color(c.rule),
    }end
end})
