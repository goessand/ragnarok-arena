--!strict
-- Ponto de entrada do servidor. Cada área acrescenta só a linha que inicia o seu sistema.

local Server = script

-- João
require(Server.Data).start()
require(Server.Combat).start()
require(Server.Bots).start()
require(Server.Match).start()
require(Server.Progression).start()

-- rk
require(Server.Matchmaking).start()
require(Server.Lobby).start()
require(Server.Shop).start()
