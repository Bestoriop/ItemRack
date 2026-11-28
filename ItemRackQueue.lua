--[[ ItemRackQueue : queues propres a chaque set

	Donnees et choix de la queue active. Les echanges automatiques sont dans ItemRackQueueEngine.lua.

	Rack_User[user].Sets[setname].queues[slot] = {
		enabled = 1 ou nil,
		list = { "itemID:enchant:suffix", ..., "stop", ... }
	}
	Rack_User[user].QueueStats[itemID de base] = { priority=1, keep=1, delay=secondes }
	Les stats sont par objet et communes a tous les sets.

	Rack_User[user].QueueOwners[slot] = { "PVP", "Mount" }
	Pile des sets equipes pour ce slot : le dernier de la liste pilote le slot.
]]

ItemRackQueue = {}

ItemRackQueue.STOP = "stop"

-- les munitions (slot 0) n'ont pas de queue
local FIRST_SLOT, LAST_SLOT = 1, 19

local function msg(text)
	DEFAULT_CHAT_FRAME:AddMessage("|cFF66AAFFItemRack Queue:|r "..text)
end

-- meme cle que celle utilisee par ItemRack.lua
local function get_user()
	return UnitName("player").." of "..GetRealmName()
end

local function base_id(id)
	local _,_,base = string.find(id or "","^(%d+)")
	return base
end

local function find_in_list(list,value)
	for i=1,table.getn(list) do
		if list[i]==value then
			return i
		end
	end
end

--[[ Acces aux donnees ]]

function ItemRackQueue.GetSet(setname)
	local data = Rack_User and Rack_User[get_user()]
	return data and data.Sets[setname or ""]
end

-- une queue n'existe que pour un slot actif du set
function ItemRackQueue.IsSlotInSet(setname,slot)
	local set = ItemRackQueue.GetSet(setname)
	return set and slot and slot>=FIRST_SLOT and slot<=LAST_SLOT and set[slot] and true
end

-- renvoie la queue, ou nil si elle n'existe pas ou si le slot est inactif
function ItemRackQueue.Get(setname,slot)
	if ItemRackQueue.IsSlotInSet(setname,slot) then
		local set = ItemRackQueue.GetSet(setname)
		return set.queues and set.queues[slot]
	end
end

--[[ Recherche des objets equipables ]]

local function fits_slot(equipLoc,slot)
	if not equipLoc or not ItemRack.Indexes[slot][equipLoc] then
		return nil
	end
	if equipLoc=="INVTYPE_WEAPON" and slot==17 and not ItemRack.CanWearOneHandOffHand then
		return nil
	end
	return true
end

-- liste des ids equipables dans ce slot : objets portes puis objets des sacs
function ItemRackQueue.FindCandidates(slot)
	local found = {}

	local function add(id)
		if id and not find_in_list(found,id) then
			table.insert(found,id)
		end
	end

	-- le slot lui-meme d'abord, puis les autres (ex: l'autre trinket)
	local function check_worn(inv)
		if GetInventoryItemLink("player",inv) then
			local _,id,_,equipLoc = Rack.GetItemInfo(inv)
			if fits_slot(equipLoc,slot) then
				add(id)
			end
		end
	end

	check_worn(slot)
	for inv=FIRST_SLOT,LAST_SLOT do
		if inv~=slot then
			check_worn(inv)
		end
	end

	for bag=0,4 do
		for bagSlot=1,GetContainerNumSlots(bag) do
			if GetContainerItemLink(bag,bagSlot) then
				local _,id,_,equipLoc = Rack.GetItemInfo(bag,bagSlot)
				if fits_slot(equipLoc,slot) and ItemRack.PlayerCanWear(bag,bagSlot,slot) then
					add(id)
				end
			end
		end
	end

	return found
end

--[[ Creation et mise a jour ]]

-- ajoute en bas de liste les objets equipables encore absents
function ItemRackQueue.Refresh(setname,slot)
	local queue = ItemRackQueue.Get(setname,slot)
	if not queue then return end

	local candidates = ItemRackQueue.FindCandidates(slot)
	local present = {}
	for i=1,table.getn(candidates) do
		present[candidates[i]] = true
	end

	for i=1,table.getn(candidates) do
		local id = candidates[i]
		if not find_in_list(queue.list,id) then
			-- meme objet dont l'enchantement a change : on garde sa place
			local replaced
			for j=1,table.getn(queue.list) do
				local old = queue.list[j]
				if not replaced and not present[old] and base_id(old)==base_id(id) then
					queue.list[j] = id
					replaced = true
				end
			end
			if not replaced then
				table.insert(queue.list,id)
			end
		end
	end

	return queue
end

-- cree la queue (si besoin) : objet du set, stop, puis tous les autres
function ItemRackQueue.Create(setname,slot)
	if not ItemRackQueue.IsSlotInSet(setname,slot) then return end

	local set = ItemRackQueue.GetSet(setname)
	set.queues = set.queues or {}

	if not set.queues[slot] then
		local list = {}
		local setItem = set[slot].id
		if type(setItem)=="string" then -- 0 = slot vide, nil = objet jamais vu
			table.insert(list,setItem)
		end
		table.insert(list,ItemRackQueue.STOP)
		set.queues[slot] = { list=list }
	end

	return ItemRackQueue.Refresh(setname,slot)
end

function ItemRackQueue.Delete(setname,slot)
	local set = ItemRackQueue.GetSet(setname)
	if set and set.queues then
		set.queues[slot] = nil
	end
end

function ItemRackQueue.SetEnabled(setname,slot,enabled)
	local queue = ItemRackQueue.Get(setname,slot)
	if queue then
		queue.enabled = enabled and 1 or nil
		return true
	end
end

-- direction : "top", "up", "down" ou "bottom". Renvoie la nouvelle position.
function ItemRackQueue.Move(setname,slot,index,direction)
	local queue = ItemRackQueue.Get(setname,slot)
	if not queue or not queue.list[index or 0] then return end

	local count = table.getn(queue.list)
	local target
	if direction=="top" then
		target = 1
	elseif direction=="up" then
		target = math.max(1,index-1)
	elseif direction=="down" then
		target = math.min(count,index+1)
	elseif direction=="bottom" then
		target = count
	else
		return
	end

	local value = table.remove(queue.list,index)
	table.insert(queue.list,target,value)
	return target
end

-- vrai si l'objet est porte ou dans les sacs (la banque ne compte pas)
function ItemRackQueue.IsCarried(id)
	for inv=1,19 do
		if GetInventoryItemLink("player",inv) then
			local _,wornId = Rack.GetItemInfo(inv)
			if wornId==id then return true end
		end
	end
	for bag=0,4 do
		for bagSlot=1,GetContainerNumSlots(bag) do
			if GetContainerItemLink(bag,bagSlot) then
				local _,bagId = Rack.GetItemInfo(bag,bagSlot)
				if bagId==id then return true end
			end
		end
	end
end

-- retire de la liste un objet qui n'est plus porte ni dans les sacs
function ItemRackQueue.Remove(setname,slot,index)
	local queue = ItemRackQueue.Get(setname,slot)
	local id = queue and queue.list[index or 0]
	if id and id~=ItemRackQueue.STOP and not ItemRackQueue.IsCarried(id) then
		table.remove(queue.list,index)
		return true
	end
end

--[[ Options par objet (communes a tous les sets) ]]

function ItemRackQueue.GetStats(id)
	local data = Rack_User[get_user()]
	local base = base_id(id)
	return base and data.QueueStats and data.QueueStats[base]
end

-- key : "priority", "keep" ou "delay". value nil, false ou 0 efface.
function ItemRackQueue.SetStat(id,key,value)
	local data = Rack_User[get_user()]
	local base = base_id(id)
	if not base then return end

	data.QueueStats = data.QueueStats or {}
	local stats = data.QueueStats[base] or {}
	if value and value~=0 then
		stats[key] = value
	else
		stats[key] = nil
	end
	data.QueueStats[base] = next(stats) and stats or nil
end

--[[ Queue active : quel set pilote chaque slot ]]

local function get_owners()
	local data = Rack_User[get_user()]
	data.QueueOwners = data.QueueOwners or {}
	return data.QueueOwners
end

local function remove_name(stack,name)
	for i=table.getn(stack),1,-1 do
		if stack[i]==name then
			table.remove(stack,i)
		end
	end
end

-- le set equipe passe en tete sur chacun de ses slots
function ItemRackQueue.Claim(setname)
	local set = ItemRackQueue.GetSet(setname)
	if not set then return end

	local owners = get_owners()
	for slot=FIRST_SLOT,LAST_SLOT do
		if set[slot] then
			owners[slot] = owners[slot] or {}
			remove_name(owners[slot],setname)
			table.insert(owners[slot],setname)
		end
	end
end

-- le set retire rend ses slots au set precedent
function ItemRackQueue.Release(setname)
	if not ItemRackQueue.GetSet(setname) then return end

	local owners = get_owners()
	for slot=FIRST_SLOT,LAST_SLOT do
		if owners[slot] then
			remove_name(owners[slot],setname)
		end
	end
end

-- set qui pilote le slot, ou nil
function ItemRackQueue.GetOwner(slot)
	local stack = get_owners()[slot]
	if not stack then return end

	while table.getn(stack)>0 do
		local setname = stack[table.getn(stack)]
		if ItemRackQueue.IsSlotInSet(setname,slot) then
			return setname
		end
		table.remove(stack) -- set supprime, ou slot retire du set
	end
end

-- queue a appliquer sur le slot (nil si aucune) et set qui le pilote
function ItemRackQueue.GetActive(slot)
	local setname = ItemRackQueue.GetOwner(slot)
	local queue = setname and ItemRackQueue.Get(setname,slot)
	if queue and queue.enabled then
		return queue, setname
	end
	return nil, setname
end

function ItemRackQueue.ResetOwners()
	Rack_User[get_user()].QueueOwners = nil
end

-- tous les equipements et retraits de sets passent par Rack.EquipSet
local original_equip_set = Rack.EquipSet
Rack.EquipSet = function(setname)
	if setname then
		local _,_,removed = string.find(setname,"^Rack%-Unequip%-(.+)$")
		if removed then
			ItemRackQueue.Release(removed)
		elseif not string.find(setname,"^Rack%-") and not string.find(setname,"^ItemRack") then
			ItemRackQueue.Claim(setname)
		end
	end
	if ItemRackQueue.RunEquip then -- ItemRackQueueEngine.lua
		ItemRackQueue.RunEquip(setname,original_equip_set)
	else
		original_equip_set(setname)
	end
end

--[[ Commandes de test : /irq ]]

local slot_suffix = { [11]=" 1", [12]=" 2", [13]=" 1", [14]=" 2" }

function ItemRackQueue.PrintActive()
	local any
	msg("active queues")
	for slot=FIRST_SLOT,LAST_SLOT do
		local queue, setname = ItemRackQueue.GetActive(slot)
		if setname then
			any = true
			DEFAULT_CHAT_FRAME:AddMessage(ItemRack.Indexes[slot].name..(slot_suffix[slot] or "").." ("..slot.."): "..setname..(queue and " - queue enabled" or " - no queue"))
		end
	end
	if not any then
		DEFAULT_CHAT_FRAME:AddMessage("No set is driving any slot. Equip a set first.")
	end
end

local function item_label(id)
	if id==ItemRackQueue.STOP then
		return "-- stop --"
	end
	return Rack.GetNameByID(id) or ("item "..id)
end

function ItemRackQueue.Print(setname,slot)
	local queue = ItemRackQueue.Get(setname,slot)
	if not queue then
		msg("No queue for slot "..slot.." of set \""..setname.."\".")
		return
	end

	local set = ItemRackQueue.GetSet(setname)
	msg("\""..setname.."\" slot "..slot.." ("..(queue.enabled and "enabled" or "disabled")..")")
	for i=1,table.getn(queue.list) do
		local id = queue.list[i]
		local text = i..". "..item_label(id)
		if id==set[slot].id then
			text = text.." (set)"
		end
		local stats = id~=ItemRackQueue.STOP and ItemRackQueue.GetStats(id)
		if stats then
			if stats.priority then text = text.." [priority]" end
			if stats.keep then text = text.." [pause queue]" end
			if stats.delay then text = text.." [delay "..stats.delay.."]" end
		end
		DEFAULT_CHAT_FRAME:AddMessage(text)
	end
end

local function usage()
	msg("test commands (the set name always comes last)")
	DEFAULT_CHAT_FRAME:AddMessage("/irq create <slot> <set>")
	DEFAULT_CHAT_FRAME:AddMessage("/irq show <slot> <set>")
	DEFAULT_CHAT_FRAME:AddMessage("/irq on <slot> <set>   |   /irq off <slot> <set>")
	DEFAULT_CHAT_FRAME:AddMessage("/irq top|up|down|bottom <slot> <position> <set>")
	DEFAULT_CHAT_FRAME:AddMessage("/irq priority|pause <slot> <position> <0 or 1> <set>")
	DEFAULT_CHAT_FRAME:AddMessage("/irq delay <slot> <position> <seconds> <set>")
	DEFAULT_CHAT_FRAME:AddMessage("/irq delete <slot> <set>")
	DEFAULT_CHAT_FRAME:AddMessage("/irq active   |   /irq reset")
end

local moves = { top=true, up=true, down=true, bottom=true }
local stat_keys = { priority="priority", pause="keep", delay="delay" }

function ItemRackQueue.SlashHandler(input)
	local word = string.lower(input or "")
	if word=="active" then
		ItemRackQueue.PrintActive()
		return
	elseif word=="reset" then
		ItemRackQueue.ResetOwners()
		ItemRackQueue.PrintActive()
		return
	end

	local _,_,command,rest = string.find(input or "","^(%a+)%s+(.+)$")
	if not command then
		usage()
		return
	end
	command = string.lower(command)

	local slot, position, value, setname
	if moves[command] then
		_,_,slot,position,setname = string.find(rest,"^(%d+)%s+(%d+)%s+(.+)$")
	elseif stat_keys[command] then
		_,_,slot,position,value,setname = string.find(rest,"^(%d+)%s+(%d+)%s+(%d+)%s+(.+)$")
	else
		_,_,slot,setname = string.find(rest,"^(%d+)%s+(.+)$")
	end

	slot, position, value = tonumber(slot), tonumber(position), tonumber(value)
	if not slot then
		usage()
		return
	end
	if not ItemRackQueue.GetSet(setname) then
		msg("Set \""..setname.."\" not found (case sensitive).")
		return
	end
	if not ItemRackQueue.IsSlotInSet(setname,slot) then
		msg("Slot "..slot.." is not part of set \""..setname.."\".")
		return
	end

	if command=="create" then
		ItemRackQueue.Create(setname,slot)
	elseif command=="show" then
		ItemRackQueue.Refresh(setname,slot)
	elseif command=="delete" then
		ItemRackQueue.Delete(setname,slot)
	elseif command=="on" or command=="off" then
		ItemRackQueue.SetEnabled(setname,slot,command=="on")
	elseif moves[command] then
		ItemRackQueue.Move(setname,slot,position,command)
	elseif stat_keys[command] then
		local queue = ItemRackQueue.Get(setname,slot)
		local id = queue and queue.list[position]
		if id and id~=ItemRackQueue.STOP then
			if command~="delay" then
				value = value~=0 and 1 or nil
			end
			ItemRackQueue.SetStat(id,stat_keys[command],value)
		end
	else
		usage()
		return
	end

	ItemRackQueue.Print(setname,slot)
end

SlashCmdList["ItemRackQueueCOMMAND"] = ItemRackQueue.SlashHandler
SLASH_ItemRackQueueCOMMAND1 = "/irq"
