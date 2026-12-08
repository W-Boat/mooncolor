local M={}
local pairsByOpen={['“']='”',['「']='」',['『']='』',['«']='»',['"']='"'}
local marker='<span class="moonflow-dialogue" style="background-color: #eef1f4; color: #1e2630;">'
local decode=require("utils.text").xmlDecode

local function ranges(text)
    local found,pos={},1
    local opening,closing
    while pos<=#text do
        local first=text:find('["&\194\226\227]',pos)
        if not first then break end
        local token=text:sub(first,first)
        local last=first
        if token=='&' then
            local _,finish,entity=text:find('^(&[%w#]+;)',first)
            if entity then token=decode(entity);last=finish end
        elseif token~='"' then
            local _,finish= text:find('^[\194\226\227][\128-\191]+',first)
            if finish then last=finish;token=text:sub(first,last)end
        end
        if token==closing then
            if first>opening.last+1 and first-opening.first<=4096 and text:find("[^%s]",opening.last+1)<first then
                found[#found+1]={first=opening.first,last=last}
            end
            opening,closing=nil,nil
        elseif not closing and pairsByOpen[token] then
            opening,closing={first=first,last=last},pairsByOpen[token]
        end
        pos=last+1
    end
    return found
end

function M.wrap(text)
    local found=ranges(text)
    if #found==0 then return text,0 end
    local parts,pos={},1
    for _,range in ipairs(found)do
        parts[#parts+1]=text:sub(pos,range.first-1)
        parts[#parts+1]=marker..text:sub(range.first,range.last).."</span>"
        pos=range.last+1
    end
    parts[#parts+1]=text:sub(pos)
    return table.concat(parts),#found
end

function M.inline(html)
    if html:find('moonflow-dialogue',1,true) then return html,0 end
    if not html:find('["&\194\226\227]') then return html,0 end
    if not html:find("<",1,true)then return M.wrap(html) end
    local nodes,texts,offset,pos={},{},0,1
    while pos<=#html do
        local tag=html:find("<",pos,true)
        local text=html:sub(pos,tag and tag-1)
        if text~="" then
            nodes[#nodes+1]={text=text,first=offset+1,last=offset+#text}
            texts[#texts+1]=text
            offset=offset+#text
        end
        if not tag then break end
        local close=tag+1
        local quote
        while close<=#html do
            local char=html:sub(close,close)
            if quote then
                if char==quote then quote=nil end
            elseif char=="'" or char=='"' then quote=char
            elseif char==">" then break end
            close=close+1
        end
        if close>#html then return html,0 end
        nodes[#nodes+1]={text=html:sub(tag,close)}
        pos=close+1
    end
    local found=ranges(table.concat(texts))
    if #found==0 then return html,0 end
    local parts,index={},1
    for _,node in ipairs(nodes)do
        local range=found[index]
        if not node.first or not range or node.last<range.first then parts[#parts+1]=node.text
        else
            local cursor=node.first
            while range and range.first<=node.last do
                local first=math.max(node.first,range.first)
                local last=math.min(node.last,range.last)
                parts[#parts+1]=node.text:sub(cursor-node.first+1,first-node.first)
                parts[#parts+1]=marker..node.text:sub(first-node.first+1,last-node.first+1).."</span>"
                cursor=last+1
                if last<range.last then break end
                index=index+1
                range=found[index]
            end
            parts[#parts+1]=node.text:sub(cursor-node.first+1)
        end
    end
    return table.concat(parts),#found
end

return M
