-- Moon book identities and names, with no library scan until a recommendation.
local M={}
function M.current(ctx, use_cached)
    if not ctx then return nil end
    local memo=ctx.shelf_memo
    if memo and memo.key then return memo.recent end
    local facts=use_cached and package.loaded["moonflow_home.facts"]
    if facts then
        local book,available=facts.cachedBook(ctx)
        if available then return book end
    end
    -- We only display one title; do not populate the native shelf memo with
    -- an incomplete list or serialize all of its cards just for a phrase.
    local source=ctx.source or(ctx.desktop and ctx.desktop.source)
    if not source then return nil end
    local Catalog=require("book.catalog")
    return (Catalog.recentShelf(source.id,4))
end
function M.next(ctx,skip)
    local source=ctx and(ctx.source or(ctx.desktop and ctx.desktop.source))
    if not source and ctx and ctx.closePanel then
        source=require("source.registry").current()
    end
    if not source then return nil end
    local Catalog=require("book.catalog")
    local rows,_,err=Catalog.listBooks(Catalog.libraryScope(source.id),{read_status="new",random=true,limit=25})
    if err then return nil end
    local previous
    for _,book in ipairs(rows)do
        book.fp=tostring(book.source_id).."\0"..tostring(book.stable_id)
        if book.fp~=skip then return book end
        previous=book
    end
    return previous
end
function M.controller(ctx)
    local known={}
    return {next=function(skip)
        local book=M.next(ctx,skip);if book then known[book.fp]=book end;return book
    end,open=function(fp)
        local book=known[fp]
        if not book or not ctx or not(ctx.plugin or ctx.desktop)then return false end
        local open=require("desktop.pages.home.base").openBook
        if ctx.closePanel then
            ctx.closePanel()
            require("ui/uimanager"):nextTick(function()
                require("ui.guard").call("moonflow recommendation",open,ctx,book)
            end)
            return true
        end
        return pcall(open,ctx,book)
    end}
end
return M
