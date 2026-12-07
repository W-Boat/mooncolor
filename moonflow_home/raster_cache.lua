-- Tiny geometry masks only; generated during construction, bounded to 32 entries.
local M={entries={},order={}}
function M.get(kind,key,build,...)
    local id=kind.."|"..key
    if not M.entries[id]then
        M.entries[id]=build(...);M.order[#M.order+1]=id
        if #M.order>32 then M.entries[table.remove(M.order,1)]=nil end
    end
    return M.entries[id]
end
return M
