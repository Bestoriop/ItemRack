--[[ ItemRackQueueEngine : applique les queues (echanges automatiques)

	Tous les slots sauf les munitions. En combat, seuls les slots d'armes et la relique
	(16, 17, 18) changent. La logique de choix reprend celle de TrinketMenu.
	ItemRack.lua n'est pas modifie : les fonctions utiles sont accrochees ici.
]]

local Q = ItemRackQueue

local Engine = {}
Q.Engine = Engine

-- slots geres par le moteur (l'ordre compte : main droite avant main gauche)
local SLOTS = { 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19 }
-- slots pouvant recevoir le meme objet
local partner = { [11]=12, [12]=11, [13]=14, [14]=13, [16]=17, [17]=16 }
local MAINHAND, OFFHAND = 16, 17

-- un objet est "pret" s'il lui reste 30s de cooldown ou moins (cooldown d'equipement)
local READY = 30

local equipping = 0 -- >0 pendant l'execution de Rack.EquipSet

local function msg(text)
	DEFAULT_CHAT_FRAME:AddMessage("|cFF66AAFFItemRack Queue:|r "..text)
end

local function logged_in()
	return Rack_User and Rack_User[UnitName("player").." of "..GetRealmName()] and true
end

--[[ Cooldowns et recherche d'objets ]]

local function remaining(start,duration)
	if not start or start==0 then
		return 0
	end
	return duration-(GetTime()-start)
end

local function worn_id(slot)
	if GetInventoryItemLink("player",slot) then
		local _,id = Rack.GetItemInfo(slot)
		return id
	end
end

-- parcourt les sacs 0-4 (jamais la banque) a la recherche d'un exemplaire
local function find_in_bags(id,readyOnly,taken)
	for bag=0,4 do
		for bagSlot=1,GetContainerNumSlots(bag) do
			local key = bag..":"..bagSlot
			if GetContainerItemLink(bag,bagSlot) and not (taken and taken[key]) then
				local _,bagId = Rack.GetItemInfo(bag,bagSlot)
				if bagId==id then
					local _,_,locked = GetContainerItemInfo(bag,bagSlot)
					if not locked then
						local start,duration = GetContainerItemCooldown(bag,bagSlot)
						if not readyOnly or remaining(start,duration)<=READY then
							return bag,bagSlot,key
						end
					end
				end
			end
		end
	end
end

-- position du stop (ou fin de liste)
local function stop_index(list)
	for i=1,table.getn(list) do
		if list[i]==Q.STOP then
			return i
		end
	end
	return table.getn(list)+1
end

local function is_above_stop(list,id)
	for i=1,stop_index(list)-1 do
		if list[i]==id then
			return true
		end
	end
end

-- dernier objet place par une queue dans chaque slot : { set=, id= }
local function placed()
	local data = Rack_User[UnitName("player").." of "..GetRealmName()]
	data.QueuePut = data.QueuePut or {}
	return data.QueuePut
end

--[[ Pause apres un echange manuel ]]

-- option globale, dans l'onglet des options d'ItemRack (decochee par defaut)
ItemRack.OptInfo["ItemRack_Opt_QueuePause"] = {
	text = "Pause queue on manual swap",
	tooltip = "When you swap an item yourself, the queue of that slot pauses until you equip a set containing that slot.",
	type = "Check",
	info = "QueuePause"
}
table.insert(ItemRack.OptScroll,{ idx="ItemRack_Opt_QueuePause" })

local function pause_option()
	return ItemRack_Settings and ItemRack_Settings.QueuePause=="ON"
end

local function paused()
	local data = Rack_User[UnitName("player").." of "..GetRealmName()]
	data.QueuePaused = data.QueuePaused or {}
	return data.QueuePaused
end

local function is_paused(slot)
	return pause_option() and paused()[slot]
end

-- l'echange vient du joueur : id est l'identifiant du nouvel objet (0 = vide)
local function manual_swap(slot,id)
	if not pause_option() or ItemRack_SetsFrame:IsVisible() then return end
	local queue,owner = Q.GetActive(slot)
	if queue then
		paused()[slot] = 1
		-- LoadSet doit toujours remettre ce qui etait porte avant ce set
		local last = placed()[slot]
		if last and last.set==owner then
			-- en combat le nouvel objet n'est pas encore porte : memoriser aussi l'actuel
			local current = worn_id(slot)
			local prev
			if current and (last.id==current or last.prev==current) then
				prev = current
			end
			placed()[slot] = { set=owner, id=id, prev=prev }
		end
	end
end

local last_worn = {} -- dernier objet vu dans chaque slot
local expected = {}  -- objet que le moteur est en train d'equiper
local settle = 0     -- les changements avant cet instant viennent d'un set
local picked = {}    -- pause creee par un choix encore en attente de combat

local function quiet_for(seconds)
	settle = math.max(settle,GetTime()+seconds)
end

local function base_item(id)
	local _,_,base = string.find(id or "","^(%d+)")
	return base or 0
end

-- raison de conserver l'objet porte (Pause Queue ou Delay), sinon nil
local function holding(slot,id)
	local stats = Q.GetStats(id)
	if not stats then return end

	local start,duration,enable = GetInventoryItemCooldown("player",slot)
	if stats.keep and (enable~=1 or remaining(start,duration)<=READY) then
		return "kept (Pause Queue)"
	end
	if stats.delay and start>0 and remaining(start,duration)>READY and GetTime()-start<stats.delay then
		return "waiting (Delay)"
	end
end

--[[ Armes a deux mains ]]

local function is_two_hand(id)
	if type(id)~="string" then return end
	local _,_,item = string.find(id,"^(%d+)")
	local _,_,_,_,_,_,_,equipLoc = GetItemInfo(item or "")
	return equipLoc=="INVTYPE_2HWEAPON"
end

local function has_free_slot()
	Rack.ClearLockList()
	for bag=0,4 do
		if Rack.FindSpaceInBag(bag) then
			return true
		end
	end
end

-- la main gauche est retenue par Delay ou Pause Queue
local function offhand_held()
	local id = worn_id(OFFHAND)
	if id and is_paused(OFFHAND) then
		return true
	end
	return id and Q.GetActive(OFFHAND) and holding(OFFHAND,id)
end

-- raison de ne pas passer a une arme a deux mains pendant le jeu
local function two_hand_refused(id)
	if is_two_hand(id) and worn_id(OFFHAND) then
		if offhand_held() then
			return "off hand is held (Delay or Pause Queue)"
		elseif worn_id(MAINHAND) and not has_free_slot() then
			return "no free bag slot for the off hand"
		end
	end
end

--[[ Choix pendant le jeu ]]

-- renvoie bag,bagSlot de l'objet a equiper, ou nil et la raison
function Engine.Decide(slot,queue,taken)
	local id = worn_id(slot)
	local list = queue.list

	if not id then
		-- main gauche vide apres une arme a deux mains : la remplir
		if slot==OFFHAND and not is_two_hand(worn_id(MAINHAND)) then
			for i=1,stop_index(list)-1 do
				local bag,bagSlot = find_in_bags(list[i],true,taken)
				if bag then
					return bag,bagSlot
				end
			end
		end
		return nil,nil,"slot is empty"
	end
	local reason = holding(slot,id)
	if reason then
		return nil,nil,reason
	end

	local start,duration,enable = GetInventoryItemCooldown("player",slot)
	local ready = remaining(start,duration)<=READY
	-- "cooldown pas encore demarre" : regle TrinketMenu, reservee aux trinkets
	local pending = enable==0 and (slot==13 or slot==14)
	local refused

	for i=1,stop_index(list)-1 do
		-- l'objet porte est pret : rien de mieux plus bas dans la liste
		if ready and list[i]==id then break end
		local stats = Q.GetStats(list[i])
		if not ready or pending or (stats and stats.priority) then
			local bag,bagSlot = find_in_bags(list[i],true,taken)
			if bag then
				local why = slot==MAINHAND and two_hand_refused(list[i])
				if why then
					refused = why
				else
					return bag,bagSlot
				end
			end
		end
	end

	return nil,nil,refused or (ready and "worn item is ready, nothing to change" or "no ready item in bags")
end

-- compare chaque slot a ce qui etait porte au passage precedent
function Engine.Observe()
	if not logged_in() then return end
	local busy = Rack.SetSwapping or Rack.TimerEnabled("WaitToIterate")
	if busy then
		quiet_for(2)
	end
	if not pause_option() then
		local list = paused()
		for i=1,table.getn(SLOTS) do
			list[SLOTS[i]] = nil
		end
	end
	local quiet = busy or GetTime()<settle
	for i=1,table.getn(SLOTS) do
		local slot = SLOTS[i]
		local id = worn_id(slot)
		local base = base_item(id)
		if last_worn[slot]~=base then
			if last_worn[slot] and not quiet and expected[slot]~=base then
				manual_swap(slot,id or 0)
			end
			expected[slot] = nil
			picked[slot] = nil
			last_worn[slot] = base
		end
	end
end

-- raison de ne rien echanger dans ce slot pour l'instant
local function blocked(slot)
	-- comme les events d'ItemRack : rien pendant qu'on configure les sets
	if ItemRack_SetsFrame:IsVisible() then
		return "sets window is open"
	elseif UnitAffectingCombat("player") and not Rack.SlotInfo[slot].swappable then
		return "in combat"
	elseif Rack.IsPlayerReallyDead() then
		return "dead"
	elseif Rack.SetSwapping then
		return "ItemRack is swapping a set"
	elseif CursorHasItem() or SpellIsTargeting() then
		return "cursor is busy"
	end
end

-- etat d'un slot ; echange si possible et si perform est vrai
local function process(slot,perform)
	local queue,setname = Q.GetActive(slot)
	if not setname then
		return "no set"
	elseif not queue then
		return setname..": no enabled queue"
	end

	if is_paused(slot) then
		return setname..": paused by a manual swap"
	end

	local why = blocked(slot)
	if not why and Rack.CombatQueue[slot] then
		why = "an item is waiting in ItemRack's combat queue"
	elseif not why and IsInventoryItemLocked(slot) then
		why = "slot is locked"
	end
	if why then
		return setname..": "..why
	end

	local bag,bagSlot,reason = Engine.Decide(slot,queue)
	if not bag then
		return setname..": "..reason
	end

	if perform then
		-- lire l'identifiant avant l'echange : le client ne se met a jour qu'a la reponse du serveur
		local _,id = Rack.GetItemInfo(bag,bagSlot)
		local offhand = slot==MAINHAND and is_two_hand(id) and worn_id(OFFHAND)
		PickupContainerItem(bag,bagSlot)
		PickupInventoryItem(slot)
		placed()[slot] = { set=setname, id=id }
		expected[slot] = base_item(id)
		if offhand then -- la main gauche est videe par l'arme a deux mains
			local _,owner = Q.GetActive(OFFHAND)
			if owner then
				placed()[OFFHAND] = { set=owner, id=0 }
			end
			expected[OFFHAND] = 0
		end
		return setname..": swapped",true
	end
	return setname..": swap pending"
end

-- un seul echange par passage : le suivant voit des sacs a jour
function Engine.Tick()
	if not logged_in() then return end
	for i=1,table.getn(SLOTS) do
		local _,swapped = process(SLOTS[i],true)
		if swapped then break end
	end
end

--[[ A l'equipement d'un set : choisir directement l'objet de la queue ]]

-- cherche un exemplaire disponible ; renvoie une cle identifiant son emplacement
local function find_copy(id,slot,readyOnly,taken,usePartner)
	local function worn(inv)
		if not taken["i"..inv] and worn_id(inv)==id then
			local start,duration = GetInventoryItemCooldown("player",inv)
			if not readyOnly or remaining(start,duration)<=READY then
				return "i"..inv
			end
		end
	end
	local key = worn(slot)
	if key then return key end
	local _,_,bagKey = find_in_bags(id,readyOnly,taken)
	if bagKey then return bagKey end
	if usePartner and partner[slot] then
		return worn(partner[slot])
	end
end

local function choose(slot,queue,taken,usePartner,refused)
	local list = {}
	for i=1,table.getn(queue.list) do
		if queue.list[i]==Q.STOP or not (refused and refused(queue.list[i])) then
			table.insert(list,queue.list[i])
		end
	end
	local last = stop_index(list)-1
	local current = worn_id(slot)

	for i=1,last do -- premier objet pret dans l'ordre de la liste
		local key = find_copy(list[i],slot,true,taken,usePartner)
		if key then return list[i],key end
	end
	if current and is_above_stop(list,current) and not taken["i"..slot] then
		return current,"i"..slot
	end
	for i=1,last do
		local key = find_copy(list[i],slot,false,taken,usePartner)
		if key then return list[i],key end
	end
end

-- remplace temporairement les objets du set par ceux des queues actives.
-- renvoie les valeurs d'origine
local function replace(set,saved,slot,id)
	saved[slot] = { id=set[slot].id, name=set[slot].name, old=set[slot].old, before=worn_id(slot) or 0, chosen=id }
	set[slot].id = id
	set[slot].name = Rack.GetNameByID(id)
end

local function substitute(set)
	local added
	local saved = {}
	local taken = {}
	local queued = {}

	for i=1,table.getn(SLOTS) do
		local slot = SLOTS[i]
		if set[slot] then
			queued[slot] = Q.GetActive(slot)
		end
	end

	-- reserver les objets fixes du set pour qu'une queue ne les prenne pas
	for i=1,table.getn(SLOTS) do
		local slot = SLOTS[i]
		if set[slot] and not queued[slot] and type(set[slot].id)=="string" then
			local key = find_copy(set[slot].id,slot,false,taken,true)
			if key then taken[key] = true end
		end
	end

	-- reserver ensuite les objets retenus a leur place (Pause Queue, Delay)
	local held = {}
	for i=1,table.getn(SLOTS) do
		local slot = SLOTS[i]
		local current = queued[slot] and worn_id(slot)
		if current and not taken["i"..slot] and is_above_stop(queued[slot].list,current) and holding(slot,current) then
			held[slot] = current
			taken["i"..slot] = true
		end
	end

	for i=1,table.getn(SLOTS) do
		local slot = SLOTS[i]
		if queued[slot] then
			local id,key = held[slot],"i"..slot
			if not id then
				local usePartner = partner[slot] and queued[partner[slot]]
				-- pas d'arme a deux mains si la main gauche est retenue ou ne peut pas aller au sac
				local refused
				if slot==MAINHAND and (held[OFFHAND]
					or (not set[OFFHAND] and offhand_held())
					or (worn_id(OFFHAND) and not has_free_slot())) then
					refused = is_two_hand
				end
				id,key = choose(slot,queued[slot],taken,usePartner,refused)
			end
			if id then
				taken[key] = true
				replace(set,saved,slot,id)
			end
		end
		-- arme a deux mains en main droite : la main gauche doit rester vide.
		-- a faire avant le choix de la main gauche
		if slot==MAINHAND and set[MAINHAND] and is_two_hand(set[MAINHAND].id) then
			if set[OFFHAND] and (queued[MAINHAND] or queued[OFFHAND]) then
				replace(set,saved,OFFHAND,0)
				queued[OFFHAND] = nil
				held[OFFHAND] = nil
			elseif not set[OFFHAND] and saved[MAINHAND] and saved[MAINHAND].id~=set[MAINHAND].id then
				-- ItemRack va ajouter la main gauche au set : a retirer ensuite
				added = true
			end
		end
	end

	return saved,added
end

local function restore(set,saved)
	for slot,old in pairs(saved) do
		set[slot].id = old.id
		set[slot].name = old.name
	end
end

-- "old" est ce que LoadSet remettra : un objet place par la queue de ce meme set
-- ne doit pas ecraser ce qui etait porte avant lui
local function was_placed(slot,setname,id)
	local last = placed()[slot]
	return last and id and last.set==setname and (last.id==id or last.prev==id)
end

local function keep_old(set,setname,saved)
	for slot,info in pairs(saved) do
		if info.old and was_placed(slot,setname,info.before) then
			set[slot].old = info.old
		elseif not set[slot].old and info.before~=0 then
			set[slot].old = info.before
		end
	end
end

-- appele par ItemRackQueue.lua a la place de Rack.EquipSet d'origine
function Q.RunEquip(setname,equip)
	local set = setname and logged_in() and Q.GetSet(setname)
	local saved,owners,added

	-- les files internes (sortie de combat) gardent l'objet deja choisi
	local internal = setname and (string.find(setname,"^ItemRack") or
		string.find(setname,"^Rack%-") and not string.find(setname,"^Rack%-Unequip%-"))
	-- ItemRack va remettre la demande a plus tard et repassera ici : choisir a ce moment-la
	local deferred = (Rack.SetSwapping or Rack.IsPlayerReallyDead()) and not UnitAffectingCombat("player")
	if setname and logged_in() then
		Engine.Observe() -- d'abord relever un echange fait juste avant par le joueur
		quiet_for(2) -- ce qui change maintenant vient d'ItemRack
	end
	if set and not internal then
		-- equiper un set contenant le slot relance sa queue
		for i=1,table.getn(SLOTS) do
			if set[SLOTS[i]] then
				paused()[SLOTS[i]] = nil
			end
		end
	end
	if set and not internal and not deferred then
		owners = {}
		for i=1,table.getn(SLOTS) do
			local _,owner = Q.GetActive(SLOTS[i])
			owners[SLOTS[i]] = owner
		end
		saved,added = substitute(set)
	end

	equipping = equipping+1
	equip(setname)
	equipping = equipping-1

	if saved then
		restore(set,saved)
		if added then
			set[OFFHAND] = nil
		end
		local _,_,removed = string.find(setname,"^Rack%-Unequip%-(.+)$")
		if not removed then
			keep_old(set,setname,saved)
		end
		for slot,info in pairs(saved) do
			if owners[slot] then
				-- en combat l'objet choisi n'est pas encore porte : memoriser aussi l'actuel
				local prev
				if was_placed(slot,owners[slot],info.before) then
					prev = info.before
				end
				placed()[slot] = { set=owners[slot], id=info.chosen, prev=prev }
			end
		end
	end
end

-- un set dont la queue a change un objet reste considere comme equipe
local original_is_equipped = Rack.IsSetEquipped
Rack.IsSetEquipped = function(setname)
	local set = setname and logged_in() and Q.GetSet(setname)
	if not set or equipping>0 then
		return original_is_equipped(setname)
	end

	local saved = {}
	for i=1,table.getn(SLOTS) do
		local slot = SLOTS[i]
		local queue,owner = Q.GetActive(slot)
		if set[slot] and queue and owner==setname and not is_paused(slot) then
			local current = Rack.CombatQueue[slot] or worn_id(slot)
			if current and is_above_stop(queue.list,current) then
				saved[slot] = { id=set[slot].id, name=set[slot].name }
				set[slot].id = current
			end
		end
	end

	-- la queue de la main droite a mis une arme a deux mains : main gauche vide attendue
	local queue,owner = Q.GetActive(MAINHAND)
	if set[OFFHAND] and queue and owner==setname and not is_paused(MAINHAND) and not worn_id(OFFHAND) then
		local current = Rack.CombatQueue[MAINHAND] or worn_id(MAINHAND)
		if current and is_two_hand(current) and is_above_stop(queue.list,current) then
			saved[OFFHAND] = saved[OFFHAND] or { id=set[OFFHAND].id, name=set[OFFHAND].name }
			set[OFFHAND].id = 0
		end
	end

	local result = original_is_equipped(setname)
	restore(set,saved)
	return result
end

--[[ Choix manuel mis en attente (menu d'ItemRack en combat) ]]

local original_combat_queue = Rack.AddToCombatQueue
Rack.AddToCombatQueue = function(slot,id)
	local before = Rack.CombatQueue[slot]
	original_combat_queue(slot,id)
	-- equipping==0 : la demande ne vient pas d'un set
	if equipping==0 and logged_in() then
		if Rack.CombatQueue[slot] then
			local was = paused()[slot]
			manual_swap(slot,id)
			if not was and paused()[slot] then
				picked[slot] = true
			end
		elseif before and picked[slot] then -- choix annule : rien ne changera
			paused()[slot] = nil
			picked[slot] = nil
		end
	end
end

--[[ Enregistrement d'un set ]]

-- un set enregistre contient ce qui est porte : il devient le set actif de ses slots
local original_save = ItemRack_Sets_Save_OnClick
ItemRack_Sets_Save_OnClick = function()
	local setname = ItemRack_Sets_Name:GetText()
	original_save()
	if setname and setname~="" and logged_in() and Q.GetSet(setname) then
		Q.Claim(setname)
		local set = Q.GetSet(setname)
		for i=1,table.getn(SLOTS) do
			if set[SLOTS[i]] then
				paused()[SLOTS[i]] = nil
			end
		end
	end
end

--[[ Engrenage sur la barre ItemRack ]]

local GEAR_TEXTURE = "Interface\\AddOns\\ItemRack\\ItemRackQueue-Gear"
local COLORS = {
	active = { 1, .78, .2 },    -- dore : la queue agit
	delay = { .82, .82, .82 },  -- gris : on attend la fin du Delay
	paused = { 1, .22, .18 },   -- rouge : echange manuel ou Pause Queue
}

-- etat de la queue d'un slot, d'apres l'objet porte
local function gear_state(slot)
	if is_paused(slot) then
		return "paused"
	end
	local id = worn_id(slot)
	local reason = id and holding(slot,id)
	if reason=="kept (Pause Queue)" then
		return "paused"
	elseif reason=="waiting (Delay)" then
		return "delay"
	end
	return "active"
end

local gears = {}
for i=1,table.getn(SLOTS) do
	local button = getglobal("ItemRackInv"..SLOTS[i])
	local frame = CreateFrame("Frame",nil,button)
	frame:SetAllPoints(button)
	frame:SetFrameLevel(button:GetFrameLevel()+2)
	-- engrenage en haut a droite
	frame.gear = frame:CreateTexture(nil,"OVERLAY")
	frame.gear:SetWidth(16)
	frame.gear:SetHeight(16)
	frame.gear:SetPoint("TOPRIGHT",frame,"TOPRIGHT",1,1)
	frame.gear:SetTexture(GEAR_TEXTURE)
	-- objet suivant en haut a gauche, comme l'attente de combat d'ItemRack
	frame.nextItem = frame:CreateTexture(nil,"OVERLAY")
	frame.nextItem:SetWidth(20)
	frame.nextItem:SetHeight(20)
	frame.nextItem:SetPoint("TOPLEFT",frame,"TOPLEFT",-2,2)
	frame.nextItem:Hide()
	frame:Hide()
	gears[SLOTS[i]] = frame
end

function Engine.UpdateGears()
	if not logged_in() then return end
	local combat = UnitAffectingCombat("player")
	local dead = Rack.IsPlayerReallyDead()
	local taken = {}
	for i=1,table.getn(SLOTS) do
		local slot = SLOTS[i]
		local frame = gears[slot]
		local queue = Q.GetActive(slot)
		if queue then
			local color = COLORS[gear_state(slot)]
			frame.gear:SetVertexColor(color[1],color[2],color[3])
			frame:Show()

			-- en combat ou mort : montrer ce qui sera equipe ensuite
			local bag,bagSlot
			local waiting = dead or (combat and not Rack.SlotInfo[slot].swappable)
			if waiting and not Rack.CombatQueue[slot] and not is_paused(slot) then
				bag,bagSlot = Engine.Decide(slot,queue,taken)
			end
			if bag then
				taken[bag..":"..bagSlot] = true
				local texture = GetContainerItemInfo(bag,bagSlot)
				frame.nextItem:SetTexture(texture)
				frame.nextItem:Show()
			else
				frame.nextItem:Hide()
			end
		else
			frame:Hide()
		end
	end
end

--[[ Boucle et commande de diagnostic ]]

local elapsed = 0
local frame = CreateFrame("Frame","ItemRackQueue_EngineFrame")
-- apres un chargement, laisser a l'inventaire le temps d'arriver
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent",function()
	quiet_for(5)
end)
frame:SetScript("OnUpdate",function()
	elapsed = elapsed+arg1
	if elapsed<1 then return end
	elapsed = 0
	Engine.Observe()
	Engine.Tick()
	Engine.UpdateGears()
end)

local original_slash = Q.SlashHandler
SlashCmdList["ItemRackQueueCOMMAND"] = function(input)
	if string.lower(input or "")=="status" then
		local any
		for i=1,table.getn(SLOTS) do
			local _,owner = Q.GetActive(SLOTS[i])
			if owner then
				msg("slot "..SLOTS[i]..": "..process(SLOTS[i],false))
				any = true
			end
		end
		if not any then
			msg("no slot is driven by a set")
		end
		return
	end
	original_slash(input)
	if not input or input=="" then
		DEFAULT_CHAT_FRAME:AddMessage("/irq status")
	end
end
