-- control.lua
-- Faza Runtime Stage (Działa nieprzerwanie w trakcie gry)

-- Pomocnicza funkcja do pobierania kanału
local function get_or_create_channel(name)
    storage.channels = storage.channels or {}
    if not storage.channels[name] then
        storage.channels[name] = {input = nil, output = nil}
    end
    return storage.channels[name]
end

-- Kodowanie kanału (łączenie sygnału i tekstu w jeden unikalny klucz)
local function encode_channel(entity_name, signal, text)
    local sig_str = "none:none"
    if signal then
        local s_type = signal.type or "item" -- Zabezpieczenie dla Factorio 2.0
        sig_str = s_type .. ":" .. signal.name
    end
    -- Dodajemy nazwę encji (tier), by całkowicie oddzielić od siebie różne kolory taśmociągów
    return entity_name .. "|" .. sig_str .. "|" .. (text or "")
end

-- Dekodowanie kanału (rozbijanie klucza z powrotem na obiekt ikony i tekst)
local function decode_channel(channel_id)
    if not channel_id or channel_id == "" then return nil, "" end
    
    -- Rozbijamy na 4 elementy: tier, typ_sygnału, nazwa_sygnału, tekst
    local entity_name, sig_type, sig_name, text = string.match(channel_id, "^(.-)|(.-):(.-)|(.*)$")
    
    if not entity_name then -- Kompatybilność wsteczna, gdybyś miał zapisane stare kanały
        sig_type, sig_name, text = string.match(channel_id, "^(.-):(.-)|(.*)$")
    end
    
    local signal = nil
    if sig_type and sig_type ~= "none" then
        signal = {type = sig_type, name = sig_name}
    end
    return signal, text or ""
end

-- Generowanie wizualnego tekstu (Rich Text) pokazującego ikonkę przedmiotu w locie
local function get_rich_text(signal, text)
    local prefix = ""
    if signal then 
        local s_type = signal.type or "item"
        prefix = "[" .. s_type .. "=" .. signal.name .. "] " 
    end
    return prefix .. (text or "")
end

-- Funkcja rysująca linię połączenia pomiędzy taśmociągami
local function update_hover_render(player)
    storage.hover_renders = storage.hover_renders or {}
    
    -- Zawsze usuwamy starą linię
    local old_render = storage.hover_renders[player.index]
    if old_render then
        if type(old_render) == "number" then
            rendering.destroy(old_render) -- Kompatybilność z Factorio 1.1
        elseif old_render.valid then
            old_render.destroy() -- Factorio 2.0
        end
        storage.hover_renders[player.index] = nil
    end

    -- Sprawdzamy czy gracz ma włączony tryb ALT (kompatybilność z Factorio 2.0 oraz 1.1)
    local is_alt_mode = false
    if player.game_view_settings then
        is_alt_mode = player.game_view_settings.show_entity_info
    else
        is_alt_mode = player.show_entity_info
    end
    if not is_alt_mode then return end

    local entity = player.selected
    if not (entity and entity.valid and string.find(entity.name, "smart%-linked%-belt")) then return end

    -- Szukamy partnera
    storage.channels = storage.channels or {}
    for ch_name, ch_data in pairs(storage.channels) do
        if ch_data.input == entity or ch_data.output == entity then
            local partner = (ch_data.input == entity) and ch_data.output or ch_data.input
            
            -- Rysujemy linię tylko jeśli cel istnieje i jest na tej samej planecie
            if partner and partner.valid and partner.surface == entity.surface then
                local render_id = rendering.draw_line{
                    color = {r = 0, g = 1, b = 0, a = 0.4}, -- Półprzezroczysty zielony
                    width = 4,
                    from = entity,
                    to = partner,
                    surface = entity.surface,
                    draw_on_ground = true,
                    players = {player} -- Linia widoczna tylko dla tego gracza
                }
                storage.hover_renders[player.index] = render_id
            end
            break
        end
    end
end

local name_to_original_map = nil

-- Funkcja do odnajdywania oryginalnej nazwy taśmociągu na podstawie wersji "smart"
local function get_original_belt_name(smart_belt_name)
    -- Budujemy mapę tylko raz podczas działania gry
    if not name_to_original_map then
        name_to_original_map = {}
        -- W Factorio 2.0 dostęp do prototypów z poziomu control.lua odbywa się przez 'prototypes'
        for name, prototype in pairs(prototypes.entity) do
            if prototype.type == "underground-belt" then
                local prefix = string.gsub(name, "underground.*", "")
                local mapped_name = prefix .. "smart-linked-belt"
                name_to_original_map[mapped_name] = name
            end
        end
    end
    return name_to_original_map[smart_belt_name]
end

-- Inicjalizacja przy starcie
script.on_init(function()
    storage.channels = {}
    storage.gui_opened = {}
    storage.hover_renders = {}
end)

-- NOWOŚĆ: Automatyczne odblokowanie nowych receptur (np. dla Odlewni) na istniejących zapisach gry
script.on_configuration_changed(function(event)
    for _, force in pairs(game.forces) do
        -- Ta funkcja ponownie aktywuje efekty zbadanych już technologii, odblokowując nowo dodane receptury
        force.reset_technology_effects()
    end
end)

-- NOWOŚĆ: Wyświetlanie informacji po najechaniu myszą (Hover)
script.on_event(defines.events.on_selected_entity_changed, function(event)
    local player = game.get_player(event.player_index)
    
    -- Zawsze czyścimy stare okienko informacyjne, jeśli gracz zjechał myszką
    if player.gui.left.smart_belt_hover then
        player.gui.left.smart_belt_hover.destroy()
    end

    local entity = player.selected
    if entity and entity.valid and string.find(entity.name, "smart%-linked%-belt") then
        local current_channel = nil
        local current_type = nil

        storage.channels = storage.channels or {}
        for ch_name, ch_data in pairs(storage.channels) do
            if ch_data.input == entity then current_channel = ch_name; current_type = "input"; break end
            if ch_data.output == entity then current_channel = ch_name; current_type = "output"; break end
        end

        -- Jeśli taśmociąg ma ustawiony kanał, pokazujemy zgrabne okienko informacyjne
        if current_channel then
            local sig, txt = decode_channel(current_channel)
            local rich_text = get_rich_text(sig, txt)
            local type_loc = current_type == "input" and {"smart-linked-belts.input"} or {"smart-linked-belts.output"}
            
            local frame = player.gui.left.add{type = "frame", name = "smart_belt_hover", direction = "vertical", style = "tooltip_frame"}
            frame.style.margin = {10, 0, 0, 10}
            frame.add{type = "label", caption = {"", {"smart-linked-belts.belt-type"}, " ", type_loc}}
            frame.add{type = "label", caption = {"", {"smart-linked-belts.channel-setup"}, " ", rich_text}}
        end
    end

    -- Aktualizacja narysowanej linii (rysowanie nowej lub usunięcie)
    update_hover_render(player)
end)

-- NOWOŚĆ: Reakcja na włączenie/wyłączenie trybu ALT klawiszem
script.on_event(defines.events.on_player_toggled_alt_mode, function(event)
    local player = game.get_player(event.player_index)
    update_hover_render(player)
end)

-- 1. Obsługa otwarcia GUI (gdy gracz kliknie na taśmociąg)
script.on_event("smart-belt-interact", function(event)
    local player = game.get_player(event.player_index)
    
    -- Sprawdzamy, w co aktualnie wycelowany jest kursor myszy gracza
    local entity = player.selected
    
    -- Reagujemy na każdy rodzaj naszego taśmociągu (string.find wyszukuje fragmentu nazwy)
    if not (entity and entity.valid and string.find(entity.name, "smart%-linked%-belt")) then return end
    if not player.can_reach_entity(entity) then return end -- Blokada, jeśli gracz stoi za daleko

    -- Zamykamy poprzednie okno, jeśli było otwarte
    if player.gui.screen["smart_belt_gui"] then
        player.gui.screen["smart_belt_gui"].destroy()
    end

    -- Sprawdzamy, w jakim kanale jest aktualnie otwierany taśmociąg
    local current_channel = ""
    local current_type = entity.linked_belt_type or "input"

    storage.channels = storage.channels or {}
    for ch_name, ch_data in pairs(storage.channels) do
        if ch_data.input == entity then
            current_channel = ch_name
            current_type = "input"
            break
        elseif ch_data.output == entity then
            current_channel = ch_name
            current_type = "output"
            break
        end
    end

    -- Rozbijamy zapisany unikalny klucz na ikonkę oraz tekst
    local current_signal, current_text = decode_channel(current_channel)
    
    -- Zbieramy listę wcześniej używanych kanałów dla tego poziomu taśmociągu
    local existing_channels = {{"", "--- ", {"smart-linked-belts.select-existing"}, " ---"}}
    local existing_channel_keys = {""}
    
    for ch_key, ch_data in pairs(storage.channels) do
        -- Automatyczne czyszczenie "martwych" kanałów z pamięci
        if not ((ch_data.input and ch_data.input.valid) or (ch_data.output and ch_data.output.valid)) then
            storage.channels[ch_key] = nil
        else
            -- Dodajemy do listy tylko aktywne kanały dla tego samego tieru taśmociągu
            local e_name = string.match(ch_key, "^(.-)|")
            if e_name == entity.name then
                local sig, txt = decode_channel(ch_key)
                table.insert(existing_channels, get_rich_text(sig, txt))
                table.insert(existing_channel_keys, ch_key)
            end
        end
    end

    -- Rysowanie własnego interfejsu gracza
    local frame = player.gui.screen.add{type = "frame", name = "smart_belt_gui", caption = {"smart-linked-belts.gui-title"}, direction = "vertical"}
    frame.auto_center = true
    
    local content = frame.add{type = "flow", direction = "vertical", name = "content_flow"}
    
    content.add{type = "label", caption = {"smart-linked-belts.belt-type"}}
    local drop = content.add{type = "drop-down", name = "smart_belt_type", items = {{"smart-linked-belts.input"}, {"smart-linked-belts.output"}}}
    drop.selected_index = (current_type == "input") and 1 or 2

    content.add{type = "label", caption = {"smart-linked-belts.channel-setup"}}
    
    -- Wyświetlamy listę rozwijaną tylko wtedy, gdy istnieją już jakieś kanały w historii
    if #existing_channel_keys > 1 then
        local drop_existing = content.add{type = "drop-down", name = "smart_belt_existing_channels", items = existing_channels}
        drop_existing.tags = {channel_keys = existing_channel_keys}
    end
    
    local channel_flow = content.add{type = "flow", direction = "horizontal", name = "channel_flow"}
    channel_flow.style.vertical_align = "center"
    
    -- Nowość: Pole pozwalające wybrać dowolną ikonę (jak w sieciach sterowniczych)
    local elem_btn = channel_flow.add{type = "choose-elem-button", elem_type = "signal", name = "smart_belt_signal"}
    elem_btn.elem_value = current_signal
    channel_flow.add{type = "textfield", name = "smart_belt_channel", text = current_text}
    
    -- NOWOŚĆ: Podgląd połączonego taśmociągu (Kamera + GPS)
    local partner = nil
    if current_channel ~= "" then
        local ch_data = storage.channels[current_channel]
        if ch_data then
            if ch_data.input == entity and ch_data.output and ch_data.output.valid then
                partner = ch_data.output
            elseif ch_data.output == entity and ch_data.input and ch_data.input.valid then
                partner = ch_data.input
            end
        end
    end

    if partner then
        content.add{type = "line"}
        content.add{type = "label", caption = {"smart-linked-belts.connected-to"}}
        local cam = content.add{type = "camera", position = partner.position, surface_index = partner.surface.index, zoom = 1.5}
        cam.style.minimal_width = 250
        cam.style.minimal_height = 200
        
        local gps_btn = content.add{type = "button", name = "smart_belt_gps", caption = {"smart-linked-belts.get-gps"}}
        gps_btn.tags = {gps_x = partner.position.x, gps_y = partner.position.y, surface = partner.surface.name}
    end

    local btn_flow = frame.add{type = "flow", direction = "horizontal"}
    btn_flow.add{type = "button", name = "smart_belt_save", caption = {"smart-linked-belts.save"}, style = "confirm_button"}
    btn_flow.add{type = "button", name = "smart_belt_cancel", caption = {"smart-linked-belts.cancel"}, style = "red_back_button"}

    -- Dodajemy przycisk odwracania przepływu tylko, jeśli taśmociąg jest już w jakimś kanale
    if current_channel ~= "" then
        btn_flow.add{type = "button", name = "smart_belt_reverse", caption = {"smart-linked-belts.reverse-flow"}}
    end

    -- Informujemy silnik gry, że to okno zastępuje domyślne GUI (pozwala na zamknięcie klawiszem 'E')
    player.opened = frame
    
    storage.gui_opened = storage.gui_opened or {}
    storage.gui_opened[player.index] = entity
end)

-- 2. Obsługa kliknięć przycisków wewnątrz naszego interfejsu
script.on_event(defines.events.on_gui_click, function(event)
    local player = game.get_player(event.player_index)
    local element = event.element

    if element.name == "smart_belt_cancel" then
        if player.gui.screen["smart_belt_gui"] then
            player.gui.screen["smart_belt_gui"].destroy()
        end
        return
    end

    -- NOWOŚĆ: Obsługa przycisku GPS
    if element.name == "smart_belt_gps" then
        local t = element.tags
        player.print({"smart-linked-belts.gps-msg", "[gps=" .. t.gps_x .. "," .. t.gps_y .. "," .. t.surface .. "]"})
        return
    end

    -- NOWOŚĆ: Obsługa kliknięcia przycisku odwracania przepływu
    if element.name == "smart_belt_reverse" then
        local gui = player.gui.screen["smart_belt_gui"]
        if not gui then return end

        local entity = storage.gui_opened[player.index]
        if entity and entity.valid then
            local current_channel = nil
            storage.channels = storage.channels or {}
            for ch_name, ch_data in pairs(storage.channels) do
                if ch_data.input == entity or ch_data.output == entity then
                    current_channel = ch_name; break
                end
            end

            if current_channel then
                local ch_data = storage.channels[current_channel]
                local old_in, old_out = ch_data.input, ch_data.output
                
                if old_in and old_in.valid then old_in.disconnect_linked_belts() end
                if old_out and old_out.valid then old_out.disconnect_linked_belts() end
                
                if old_in and old_in.valid then old_in.linked_belt_type = "output" end
                if old_out and old_out.valid then old_out.linked_belt_type = "input" end
                
                ch_data.input, ch_data.output = old_out, old_in
                
                if ch_data.input and ch_data.input.valid and ch_data.output and ch_data.output.valid then
                    ch_data.input.connect_linked_belts(ch_data.output)
                end
                player.create_local_flying_text{text={"smart-linked-belts.flow-reversed"}, position=entity.position, color={r=0, g=1, b=0}}
            end
        end
        gui.destroy()
        return
    end

    if element.name == "smart_belt_save" then
        local gui = player.gui.screen["smart_belt_gui"]
        if not gui then return end

        local entity = storage.gui_opened[player.index]
        if entity and entity.valid then
            local content_flow = gui.content_flow
            local type_idx = content_flow.smart_belt_type.selected_index
            local new_type = (type_idx == 1) and "input" or "output"
            
            local channel_flow = content_flow.channel_flow
            local selected_signal = channel_flow.smart_belt_signal.elem_value
            local custom_text = channel_flow.smart_belt_channel.text

            local new_channel = encode_channel(entity.name, selected_signal, custom_text)

            if not selected_signal and (custom_text == nil or custom_text == "") then
                player.print({"smart-linked-belts.invalid-channel"})
            else
                -- Sprawdzanie limitu dystansu dla danego tieru
                local original_belt_name = get_original_belt_name(entity.name)
                local max_dist = 0 -- Domyślnie nieskończony, jeśli coś pójdzie nie tak
                if original_belt_name then
                    local setting_name = "smart-belts-max-distance-" .. original_belt_name
                    if settings.global[setting_name] then
                        max_dist = settings.global[setting_name].value
                    else
                        max_dist = 250 -- Fallback limit, gdy nie ma go na liscie w settings.lua
                    end
                end

                if max_dist > 0 then
                    local ch_data = storage.channels[new_channel]
                    if ch_data then
                        local partner = (new_type == "input") and ch_data.output or ch_data.input
                        if partner and partner.valid then
                            if entity.surface ~= partner.surface then
                                player.print({"smart-linked-belts.too-far-surface"})
                                return
                            end
                            local dx = entity.position.x - partner.position.x
                            local dy = entity.position.y - partner.position.y
                            if math.sqrt(dx*dx + dy*dy) > max_dist then
                                player.print({"smart-linked-belts.too-far", max_dist})
                                return
                            end
                        end
                    end
                end

                -- Najpierw usuwamy taśmociąg z jakichkolwiek dotychczasowych kanałów
                storage.channels = storage.channels or {}
                for ch_name, ch_data in pairs(storage.channels) do
                    if ch_data.input == entity then ch_data.input = nil end
                    if ch_data.output == entity then ch_data.output = nil end
                end

                -- Zmieniamy fizyczny typ encji i przypisujemy do nowego kanału
                entity.disconnect_linked_belts()
                entity.linked_belt_type = new_type
                local channel = get_or_create_channel(new_channel)
                
                if new_type == "input" then
                    channel.input = entity
                    if channel.output and channel.output.valid then
                        entity.connect_linked_belts(channel.output)
                    end
                else
                    channel.output = entity
                    if channel.input and channel.input.valid then
                        channel.input.connect_linked_belts(entity)
                    end
                end
                
                -- Wyświetlamy wizualny komunikat używając lokalizacji i Rich Text (wybrana ikona)
                local rich_text = get_rich_text(selected_signal, custom_text)
                player.create_local_flying_text{text={"", {"smart-linked-belts.channel-set"}, ": ", rich_text}, position=entity.position, color={r=0, g=1, b=0}}
                
                gui.destroy()
            end
        else
            gui.destroy()
        end
    end
end)

-- NOWOŚĆ: Obsługa wyboru z historii kanałów (wypełnianie pól ikonki i tekstu)
script.on_event(defines.events.on_gui_selection_state_changed, function(event)
    local element = event.element
    if element.name == "smart_belt_existing_channels" then
        local idx = element.selected_index
        local ch_key = element.tags.channel_keys[idx]
        if ch_key and ch_key ~= "" then
            local sig, txt = decode_channel(ch_key)
            local channel_flow = element.parent.channel_flow
            channel_flow.smart_belt_signal.elem_value = sig
            channel_flow.smart_belt_channel.text = txt
        end
    end
end)

-- 3. Zamykanie okna pod standardowym klawiszem gry (np. 'E' lub ESC)
script.on_event(defines.events.on_gui_closed, function(event)
    if event.element and event.element.name == "smart_belt_gui" then
        event.element.destroy()
    end
end)

-- 4. Czyszczenie pamięci, by gra "zapomniała" o taśmociągu po jego zniszczeniu
local function handle_destroyed(event)
    local entity = event.entity
    if entity and entity.valid and string.find(entity.name, "smart%-linked%-belt") then
        storage.channels = storage.channels or {}
        for ch_name, ch_data in pairs(storage.channels) do
            if ch_data.input == entity then ch_data.input = nil end
            if ch_data.output == entity then ch_data.output = nil end
        end
    end
end

script.on_event(defines.events.on_player_mined_entity, handle_destroyed)
script.on_event(defines.events.on_robot_mined_entity, handle_destroyed)
script.on_event(defines.events.on_entity_died, handle_destroyed)
