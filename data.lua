-- data.lua
-- Faza Data Stage (Uruchamiana raz przy starcie gry)
log("Ładowanie data.lua dla modu smart-linked-belts...")

-- Funkcja pomocnicza do tworzenia wszystkich poziomów (tierów) taśmociągów
local function create_smart_belt(prefix, original_belt_name)
    local entity_name = prefix .. "smart-linked-belt"

    -- 1. Kopiujemy encję i dopasowujemy jej prędkość oraz animację (kolor taśmy)
    local smart_belt = table.deepcopy(data.raw["linked-belt"]["linked-belt"])
    local base_underground = data.raw["underground-belt"][original_belt_name]
    
    smart_belt.name = entity_name
    smart_belt.minable = {mining_time = 0.1, result = entity_name}
    
    if base_underground then
        smart_belt.speed = base_underground.speed
        smart_belt.structure = table.deepcopy(base_underground.structure)
        -- Kopiujemy animację taśmy (żeby strzałki miały właściwy kolor tieru)
        if base_underground.belt_animation_set then
            smart_belt.belt_animation_set = table.deepcopy(base_underground.belt_animation_set)
        end
    end

    -- 2. Przedmiot w ekwipunku
    local smart_item = table.deepcopy(data.raw["item"][original_belt_name])
    smart_item.name = entity_name
    smart_item.place_result = entity_name
    smart_item.order = "a[" .. entity_name .. "]"
    
    -- 3. Receptura (bazująca na oryginale + zielone obwody)
    local smart_recipe = table.deepcopy(data.raw["recipe"][original_belt_name])
    smart_recipe.name = entity_name
    smart_recipe.result = nil
    smart_recipe.results = {{type = "item", name = entity_name, amount = 2}}
    
    -- Dodajemy zielone obwody do oryginalnej listy składników
    smart_recipe.ingredients = smart_recipe.ingredients or {}
    table.insert(smart_recipe.ingredients, {type = "item", name = "electronic-circuit", amount = 2})
    
    data:extend({smart_belt, smart_item, smart_recipe})
    
    -- 4. Przypinamy nową recepturę do technologii, która odblokowuje oryginalny taśmociąg
    for _, tech in pairs(data.raw.technology) do
        if tech.effects then
            local unlocks_original = false
            for _, effect in pairs(tech.effects) do
                if effect.type == "unlock-recipe" and effect.recipe == original_belt_name then
                    unlocks_original = true
                    break
                end
            end
            if unlocks_original then
                table.insert(tech.effects, {type = "unlock-recipe", recipe = entity_name})
            end
        end
    end
end

-- Generujemy 3 standardowe poziomy
create_smart_belt("", "underground-belt")
create_smart_belt("fast-", "fast-underground-belt")
create_smart_belt("express-", "express-underground-belt")

-- Obsługa Factorio 2.0 (jeśli istnieje turbo-taśmociąg, generujemy go)
if data.raw["underground-belt"]["turbo-underground-belt"] then
    create_smart_belt("turbo-", "turbo-underground-belt")
end

-- 4. Tworzymy własne zdarzenie dla kliknięcia myszą
local click_event = {
    type = "custom-input",
    name = "smart-belt-interact",
    key_sequence = "mouse-button-1",
    consuming = "none" -- Nie blokujemy normalnego klikania w grze!
}

-- Rejestrujemy wszystkie 3 nowe obiekty w silniku gry!
data:extend({click_event})
