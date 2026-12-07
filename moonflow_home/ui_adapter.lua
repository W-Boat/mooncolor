local Theme=require("ui.themes")
return setmetatable({makeTextBox=function(args,alpha)
    return require("ui.themes.widgets.text").box("body",args.text,args.width,{face=args.face,bold=args.bold,
        height=args.height,color=args.fgcolor,transparent=alpha,align=args.alignment,ellipsis=args.height_overflow_show_ellipsis})
end},{__index=function(_,key)if key=="CLR_TEXT_SUB"then return Theme.color(Theme.current().color.muted)end end})
