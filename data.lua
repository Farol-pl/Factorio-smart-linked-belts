-- data.lua
-- Faza Data Stage (Uruchamiana raz przy starcie gry)
log("Ładowanie data.lua dla modu smart-linked-belts...")

-- Funkcja pomocnicza do tworzenia wszystkich poziomów (tierów) taśmociągów
local function create_smart_belt(prefix, original_belt_name)
    -- Sprawdzamy, czy wszystkie potrzebne prototypy istnieją, zanim zaczniemy
    local base_underground = data.raw["underground-belt"][original_belt_name]
    local base_item = data.raw["item"][original_belt_name]
    local base_recipe = data.raw["recipe"][original_belt_name]

    if not (base_underground and base_item and base_recipe) then
        log("Smart Linked Belts: Pomijam tworzenie dla '" .. original_belt_name .. "', ponieważ brakuje jednego z jego bazowych prototypów (encja, przedmiot lub receptura).")
        return -- Zatrzymujemy funkcję, jeśli czegoś brakuje
    end

    local entity_name = prefix .. "smart-linked-belt"

    -- 1. Kopiujemy encję i dopasowujemy jej prędkość oraz animację (kolor taśmy)
    local smart_belt = table.deepcopy(data.raw["linked-belt"]["linked-belt"])
    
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
    local smart_item = table.deepcopy(base_item)
    smart_item.name = entity_name
    smart_item.place_result = entity_name
    smart_item.order = "a[" .. entity_name .. "]"
    -- Dynamiczne generowanie zlokalizowanej nazwy i opisu
    -- Tworzy nazwę w stylu: "Inteligentny [Oryginalna nazwa przedmiotu]"
    smart_item.localised_name = {"", {"smart-linked-belts.smart-prefix"}, " ", base_item.localised_name or original_belt_name}
    smart_belt.localised_name = smart_item.localised_name
    smart_belt.localised_description = {"", {"smart-linked-belts.smart-description-prefix"}, " ", base_item.localised_name or original_belt_name}
    
    -- 3. Receptura (bazująca na oryginale + zielone obwody)
    local smart_recipe = table.deepcopy(base_recipe)
    smart_recipe.name = entity_name
    smart_recipe.result = nil
    smart_recipe.results = {{type = "item", name = entity_name, amount = 2}}
    smart_recipe.main_product = entity_name -- Aktualizujemy główny produkt, naprawiając błąd ładowania
    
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

-- Automatyczne generowanie dla WSZYSTKICH dostępnych taśmociągów podziemnych
for original_name, _ in pairs(data.raw["underground-belt"]) do
    -- Tworzymy unikalny prefix na podstawie nazwy oryginalnego taśmociągu
    -- Obsługuje różne konwencje nazewnictwa w modach (np. "fast-underground-belt", "high-speed-underground")
    local prefix = string.gsub(original_name, "underground.*", "")
    create_smart_belt(prefix, original_name)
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
