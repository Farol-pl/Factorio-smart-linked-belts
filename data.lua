-- data.lua
-- Faza Data Stage (Uruchamiana raz przy starcie gry)
log("Ładowanie data.lua dla modu smart-linked-belts...")

-- Funkcja pomocnicza do tworzenia wszystkich poziomów (tierów) taśmociągów
local function create_smart_belt(prefix, original_belt_name)
    local base_underground = data.raw["underground-belt"][original_belt_name]
    local base_item = data.raw["item"][original_belt_name]
    
    -- Szukamy prawdziwej receptury (często w Space Age przepisy mają inną nazwę)
    local base_recipe_name = original_belt_name
    local base_recipe = data.raw["recipe"][base_recipe_name]
    
    if not base_recipe then
        for r_name, r in pairs(data.raw.recipe) do
            if r.result == original_belt_name then
                base_recipe = r
                base_recipe_name = r_name
                break
            elseif r.results then
                for _, res in pairs(r.results) do
                    if (res.name == original_belt_name or res[1] == original_belt_name) then
                        base_recipe = r
                        base_recipe_name = r_name
                        break
                    end
                end
            end
            if base_recipe then break end
        end
    end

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
    smart_item.subgroup = base_item.subgroup or "belt"
    smart_item.order = "z-smart-" .. (base_item.order or entity_name) -- NAPRAWA: Grupuje wszystkie inteligentne taśmociągi razem w poprawnej kolejności
    -- Dynamiczne generowanie zlokalizowanej nazwy i opisu
    -- Tworzy nazwę w stylu: "Inteligentny [Oryginalna nazwa przedmiotu]"
    smart_item.localised_name = {"", {"smart-linked-belts.smart-prefix"}, " ", base_item.localised_name or original_belt_name}
    smart_belt.localised_name = smart_item.localised_name
    smart_belt.localised_description = {"", {"smart-linked-belts.smart-description-prefix"}, " ", base_item.localised_name or original_belt_name}
    
    data:extend({smart_belt, smart_item})

    local created_recipes = {}

    -- 3A. Tworzymy recepturę dla zwykłych automatów (dla WSZYSTKICH tierów, w tym Turbo)
    local smart_recipe_asm = table.deepcopy(base_recipe)
    smart_recipe_asm.name = entity_name
    smart_recipe_asm.result = nil
    smart_recipe_asm.results = {{type = "item", name = entity_name, amount = 2}}
    smart_recipe_asm.main_product = entity_name
    smart_recipe_asm.localised_name = smart_item.localised_name -- NAPRAWA: Zapewnia poprawną nazwę w grze
    
    -- NAPRAWA DUPLIKATÓW W ODLEWNI ORAZ BŁĘDU Z PŁYNAMI:
    -- Taśmociągi Turbo mają domyślnie kategorię "pressing", co powoduje duplikaty.
    if smart_recipe_asm.category == "pressing" or smart_recipe_asm.category == "metallurgy" then
        local has_fluid = false
        if smart_recipe_asm.ingredients then
            for _, ing in pairs(smart_recipe_asm.ingredients) do
                if ing.type == "fluid" then
                    has_fluid = true
                    break
                end
            end
        end
        -- Jeśli receptura wymaga płynu (np. smar), musi trafić do "crafting-with-fluid"
        smart_recipe_asm.category = has_fluid and "crafting-with-fluid" or "crafting"
    end
    
    smart_recipe_asm.ingredients = smart_recipe_asm.ingredients or {}
    -- Standardowa ilość zielonych płytek dla zwykłych automatów montażowych
    table.insert(smart_recipe_asm.ingredients, {type = "item", name = "electronic-circuit", amount = 2})
    
    data:extend({smart_recipe_asm})
    table.insert(created_recipes, smart_recipe_asm.name)

    -- 3B. Tworzymy recepturę dla Odlewni (Foundry)
    local smart_recipe_foundry = table.deepcopy(base_recipe)
    smart_recipe_foundry.name = entity_name .. "-foundry"
    smart_recipe_foundry.result = nil
    smart_recipe_foundry.results = {{type = "item", name = entity_name, amount = 2}}
    smart_recipe_foundry.main_product = entity_name
    smart_recipe_foundry.localised_name = smart_item.localised_name -- NAPRAWA: Brak "Unknown recipe name..."
    
    smart_recipe_foundry.category = "metallurgy"
    smart_recipe_foundry.hide_from_player_crafting = true -- NAPRAWA: Ukrywa duplikat w osobistym menu 'E' u gracza
    smart_recipe_foundry.ingredients = smart_recipe_foundry.ingredients or {}
    -- Taśmociągi produkowane w Odlewni wymagają większej ilości zielonych płytek
    table.insert(smart_recipe_foundry.ingredients, {type = "item", name = "electronic-circuit", amount = 10})
    
    data:extend({smart_recipe_foundry})
    table.insert(created_recipes, smart_recipe_foundry.name)
    
    -- 4. Przypinamy nowo utworzone receptury do technologii
    for _, tech in pairs(data.raw.technology) do
        if tech.effects then
            local unlocks_original = false
            for _, effect in pairs(tech.effects) do
                if effect.type == "unlock-recipe" and effect.recipe == base_recipe_name then
                    unlocks_original = true
                    break
                end
            end
            if unlocks_original then
                for _, new_rec in pairs(created_recipes) do
                    table.insert(tech.effects, {type = "unlock-recipe", recipe = new_rec})
                end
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
