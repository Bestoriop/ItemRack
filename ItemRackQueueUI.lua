--[[ ItemRackQueueUI : edition des queues dans la fenetre des sets

	Lot 2 : interface uniquement. Aucun objet n'est equipe par ce fichier.
	ItemRack.lua n'est pas modifie : les fonctions utiles sont accrochees ici.
]]

local Q = ItemRackQueue

local UI = {
	slot = nil,     -- slot affiche, nil si la vue est fermee
	setname = nil,  -- set affiche
	selected = nil, -- position selectionnee dans la liste
}
Q.UI = UI

local ROWS = 6
local ROW_HEIGHT = 20
local ICON_TEXTURE = "Interface\\Icons\\INV_Misc_Gear_01"

local slot_suffix = { [11]=" 1", [12]=" 2", [13]=" 1", [14]=" 2" }

local function slot_label(slot)
	return ItemRack.Indexes[slot].name..(slot_suffix[slot] or "")
end

local function current_setname()
	return ItemRack_Sets_Name:GetText() or ""
end

-- slot coche dans la fenetre
local function is_ticked(slot)
	return ItemRack.SetBuild and ItemRack.SetBuild[slot]==1
end

-- slot coche et present dans le set enregistre
local function is_editable(slot)
	return is_ticked(slot) and Q.IsSlotInSet(current_setname(),slot)
end

local function tooltips_on()
	return ItemRack_Settings.ShowTooltips~="OFF"
end

local function base_item(id)
	local _,_,base = string.find(id or "","^(%d+)")
	return tonumber(base)
end

local function selected_item()
	local queue = UI.slot and Q.Get(UI.setname,UI.slot)
	local id = queue and UI.selected and queue.list[UI.selected]
	if id and id~=Q.STOP then
		return id
	end
end

--[[ Icones sur les slots ]]

function UI.UpdateIcons()
	-- les icones n'apparaissent que dans l'onglet des sets
	local on_sets_tab = ItemRack.SelectedTab==2
	for slot=1,19 do
		local button = getglobal("ItemRack_Sets_Inv"..slot.."Queue")
		if on_sets_tab then
			local queue = is_editable(slot) and Q.Get(current_setname(),slot)
			local lit = queue and queue.enabled
			SetDesaturation(button.icon,not lit and 1 or nil)
			if lit then
				button.icon:SetVertexColor(1,1,1)
			else
				button.icon:SetVertexColor(.5,.5,.5)
			end
			button:Show()
		else
			button:Hide()
		end
	end
end

local function icon_tooltip()
	if not tooltips_on() then return end
	local slot = this.slot
	GameTooltip:SetOwner(this,"ANCHOR_RIGHT")
	GameTooltip:AddLine("Queue : "..slot_label(slot))
	if not is_ticked(slot) then
		GameTooltip:AddLine("Slot inactif",.6,.6,.6)
	elseif not is_editable(slot) then
		GameTooltip:AddLine("Enregistre le set (Save) pour configurer ce slot",1,.5,.5)
	else
		local queue = Q.Get(current_setname(),slot)
		if queue and queue.enabled then
			GameTooltip:AddLine("Queue active",.3,1,.3)
		else
			GameTooltip:AddLine("Cliquer pour configurer",.8,.8,.8)
		end
	end
	GameTooltip:Show()
end

local function icon_click()
	local slot = this.slot
	if not is_editable(slot) then return end
	PlaySound("igMainMenuOptionCheckBoxOn")
	ItemRack_MenuFrame:Hide()
	if UI.slot==slot then
		UI.Close()
	else
		UI.Open(slot)
	end
end

-- le nom commence par ItemRack_Sets_Inv : ItemRack garde ainsi son menu ouvert
local function create_icon(slot)
	local parent = getglobal("ItemRack_Sets_Inv"..slot)
	local button = CreateFrame("Button","ItemRack_Sets_Inv"..slot.."Queue",parent)
	button.slot = slot
	button:SetWidth(15)
	button:SetHeight(15)
	button:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT",1,-1)
	button.icon = button:CreateTexture(nil,"ARTWORK")
	button.icon:SetAllPoints(button)
	button.icon:SetTexture(ICON_TEXTURE)
	button.icon:SetTexCoord(.08,.92,.08,.92)
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
	button:SetScript("OnClick",icon_click)
	button:SetScript("OnEnter",icon_tooltip)
	button:SetScript("OnLeave",function() GameTooltip:Hide() end)
	button:Hide()
end

--[[ Vue centrale ]]

local view = CreateFrame("Frame","ItemRackQueue_View",ItemRack_SetsFrame)
view:Hide()
view:SetWidth(186)
view:SetHeight(270)
view:SetPoint("TOP",ItemRack_SetsFrame,"TOP",0,-20)
view:SetBackdrop({
	bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
	edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
	tile = true, tileSize = 16, edgeSize = 9,
	insets = { left=3, right=3, top=6, bottom=6 },
})
view:SetBackdropColor(.25,.25,.25,1)

local function label(parent,font,x,y,width)
	local text = parent:CreateFontString(nil,"ARTWORK",font)
	text:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
	text:SetWidth(width)
	text:SetHeight(12)
	text:SetJustifyH("LEFT")
	return text
end

local title_set = label(view,"GameFontNormalSmall",10,-10,118)
local title_slot = label(view,"GameFontHighlightSmall",10,-23,118)

local function push_button(name,text,width,x,y,onclick)
	local button = CreateFrame("Button",name,view,"UIPanelButtonTemplate")
	button:SetWidth(width)
	button:SetHeight(18)
	button:SetPoint("TOPLEFT",view,"TOPLEFT",x,y)
	button:SetText(text)
	button:SetScript("OnClick",onclick)
	return button
end

local function check_button(name,text,x,y,onclick)
	local button = CreateFrame("CheckButton",name,view,"UICheckButtonTemplate")
	button:SetWidth(20)
	button:SetHeight(20)
	button:SetPoint("TOPLEFT",view,"TOPLEFT",x,y)
	getglobal(name.."Text"):SetText(text)
	button:SetScript("OnClick",onclick)
	return button
end

push_button("ItemRackQueue_Back","Retour",50,129,-10,function()
	PlaySound("GAMEGENERICBUTTONPRESS")
	UI.Close()
end)

local enabled_check = check_button("ItemRackQueue_Enabled","Queue active",8,-36,function()
	Q.SetEnabled(UI.setname,UI.slot,this:GetChecked())
	UI.UpdateIcons()
end)

-- liste

local scroll = CreateFrame("ScrollFrame","ItemRackQueue_Scroll",view,"FauxScrollFrameTemplate")
scroll:SetWidth(150)
scroll:SetHeight(ROWS*ROW_HEIGHT)
scroll:SetPoint("TOPLEFT",view,"TOPLEFT",8,-58)
scroll:SetScript("OnVerticalScroll",function()
	FauxScrollFrame_OnVerticalScroll(ROW_HEIGHT,UI.Update)
end)

local function row_tooltip()
	local queue = Q.Get(UI.setname,UI.slot)
	local id = queue and queue.list[this.index]
	if not id or not tooltips_on() then return end
	GameTooltip:SetOwner(this,"ANCHOR_RIGHT")
	if id==Q.STOP then
		GameTooltip:AddLine("Arret de la queue")
		GameTooltip:AddLine("Les objets places sous cette ligne ne sont pas utilises.",.8,.8,.8,1)
	elseif GetItemInfo(base_item(id)) then
		GameTooltip:SetHyperlink("item:"..id..":0")
	else
		GameTooltip:AddLine(Rack.GetNameByID(id) or ("objet "..id))
	end
	if id~=Q.STOP and not Q.IsCarried(id) then
		GameTooltip:AddLine("Absent : clic droit pour retirer",1,.5,.5)
	end
	GameTooltip:Show()
end

-- clic droit : retire un objet absent. La selection suit son objet.
local function remove_row(index)
	if not Q.Remove(UI.setname,UI.slot,index) then return end
	GameTooltip:Hide()
	if UI.selected==index then
		UI.selected = nil
	elseif UI.selected and UI.selected>index then
		UI.selected = UI.selected-1
	end
	local count = table.getn(Q.Get(UI.setname,UI.slot).list)
	local offset = math.max(0,math.min(FauxScrollFrame_GetOffset(ItemRackQueue_Scroll),count-ROWS))
	FauxScrollFrame_SetOffset(ItemRackQueue_Scroll,offset)
	ItemRackQueue_ScrollScrollBar:SetValue(offset*ROW_HEIGHT)
	UI.Update()
end

local function row_click()
	ItemRackQueue_Delay:ClearFocus()
	if arg1=="RightButton" then
		remove_row(this.index)
		return
	end
	UI.selected = this.index
	UI.Update()
end

local rows = {}
for i=1,ROWS do
	local row = CreateFrame("Button","ItemRackQueue_Row"..i,view,"ItemRackSetsCompactTemplate")
	row:SetWidth(150)
	row:SetPoint("TOPLEFT",view,"TOPLEFT",10,-58-(i-1)*ROW_HEIGHT)
	row:SetFrameLevel(scroll:GetFrameLevel()+2)
	row:RegisterForClicks("LeftButtonUp","RightButtonUp")
	row:SetScript("OnClick",row_click)
	row:SetScript("OnEnter",row_tooltip)
	row:SetScript("OnLeave",function() GameTooltip:Hide() end)
	row.icon = getglobal("ItemRackQueue_Row"..i.."Icon")
	row.text = getglobal("ItemRackQueue_Row"..i.."Name")
	row.mark = row:CreateFontString(nil,"ARTWORK","GameFontNormalSmall")
	row.mark:SetPoint("RIGHT",row,"RIGHT",0,0)
	rows[i] = row
end

-- deplacements

local function move(direction)
	if not UI.selected then return end
	ItemRackQueue_Delay:ClearFocus()
	UI.selected = Q.Move(UI.setname,UI.slot,UI.selected,direction) or UI.selected
	UI.ShowSelected()
	UI.Update()
end

local move_buttons = {
	push_button("ItemRackQueue_Top","Top",42,9,-182,function() move("top") end),
	push_button("ItemRackQueue_Up","Haut",42,51,-182,function() move("up") end),
	push_button("ItemRackQueue_Down","Bas",42,93,-182,function() move("down") end),
	push_button("ItemRackQueue_Bottom","Fin",42,135,-182,function() move("bottom") end),
}

-- options de l'objet selectionne (communes a tous les sets)

local item_title = label(view,"GameFontNormalSmall",10,-205,168)

local priority_check = check_button("ItemRackQueue_Priority","Priority",8,-218,function()
	local id = selected_item()
	if id then Q.SetStat(id,"priority",this:GetChecked() and 1 or nil) end
end)

local keep_check = check_button("ItemRackQueue_Keep","Keep",96,-218,function()
	local id = selected_item()
	if id then Q.SetStat(id,"keep",this:GetChecked() and 1 or nil) end
end)

local delay_label = label(view,"GameFontHighlightSmall",12,-247,60)
delay_label:SetText("Delay (s)")

local delay_box = CreateFrame("EditBox","ItemRackQueue_Delay",view,"InputBoxTemplate")
delay_box:SetWidth(44)
delay_box:SetHeight(18)
delay_box:SetPoint("TOPLEFT",view,"TOPLEFT",78,-243)
delay_box:SetAutoFocus(false)
delay_box:SetNumeric(true)
delay_box:SetMaxLetters(4)
delay_box:SetScript("OnEscapePressed",function() this:ClearFocus() end)
delay_box:SetScript("OnEnterPressed",function() this:ClearFocus() end)
delay_box:SetScript("OnTextChanged",function()
	local id = selected_item()
	if id then Q.SetStat(id,"delay",tonumber(this:GetText()) or 0) end
end)

local function show_if(frame,condition)
	if condition then
		frame:Show()
	else
		frame:Hide()
	end
end

-- fait defiler la liste pour garder la ligne selectionnee visible
function UI.ShowSelected()
	local offset = FauxScrollFrame_GetOffset(scroll)
	local wanted = offset
	if UI.selected<=offset then
		wanted = UI.selected-1
	elseif UI.selected>offset+ROWS then
		wanted = UI.selected-ROWS
	end
	if wanted~=offset then
		FauxScrollFrame_SetOffset(scroll,wanted)
		ItemRackQueue_ScrollScrollBar:SetValue(wanted*ROW_HEIGHT)
	end
end

function UI.Update()
	local queue = UI.slot and Q.Get(UI.setname,UI.slot)
	if not queue then return end

	local list = queue.list
	local count = table.getn(list)
	local set_item = Q.GetSet(UI.setname)[UI.slot].id

	local stop = count+1
	for i=1,count do
		if list[i]==Q.STOP then stop = i end
	end

	title_set:SetText(UI.setname)
	title_slot:SetText(slot_label(UI.slot))
	enabled_check:SetChecked(queue.enabled)

	FauxScrollFrame_Update(scroll,count,ROWS,ROW_HEIGHT)
	local offset = FauxScrollFrame_GetOffset(scroll)

	for i=1,ROWS do
		local row = rows[i]
		local index = offset+i
		local id = list[index]
		if id then
			row.index = index
			row.mark:SetText(id==set_item and "set" or "")
			if id==Q.STOP then
				row.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
				row.text:SetText("-- stop --")
				row.text:SetTextColor(1,1,1)
			else
				local name,texture = Rack.GetNameByID(id)
				local _,_,quality = GetItemInfo(base_item(id))
				row.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
				row.text:SetText(name or ("objet "..id))
				if quality then
					local r,g,b = GetItemQualityColor(quality)
					row.text:SetTextColor(r,g,b)
				else
					row.text:SetTextColor(1,1,1)
				end
			end
			-- les objets sous le stop sont attenues
			row:SetAlpha(index>stop and .45 or 1)
			if index==UI.selected then
				row:LockHighlight()
			else
				row:UnlockHighlight()
			end
			row:Show()
		else
			row:Hide()
		end
	end

	for i=1,4 do
		local up = i<=2
		if UI.selected and (up and UI.selected>1 or not up and UI.selected<count) then
			move_buttons[i]:Enable()
		else
			move_buttons[i]:Disable()
		end
	end

	local id = selected_item()
	show_if(priority_check,id)
	show_if(keep_check,id)
	show_if(delay_label,id)
	show_if(delay_box,id)
	if id then
		local stats = Q.GetStats(id) or {}
		item_title:SetText("Tous les sets : "..(Rack.GetNameByID(id) or id))
		priority_check:SetChecked(stats.priority)
		keep_check:SetChecked(stats.keep)
		local text = stats.delay and tostring(stats.delay) or ""
		if delay_box:GetText()~=text then
			delay_box:SetText(text)
		end
	else
		item_title:SetText("Selectionne un objet")
	end
end

function UI.Open(slot)
	local setname = current_setname()
	if not Q.Create(setname,slot) then return end

	UI.slot = slot
	UI.setname = setname
	UI.selected = nil

	ItemRack_Sets_SetSelect:Hide() -- avant : son OnHide reaffiche l'onglet
	ItemRack_Sets_SubFrame2:Hide()
	FauxScrollFrame_SetOffset(scroll,0)
	ItemRackQueue_ScrollScrollBar:SetValue(0)
	delay_box:ClearFocus()
	view:Show()
	UI.Update()
	UI.UpdateIcons()
end

local function hide_view()
	delay_box:ClearFocus()
	UI.slot, UI.setname, UI.selected = nil, nil, nil
	view:Hide()
end

-- bouton Retour : revient a l'onglet en cours
function UI.Close()
	hide_view()
	ItemRack_Tab()
end

--[[ Accroches sur ItemRack ]]

for slot=1,19 do
	create_icon(slot)
end

local original_tab = ItemRack_Tab
ItemRack_Tab = function(tab)
	hide_view()
	original_tab(tab)
	UI.UpdateIcons()
end

local original_toggle = ItemRack_Sets_InvToggle
ItemRack_Sets_InvToggle = function()
	local slot = this:GetID()
	original_toggle()
	if UI.slot==slot and not is_ticked(slot) then
		UI.Close()
	else
		UI.UpdateIcons()
	end
end

local original_saved_click = ItemRack_Sets_Saved_OnClick
ItemRack_Sets_Saved_OnClick = function(button)
	original_saved_click(button)
	UI.UpdateIcons()
end

local original_save = ItemRack_Sets_Save_OnClick
ItemRack_Sets_Save_OnClick = function()
	original_save()
	UI.UpdateIcons()
end

local original_remove = ItemRack_Sets_Remove_OnClick
ItemRack_Sets_Remove_OnClick = function()
	original_remove()
	UI.UpdateIcons()
end

local original_name_changed = ItemRack_Sets_Name_OnTextChanged
ItemRack_Sets_Name_OnTextChanged = function()
	original_name_changed()
	UI.UpdateIcons()
end
