-- settings.lua

-- Domyślne zasięgi dla znanych poziomów taśmociągów. 0 oznacza nieskończoność.
local default_ranges = {
    ["underground-belt"] = 50,
    ["fast-underground-belt"] = 100,
    ["express-underground-belt"] = 200,
    ["turbo-underground-belt"] = 500,
    ["advanced-underground-belt"] = 1000,
    ["elite-underground-belt"] = 2000,
    ["ultimate-underground-belt"] = 0
}

local settings_to_add = {}

-- W fazie wczytywania ustawień (settings.lua) nie ma jeszcze dostępu do encji z gry (data.raw["underground-belt"] jest nil).
-- Iterujemy po zdefiniowanej wyżej liście znanych taśmociągów.
for original_name, range in pairs(default_ranges) do
    local setting_name = "smart-belts-max-distance-" .. original_name
    
    table.insert(settings_to_add, {
        type = "int-setting",
        name = setting_name,
        setting_type = "runtime-global",
        default_value = range,
        min_value = 0,
        order = "slb-a-" .. original_name,
        localised_name = {"", {"mod-setting-name.smart-linked-belts-max-distance-per-tier"}, " (", {"?", {"entity-name." .. original_name}, {"item-name." .. original_name}, original_name}, ")"},
        localised_description = {"mod-setting-description.smart-linked-belts-max-distance-per-tier"}
    })
end

data:extend(settings_to_add)