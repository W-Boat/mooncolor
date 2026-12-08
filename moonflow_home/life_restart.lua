local _=require("moonflow_home.l10n")
local M={title=_("人生重开模拟器"),url="https://liferestart.syaro.io/"}

function M.open(on_exit)
    local device=require("device")
    if device:canOpenLink() then
        local ok,opened=pcall(device.openLink,device,M.url)
        if ok and opened then
            if on_exit then on_exit()end
            return
        end
    end
    return require("ui.themes.widgets.qr"):new{
        title=M.title,
        text=M.url,
        caption=_("扫码在浏览器玩原版").."\n"..M.url,
        close_callback=on_exit and function()
            require("ui/uimanager"):nextTick(function()
                if not require("ui.exit_windows").exiting then on_exit()end
            end)
        end,
    }:show()
end

return M
