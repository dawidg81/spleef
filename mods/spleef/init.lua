-- Rejestracja bloków: Powietrze, Szkło, Lawa, Kamień (Lobby)
minetest.register_node("spleef:glass", {
    description = "Spleef Glass",
    tiles = {"default_glass.png^[white"}, -- Używa domyślnej tekstury lub białego koloru
    drawtype = "glasslike",
    paramtype = "light",
    sunlight_propagates = true,
    groups = {cracky = 3, oddly_breakable_by_hand = 3},
    -- Blok pęka natychmiast po kliknięciu
    on_punch = function(pos, node, puncher, pointed_thing)
        if puncher and puncher:is_player() then
            minetest.remove_node(pos)
        end
    end,
})

minetest.register_node("spleef:lava", {
    description = "Spleef Lava",
    tiles = {"default_lava.png"},
    light_source = 14,
    damage_per_second = 20, -- Szybka śmierć po wpadnięciu
    groups = {igniter = 1},
})

minetest.register_node("spleef:lobby_stone", {
    description = "Lobby Block",
    tiles = {"default_stone.png^[colorize:#333333:100"},
    groups = {immortal = 1}, -- Blok nie do zniszczenia
})

-- Konfiguracja Współrzędnych Mapy
local LOBBY_SPAWN = {x = 0, y = 20, z = 0}
local ARENA_SPAWN = {x = 8, y = 6, z = 8}
local ARENA_SIZE = 16

-- Stan Gry
local game_active = false
local players_in_arena = {}

-- Funkcja generująca mapę (Lobby na y=20, Arena na y=5)
local function generate_map()
    -- 1. Budowa Lobby (Platforma 10x10)
    for x = -5, 5 do
        for z = -5, 5 do
            minetest.set_node({x = x, y = 19, z = z}, {name = "spleef:lobby_stone"})
        end
    end
    
    -- 2. Budowa Areny Spleef (16x16)
    -- Warstwa Lawy na y=1
    for x = 0, ARENA_SIZE + 1 do
        for z = 0, ARENA_SIZE + 1 do
            minetest.set_node({x = x, y = 1, z = z}, {name = "spleef:lava"})
            -- Ściany zabezpieczające arenę
            if x == 0 or x == ARENA_SIZE + 1 or z == 0 or z == ARENA_SIZE + 1 then
                for y = 2, 10 do
                    minetest.set_node({x = x, y = y, z = z}, {name = "spleef:lobby_stone"})
                end
            end
        end
    end
    
    -- Warstwa Szkła Spleef na y=5
    for x = 1, ARENA_SIZE do
        for z = 1, ARENA_SIZE do
            minetest.set_node({x = x, y = 5, z = z}, {name = "spleef:glass"})
            -- Czyszczenie przestrzeni nad szkłem
            for y = 6, 9 do
                minetest.set_node({x = x, y = y, z = z}, {name = "air"})
            end
        end
    end
end

-- Generuj mapę przy starcie serwera
minetest.register_on_mods_loaded(function()
    generate_map()
end--[===[ Zabezpieczenie przed generatorem map v7 ]===])
minetest.register_on_generated(function(minp, maxp, blockseed)
    -- Nadpisujemy domyślny generator, aby nie niszczył naszej areny
    local vm, emin, emax = minetest.get_mapgen_object("voxelmanip")
    if vm then vm:set_data({}) end
end)

-- Obsługa dołączania graczy i respawnu
minetest.register_on_newplayer(function(player)
    player:set_pos(LOBBY_SPAWN)
end)

minetest.register_on_respawnplayer(function(player)
    local name = player:get_player_name()
    if players_in_arena[name] then
        players_in_arena[name] = nil
        minetest.chat_send_all(name .. " odpadł z gry!")
    end
    player:set_pos(LOBBY_SPAWN)
    return true
end)

-- Sprawdzanie warunku zwycięstwa
minetest.register_globalstep(function(dtime)
    if not game_active then return end
    
    local alive_count = 0
    local winner_name = ""
    
    for name, in_game in pairs(players_in_arena) do
        if in_game then
            local player = minetest.get_player_by_name(name)
            if player then
                alive_count = alive_count + 1
                winner_name = name
            else
                players_in_arena[name] = nil
            end
        end
    end
    
    if alive_count <= 1 and game_active then
        game_active = false
        if alive_count == 1 then
            minetest.chat_send_all("🏆 Gracz " .. winner_name .. " wygrywa rundę!")
            local winner = minetest.get_player_by_name(winner_name)
            if winner then winner:set_pos(LOBBY_SPAWN) end
        else
            minetest.chat_send_all("Remis! Nikt nie przetrwał.")
        end
        minetest.chat_send_all("Za 5 sekund arena zostanie zresetowana...")
        minetest.after(5, function()
            generate_map()
            minetest.chat_send_all("Arena gotowa! Wpisz /start, aby zagrać ponownie.")
        end)
    end
end)

-- Komenda startu gry
minetest.register_chatcommand("start", {
    description = "Uruchamia rundę Spleef dla wszystkich graczy",
    privs = {interact = true},
    func = function(name, param)
        local players = minetest.get_connected_players()
        if #players < 2 then
            return false, "Do startu gry potrzeba co najmniej 2 graczy!"
        end
        
        generate_map()
        players_in_arena = {}
        game_active = true
        
        for _, player in ipairs(players) do
            local p_name = player:get_player_name()
            players_in_arena[p_name] = true
            player:set_pos(ARENA_SPAWN)
        end

        
        minetest.chat_send_all("▶️ Spleef wystartował! Niszcz bloki pod przeciwnikami!")
        return true, "Gra uruchomiona."
    end,
})
