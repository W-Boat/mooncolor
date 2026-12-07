local filename=debug.getinfo(1,"S").source:sub(2):gsub("\\","/")
local root=filename:match("^(.*)/moonflow_home/[^/]+$")or "."
return {getPluginDir=function()return root.."/"end}
