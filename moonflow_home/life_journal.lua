-- An original offline life simulation. State is plain data for Moon's backup.
local M={}
M.talents={
    {name="好奇心",desc="学识 +2",stats={2,0,0,0}},
    {name="耐力好",desc="体力 +2",stats={0,2,0,0}},
    {name="有一笔压岁钱",desc="积蓄 +2",stats={0,0,2,0}},
    {name="记得别人的名字",desc="人缘 +2",stats={0,0,0,2}},
    {name="会修东西",desc="学识 +1，积蓄 +1",stats={1,0,1,0}},
    {name="爱走远路",desc="体力 +1，人缘 +1",stats={0,1,0,1}},
    {name="会过日子",desc="体力 +1，积蓄 +1",stats={0,1,1,0}},
    {name="善于倾听",desc="学识 +1，人缘 +1",stats={1,0,0,1}},
}
M.attributes={"学识","体力","积蓄","人缘"}

-- age, prompt, and choices: text, resulting entry, four attribute changes,
-- optional requirement {attribute, minimum}.
local events={
    {8,"暑假第一天，街角修表铺和图书馆同时敞着门。你只有半天自由时间。",{
        {"去图书馆","管理员准你把一本厚词典带回家。",{2,0,0,0}},
        {"帮师傅整理零件","你把一袋螺丝按长度分好，赚到了第一笔零用钱。",{1,0,1,0}},
        {"喊同学去打球","傍晚散场时，你们约好下一周还来。",{0,1,0,1}},
    }},
    {13,"上学的旧桥封了。绕行很远，附近几家人正讨论一起修一条小路。",{
        {"画一张路线图","你画出一条经过菜地的近路，邻居把它钉在告示板上。",{2,0,0,1}},
        {"去清理路上的石块","一下午搬下来，路已经能过自行车了。",{0,2,0,1}},
        {"替邻居送货，攒车费","有人给了你一辆旧车，报酬比预想的好。",{0,0,2,0}},
    }},
    {18,"毕业时，你拿到一张去外地的车票。家里也有人愿意教你手艺。",{
        {"进城继续念书","你在宿舍窗台堆满旧课本，头一回独自过冬。",{3,0,-2,1},{3,2}},
        {"留下学一门手艺","你开始用自己挣的钱交电费。",{1,1,2,0}},
        {"和朋友结伴去找活","换了三趟车才到，朋友的朋友给你们腾了一间房。",{0,0,1,3}},
    }},
    {24,"一间临街小屋正在出租。房东愿意留三天，等你想清楚用它做什么。",{
        {"盘下一间修理铺","第一个客人拿来一台坏收音机，经你修好后，整条街都听见了乐声。",{1,0,3,1},{3,4}},
        {"办一个夜间读书小组","初次来的人不多，到第三个月已经坐不下了。",{2,0,-1,3}},
        {"先保住现在的工作","你把租金记在本子上，决定再攒一阵。",{0,1,2,0}},
    }},
    {31,"暴雨让运输停了两周，街坊都在想办法渡过这段日子。",{
        {"把手上的余钱借出去","几个月后，收借条的人没来，送新米的人倒来了好几拨。",{0,0,-2,3},{3,3}},
        {"组织大家一起跑腿","你给每条巷子排了班，自己的门也终于有人帮忙修了。",{0,2,0,2}},
        {"记录应急经验","雨停后，你把记录发给了下一条容易积水的街道。",{3,0,0,1}},
    }},
    {39,"老同学寄来一封信，问你要不要到河对岸一起做点新事。",{
        {"合办一间工作室","你负责手艺，朋友跑订单。第一年末拿到了真正的盈余。",{1,0,3,1},{4,5}},
        {"留在原地教新人","学生做成第一件东西时，你比自己做成还高兴。",{2,0,0,2}},
        {"放下业务，远足一趟","回来后你给自己定下一条规矩，每周留出一天给自己。",{0,3,-1,0}},
    }},
    {48,"街上的老地标准备拆除。社区问居民愿意留下些什么。",{
        {"访谈街坊，整理成册","最后一位受访者带来了几十年前的合照，你把它贴在封面里。",{3,0,0,1}},
        {"募集资金，迁走一部分","第一笔捐款来自一个早已搬走的邻居。",{0,1,-2,3},{3,4}},
        {"接手闲置的后院","你腾出一处可以坐着晒太阳的地方。",{0,2,1,1}},
    }},
    {57,"你可以少接一些活了。墙上的日历忽然空了好几格。",{
        {"把经验写给后来的人","你留下了一套谁都可以借走的手册。",{3,0,0,1}},
        {"照顾身体，定期散步","你给每段散步路线起了一个名字。",{0,3,0,1}},
        {"把闲下来的时间留给亲友","你家饭桌上最常出现的话是「下次也来」。",{0,0,1,3}},
    }},
    {66,"社区旧站改造征集方案。你希望它再开门时，门里有什么？",{
        {"一间可以借书的房间","后来有人拿着你的借书证样张去别的街区照着做。",{3,0,0,2}},
        {"一个大家用得起的工坊","第一批工具的标签上还留着你写的名字。",{0,0,3,1},{3,3}},
        {"一块每天可以去的绿地","有人在小径旁写了一张牌子，欢迎和他一起散步。",{0,3,0,1}},
    }},
    {76,"有人问你，怎样才算把日子过好了。你有一整个下午可以回答。",{
        {"把答案写在本子里","写到黄昏时，你把最后一页留给还没遇见的人。",{2,0,0,1}},
        {"带对方去走自己熟悉的路","你们走得很慢，每经过一处便讲一段往事。",{0,2,0,1}},
        {"请大家过来吃顿饭","那天没讲完的故事，被别人接了下去。",{0,0,0,3}},
    }},
}

local circumstances={
    {"你出生在一座临河的小城。家里没有多余的钱，但河堤总是免费开放。",2,3,1,2},
    {"你出生在一个车站附近的家庭，窗外每天都有不同方向的人经过。",2,1,3,2},
    {"你跟家人在一条山路尽头长大，邻居家离得远，来往却很勤。",1,2,2,3},
}

local alternatives={
    [4]={24,"有人在月台捡到一箱泡过水的书。车站愿意腾出一间小屋，看看还能救回多少。",{
        {"和管理员修补书页","你们把可读的书送给了常在月台等车的人。",{3,0,0,2}},
        {"买些材料，做一批书架","第一排书架立起来时，原本路过的人也动手帮忙。",{1,1,-2,2},{3,3}},
        {"回去完成手头的工作","几周后你带着攒下的钱买来一册新书。",{0,1,2,0}},
    }},
    [7]={48,"一列夜车就要停运了。有人提议在最后一站办一场告别会。",{
        {"记录最后一趟夜车","你收集了几页旅客写下的地名，日后有人把它们做成一张地图。",{3,0,0,2}},
        {"准备食物和热水","卖票员喝完最后一杯茶，给你留下了那天的末班车票。",{0,1,-1,3}},
        {"去一趟从未下车的小站","回来时你已经找到了下一次散步的路线。",{0,3,0,1}},
    }},
}

function M.offer(random)
    random=random or math.random
    local available={1,2,3,4,5,6,7,8}
    local picks={}
    for i=1,3 do picks[i]=table.remove(available,random(#available)) end
    return picks
end

function M.new(talent,random)
    assert(M.talents[talent],"invalid talent")
    random=random or math.random
    local start=circumstances[random(#circumstances)]
    local stats={}
    for i,bonus in ipairs(M.talents[talent].stats)do stats[i]=start[i+1]+bonus end
    local routes={random(2)==2,random(2)==2}
    return {version=1,turn=1,stats=stats,talent=talent,routes=routes,log={{age=0,text=start[1]}}}
end

function M.event(state)
    local branch=state.turn==4 and 1 or state.turn==7 and 2
    if branch and state.routes and state.routes[branch] then return alternatives[state.turn] end
    return events[state.turn]
end

function M.canChoose(state,choice)
    local need=choice[4]
    return not need or state.stats[need[1]]>=need[2]
end

function M.step(state,index)
    local event=M.event(state)
    local choice=event and event[3][index]
    if not choice or not M.canChoose(state,choice) then return false end
    for i,delta in ipairs(choice[3])do state.stats[i]=math.max(0,state.stats[i]+delta) end
    state.log[#state.log+1]={age=event[1],text=choice[2]}
    state.turn=state.turn+1
    return true
end

function M.ending(state)
    local strongest=1
    for i=2,#state.stats do if state.stats[i]>state.stats[strongest] then strongest=i end end
    return ({"留下手稿","山路上的常客","会开门的店","一直有人来访"})[strongest]
end

function M.valid(state)
    if type(state)~="table" or state.version~=1 or type(state.turn)~="number"
        or state.turn%1~=0 or state.turn<1 or state.turn>#events+1 or not M.talents[state.talent]
        or type(state.stats)~="table" or type(state.log)~="table" or #state.log~=state.turn then return false end
    if state.routes and type(state.routes)~="table" then return false end
    for i=1,#M.attributes do
        local n=state.stats[i]
        if type(n)~="number" or n%1~=0 or n<0 or n>64 then return false end
    end
    for _,entry in ipairs(state.log)do
        if type(entry)~="table" or type(entry.age)~="number" or type(entry.text)~="string" then return false end
    end
    return true
end

return M
