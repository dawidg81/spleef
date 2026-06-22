minetest.register_node("spleef:glass", {
    description = "Spleef Glass",
    tiles = {"default_glass.png"},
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

minetest.register_node("spleef:lobby_glass", {
    description = "Lobby Glass",
    tiles = {"default_glass.png"},
    drawtype = "glasslike",
    paramtype = "light",
    sunlight_propagates = true,
    groups = {immortal = 1},
})

minetest.register_node("spleef:lava", {
    description = "Spleef Lava",
    tiles = {"default_lava.png"},
    light_source = 14,
    damage_per_second = 0,
    groups = {igniter = 1},
})

minetest.register_node("spleef:lobby_stone", {
    description = "Lobby Block",
    tiles = {"default_stone.png^[colorize:#333333:100"},
    groups = {immortal = 1},
})

local LOBBY_SPAWN = {x = 0, y = 30, z = 0}
local LOBBY_SIZE = 10 -- Lobby 10x10 (od -5 do 5)
local LOBBY_PLATFORM_Y = 29
local LOBBY_CLEAR_TOP_Y = 33

local ARENA_SINGLE_SIZE = 16 -- Każda arena 16x16
local ARENA_BASE_Y = 1 -- Warstwa lawy
local ARENA_GLASS_Y = 5 -- Warstwa szkła
local ARENA_SPACING = 20 -- Przestrzeń między arenami (x-owa)
local MAX_ARENAS = 10 -- Maksymalna liczba aren do wygenerowania

local queue = {} -- Kolejka graczy czekających na grę: {player_name, player_name, ...}
local active_matches = {} -- Aktywne mecze: {match_id = {player1, player2, arena_id, countdown, game_active, match_state}}
local available_arenas = {} -- Dostępne areny: {arena_id = {x_offset, is_used}}
local next_match_id = 1
local next_arena_id = 1
local countdown_locked = {} -- Gracze z zablokowanym poruszaniem: {player_name = true}

-- ============================================
-- GENEROWANIE POJEDYNCZEJ ARENY
-- ============================================
local function generate_arena(arena_id)
    local x_offset = (arena_id - 1) * ARENA_SPACING
    local arena_start_x = x_offset
    local arena_end_x = arena_start_x + ARENA_SINGLE_SIZE + 1
    local arena_start_z = 0
    local arena_end_z = ARENA_SINGLE_SIZE + 1
    
    -- Warstwa lawy na y=1
    for x = arena_start_x, arena_end_x do
        for z = arena_start_z, arena_end_z do
            minetest.set_node({x = x, y = ARENA_BASE_Y, z = z}, {name = "spleef:lava"})
            
            -- Ściany zabezpieczające (x=0 i x=16+1 dla każdej areny)
            if x == arena_start_x or x == arena_end_x or z == arena_start_z or z == arena_end_z then
                for y = 2, 10 do
                    minetest.set_node({x = x, y = y, z = z}, {name = "spleef:lobby_stone"})
                end
            end
        end
    end
    
    -- Warstwa szkła na y=5 (tylko wewnątrz areny)
    for x = arena_start_x + 1, arena_end_x - 1 do
        for z = arena_start_z + 1, arena_end_z - 1 do
            minetest.set_node({x = x, y = ARENA_GLASS_Y, z = z}, {name = "spleef:glass"})
            -- Czyszczenie przestrzeni nad szkłem
            for y = 6, 9 do
                minetest.set_node({x = x, y = y, z = z}, {name = "air"})
            end
        end
    end
    
    available_arenas[arena_id] = {x_offset = x_offset, is_used = false}
end

-- ============================================
-- CZYSZCZENIE/REGENERACJA ARENY
-- ============================================
local function reset_arena(arena_id)
    local x_offset = available_arenas[arena_id].x_offset
    local arena_start_x = x_offset
    local arena_end_x = arena_start_x + ARENA_SINGLE_SIZE + 1
    local arena_start_z = 0
    local arena_end_z = ARENA_SINGLE_SIZE + 1
    
    -- Regenerujemy całą arenę (lawe + ściany + szkło)
    generate_arena(arena_id)
end

-- ============================================
-- BUDOWANIE LOBBY (jeden raz)
-- ============================================
local function generate_lobby()
    for x = -5, 5 do
        for z = -5, 5 do
            -- Platform
            minetest.set_node({x = x, y = LOBBY_PLATFORM_Y, z = z}, {name = "spleef:lobby_stone"})

            -- Clear space above
            for y = 30, LOBBY_CLEAR_TOP_Y do
                minetest.set_node({x = x, y = y, z = z}, {name = "air"})
            end

            -- Two-block-high glass barrier around the edge
            if x == -5 or x == 5 or z == -5 or z == 5 then
                minetest.set_node(
                    {x = x, y = LOBBY_PLATFORM_Y + 1, z = z},
                    {name = "spleef:lobby_glass"}
                )
                minetest.set_node(
                    {x = x, y = LOBBY_PLATFORM_Y + 2, z = z},
                    {name = "spleef:lobby_glass"}
                )
            end
        end
    end
end

-- ============================================
-- INICJALIZACJA MAPY
-- ============================================
minetest.register_on_mods_loaded(function()
    generate_lobby()
    -- Generujemy początkowe areny
    for i = 1, 2 do
        generate_arena(i)
        next_arena_id = next_arena_id + 1
    end
end)

-- Wymuszenie pustego świata przez mapgen
minetest.register_on_generated(function(minp, maxp, blockseed)
    local vm, emin, emax = minetest.get_mapgen_object("voxelmanip")
    if vm then vm:set_data({}) end
end)

-- ============================================
-- TELEPORTACJA PO WEJŚCIU NA SERWER
-- ============================================
minetest.register_on_joinplayer(function(player)
    minetest.after(0.5, function()
        player:set_pos(LOBBY_SPAWN)
    end)
end)

-- Usunięcie gracza z kolejki przy opuszczeniu serwera
minetest.register_on_leaveplayer(function(player)
    local player_name = player:get_player_name()
    
    -- Usuwamy z kolejki
    for i, name in ipairs(queue) do
        if name == player_name then
            table.remove(queue, i)
            break
        end
    end
    
    -- Usuwamy z aktywnego meczu (jeśli gra)
    for match_id, match in pairs(active_matches) do
        if match.player1 == player_name or match.player2 == player_name then
            -- Drugi gracz wygrywa
            local winner = (match.player1 == player_name) and match.player2 or match.player1
            local winner_player = minetest.get_player_by_name(winner)
            if winner_player then
                winner_player:set_pos(LOBBY_SPAWN)
            end
            
            -- Zwalniamy arenę
            available_arenas[match.arena_id].is_used = false
            active_matches[match_id] = nil
            
            minetest.chat_send_all(winner .. " wins the match (opponent left)!")
            break
        end
    end
end)

-- ============================================
-- RESPAWN W LOBBY
-- ============================================
minetest.register_on_respawnplayer(function(player)
    player:set_pos(LOBBY_SPAWN)
    return true
end)

-- ============================================
-- OBSŁUGA RUCHU (blokowanie podczas odliczania)
-- ============================================
minetest.register_globalstep(function(dtime)
    for name, _ in pairs(countdown_locked) do
        local player = minetest.get_player_by_name(name)
        if player then
            -- Gracz jest zablokowany - cofamy jego pozycję
            local pos = player:get_pos()
            
            -- Szukamy jego matchu aby wrócić na startową pozycję
            for match_id, match in pairs(active_matches) do
                if (match.player1 == name or match.player2 == name) and match.countdown > 0 then
                    local start_pos
                    if match.player1 == name then
                        -- Lewy dolny róg areny
                        start_pos = {x = available_arenas[match.arena_id].x_offset + 2, y = ARENA_GLASS_Y + 0.5, z = 2}
                    else
                        -- Prawy górny róg areny
                        start_pos = {x = available_arenas[match.arena_id].x_offset + ARENA_SINGLE_SIZE - 1, y = ARENA_GLASS_Y + 0.5, z = ARENA_SINGLE_SIZE - 1}
                    end
                    player:set_pos(start_pos)
                    break
                end
            end
        end
    end
end)

-- ============================================
-- GŁÓWNA PĘTLA GRY
-- ============================================
minetest.register_globalstep(function(dtime)
    -- Przetwarzanie aktywnych meczy
    for match_id, match in pairs(active_matches) do
        -- ===== FAZA ODLICZANIA =====
        if match.countdown > 0 then
            match.countdown = match.countdown - dtime
            
            -- Wyświetlanie odliczania: 3, 2, 1
            if match.countdown > 2 and match.countdown <= 3 then
                if match.countdown > 2.9 then -- Tylko raz na 3
                    minetest.chat_send_all("3...")
                end
            elseif match.countdown > 1 and match.countdown <= 2 then
                if match.countdown > 1.9 then -- Tylko raz na 2
                    minetest.chat_send_all("2...")
                end
            elseif match.countdown > 0 and match.countdown <= 1 then
                if match.countdown > 0.9 then -- Tylko raz na 1
                    minetest.chat_send_all("1...")
                end
            elseif match.countdown <= 0 then
                -- Koniec odliczania - odblokowujemy graczy
                countdown_locked[match.player1] = nil
                countdown_locked[match.player2] = nil
                minetest.chat_send_all("START!")
                match.countdown = -1 -- Flaga że odliczanie się skończyło
            end
        end
        
        -- ===== FAZA Gxmlu =====
        if match.countdown < 0 or match.countdown == 0 then
            reset_arena(match.arena_id)
            local player1 = minetest.get_player_by_name(match.player1)
            local player2 = minetest.get_player_by_name(match.player2)
            
            if not player1 or not player2 then
                local winner = player1 and match.player1 or match.player2
                local winner_player = minetest.get_player_by_name(winner)
                if winner_player then
                    winner_player:set_pos(LOBBY_SPAWN)
                end
                
                reset_arena(match.arena_id)
                available_arenas[match.arena_id].is_used = false
                active_matches[match_id] = nil
                minetest.chat_send_all(winner .. " wins the match (opponent left)!")
            else
                local pos1 = player1:get_pos()
                local pos2 = player2:get_pos()

                if pos1.y <= 2 then
                    minetest.chat_send_all(match.player1 .. " has fallen and lost!")
                    player1:set_pos(LOBBY_SPAWN)
                    player2:set_pos(LOBBY_SPAWN)
                    minetest.chat_send_all(match.player2 .. " WINS!")
                    
                    reset_arena(match.arena_id)
                    available_arenas[match.arena_id].is_used = false
                    active_matches[match_id] = nil
                elseif pos2.y <= -100 then
                    minetest.chat_send_all(match.player2 .. " has fallen and lost!")
                    player1:set_pos(LOBBY_SPAWN)
                    player2:set_pos(LOBBY_SPAWN)
                    minetest.chat_send_all(match.player1 .. " WINS!")
                    
                    reset_arena(match.arena_id)
                    available_arenas[match.arena_id].is_used = false
                    active_matches[match_id] = nil
                end
            end
        end
    end
end)

minetest.register_chatcommand("join", {
    description = "Join the queue to play 1v1 match.",
    func = function(name, param)
        -- Sprawdzenie czy gracz już jest w kolejce
        for _, player_name in ipairs(queue) do
            if player_name == name then
                return false, "You are already in the queue!"
            end
        end
        
        -- Sprawdzenie czy gracz już gra
        for match_id, match in pairs(active_matches) do
            if match.player1 == name or match.player2 == name then
                return false, "You are in a match!"
            end
        end
        
        table.insert(queue, name)
        minetest.chat_send_all(name .. " joined the queue! Players in queue: " .. #queue)
        
        -- Jeśli co najmniej 2 graczy - startujemy mecz
        if #queue >= 2 then
            local player1 = table.remove(queue, 1)
            local player2 = table.remove(queue, 1)
            
            -- Szukamy wolnej areny
            local arena_id = nil
            for id, arena in pairs(available_arenas) do
                if not arena.is_used then
                    arena_id = id
                    break
                end
            end
            
            -- Jeśli brak wolnych aren - generujemy nową
            if not arena_id then
                if next_arena_id > MAX_ARENAS then
                    return false, "Too much active games! Please wait until one of them ends."
                end
                arena_id = next_arena_id
                generate_arena(arena_id)
                next_arena_id = next_arena_id + 1
            end
            
            -- Oznaczamy arenę jako używaną
            available_arenas[arena_id].is_used = true
            
            -- Tworzymy nowy mecz
            local match = {
                player1 = player1,
                player2 = player2,
                arena_id = arena_id,
                countdown = 3.5, -- 3 sekundy odliczania + 0.5 na start
                game_active = true
            }
            active_matches[next_match_id] = match
            next_match_id = next_match_id + 1
            
            -- Teleportujemy graczy na arenę (w roги)
            local p1 = minetest.get_player_by_name(player1)
            local p2 = minetest.get_player_by_name(player2)
            
            if p1 and p2 then
                local arena = available_arenas[arena_id]
                -- Player1: lewy dolny róg
                p1:set_pos({x = arena.x_offset + 2, y = ARENA_GLASS_Y + 0.5, z = 2})
                -- Player2: prawy górny róg
                p2:set_pos({x = arena.x_offset + ARENA_SINGLE_SIZE - 1, y = ARENA_GLASS_Y + 0.5, z = ARENA_SINGLE_SIZE - 1})
                
                -- Blokujemy ich poruszanie
                countdown_locked[player1] = true
                countdown_locked[player2] = true
                
                minetest.chat_send_all("MATCH STARTS: " .. player1 .. " vs " .. player2 .. "!")
            end
        end
        
        return true, "You've joined the queue!"
    end,
})

-- ============================================
-- KOMENDA /leave - OPUSZCZENIE KOLEJKI
-- ============================================
minetest.register_chatcommand("leave", {
    description = "Leave the queue.",
    func = function(name, param)
        for i, player_name in ipairs(queue) do
            if player_name == name then
                table.remove(queue, i)
                minetest.chat_send_all(name .. " has left the queue! Players in queue: " .. #queue)
                return true, "You've left the queue."
            end
        end
        
        return false, "You are no longer in the queue!"
    end,
})

-- ============================================
-- KOMENDA /queue - SPRAWDZENIE KOLEJKI
-- ============================================
minetest.register_chatcommand("queue", {
    description = "List players in queue.",
    func = function(name, param)
        if #queue == 0 then
            return true, "Queue is empty!"
        end
        
        local queue_str = "Players in queue (" .. #queue .. "): "
        for i, player_name in ipairs(queue) do
            queue_str = queue_str .. player_name
            if i < #queue then queue_str = queue_str .. ", " end
        end
        
        return true, queue_str
    end,
})