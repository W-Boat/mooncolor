local Rules={}
local _=require("moonflow_home.l10n")

Rules.choices={
    {value="auto",text=_("月读自动识别"),icon="auto_awesome"},
    {value="headings",text=_("卷章标题"),icon="format_list_numbered"},
    {value="numbered",text=_("卷章与编号标题"),icon="numbers"},
    {value="continuous",text=_("连续正文"),icon="article"},
}

local numbers="零〇一二三四五六七八九十百千万萬两兩壹贰貳叁參肆伍陆陸柒捌玖拾佰仟"
local specials={"序章","楔子","引子","前言","后记","後記","终章","終章","尾声","尾聲","番外","附录","附錄"}
local marks={["卷"]=1,["部"]=1,["集"]=1,["章"]=2,["节"]=2,["節"]=2,["回"]=2,["篇"]=2,["話"]=2,["话"]=2}
local heading_patterns={}
for unit,level in pairs(marks)do heading_patterns[unit]={pattern="^第%s*(.-)%s*"..unit.."(.*)$",level=level}end

local function numberToken(value)
    if value=="" or #value>36 then return false end
    for char in value:gmatch("[%z\1-\127\194-\244][\128-\191]*")do
        if not (char:match("^%d$") or numbers:find(char,1,true))then return false end
    end
    return true
end

local function trim(line)
    return (line:gsub("^%s+",""):gsub("　"," "):match("^%s*(.-)%s*$"))
end

function Rules.heading(line,mode)
    if mode=="continuous"or #line>240 then return end
    line=trim(line)
    if line=="" or line:find("[!?;]") or line:find("。",1,true)
        or line:find("！",1,true) or line:find("？",1,true)then return end
    if line:sub(1,3)=="第"then
        -- The title unit follows the complete number, including multi-digit Chinese numbers.
        for unit,rule in pairs(heading_patterns)do
            local number,suffix=line:match(rule.pattern)
            local depth=rule.level
            if number and numberToken(number) and not (unit=="部" and suffix:match("^门"))
                and (depth==2 or suffix=="" or suffix:match("^[%s:.-]") or suffix:sub(1,3)=="：")then
                return line,depth
            end
        end
    end
    local volume=line:match("^卷%s*(%S+)")
    if volume then
        volume=volume:match("^(.-)：") or volume:match("^(.-):") or volume
        if numberToken(volume)then return line,1 end
    end
    if line=="上卷" or line=="中卷" or line=="下卷"then return line,1 end
    local english,token=line:lower():match("^(%a+)%s+([%w]+)")
    if (english=="chapter" or english=="section" or english=="volume" or english=="part")
        and (token:match("^%d+$") or token:match("^[ivxlcdm]+$"))then
        return line,(english=="volume" or english=="part")and 1 or 2
    end
    for _,name in ipairs(specials)do
        local tail=line:sub(#name+1)
        if line:sub(1,#name)==name and (tail=="" or tail:match("^[%s:.-]")
            or tail:sub(1,3)=="：" or numberToken(tail))then return line,2 end
    end
    if mode=="numbered"then
        local label,tail=line:match("^(.-)．%s*(.+)$")
        if not label then label,tail=line:match("^(.-)、%s*(.+)$")end
        if not label then label,tail=line:match("^(.-)%.%s+(.+)$")end
        if not label then label,tail=line:match("^（(.-)）%s*(.*)$")end
        if not label then label,tail=line:match("^%((.-)%)%s*(.*)$")end
        if label and #label<=12 and #tail<=100 and numberToken(label)
            and not (label:match("^%d+$") and #label>=4)then return line,2 end
    end
end

-- Never split UTF-8 mid-character, even if the original is one long line.
local function boundary(text,start,limit)
    local last=math.min(#text,start+limit-1)
    while last<#text and text:byte(last+1)>=128 and text:byte(last+1)<=191 do last=last-1 end
    return last
end

function Rules.parse(text,opts,mode,progress)
    local Text=require("utils.text")
    local title=opts.title
    if type(title)~="string" or title==""then
        title=(opts.source or ""):match("([^/\\]+)%.%w+$")or _("未命名")
    end
    local chapters,body,bytes={}, {},0
    local heading,depth,first,have_volume,explicit=title,1,true,false,false
    local limit=64*1024
    local function flush()
        if #body==0 and not first then return end
        local label=first and "<h1>"..Text.xmlEscape(heading).."</h1>\n" or ""
        chapters[#chapters+1]={title=heading,html=label..table.concat(body,"\n"),toc=first,depth=depth}
        body,bytes,first={},0,false
    end
    text=Text.stripBom(Text.normalizeNewlines(text))
    local scanned,next_report=0,64*1024
    for line in (text.."\n"):gmatch("([^\n]*)\n")do
        scanned=scanned+#line+1
        if progress and scanned>=next_report then
            progress(math.min(scanned,#text),#text)
            next_report=scanned+64*1024
        end
        local name,level=Rules.heading(line,mode)
        if name then
            if #body>0 or explicit or not first then flush()end
            have_volume=have_volume or level==1
            heading,depth,first=name,have_volume and level or 1,true
            explicit=true
        elseif line:find("%S")then
            local start=1
            while start<=#line do
                if bytes+math.min(#line-start+1,limit)>limit then flush()end
                local last=boundary(line,start,limit)
                body[#body+1]="<p>"..Text.xmlEscape(line:sub(start,last)).."</p>"
                bytes=bytes+last-start+1
                start=last+1
            end
        end
    end
    flush()
    if progress then progress(#text,#text)end
    return {title=title,author=opts.author,chapters=chapters}
end

return Rules
