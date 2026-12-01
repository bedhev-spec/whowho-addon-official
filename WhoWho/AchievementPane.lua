-- Achievements page: title with the earned count. Reads the catalog and the engine; writes nothing.
local P=WhowhoPreview
local L=P.L
local C=P.colors
local Catalog,Engine=P.AchievementCatalog,P.Achievements
local inset=24

-- Catalog rows the page shows: a pending row waits on a signal and is hidden and never counted.
local function visibleRows()
    local rows={}
    for _,row in ipairs(Catalog.list) do
        if not row.pending then rows[#rows+1]=row end
    end
    return rows
end

local function earnedIn(rows)
    local n=0
    for _,row in ipairs(rows) do
        if Engine.state(row.id)=="earned" then n=n+1 end
    end
    return n
end

function P.CreateAchievementPane(parent)
    local pane=CreateFrame("Frame",nil,parent)
    P.Paint(pane,C.panel)
    pane.header=P.PageHeader(pane,66)
    local title=P.Label(pane,L("Achievements"),"page")
    pane.title=title
    title:SetPoint("TOPLEFT",inset,-15); title:SetHeight(36); title:SetJustifyV("MIDDLE")
    local count=P.Label(pane,"","small",C.muted)
    pane.count=count
    count:SetHeight(36); count:SetJustifyV("MIDDLE"); count:SetWordWrap(false)
    count:SetPoint("LEFT",title,"RIGHT",16,0)
    local rows=visibleRows()

    -- Repaints from the engine; step 16 calls it on an unlock.
    function pane:Refresh()
        count:SetText(L("%d of %d earned",earnedIn(rows),#rows))
    end
    function pane:Arrange() end
    pane:SetScript("OnShow",function(self) self:Refresh() end)
    return pane
end
