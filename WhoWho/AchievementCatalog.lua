-- Achievement catalog: data only. Ids are the save schema: never rename or reuse one.
-- Row: id, section, art, title and line (English P.L keys), rule name, arg, target.
-- A pending row (step 17) has no rule and is never evaluated.
local P = WhowhoPreview
local C = {}
P.AchievementCatalog = C

local list, byId = {}, {}
C.list, C.byId = list, byId

-- Entry: {id, art, title, line, rule, arg, target, pending signal, veteran-only}.
local function section(name, entries)
    for _, e in ipairs(entries) do
        local row = {section=name, id=e[1], art=e[2], title=e[3], line=e[4],
            rule=e[5], arg=e[6], target=e[7], pending=e[8], veteran=e[9]}
        list[#list + 1] = row
        byId[row.id] = row
    end
end

section("whowho", {
    {"whowho.new-chapter", "general/whowho-1-0", "A New Chapter", "Use WhoWho 1.0.", "once", "load", 1},
    {"whowho.thanks", "general/thank-you", "Thanks for Sticking Around", "Used WhoWho before 1.0.", "once", "load", 1, nil, true},
    {"whowho.test-banner", "general/test-alert", "False Alarm", "Show the test banner in Settings.", "once", "testBanner", 1},
    {"whowho.test-sound", "general/test-sound", "Is This Thing On?", "Play the test sound in Settings.", "once", "testSound", 1},
    {"whowho.true-colors", "general/true-colors", "True Colors", "Change the WhoWho colors or theme in Settings.", "once", "palette", 1},
    {"whowho.whats-up-doc", "general/whats-up-doc", "What's Up, Doc?", "Open the Changelog to find out.", "once", "changelog", 1},
})
section("classes", {
    {"class.mage", "classe/mage", "Never Thirsty Again!", "Have a Mage friend.", "friendClass", "MAGE", 1},
    {"class.paladin", "classe/paladin", "No More Fear of the Dark!", "Have a Paladin friend.", "friendClass", "PALADIN", 1},
    {"class.rogue", "classe/rogue", "Now You See Me...", "Have a Rogue friend.", "friendClass", "ROGUE", 1},
    {"class.shaman", "classe/shaman", "A Shocking Friendship", "Have a Shaman friend.", "friendClass", "SHAMAN", 1},
    {"class.priest", "classe/priest", "Life Insurance", "Have a Priest friend.", "friendClass", "PRIEST", 1},
    {"class.warrior", "classe/warrior", "Do You Even Lift?", "Have a Warrior friend.", "friendClass", "WARRIOR", 1},
    {"class.druid", "classe/druid", "A Furry Good Friend", "Have a Druid friend.", "friendClass", "DRUID", 1},
    {"class.warlock", "classe/warlock", "Questionable Company", "Have a Warlock friend.", "friendClass", "WARLOCK", 1},
    {"class.hunter", "classe/hunt", "Two for the Price of One", "Have a Hunter friend.", "friendClass", "HUNTER", 1},
    {"class.reunion", "classe/class-reunion", "Class Reunion", "Have a friend of every class at the same time.", "friendClasses", nil, 9},
})
section("friends", {
    {"friend.hello-stranger", "friend/hello-stranger", "Hello, Stranger!", "Add your first friend.", "friendCount", nil, 1},
    {"friend.small-world", "friend/small-world", "Small World", "Meet a friend again in another zone.", "friendMoved", nil, 1},
    {"friend.fellowship", "friend/fellowship", "The Fellowship", "Form a full group of friends.", "once", "friendGroup", 1},
    {"friend.booked-solid", "friend/booked-solid", "Booked Solid", "Have 25 friends.", "friendCount", nil, 25},
    {"friend.around-azeroth", "friend/around-azeroth", "Around Azeroth", "Meet friends in 5 different zones.", "friendZone", nil, 5},
    {"friend.what-are-the-odds", "friend/what-are-the-odds", "What Are the Odds?", "Meet the same friend in three zones on the same calendar day.", "friendDay", nil, 1},
    {"friend.tank", "friend/tank", "Decoy for Rent", "Have a Tank friend.", "friendRole", "TANK", 1},
    {"friend.healer", "friend/heal", "Never Sick Again", "Have a Healer friend.", "friendRole", "HEALER", 1},
    {"friend.dps", "friend/dps", "Pulls Before the Tank", "Have a DPS friend.", "friendRole", "DAMAGER", 1},
    {"friend.trinity", "friend/role-trinity", "The Holy Trinity", "Have a Tank, a Healer and a DPS friend at the same time.", "friendRoles", nil, 3},
})
section("blacklist", {
    {"blacklist.taking-names", "blacklist/list-start", "Taking Names", "Add your first Blacklist entry.", "blacklistCount", nil, 1},
    {"blacklist.little-black-book", "blacklist/little-black-book", "Little Black Book", "Have 10 Blacklist entries.", "blacklistCount", nil, 10},
    {"blacklist.not-you-again", "blacklist/not-you-again", "Not You Again!", "Meet a blacklisted player again, at least 45 min after the last time.", "metAgain", "personal", 1},
    {"blacklist.guild-remembers", "blacklist/not-you-again", "The Guild Remembers", "Meet a player from your Guild Blacklist again, at least 45 min after the last time.", "metAgain", "guild", 1},
    {"blacklist.everywhere", "blacklist/around-azeroth", "They're Everywhere!", "See, target or hover blacklisted players in 5 different zones.", "zone", "personal", 5},
    {"blacklist.most-wanted", "blacklist/around-azeroth", "Most Wanted", "See, target or hover Guild Blacklist players in 5 different zones.", "zone", "guild", 5},
    {"blacklist.nothing-personal", "blacklist/nothing-personal", "Nothing Personal", "Duel a blacklisted player.", nil, nil, 1, "duels"},
    {"blacklist.forgive", "blacklist/forgive-and-forget", "Forgive and Forget", "Remove a player from your Blacklist.", "once", "blacklistRemoved", 1},
    {"blacklist.complicated", "blacklist/non-eternal-friendship", "It's Complicated", "Blacklist a former friend.", "formerFriend", nil, 1},
    {"blacklist.fool-me-twice", "blacklist/unforgiveness", "Fool Me Twice", "Blacklist again a player you had removed.", "blacklistedAgain", nil, 1},
})
