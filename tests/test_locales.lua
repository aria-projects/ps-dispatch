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

print(failures == 0 and 'locales ok' or (failures .. ' failures'))
os.exit(failures == 0 and 0 or 1)
