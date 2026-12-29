-- Shared shell bounds and roster rhythm. Component-only offsets stay local.
local D = {
    windowWidth=1260, windowHeight=720, minimumWidth=472, viewportMargin=24,
    headerHeight=72, paneHeight=608, navTop=32,
    wideNavWidth=184, compactNavWidth=80, wideDetailWidth=378, intermediateDetailWidth=300,
    switchTop=20, switchHeight=26, -- Encounters Blacklist/Group switch: in the title band, centred on the 36 px title row (15 to 51)
    underTitle=80, guildSwitchMin=680, -- Guild views: top of what stands under the title; narrower lists put the switch there
    rowHeight=56, frameInset=6, -- flush with the inner edge of the 6 px rim; the rim is drawn above and its chamfer covers the band corners
    -- A detail name or prompt stands in a band: its height (0: none, panes keep their own places), its top under a stacked
    -- or a docked pane's top, and the room added under the name.
    headBand=0, headTop=0, headTopDocked=0, headGap=0,
    rowGap=0, -- space under each achievement row
    cellPad=0, -- room above and below the text of a Settings cell (toggle and choice rows)
    -- Tops of the two lines of a roster row and of a group row with a "joined in" line, under the row's top.
    rowNameTop=9, rowNoteTop=32, joinedNameTop=7, joinedLateTop=29,
}
WhowhoPreview.LayoutMetrics = D
-- Top of the footer line and of the refresh status that takes its place.
function D.footerTop() return D.windowHeight-31 end
function D.headStart(docked) return docked and D.headTopDocked or D.headTop end
-- Space above a first line of this height, so that it centres in the band.
function D.headRoom(lineHeight) return (D.headBand-lineHeight)/2 end
-- Top of a head's first line: centred in its band (shift: what the page puts above it), else the pane's own place.
function D.headAt(docked,lineHeight,plain,shift)
    if D.headBand>0 then return D.headStart(docked)+(shift or 0)+D.headRoom(lineHeight) end
    return plain
end
