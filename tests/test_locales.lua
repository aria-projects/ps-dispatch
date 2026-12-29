-- Every locale we ship must have the same keys and placeholders as en.json.
-- Run from the resource root: lua5.4 tests/test_locales.lua

local function load(name)
    local file = assert(io.open(('locales/%s.json'):format(name), 'r'))
    local text = file:read('a')
    file:close()

    local entries = {}
    for key, value in text:gmatch('"([%w_]+)"%s*:%s*"(.-)"%s*[,\n}]') do
        local _, placeholders = value:gsub('%%s', '')
        entries[key] = placeholders
    end
    return entries
end

local en, ja = load('en'), load('ja')
local failures = 0

local function fail(message)
    failures = failures + 1
    print('FAIL ' .. message)
end

for key, placeholders in pairs(en) do
    if ja[key] == nil then
        fail('ja.json is missing ' .. key)
    elseif ja[key] ~= placeholders then
        fail('placeholder count differs for ' .. key)
    end
end
for key in pairs(ja) do
    if en[key] == nil then fail('ja.json has an unknown key ' .. key) end
end
for _, key in ipairs({ 'call_full', 'monitor_on', 'monitor_off', 'ui_respond', 'ui_complete' }) do
    if en[key] == nil then fail('en.json is missing ' .. key) end
end

local function read(path)
    local file = assert(io.open(path, 'r'))
    local text = file:read('a')
    file:close()
    return (text:gsub('\r', ''))
end

-- Upstream writes these in English. Players can reach each one, so they must come
-- from locales/. (Screens that are hidden with a backend are not listed.)
local HARD_CODED = {
    ['ui/src/components/CallRow.svelte'] = { 'title="Enlarge map"' },
    ['ui/src/components/Menu.svelte'] = {
        '>Map Thumbnails<', '>Scene preview on alerts and expanded calls<', '>Scroll to zoom<',
        'title="Close"', 'title="Zoom in"', 'title="Zoom out"',
    },
    ['ui/src/components/PlateRow.svelte'] = {
        "'Copied'", "'Copy plate'", "'Unknown vehicle'", "'Could not request backup'",
        'Backup requested', 'Confirm — alert all units', 'Request backup\n', ' Dismiss\n',
    },
    ['client/main.lua'] = {
        "'Set waypoint to last call location'", "'Open Dispatch Menu'",
        "'Dispatch settings reset", "'Alerts are muted",
    },
    ['client/alerts.lua'] = { '"Command on cooldown"' },
    ['client/utils.lua'] = { "'You need a communications device" },
    ['server/main.lua'] = {
        "'Send a message to 911'", "'Send an anonymous message to 911'",
        "'Send a message to 311'", "'Send an anonymous message to 311'",
        "'911 Message'", "'311 Message'",
    },
}
for path, phrases in pairs(HARD_CODED) do
    local source = read(path)
    for _, phrase in ipairs(phrases) do
        if source:find(phrase, 1, true) then fail(path .. ' hard-codes ' .. (phrase:gsub('\n', ''))) end
    end
end

-- timeAgo() needs the translator; without it the row throws while drawing
for _, name in ipairs({ 'CallRow', 'Main', 'PlateRow' }) do
    local path = 'ui/src/components/' .. name .. '.svelte'
    for args in read(path):gmatch('{timeAgo%(([^)]*)%)') do
        if not args:find(',') then fail(path .. ' calls timeAgo without a translator: ' .. args) end
    end
end

-- Every key the screens and scripts ask for exists
for _, path in ipairs({
    'ui/src/components/CallRow.svelte', 'ui/src/components/Main.svelte', 'ui/src/components/Menu.svelte',
    'ui/src/components/PlateRow.svelte', 'client/main.lua', 'client/alerts.lua', 'client/utils.lua', 'server/main.lua',
}) do
    local source = read(path)
    for _, pattern in ipairs({ "%$t%('([%w_]+)'", "translate%('([%w_]+)'", "locale%('([%w_]+)'%)" }) do
        for key in source:gmatch(pattern) do
            if en[key] == nil then fail(path .. ' uses a missing key ' .. key) end
        end
    end
end

-- aria_locale switches the language after start: the screens must be told again
if not read('client/main.lua'):find("AddEventHandler('ox_lib:setLocale'", 1, true) then
    fail('client/main.lua does not resend the screen text when the language changes')
end

print(failures == 0 and 'locales ok' or (failures .. ' failures'))
os.exit(failures == 0 and 0 or 1)
