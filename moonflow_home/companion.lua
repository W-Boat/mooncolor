-- Shared full SimpleUI companion state; no background timer or global repaint.
local M={live=setmetatable({},{__mode="k"}),revision=0}
local Store=require("moonflow_home.store")
local Settings=require("moonflow_home.vendor.settings")
function M.visible(facts)
    local shown=M.shown
    if shown and (shown.sticky or shown.phrase and shown.phrase.idle or shown.facts==facts)then return shown.phrase end
end
local function phraseOptions(Phrases)
    local source=Settings.source();local enabled={};local parts={source,Settings.pick()or "",Settings.userName()or ""}
    for _,cat in ipairs(Phrases.CATEGORIES)do enabled[cat.id]=Settings.categoryOn(cat.id);parts[#parts+1]=tostring(enabled[cat.id])end
    local custom,mtime
    if source~="builtin"then custom,mtime=Phrases.loadCustom(require("moonflow_home.vendor.assets").phrasesFile())end
    parts[#parts+1]=tostring(mtime)
    return {builtin=source~="custom",enabled=enabled,custom=custom},table.concat(parts,"|")
end
function M.notify(layout_changed)
    M.revision=M.revision+1
    for c in pairs(M.live)do
        if c.active and c.slot then
            if layout_changed then
                c.phrase=nil
                c:refresh()
                if not c.panel then c:requestFacts()end
            elseif M.shown then
                c:updateFacts(c.facts,M.shown.phrase)
            end
        elseif layout_changed then
            c.layout_pending=true
        else
            c.pending=true
        end
    end
end
function M.reply(reply,owner)
    M.ai_exchange=nil
    M.shown={phrase=reply,at=os.time(),sticky=true}
    if owner and owner.bubble and owner.slot then
        owner.phrase=reply
        owner.bubble:setSpeech(reply.text,reply.sub)
        owner:dirty(true)
        for c in pairs(M.live)do if c~=owner then c.pending=true end end
    else M.notify()end
end
function M.clearSpeech(owner,phrase)
    local shown=M.shown
    if owner.phrase~=phrase or phrase and phrase.idle then return end
    local idle={mood="neutral",idle=true}
    if not shown or shown.phrase==phrase then
        M.shown={phrase=idle,at=os.time()}
        M.ai_exchange=nil
        for c in pairs(M.live)do if c~=owner then c.pending=true end end
    end
    owner.phrase=idle
    if owner.bubble then owner.bubble:setSpeech(nil)end
end
function M.prepare(facts,device)
    local Mood=require("moonflow_home.vendor.mood")
    local Reactions=require("moonflow_home.vendor.reactions")
    local Challenge=require("moonflow_home.vendor.challenge")
    return Store.afterPaint(function()
        local day=os.date("%Y-%m-%d")
        Mood.update(day,facts.stats_fresh and facts.today_secs or nil,facts.daily_goal_secs)
        Reactions.observe(day)
        if device and Settings.reactionsOn()then
            local ok,capacity,charging=pcall(function()
                local p=require("device"):getPowerDevice();return p:getCapacity(),p:isCharging()
            end)
            if ok then Reactions.observeDevice(capacity,charging==true)end
        end
        if facts.stats_fresh then
            local challenge=Challenge.read()
            if challenge and not challenge.credited then
                local next=Challenge.evaluated(challenge,facts)
                if next.done then
                    Mood.write(Mood.reward(Mood.read(),5));Challenge.write(Challenge.credited(next))
                    Reactions.record("challenge_done",{kind=next.kind})
                end
            end
            facts.challenge=Challenge.facts(Challenge.read(),facts,os.time(),math.random)
            local best=tonumber(Store:get("simpleui_critter_best_streak"))
            if best==nil or facts.longest_streak and facts.longest_streak>best then
                Store:setNoFlush("simpleui_critter_best_streak",facts.longest_streak or 0)
                if best and facts.streak>=3 and facts.streak>=facts.longest_streak then Store:setNoFlush("simpleui_critter_best_streak_day",day)end
            end
            facts.streak_record=Store:get("simpleui_critter_best_streak_day")==day
            facts.streak_milestone=({[7]=true,[14]=true,[30]=true,[50]=true,[100]=true,[365]=true})[facts.streak or 0]
        end
        return facts
    end)
end
function M.phrase(facts,force)
    return Store.afterPaint(function()
        local now=os.time();local last=M.shown
        if not force and last and last.phrase and last.phrase.idle then return last.phrase end
        local holding=last and last.sticky and now-last.at<1200
        if not force and holding then return last.phrase end
        if not force and last and last.facts==facts and now-last.at<1200 then return last.phrase end
        local Phrases=require("moonflow_home.vendor.phrases")
        local opts,signature=phraseOptions(Phrases)
        if not force and not holding and Settings.reactionsOn()then
            local Reactions=require("moonflow_home.vendor.reactions")
            local reaction=Reactions.peek()
            local line
            if reaction then
                local Mood=require("moonflow_home.vendor.mood")
                line=require("moonflow_home.vendor.reaction_lines").pick(reaction.kind,reaction.data,Mood.tier(Mood.read().score),Settings.pick())
            end
            if line then Reactions.take();M.shown={phrase=line,at=now,sticky=true};return line end
        end
        local token=(facts.streak_record or facts.streak_milestone)and(os.date("%Y-%m-%d")..":"..tostring(facts.streak))or nil
        local due=token and Store:get("simpleui_critter_celebrated")~=token
        if not force and last and now-last.at<1200 then
            if last.signature==signature and not due then
                local kept=Phrases.refresh(last.phrase,facts)
                if kept then M.shown.phrase,M.shown.facts=kept,facts;return kept end
            end
        end
        local phrase=Phrases.pick(facts,opts,due)
        if due and phrase and phrase.source and phrase.source.celebrate then Store:setNoFlush("simpleui_critter_celebrated",token)end
        M.shown={phrase=phrase,at=now,signature=signature,facts=facts}
        return phrase
    end)
end
function M.talk(owner,builtin)
    if not builtin and M.ai_exchange and owner.phrase and owner.phrase.text==M.ai_exchange.opener then
        return require("moonflow_home.reading_ai").show(owner,M.ai_exchange)
    end
    return Store.afterPaint(function()
        local facts=owner.facts or require("moonflow_home.facts").blank()
        local anchor=owner.bubble and owner.bubble.anchor
        if not anchor then
            local T=require("ui.themes");local screen=require("device").screen
            local t=T.current()
            local margin=T.px(t.space.md)
            anchor={x=margin,y=T.px(t.control.height+t.space.lg),w=screen:getWidth()-2*margin,
                h=T.px(2*t.control.height+t.space.lg)}
        end
        owner.dialogue_count=(owner.dialogue_count or 0)+1
        local turn=owner.dialogue_count%3
        local face=require("moonflow_home.fonts").face(false)
        return require("moonflow_home.vendor.talk").open{
            show_reading=turn==1,show_topics=turn==2,show_copilot=turn==0,
            owner=owner,
            anchor=anchor,critter_rect=owner.critter_rect,unit=owner.bubble and owner.bubble.unit or require("ui.themes").px(2),
            scale=owner.bubble and owner.bubble.scale or require("ui.themes").scale()/100,
            facts=facts,side=owner.panel and require("moonflow_home.options").get("critter_panel_side")or require("moonflow_home.options").get("critter_side"),
            style=Settings.bubbleStyle(),faces={message=face,message_bold=require("moonflow_home.options").get("critter_text_bold"),answer=face},
            library=require("moonflow_home.library").controller(owner.ctx),
            on_accept=function(offer)
                if not facts.stats_fresh then return end
                local Challenge=require("moonflow_home.vendor.challenge")
                local challenge=Challenge.accept(offer,facts,os.time(),Challenge.read())
                if challenge then Challenge.write(challenge);facts.challenge=Challenge.facts(challenge,facts,os.time(),math.random)end
            end,
            on_reply=function(reply)M.reply(reply,owner)end,
            on_ai=function()require("moonflow_home.reading_ai").request(owner,true)end,
            on_topics=function()
                local AI=require("moonflow_home.reading_ai")
                local show=require("moonflow_home.talk_window").open
                show{owner=owner,anchor=anchor,side=require("moonflow_home.options").get(owner.panel and "critter_panel_side"or "critter_side"),
                    critter_rect=owner.critter_rect,unit=owner.bubble and owner.bubble.unit or require("ui.themes").px(2),
                    scale=owner.bubble and owner.bubble.scale or require("ui.themes").scale()/100,
                    faces={message=face,message_bold=require("moonflow_home.options").get("critter_text_bold"),answer=face},
                    style=owner.bubble and owner.bubble.style or Settings.bubbleStyle(),opener="想聊点什么？",options={
                        {text="普通话题",on_pick=function()AI.request(owner,true,false,"normal")end},
                        {text="趣味话题",on_pick=function()AI.request(owner,true,false,"fun")end},
                    }}
            end,
            on_copilot=function()require("moonflow_home.copilot").open(owner.ctx,owner)end,
            on_other=function()M.phrase(facts,true);M.notify()end,
        }
    end)
end
return M
