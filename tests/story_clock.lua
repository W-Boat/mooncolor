check("story clock binds AI evidence to the EPUB section and survives reflow", function()
    local Clock = require("moonflow_home.story_clock")
    local pos = {start = 1, current = 5, ["end"] = 10, next = 12, later = 20}
    local doc = {file = "/books/example.epub", pointer = "current"}
    function doc:getXPointer() return self.pointer end
    function doc:getPosFromXPointer(p) return pos[p] end
    function doc:isXPointerInDocument(p) return pos[p] ~= nil end
    function doc:compareXPointers(a, b)
        if not pos[a] or not pos[b] then return end
        return pos[a] < pos[b] and 1 or (pos[a] > pos[b] and -1 or 0)
    end
    function doc:getPageCount() return 2 end
    function doc:getPageXPointer(p) return ({"start", "later"})[p] end
    function doc:getPageFromXPointer(p) return pos[p] >= pos.later and 2 or 1 end
    function doc:getTextFromXPointers(a, b)
        assert(a == "start" and b == "next", "text after current section was requested")
        return "案发前六小时，外面正在下雨。"
    end
    local toc = {toc = {{title = "重名", xpointer = "start"}, {title = "重名", xpointer = "next"}}}
    function toc:getTocIndexByPage(p) return pos[p] >= pos.next and 2 or 1 end
    local refs = {}
    local footer = {
        addAdditionalFooterContent = function(_, fn) refs[#refs + 1] = fn end,
        removeAdditionalFooterContent = function(_, fn) assert(table.remove(refs) == fn) end,
    }
    local samples, title
    local anchor_data = {schema = 1, anchors = {
        {section = "start", at = "start", label = "案发", minutes = -360},
        {section = "start", at = "end", label = "案发", minutes = 180},
        {section = "next", at = "next", label = "翌年", quote = "翌年雨季开头"},
        {section = "next", at = "invalid", label = "错误"},
    }}
    local ui = {document = doc, rolling = {}, toc = toc, view = {footer = footer},
        doc_settings = {readSetting = function() return anchor_data end}}
    samples, title = Clock.samples(ui)
    assert(#samples == 1 and samples[1].section == "start" and title == "重名")
    local anchors = Clock.bind({anchors = {
        {id = 2, label = "不存在", quote = "案发前六小时"},
        {id = 1, label = "无证据", quote = "这是模型编造的句子"},
        {id = 1, label = "案发", minutes = -360, quote = "案发前六小时"},
        {id = 1, label = "重复", quote = "案发前六小时"},
    }}, samples)
    assert(#anchors == 1 and anchors[1].at == "start" and anchors[1].section == "start" and anchors[1].minutes == -360)
    local options = saved.story_clock_external
    saved.story_clock_external = true
    Clock.attach(ui)
    Clock.attach(ui)
    assert(#refs == 1 and refs[1]() == "案发前2小时")
    doc.pointer = "next"
    Clock.update(ui)
    assert(refs[1]() == "翌年")
    doc.pointer = "current"
    for k, y in pairs(pos) do pos[k] = y * 3 end
    Clock.update(ui, true)
    assert(refs[1]() == "案发前2小时")
    Clock.syncFooter(ui, true)
    assert(#refs == 0 and ui.moonflow_story_footer == nil)
    saved.story_clock_external = options
end)

check("story clock joins both native Moon reading bar catalogs and their previews", function()
    local Clock = require("moonflow_home.story_clock")
    local Items = require("features.bars.items")
    assert(Clock.registerBar() and Clock.registerBar())
    for _, which in ipairs{"top", "bottom"} do
        local n = 0
        for _, item in ipairs(Items.catalog(which)) do if item.id == Clock.id then n = n + 1 end end
        assert(n == 1)
    end
    assert(Items.text(Clock.id, Items.sampleContext()) == "案发前6小时")
    local name = "apps/reader/readerui"
    local reader = package.loaded[name]
    package.loaded[name] = {instance = {moonflow_story_clock = {text = "马孔多雨季"}}}
    assert(Items.text(Clock.id, {}) == "马孔多雨季")
    package.loaded[name] = reader
end)

check("story clock only submits explicit bounded requests and ignores cancelled responses", function()
    local Clock = require("moonflow_home.story_clock")
    local module_names = {"ai", "reader.session", "ui.themes.widgets.progress_dialog", "ui.themes.widgets.list", "json"}
    local old = {}
    for _, name in ipairs(module_names) do old[name] = package.loaded[name] end
    local calls, cancelled, writes, response = 0, 0, 0
    local stored
    local doc = {file = "/books/short.epub"}
    local xp1, xp2 = "/body/DocFragment[1]/body/p[1]", "/body/DocFragment[1]/body/p[2]"
    local text = "案发前六小时，外面正在下雨。"
    function doc:getXPointer() return xp1 end
    function doc:getPosFromXPointer(p) return p == xp1 and 0 or 10 end
    function doc:getPageFromXPointer() return 1 end
    function doc:getPageXPointer(page) return page == 1 and xp1 or xp2 end
    function doc:compareXPointers(a, b) return a == b and 0 or (a < b and 1 or -1) end
    function doc:getTextFromXPointers() return text end
    local ui = {document = doc, rolling = {}, toc = {
        toc = {{title = "序章", xpointer = xp1}}, getTocIndexByPage = function() return 1 end,
    }, doc_settings = {
        readSetting = function() return stored end,
        saveSetting = function(_, _, data) stored = data; writes = writes + 1 end,
    }}
    package.loaded.ai = {isConfigured = function() return true end, jsonExtract = function(messages, options, done)
        calls = calls + 1
        assert(options.max_tokens == 420 and #messages[2].content < 700)
        assert(messages[2].content:find("案发前六小时", 1, true) and not messages[2].content:find("DocFragment"))
        response = done
        return {cancel = function() cancelled = cancelled + 1 end}
    end}
    package.loaded["reader.session"] = {current = function() return {identity = {book = {title = "短篇"}}} end}
    package.loaded.json = {encode = function(data)
        assert(data.chapter == "序章" and #data.excerpts == 1 and data.excerpts[1].id == 1)
        return data.excerpts[1].text
    end}
    package.loaded["ui.themes.widgets.progress_dialog"] = {new = function(_, spec)
        return {show = function() end, close = function() spec.close_callback() end}
    end}
    package.loaded["ui.themes.widgets.list"] = {new = function() return {show = function() end} end}
    Clock.attach(ui)
    Clock.update(ui)
    assert(calls == 0)
    Clock.generate(ui)
    local result = {anchors = {{id = 1, label = "案发", minutes = -360, quote = "案发前六小时"}}}
    Clock.generate(ui)
    assert(calls == 1)
    Clock.cancel(ui)
    response(result)
    assert(cancelled == 1 and writes == 0)
    Clock.generate(ui)
    response(result)
    assert(calls == 2 and writes == 1 and stored.anchors[1].at == xp1 and ui.moonflow_story_clock.text == "案发前6小时")
    for _, name in ipairs(module_names) do package.loaded[name] = old[name] end
end)
