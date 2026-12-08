--[[
    Name: How Did I Get That?
    Author: Alfthebigheaded
]]
local mod = get_mod("how_did_I_get_that")

local hold_packages = mod:io_dofile("how_did_I_get_that/scripts/mods/how_did_I_get_that/utils/package_hold")
hold_packages()

local ViewElementGrid = require("scripts/ui/view_elements/view_element_grid/view_element_grid")
local Blueprints = mod:io_dofile("how_did_I_get_that/scripts/mods/how_did_I_get_that/how_did_I_get_that_blueprints")
local Definitions = mod:io_dofile("how_did_I_get_that/scripts/mods/how_did_I_get_that/how_did_I_get_that_definitions")
local InventoryViewDefinitions =
	require("scripts/ui/views/inventory_cosmetics_view/inventory_cosmetics_view_definitions")
local AchievementUIHelper = require("scripts/managers/achievements/utility/achievement_ui_helper")
local AchievementTypes = require("scripts/managers/achievements/achievement_types")
local UIWidget = require("scripts/managers/ui/ui_widget")
local MasterItems = require("scripts/backend/master_items")
local Items = require("scripts/utilities/items")
local InventoryCosmeticsView = require("scripts/ui/views/inventory_cosmetics_view/inventory_cosmetics_view")
local InventoryCosmeticsViewDefinitions = InventoryViewDefinitions

local Promise = require("scripts/foundation/utilities/promise")
local Archetypes = require("scripts/settings/archetype/archetypes")

local PENANCE_TRACK_ID = "dec942ce-b6ba-439c-95e2-022c5d71394d"
local commisary_cache
local commisary_cache_promise
local hestias_rewards_cache = {}
local hestias_cache_promise
local current_penance_points = 0

local function _aspect_ratio()
	local lookup = RESOLUTION_LOOKUP
	local width = lookup and lookup.width
	local height = lookup and lookup.height

	if not width or not height or height == 0 then
		return 0
	end

	return tonumber(string.format("%.1f", width / height)) or 0
end

mod.is_weapon_customization_installed = function(self)
	self.weapon_customization = self.weapon_customization or get_mod("weapon_customization")
end

mod:hook_safe(CLASS.InventoryCosmeticsView, "on_enter", function(self)
	-- Load cache with items
	mod.cache_hestias(self)
	mod.cache_commissary_cosmetics(self)
end)

mod:hook_safe(CLASS.InventoryCosmeticsView, "on_exit", function(self)
	-- clear cache
	commisary_cache = nil
	commisary_cache_promise = nil
	hestias_rewards_cache = {}
	hestias_cache_promise = nil
end)

mod:hook_safe(CLASS.InventoryWeaponCosmeticsView, "on_enter", function(self)
	mod.is_weapon_customization_installed(self)
	-- Load cache with items
	mod.cache_hestias(self)
	mod.cache_commissary_cosmetics(self)
end)

mod:hook_safe(CLASS.InventoryWeaponCosmeticsView, "on_exit", function(self)
	-- clear cache
	commisary_cache = nil
	commisary_cache_promise = nil
	hestias_rewards_cache = {}
	hestias_cache_promise = nil
end)

------------------------------------------------------------------------------------------------------
--- Hooks into the inventory weapons cosmetics view, on selecting any item.
------------------------------------------------------------------------------------------------------

mod:hook_safe(CLASS.InventoryWeaponCosmeticsView, "_preview_element", function(self, element)
	-- Extended Weapon Customization Compatability
	if self._context and self._context.customize_attachments then
		return
	end

	if element then
		self.real_item = element.real_item
		mod.display_obtained_weapon_cosmetic_view(self)
	end
end)

------------------------------------------------------------------------------------------------------
--- Hooks into the inventory cosmetics view, on selecting an item.
------------------------------------------------------------------------------------------------------
mod:hook_safe(CLASS.InventoryCosmeticsView, "_preview_element", function(self, element)
	mod.display_obtained_cosmetic_view(self)
end)

InventoryCosmeticsView._setup_side_panel = function(self, item, is_locked, dx, dy)
	self:_destroy_side_panel()

	if not item then
		return
	end

	local y_offset = 0
	local scenegraph_id = "side_panel_area"
	local scenegraph = self._ui_scenegraph and self._ui_scenegraph[scenegraph_id]
	local max_width = scenegraph and scenegraph.size and scenegraph.size[1] or 0
	local widgets = {}

	dx = dx or 0
	dy = dy or 0
	self._side_panel_widgets = widgets

	local function _add_text_widget(pass_template, text)
		text = text or ""

		local widget_definition = UIWidget.create_definition(pass_template, scenegraph_id, nil, { max_width, 0 })
		local widget = self:_create_widget(string.format("side_panel_widget_%d", #widgets), widget_definition)

		widget.content.text = text
		widget.offset[2] = y_offset

		local widget_text_style = widget.style and widget.style.text
		local text_height = 0

		if widget_text_style then
			local _, measured_height = self:_text_size(text, widget_text_style, {
				max_width,
				1080,
			})

			text_height = measured_height or 0
		end

		y_offset = y_offset + text_height

		if widget.content.size then
			widget.content.size[2] = text_height
		end

		widgets[#widgets + 1] = widget
	end

	local function _add_spacing(height)
		y_offset = y_offset + height
	end

	local properties_text = Items.item_property_text(item, true)
	local unlock_title, unlock_description = Items.obtained_display_name(item)

	if unlock_title and is_locked then
		unlock_title = string.format("%s %s", "", unlock_title)
	end

	local any_text = properties_text or unlock_title or unlock_description
	local should_display_side_panel = any_text

	if not should_display_side_panel then
		return
	end

	if properties_text then
		if #widgets > 0 then
			_add_spacing(24)
		end

		_add_text_widget(
			InventoryCosmeticsViewDefinitions.small_header_text_pass,
			Utf8.upper(Localize("loc_item_property_header"))
		)
		_add_spacing(8)
		_add_text_widget(InventoryCosmeticsViewDefinitions.small_body_text_pass, properties_text)
	end

	if unlock_title or unlock_description then
		if #widgets > 0 then
			_add_spacing(24)
		end

		_add_text_widget(
			InventoryCosmeticsViewDefinitions.big_header_text_pass,
			Utf8.upper(Localize("loc_item_source_obtained_title"))
		)
		_add_spacing(12)

		if unlock_title then
			_add_text_widget(InventoryCosmeticsViewDefinitions.big_body_text_pass, unlock_title)
		end

		if unlock_title and unlock_description then
			_add_spacing(8)
		end

		if unlock_description then
			-- _add_text_widget(InventoryCosmeticsViewDefinitions.big_details_text_pass, unlock_description)
		end

		if unlock_title then
			_add_spacing(8)
		end

		if unlock_title then
			_add_text_widget(InventoryCosmeticsViewDefinitions.big_details_text_pass, "")
		end
	end

	for i = 1, #widgets do
		local widget_offset = widgets[i].offset

		widget_offset[1] = dx
		widget_offset[2] = dy + widget_offset[2] - y_offset
	end
end

-- Removes all default "Obtained from:" elements so that I can add my own easier and more consistently...
local remove_obtained_from_elements = function(self)
	local widgets = self._side_panel_widgets

	if widgets then
		for i = #widgets, 1, -1 do
			local widget = widgets[i]

			if widget and widget.name and self._unregister_widget_name then
				self:_unregister_widget_name(widget.name)
			end

			table.remove(widgets, i)
		end
	end
end

mod.display_obtained_cosmetic_view = function(self)
	local selected_item = self._previewed_item

	if not selected_item then
		return
	end

	local selected_item_source = selected_item.source -- 1 = Penance, 2 = Commisary, 3 = Commodore's Vestures, 4 = Hestia's Blessings

	-- Hide penance view if present
	if self.penance_grid_view then
		self.penance_grid_view:set_visibility(false)
	end

	remove_obtained_from_elements(self)

	if selected_item_source == "penance" then
		mod.display_penances_inventory_view(self, selected_item)
	elseif selected_item_source == "credits_store" then
		mod.display_commisary_inventory_view(self, selected_item)
	elseif selected_item_source == "premium_store" then
		mod.display_commodores_vestures(self, selected_item)
	elseif selected_item_source == "penance_track" then
		mod.display_hestias_blessings_inventory_view(self, selected_item)
	else
		mod.fetch_unknown_item_source_text(self, selected_item, 0)
	end

	if self.penance_grid_view then
		local aspect_ratio = _aspect_ratio()

		if aspect_ratio > 2 and aspect_ratio < 2.5 then
			self.penance_grid_view:set_pivot_offset(900, 800)
		elseif aspect_ratio > 2.5 and aspect_ratio < 3 then
			self.penance_grid_view:set_pivot_offset(1250, 800)
		elseif aspect_ratio > 3 and aspect_ratio < 3.5 then
			self.penance_grid_view:set_pivot_offset(1400, 800)
		elseif aspect_ratio > 3.5 and aspect_ratio < 4 then
			self.penance_grid_view:set_pivot_offset(1550, 800)
		elseif aspect_ratio > 1.35 and aspect_ratio < 1.63 then
			self.penance_grid_view:set_pivot_offset(570, 900)
		elseif aspect_ratio > 1 and aspect_ratio < 1.35 then
			self.penance_grid_view:set_pivot_offset(570, 1000)
		else
			self.penance_grid_view:set_pivot_offset(570, 800)
		end
	end
end

mod.display_obtained_weapon_cosmetic_view = function(self)
	local real_item = self.real_item

	-- Hide penance view if present
	if self.penance_grid_view then
		self.penance_grid_view:set_visibility(false)
	end

	if real_item then
		-- Update: check for source
		if not real_item.__master_item and not real_item.source then
			return
		end

		local source = real_item.source or (real_item.__master_item and real_item.__master_item.source)

		-- sort out broken items
		-- Fix "Plasma Canister" trinket being set as a Hestia's reward - when it's actually a penance reward.
		if
			real_item.__master_item
			and real_item.__master_item.name == "content/items/weapons/player/trinkets/trinket_17b"
		then
			real_item.__master_item.source = "penance"
			source = "penance"
		end

		remove_obtained_from_elements(self)

		if source == "penance" then
			mod.display_penances_weapon_view(self, real_item)
		elseif source == "credits_store" then
			mod.display_commisary_weapon_view(self, real_item)
		elseif source == "premium_store" then
			mod.display_commodores_vestures_weapon_view(self, real_item)
		elseif source == "penance_track" then
			mod.display_hestias_blessings_weapon_view(self, real_item)
		else
			mod.fetch_unknown_item_source_text(self, real_item, 1)
		end

		if self.weapon_customization then
			if self.penance_grid_view then
				local aspect_ratio = _aspect_ratio()

				if aspect_ratio > 2 and aspect_ratio < 2.5 then
					self.penance_grid_view:set_pivot_offset(1700, 20)
				elseif aspect_ratio > 2.5 and aspect_ratio < 3 then
					self.penance_grid_view:set_pivot_offset(1900, 20)
				elseif aspect_ratio > 3 and aspect_ratio < 3.5 then
					self.penance_grid_view:set_pivot_offset(2000, 20)
				elseif aspect_ratio > 3.5 and aspect_ratio < 4 then
					self.penance_grid_view:set_pivot_offset(2300, 20)
				elseif aspect_ratio > 1.35 and aspect_ratio < 1.63 then
					self.penance_grid_view:set_pivot_offset(1250, 50)
				elseif aspect_ratio > 1 and aspect_ratio < 1.35 then
					self.penance_grid_view:set_pivot_offset(1200, 150)
				else
					self.penance_grid_view:set_pivot_offset(1200, 20)
				end
			end
		else
			if self.penance_grid_view then
				local aspect_ratio = _aspect_ratio()

				if aspect_ratio > 2 and aspect_ratio < 2.5 then
					self.penance_grid_view:set_pivot_offset(1000, 800)
				elseif aspect_ratio > 2.5 and aspect_ratio < 3 then
					self.penance_grid_view:set_pivot_offset(1350, 800)
				elseif aspect_ratio > 3 and aspect_ratio < 3.5 then
					self.penance_grid_view:set_pivot_offset(1500, 800)
				elseif aspect_ratio > 3.5 and aspect_ratio < 4 then
					self.penance_grid_view:set_pivot_offset(1650, 800)
				elseif aspect_ratio > 1.35 and aspect_ratio < 1.63 then
					self.penance_grid_view:set_pivot_offset(670, 900)
				elseif aspect_ratio > 1 and aspect_ratio < 1.35 then
					self.penance_grid_view:set_pivot_offset(670, 1000)
				else
					self.penance_grid_view:set_pivot_offset(670, 800)
				end
			end
		end
	end
end

mod.display_commodores_vestures = function(self, selected_item)
	local text = Localize("loc_premium_store_main_title")
	-- add new widgets...
	local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))
	mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)
	mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, text, -40)
end

------------------------------------------------------------------------------------------------------
--- For the inventory cosmetics view, displays the ordo docket cost of commisary items.
---@param selected_item any The selected item from the _preview_element function.
------------------------------------------------------------------------------------------------------
mod.display_commisary_inventory_view = function(self, selected_item)
	local selected_item_sku_name = selected_item and selected_item.display_name
	local selected_item_cost = 0
	local offer_found = false

	local function _display_offer(offers)
		if offers then
			for i = 1, #offers do
				local offer = offers[i]
				local sku = offer and offer.sku
				local price = offer and offer.price and offer.price.amount

				if sku and price and selected_item_sku_name == sku.name then
					selected_item_cost = price.amount

					local text = Localize("loc_cosmetics_vendor_view_title")
						.. mod:localize("ordo_docket_amount_text")
							:gsub("!content", mod.format_number(selected_item_cost))

					local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))
					mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)
					mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, text, -40)
					offer_found = true

					break
				end
			end
		end

		if not offer_found or not selected_item_cost or selected_item_cost == 0 then
			mod.fetch_unknown_item_source_text(self, selected_item, 0)
		end
	end

	local cache = commisary_cache

	if cache then
		_display_offer(cache.offers)
	else
		local promise = mod.cache_commissary_cosmetics(self)

		if promise then
			promise:next(function(result)
				if result then
					_display_offer(result.offers)
				else
					mod.fetch_unknown_item_source_text(self, selected_item, 0)
				end
			end)
		else
			mod.fetch_unknown_item_source_text(self, selected_item, 0)
		end
	end
end

------------------------------------------------------------------------------------------------------
--- For the inventory cosmetics view, gathers and displays required penances for the selected item in a grid view.
---@param selected_item any The selected item from the _preview_element function.
------------------------------------------------------------------------------------------------------
mod.display_penances_inventory_view = function(self, selected_item)
	local penance_list = {}
	local item_penance = selected_item and AchievementUIHelper.get_achievement_by_reward_item(selected_item)

	if item_penance then
		local requiredPenances = {}

		if item_penance.achievements then
			requiredPenances = table.keys(item_penance.achievements)
		elseif item_penance.id then
			requiredPenances[1] = item_penance.id
		end

		local achievement_manager = Managers.achievements
		local player_manager = Managers.player
		local penance_grid_settings = Definitions.penance_grid_settings

		if self.penance_grid_view and self._remove_element then
			self:_remove_element("penance_grid")
		end

		self.penance_grid_view = nil

		local penance_grid_view = self:_add_element(ViewElementGrid, "penance_grid", 100, penance_grid_settings)

		if not penance_grid_view then
			mod.fetch_unknown_item_source_text(self, selected_item, 0)

			return
		end

		self.penance_grid_view = penance_grid_view
		penance_grid_view:present_grid_layout({}, {})
		penance_grid_view:set_visibility(true)

		for i = 1, #requiredPenances do
			local currentAchievement = AchievementUIHelper.achievement_definition_by_id(requiredPenances[i])

			if currentAchievement and currentAchievement.id and achievement_manager and player_manager then
				local achievement_id = currentAchievement.id
				local achievement_definition = achievement_manager:achievement_definition(achievement_id)

				if achievement_definition then
					local progress = 0
					local goal = 1
					local player = player_manager:local_player_safe(1)
					local type_settings = AchievementTypes[achievement_definition.type]
					local has_progress_bar = player and type_settings and type_settings.get_progress ~= nil

					if has_progress_bar then
						local current_progress, current_goal =
							type_settings.get_progress(achievement_definition, player)

						progress = current_progress or progress
						goal = current_goal or goal
					end

					penance_list[#penance_list + 1] = {
						widget_type = "penance_list_item",
						achievement_definition = achievement_definition,
						progress = progress,
						goal = goal,
					}

					local sub_achievements = achievement_definition.achievements

					if sub_achievements then
						for sub_achievement_id, _ in pairs(sub_achievements) do
							local sub_achievement_definition =
								achievement_manager:achievement_definition(sub_achievement_id)

							if sub_achievement_definition then
								local sub_progress = 0
								local sub_goal = 1
								local sub_player = player_manager:local_player_safe(1)
								local sub_type_settings = AchievementTypes[sub_achievement_definition.type]
								local sub_has_progress_bar = sub_player
									and sub_type_settings
									and sub_type_settings.get_progress ~= nil

								if sub_has_progress_bar then
									local current_sub_progress, current_sub_goal =
										sub_type_settings.get_progress(sub_achievement_definition, sub_player)

									sub_progress = current_sub_progress or sub_progress
									sub_goal = current_sub_goal or sub_goal
								end

								local sub_is_completed = sub_player
									and achievement_manager:achievement_completed(sub_player, sub_achievement_id)

								if sub_is_completed and sub_progress < sub_goal then
									sub_progress = sub_goal
								end

								penance_list[#penance_list + 1] = {
									widget_type = "sub_penance_list_item",
									achievement_definition = sub_achievement_definition,
									progress = sub_progress,
									goal = sub_goal,
								}
							end
						end
					end
				end
			end
		end

		remove_obtained_from_elements(self)

		local text = mod:localize("penance_amount_singular_text")

		if #penance_list > 1 then
			text = mod:localize("penance_amount_multiple_text"):gsub("!content", mod.format_number(#penance_list))
		end

		local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))

		if text ~= "" then
			mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)
			mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, text, -40)

			self.penance_grid_view:present_grid_layout(penance_list, Blueprints)
		else
			self.penance_grid_view:set_visibility(false)
			mod.fetch_unknown_item_source_text(self, selected_item, 0)
		end
	else
		if self.penance_grid_view then
			self.penance_grid_view:set_visibility(false)
		end

		mod.fetch_unknown_item_source_text(self, selected_item, 0)
	end
end

------------------------------------------------------------------------------------------------------
--- For the inventory cosmetics view, displays the required number of penance points required for hestias blessing items.
---@param selected_item any The selected item from the _preview_element function.
------------------------------------------------------------------------------------------------------
mod.display_hestias_blessings_inventory_view = function(self, selected_item)
	local hestias_penance = {}
	local item_name = selected_item and selected_item.name

	if #hestias_rewards_cache < 1 then
		local promise = mod.cache_hestias(self)

		if promise then
			promise:next(function()
				local previewed_item = self._previewed_item

				if #hestias_rewards_cache > 0 and previewed_item and previewed_item.name == item_name then
					mod.display_hestias_blessings_inventory_view(self, previewed_item)
				end
			end)
		end

		return
	end

	for i = 1, #hestias_rewards_cache do
		local reward = hestias_rewards_cache[i]
		local items = reward and reward.items

		if items then
			for j = 1, #items do
				local item = items[j]

				if item and item.name == item_name then
					hestias_penance = reward

					break
				end
			end
		end

		if hestias_penance == reward then
			break
		end
	end

	if hestias_penance and hestias_penance.points_required then
		local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))
		mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)

		local text_required = mod:localize("hestias_blessings_obtained_text")
			:gsub("!content", mod.format_number(hestias_penance.points_required))
		mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, text_required, -40)

		local text_available = mod:localize("hestias_blessings_current_text")
			:gsub("!content", mod.format_number(current_penance_points))
		mod.create_text_widget(self, InventoryViewDefinitions.small_body_text_pass, text_available, -10)
	else
		mod.fetch_unknown_item_source_text(self, selected_item, 0)
	end
end

------------------------------------------------------------------------------------------------------
--- For the inventory cosmetics view, displays the required number of penance points required for hestias blessing items.
---@param selected_item any The selected item from the _preview_element function.
------------------------------------------------------------------------------------------------------
mod.display_commisary_weapon_view = function(self, selected_item)
	if not selected_item then
		return
	end

	local item_name = selected_item.display_name
		or (selected_item.__master_item and selected_item.__master_item.display_name)
	local selected_item_cost = 0
	local offer_found = false

	local function _display_offer(offers)
		if offers then
			for i = 1, #offers do
				local offer = offers[i]
				local sku = offer and offer.sku
				local price = offer and offer.price and offer.price.amount

				if sku and price and item_name == sku.name then
					selected_item_cost = price.amount

					local text = Localize("loc_cosmetics_vendor_view_title")
						.. mod:localize("ordo_docket_amount_text")
							:gsub("!content", mod.format_number(selected_item_cost))

					local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))
					mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)
					mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, text, -40)
					offer_found = true

					break
				end
			end
		end

		if not offer_found or not selected_item_cost or selected_item_cost == 0 then
			mod.fetch_unknown_item_source_text(self, selected_item, 1)
		end
	end

	local cache = commisary_cache

	if cache then
		_display_offer(cache.offers)
	else
		local promise = mod.cache_commissary_cosmetics(self)

		if promise then
			promise:next(function(result)
				if result then
					_display_offer(result.offers)
				else
					mod.fetch_unknown_item_source_text(self, selected_item, 1)
				end
			end)
		else
			mod.fetch_unknown_item_source_text(self, selected_item, 1)
		end
	end
end

------------------------------------------------------------------------------------------------------
--- Displays penance info for weapon cosmetics
---@param selected_item any The selected item from the _preview_element function.
------------------------------------------------------------------------------------------------------
mod.display_penances_weapon_view = function(self, selected_item)
	if not selected_item then
		return
	end

	local penance_list = {}
	local item_penance = AchievementUIHelper.get_achievement_by_reward_item(selected_item)

	if item_penance then
		local requiredPenances = {}

		if item_penance.achievements then
			requiredPenances = table.keys(item_penance.achievements)
		elseif item_penance.id then
			requiredPenances[1] = item_penance.id
		end

		local achievement_manager = Managers.achievements
		local player_manager = Managers.player
		local penance_grid_settings = Definitions.penance_grid_settings

		if self.penance_grid_view and self._remove_element then
			self:_remove_element("penance_grid")
		end

		self.penance_grid_view = nil

		local penance_grid_view = self:_add_element(ViewElementGrid, "penance_grid", 100, penance_grid_settings)

		if not penance_grid_view then
			mod.fetch_unknown_item_source_text(self, selected_item, 0)

			return
		end

		self.penance_grid_view = penance_grid_view
		penance_grid_view:present_grid_layout({}, {})
		penance_grid_view:set_visibility(true)

		for i = 1, #requiredPenances do
			local currentAchievement = AchievementUIHelper.achievement_definition_by_id(requiredPenances[i])

			if currentAchievement and currentAchievement.id and achievement_manager and player_manager then
				local achievement_id = currentAchievement.id
				local achievement_definition = achievement_manager:achievement_definition(achievement_id)

				if achievement_definition then
					local progress = 0
					local goal = 1
					local player = player_manager:local_player_safe(1)
					local type_settings = AchievementTypes[achievement_definition.type]
					local has_progress_bar = player and type_settings and type_settings.get_progress ~= nil
					local is_completed = player and achievement_manager:achievement_completed(player, achievement_id)

					if has_progress_bar then
						local current_progress, current_goal =
							type_settings.get_progress(achievement_definition, player)

						progress = current_progress or progress
						goal = current_goal or goal

						if is_completed and progress < goal then
							progress = goal
						end
					end

					penance_list[#penance_list + 1] = {
						widget_type = "penance_list_item",
						achievement_definition = achievement_definition,
						progress = progress,
						goal = goal,
					}

					local sub_achievements = achievement_definition.achievements

					if sub_achievements then
						for sub_achievement_id, _ in pairs(sub_achievements) do
							local sub_achievement_definition =
								achievement_manager:achievement_definition(sub_achievement_id)

							if sub_achievement_definition then
								local sub_progress = 0
								local sub_goal = 1
								local sub_player = player_manager:local_player_safe(1)
								local sub_type_settings = AchievementTypes[sub_achievement_definition.type]
								local sub_has_progress_bar = sub_player
									and sub_type_settings
									and sub_type_settings.get_progress ~= nil
								local sub_is_completed = sub_player
									and achievement_manager:achievement_completed(sub_player, sub_achievement_id)

								if sub_has_progress_bar then
									local current_sub_progress, current_sub_goal =
										sub_type_settings.get_progress(sub_achievement_definition, sub_player)

									sub_progress = current_sub_progress or sub_progress
									sub_goal = current_sub_goal or sub_goal

									if sub_is_completed and sub_progress < sub_goal then
										sub_progress = sub_goal
									end
								end

								penance_list[#penance_list + 1] = {
									widget_type = "sub_penance_list_item",
									achievement_definition = sub_achievement_definition,
									progress = sub_progress,
									goal = sub_goal,
								}
							end
						end
					end
				end
			end
		end

		remove_obtained_from_elements(self)

		local text = mod:localize("penance_amount_singular_text")

		if #penance_list > 1 then
			text = mod:localize("penance_amount_multiple_text"):gsub("!content", mod.format_number(#penance_list))
		end

		local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))

		mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)
		mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, text, -40)

		self.penance_grid_view:present_grid_layout(penance_list, Blueprints)
	else
		if self.penance_grid_view then
			self.penance_grid_view:set_visibility(false)
		end

		mod.fetch_unknown_item_source_text(self, selected_item, 1)
	end
end

------------------------------------------------------------------------------------------------------
--- Displays weapon cosmetics information for commodores vestures
---@param selected_item any The selected item from the _preview_element function.
------------------------------------------------------------------------------------------------------
mod.display_commodores_vestures_weapon_view = function(self, selected_item)
	local text = Localize("loc_premium_store_main_title")
	-- add new widgets...
	local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))
	mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)
	mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, text, -40)
end

------------------------------------------------------------------------------------------------------
--- Displays hestias blessing penance points for weapon cosmetics
---@param selected_item any The selected item from the _preview_element function.
------------------------------------------------------------------------------------------------------
mod.display_hestias_blessings_weapon_view = function(self, selected_item)
	if not selected_item then
		return
	end

	local hestias_penance = {}
	local item_name = selected_item.__master_item and selected_item.__master_item.name or selected_item.name

	if not item_name then
		return
	end

	if #hestias_rewards_cache < 1 then
		local promise = mod.cache_hestias(self)

		if promise then
			promise:next(function()
				local previewed_item = self.real_item or self._previewed_item
				local previewed_name = previewed_item
					and (previewed_item.__master_item and previewed_item.__master_item.name or previewed_item.name)

				if #hestias_rewards_cache > 0 and previewed_name == item_name then
					mod.display_hestias_blessings_weapon_view(self, previewed_item)
				end
			end)
		end

		return
	end

	for i = 1, #hestias_rewards_cache do
		local reward = hestias_rewards_cache[i]
		local items = reward and reward.items

		if items then
			for j = 1, #items do
				local item = items[j]

				if item and item.name == item_name then
					hestias_penance = reward

					break
				end
			end
		end

		if hestias_penance == reward then
			break
		end
	end

	if hestias_penance and hestias_penance.points_required then
		local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))
		mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)

		local text_required = mod:localize("hestias_blessings_obtained_text")
			:gsub("!content", mod.format_number(hestias_penance.points_required))
		mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, text_required, -40)

		local text_available = mod:localize("hestias_blessings_current_text")
			:gsub("!content", mod.format_number(current_penance_points))
		mod.create_text_widget(self, InventoryViewDefinitions.small_body_text_pass, text_available, -10)
	else
		mod.fetch_unknown_item_source_text(self, selected_item, 1)
	end
end

mod.fetch_unknown_item_source_text = function(self, selected_item, source)
	if not selected_item then
		return
	end

	local item_name = selected_item.name or (selected_item.__master_item and selected_item.__master_item.name)

	if not item_name then
		return
	end

	--Clipboard.put(item_name)

	local obtained_desc = string.upper(Localize("loc_item_source_obtained_title"))
	local name = item_name:lower()
	local widgets = self._side_panel_widgets

	if widgets then
		for i = #widgets, 1, -1 do
			local widget = widgets[i]

			if widget and widget.content and type(widget.content.text) == "string" then
				if string.find(widget.content.text, obtained_desc, 1, true) then
					if widget.name and self._unregister_widget_name then
						self:_unregister_widget_name(widget.name)
					end

					table.remove(widgets, i)

					local next_widget = widgets[i]

					if next_widget then
						if next_widget.name and self._unregister_widget_name then
							self:_unregister_widget_name(next_widget.name)
						end

						table.remove(widgets, i)
					end
				end
			end
		end
	end

	local special_sources = {
		{ -- Imperial/Deluxe/Skull Edition
			patterns = { "skull_edition" },
			desc_key = "imperial_edition",
			extra_names = {
				"content/items/2d/portrait_frames/special_deluxe_edition",
			},
		},
		{ -- ARBITES
			patterns = {},
			desc_key = "arbites_deluxe",
			extra_names = {
				"content/items/characters/player/human/gear_head/adamant_headgear_02_var_01",
				"content/items/characters/player/human/gear_upperbody/adamant_upperbody_e_var_01",
				"content/items/characters/player/human/gear_lowerbody/adamant_lowerbody_e_var_01",
				"content/items/2d/portrait_frames/class_adamant_deluxe",
				"content/items/characters/companion/companion_dog/gear_full/companion_dog_set_04_var_01",
				"content/items/weapons/player/skins/powermaul/powermaul_p2_deluxe01",
				"content/items/weapons/player/skins/shotgun/shotgun_p4_deluxe01",
			},
		},
		{ -- Twitch Drops
			patterns = { "twitch" },
			desc_key = "twitch_drop",
		},
		{ -- First Year/Atoma
			patterns = { "atoma" },
			desc_key = "first_year",
			extra_names = {
				"content/items/characters/player/human/backpacks/backpack_b_var_02",
				"content/items/2d/portrait_frames/achievements_47",
				"content/items/2d/portrait_frames/achievements_49",
			},
		},
		{ -- Beta
			patterns = { "beta" },
			desc_key = "beta",
		},
		{ -- Default/Prisoner
			patterns = { "prisoner" },
			desc_key = "default_item",
			extra_names = {
				"content/items/characters/player/human/gear_head/empty_headgear",
				"content/items/2d/portrait_frames/achievements_49",
				"content/items/2d/portrait_frames/portrait_frame_default",
				"content/items/2d/insignias/insignia_default",
				"content/items/animations/emotes/emote_human_personality_006_squat_01",
				"content/items/animations/emotes/emote_human_personality_005_kneel_01",
				"content/items/animations/emotes/emote_human_negative_001_refuse_01",
				"content/items/animations/emotes/emote_human_affirmative_001_thumbs_up_01",
				"content/items/animations/emotes/emote_human_greeting_002_wave_02",
				"content/items/animations/end_of_round/end_of_round_psyker_009",
				"content/items/animations/end_of_round/end_of_r`ound_veteran_003",
				"content/items/animations/end_of_round/end_of_round_zealot_001",
				"content/items/animations/emotes/emote_ogryn_personality_005_kneel_01",
				"content/items/animations/emotes/emote_ogryn_negative_002_head_shake_01",
				"content/items/animations/emotes/emote_ogryn_personality_004_pants_01",
				"content/items/animations/emotes/emote_ogryn_affirmative_006_thumbs_up_02",
				"content/items/animations/emotes/emote_ogryn_greeting_002_wave_02",
				"content/items/animations/end_of_round/end_of_round_ogryn_002",
				"content/items/titles/title_default",
				"content/items/characters/player/human/gear_head/adamant_headgear_01_var_01",
				"content/items/characters/player/human/gear_upperbody/adamant_upperbody_a_var_01",
				"content/items/characters/player/human/gear_lowerbody/adamant_lowerbody_a_var_01",
				"content/items/characters/player/human/backpacks/empty_backpack",
				"content/items/animations/end_of_round/end_of_round_adamant_001",
				"content/items/characters/companion/companion_dog/gear_full/companion_dog_set_03_var_01",
				"content/items/characters/player/human/gear_head/cryptic_headgear_10_var_04",
				"content/items/characters/player/human/gear_head/cryptic_headgear_10_var_01",
				"content/items/characters/player/human/gear_head/cryptic_headgear_10_var_02",
				"content/items/characters/player/human/gear_head/cryptic_headgear_10_var_03",
				"content/items/characters/companion/companion_servo_skull/gear_full/cryptic_servo_skull_scanning_var_01",
				"content/items/characters/player/human/gear_upperbody/cryptic_upperbody_b_var_04",
				"content/items/characters/player/human/gear_upperbody/cryptic_upperbody_b_var_01",
				"content/items/characters/player/human/gear_upperbody/cryptic_upperbody_b_var_02",
				"content/items/characters/player/human/gear_upperbody/cryptic_upperbody_b_var_03",
				"content/items/characters/player/human/gear_lowerbody/cryptic_lowerbody_b_var_04",
				"content/items/characters/player/human/gear_lowerbody/cryptic_lowerbody_b_var_01",
				"content/items/characters/player/human/gear_lowerbody/cryptic_lowerbody_b_var_02",
				"content/items/characters/player/human/gear_lowerbody/cryptic_lowerbody_b_var_03",
				"content/items/characters/player/human/backpacks/cryptic_backpack_d_var_01",
				"content/items/titles/penances/title_achievement_103",
				"content/items/animations/emotes/emote_cryptic_unique_001",
				"content/items/characters/player/human/gear_head/broker_headgear_15_var_03",
				"content/items/characters/player/human/gear_head/broker_headgear_15_var_02",
				"content/items/characters/player/human/gear_head/broker_headgear_15_var_01",
				"content/items/characters/player/human/gear_head/broker_headgear_15_var_04",
				"content/items/characters/player/human/gear_upperbody/broker_upperbody_progression_a_var_03",
				"content/items/characters/player/human/gear_upperbody/broker_upperbody_progression_a_var_02",
				"content/items/characters/player/human/gear_upperbody/broker_upperbody_progression_a_var_01",
				"content/items/characters/player/human/gear_upperbody/broker_upperbody_progression_a_var_04",
				"content/items/characters/player/human/gear_lowerbody/broker_lowerbody_progression_a_var_03",
				"content/items/characters/player/human/gear_lowerbody/broker_lowerbody_progression_a_var_02",
				"content/items/characters/player/human/gear_lowerbody/broker_lowerbody_progression_a_var_01",
				"content/items/characters/player/human/gear_lowerbody/broker_lowerbody_progression_a_var_04",
				"content/items/animations/end_of_round/end_of_round_broker_003",
				"content/items/animations/end_of_round/end_of_round_cryptic_001",
				"content/items/2d/portrait_frames/class_broker_rail_01",
				"content/items/2d/portrait_frames/class_broker_carnival_01",
				"content/items/2d/portrait_frames/class_broker_steel_01",
				"content/items/2d/portrait_frames/class_broker_water_01",
				"content/items/characters/player/human/gear_head/dauntless_headgear_01_var_01",
				"content/items/characters/player/human/gear_head/dauntless_headgear_01_var_02",
				"content/items/characters/player/human/gear_head/dauntless_headgear_01_var_03",
				"content/items/characters/player/human/gear_head/dauntless_headgear_01_var_04",
				"content/items/characters/player/human/gear_upperbody/dauntless_upperbody_a_var_01",
				"content/items/characters/player/human/gear_upperbody/dauntless_upperbody_a_var_02",
				"content/items/characters/player/human/gear_upperbody/dauntless_upperbody_a_var_03",
				"content/items/characters/player/human/gear_upperbody/dauntless_upperbody_a_var_04",
				"content/items/characters/player/human/gear_lowerbody/dauntless_lowerbody_a_var_01",
				"content/items/characters/player/human/gear_lowerbody/dauntless_lowerbody_a_var_02",
				"content/items/characters/player/human/gear_lowerbody/dauntless_lowerbody_a_var_03",
				"content/items/characters/player/human/gear_lowerbody/dauntless_lowerbody_a_var_04",
				"content/items/animations/end_of_round/end_of_round_dauntless_002",
			},
		},
		{ -- Pre-order
			patterns = { "pre_order" },
			desc_key = "pre_order",
			extra_names = { "content/items/weapons/player/trinkets/trinket_3d" },
		},
		{ -- Rogue Trader Crossover
			patterns = {},
			desc_key = "rogue_trader_crossover",
			extra_names = { "content/items/weapons/player/trinkets/trinket_18a" },
		},
		{ -- Surveyor of the Storm Live Event
			patterns = {},
			desc_key = "live_event_surveyor_of_the_storm",
			extra_names = { "content/items/2d/insignias/insignia_94" },
		},
		{ -- A day at the theatre Live Event
			patterns = {},
			desc_key = "live_event_day_at_the_theatre",
			extra_names = { "content/items/2d/insignias/insignia_event_hordes" },
		},
		{ -- Communication Breakdown Live Event
			patterns = {},
			desc_key = "live_event_communication_breakdown",
			extra_names = { "content/items/2d/insignias/insignia_event_hack" },
		},
		{ -- Admonition Ascendant Live Event
			patterns = {},
			desc_key = "live_event_admonition_ascendant",
			extra_names = { "content/items/2d/insignias/insignia_skull_week_2025" },
		},
		{ -- Warhammer Fest Live Event
			patterns = {},
			desc_key = "live_event_warhammer_fest",
			extra_names = { "content/items/2d/portrait_frames/events_warhammer_fest_01" },
		},
		{ -- Waking giants Live Event
			patterns = {},
			desc_key = "live_event_waking_giants",
			extra_names = { "content/items/2d/portrait_frames/class_ogryn_05_yellow" },
		},
		{ -- Grandfathers Gifts Live Event
			patterns = {},
			desc_key = "live_event_grandfather_gifts",
			extra_names = {
				"content/items/2d/portrait_frames/events_poxwalker",
			},
		},
		{ -- Grandfathers Gifts Live Event
			patterns = {},
			desc_key = "live_event_grandfather_gifts_2026",
			extra_names = {
				"content/items/2d/insignias/insignia_event_nurgle_explosion_2026",
			},
		},
		{ -- Developer Exclusive
			patterns = {},
			desc_key = "dev_exclusive",
			extra_names = { "content/items/2d/portrait_frames/developer_exclusive" },
		},
		{ -- Cry Havoc Live Event
			patterns = {},
			desc_key = "live_event_cry_havoc",
			extra_names = { "content/items/weapons/player/trinkets/trinket_15c" },
		},
		{ -- The Day of Atonement Live Event
			patterns = {},
			desc_key = "live_event_the_day_of_atonement",
			extra_names = { "content/items/2d/insignias/insignia_event_saint_b" },
		},
		{ -- Stolen Rations Live Event
			patterns = {},
			desc_key = "live_event_stolen_rations",
			extra_names = { "content/items/weapons/player/trinkets/trinket_21a" },
		},
		{ -- Smuggled Munitions Live Event
			patterns = {},
			desc_key = "live_event_smuggled_munitions",
			extra_names = { "content/items/2d/portrait_frames/events_plasma_smugglers" },
		},
		{ -- Light the Fuse Live Event
			patterns = {},
			desc_key = "live_event_light_the_fuse",
			extra_names = { "content/items/2d/insignias/insignia_event_explosions" },
		},
		{ -- Rotten Armour Live Event
			patterns = {},
			desc_key = "live_event_rotten_armour",
			extra_names = { "content/items/2d/portrait_frames/achievements_86" },
		},
		{ -- Inferno Live Event
			patterns = {},
			desc_key = "live_event_inferno",
			extra_names = { "content/items/2d/portrait_frames/events_spring_01" },
		},
		{ -- Cartel's Favour Live Event
			patterns = {},
			desc_key = "live_event_cartels_favour",
			extra_names = { "content/items/2d/insignias/insignia_event_stimms" },
		},
		{ -- Rumbling Giants Live Event
			patterns = {},
			desc_key = "live_event_rumbling_giants",
			extra_names = { "content/items/2d/insignias/insignia_event_abhuman_explosions" },
		},
		{ -- Deadside Patrol Live Event
			patterns = {},
			desc_key = "live_event_deadside_patrol",
			extra_names = { "content/items/2d/portrait_frames/events_play_expeditions" },
		},
		{ -- Warhammer Skulls 2023
			patterns = { "_skulls_" },
			desc_key = "skulls_2023",
			extra_names = {
				"content/items/characters/player/ogryn/gear_head/ogryn_skulls_headgear_01",
				"content/items/2d/portrait_frames/events_skulls_01",
			},
		},
		{ -- Warhammer Fest 2023
			patterns = { "wh_fest" },
			desc_key = "fest_2023",
			extra_names = { "content/items/characters/player/ogryn/gear_head/ogryn_wh_fest_headgear_01" },
		},
		{ -- Skitarii
			patterns = { "dlc_cryptic_deluxe" },
			desc_key = "cryptic_deluxe",
			extra_names = {},
		},
		{ -- hive scum
			patterns = { "dlc_broker_deluxe" },
			desc_key = "broker_deluxe",
			extra_names = {},
		},
		{ -- Live event: Nurgle's Might
			patterns = {},
			desc_key = "live_event_nurgles_might",
			extra_names = { "content/items/2d/insignias/insignia_event_elite_army" },
		},
		{ -- Catch for commissary that should exist but dont
			patterns = { "credits_store" },
			desc_key = "unknown_commissary",
			extra_names = {},
		},
		{ -- Catch for hestias that should exist but dont
			patterns = { "penance_track" },
			desc_key = "unknown_hestias",
			extra_names = {},
		},
		{ -- Catch for penances that should exist but dont
			patterns = { "penance" },
			desc_key = "unknown_penance",
			extra_names = {},
		},
		{ -- live_event_heretical_artefacts
			patterns = {},
			desc_key = "live_event_heretical_artefacts",
			extra_names = { "content/items/2d/portrait_frames/portrait_frame_event_leftover" },
		},
		{ -- special gw frame
			patterns = {},
			desc_key = "gw_items",
			extra_names = { "content/items/2d/portrait_frames/special_gw" },
		},
		{ -- live_event_shambling_horrors
			patterns = {},
			desc_key = "live_event_shambling_horrors",
			extra_names = { "content/items/2d/insignias/insignia_event_endless_hordes" },
		},
		{ -- live_event_heretic_raiders
			patterns = {},
			desc_key = "live_event_heretic_raiders",
			extra_names = { "content/items/2d/insignias/insignia_event_barren" },
		},
		{ -- live_event_arcane_ruin
			patterns = {},
			desc_key = "live_event_arcane_ruin",
			extra_names = {
				"content/items/2d/portrait_frames/events_torment_global_01",
				"content/items/weapons/player/trinkets/live_event/trinket_live_event_torment_01",
			},
		},
		{ -- warhammer_plus
			patterns = { "warhammerplus" },
			desc_key = "warhammer_plus",
			extra_names = { "content/items/2d/portrait_frames/portrait_frame_warhammerplus" },
		},
		{ -- live_event_allies_adversaries
			patterns = {},
			desc_key = "live_event_allies_adversaries",
			extra_names = { "content/items/2d/insignias/insignia_event_play_spillway" },
		},
	}

	local found = false

	for i = 1, #special_sources do
		local entry = special_sources[i]
		local patterns = entry.patterns

		for j = 1, #patterns do
			if string.find(name, patterns[j], 1, true) then
				found = entry
				break
			end
		end

		if not found and entry.extra_names then
			for j = 1, #entry.extra_names do
				if item_name == entry.extra_names[j] then
					found = entry
					break
				end
			end
		end

		if not found and type(selected_item.source) == "string" then
			for j = 1, #patterns do
				if string.find(selected_item.source, patterns[j], 1, true) then
					found = entry
					break
				end
			end
		end

		if found then
			break
		end
	end

	if not found and selected_item.__master_item and selected_item.__master_item.is_starting_gear == true then
		for i = 1, #special_sources do
			if special_sources[i].desc_key == "default_item" then
				found = special_sources[i]
				break
			end
		end
	end

	-- use base-game new localisations for live event rewards if found...
	local base_desc = nil
	if selected_item and selected_item.name then
		if selected_item.source and selected_item.source == "live_event" or not found then
			base_desc = Items.obtained_display_name(selected_item)
		end
	elseif selected_item and selected_item.__master_item and selected_item.__master_item.name then
		if selected_item.__master_item.source and selected_item.__master_item.source == "live_event" or not found then
			base_desc = Items.obtained_display_name(selected_item.__master_item)
		end
	end

	local description = base_desc
		or (found and found.desc_key and mod:localize(found.desc_key))
		or (mod:localize("redacted"))

	if source == 0 or source == 1 then
		mod.create_text_widget(self, InventoryViewDefinitions.big_header_text_pass, obtained_desc, -70)
		mod.create_text_widget(self, InventoryViewDefinitions.big_body_text_pass, description, -40)
	end
end

------------------------------------------------------------------------------------------------------
--- Formats integers into nice, readable strings with comma separation.
---@param number any The number to convert.
---@return string any formatted number with comma separators.
------------------------------------------------------------------------------------------------------
mod.format_number = function(number)
	if type(number) == "number" then
		return tostring(math.floor(number)):reverse():gsub("(%d%d%d)", "%1,"):gsub(",(%-?)$", "%1"):reverse()
	end

	return "0"
end

------------------------------------------------------------------------------------------------------
--- Caches items of the hestias blessings rewards.
------------------------------------------------------------------------------------------------------
mod.cache_hestias = function(self)
	if hestias_cache_promise then
		return hestias_cache_promise
	end

	local state_promise = mod._fetch_penance_track_account_state()
		:next(function(response)
			local state = response and response.state
			current_penance_points = state and state.xpTracked or 0
		end)
		:catch(function()
			current_penance_points = 0

			return nil
		end)

	if #hestias_rewards_cache > 0 then
		hestias_cache_promise = state_promise

		return hestias_cache_promise
	end

	local penance_track_service = Managers.data_service and Managers.data_service.penance_track

	if not penance_track_service or not penance_track_service.get_track then
		hestias_cache_promise = state_promise

		return hestias_cache_promise
	end

	local track_request = penance_track_service:get_track(PENANCE_TRACK_ID)

	if not track_request then
		hestias_cache_promise = state_promise

		return hestias_cache_promise
	end

	local track_promise = track_request:next(function(data)
		self._track_data = data
		local track_data = self._track_data
		local tiers = track_data and track_data.tiers

		if not tiers then
			return
		end

		local player = self._player and self:_player()
		local archetype_name = player and player:archetype_name()

		for i = 1, #tiers do
			local tier = tiers[i]
			local tier_rewards = tier and tier.rewards
			local items = {}

			if tier_rewards then
				for reward_name, reward in pairs(tier_rewards) do
					if reward and reward.type == "item" then
						local item = MasterItems.get_item(reward.id)

						if item then
							if #items > 0 then
								local first_item_archetypes = items[1].archetypes
								local first_item_has_matching_archetype = false

								if first_item_archetypes then
									for j = 1, #first_item_archetypes do
										local item_archetype = first_item_archetypes[j]

										if item_archetype == archetype_name then
											first_item_has_matching_archetype = true

											break
										end
									end
								end

								if not first_item_has_matching_archetype then
									local archetypes = item.archetypes
									local added_item = false

									if archetypes then
										for j = 1, #archetypes do
											local item_archetype = archetypes[j]

											if item_archetype == archetype_name then
												items[#items + 1] = items[1]
												items[1] = item
												added_item = true

												break
											end
										end
									end

									if not added_item then
										items[#items + 1] = item
									end
								else
									items[#items + 1] = item
								end
							else
								items[#items + 1] = item
							end
						end
					end
				end
			end

			hestias_rewards_cache[i] = { points_required = tier and tier.xpLimit, items = items }
		end
	end)

	hestias_cache_promise = Promise.all(state_promise, track_promise)
		:next(function()
			return hestias_rewards_cache
		end)
		:catch(function(error)
			mod:error("Failed to cache hestias rewards: " .. tostring(error))
			hestias_cache_promise = nil

			return nil
		end)

	return hestias_cache_promise
end

------------------------------------------------------------------------------------------------------
--- Caches cosmetic items of the commisary rewards.
------------------------------------------------------------------------------------------------------
mod.cache_commissary_cosmetics = function(self)
	if commisary_cache then
		return Promise.resolved(commisary_cache)
	end

	if commisary_cache_promise then
		return commisary_cache_promise
	end

	local all_promises = {}
	local data_service = Managers.data_service
	local store_service = data_service and data_service.store

	if
		not store_service
		or not store_service.get_credits_cosmetics_store
		or not store_service.get_credits_weapon_cosmetics_store
	then
		return Promise.resolved({ offers = {} })
	end

	for archetype_name, _ in pairs(Archetypes) do
		local cosmetics_promise = store_service:get_credits_cosmetics_store(archetype_name):catch(function(error)
			mod:error("Failed to cache commissary cosmetics store for %s: %s", archetype_name, tostring(error))
			return { offers = {} }
		end)
		all_promises[#all_promises + 1] = cosmetics_promise

		local weapon_cosmetics_promise = store_service
			:get_credits_weapon_cosmetics_store(archetype_name)
			:catch(function(error)
				mod:error(
					"Failed to cache commissary weapon cosmetics store for %s: %s",
					archetype_name,
					tostring(error)
				)
				return { offers = {} }
			end)
		all_promises[#all_promises + 1] = weapon_cosmetics_promise
	end

	commisary_cache_promise = Promise.all(unpack(all_promises))
		:next(function(results)
			local combined_offers = {}
			for i = 1, #results do
				local offers = results[i] and results[i].offers
				if offers then
					for j = 1, #offers do
						combined_offers[#combined_offers + 1] = offers[j]
					end
				end
			end
			commisary_cache = { offers = combined_offers }

			return commisary_cache
		end)
		:catch(function(error)
			mod:error("Failed to cache commissary store: " .. tostring(error))
			commisary_cache_promise = nil
			return nil
		end)

	return commisary_cache_promise
end

------------------------------------------------------------------------------------------------------
--- Creates a new text widget from the passed template.
---@param pass_template any
---@param text any Text to be contained.
------------------------------------------------------------------------------------------------------
mod.create_text_widget = function(self, pass_template, text, y_offset)
	text = text or ""

	local scenegraph_id = "side_panel_area"
	local scenegraph = self._ui_scenegraph and self._ui_scenegraph[scenegraph_id]
	local max_width = scenegraph and scenegraph.size and scenegraph.size[1] or 0
	local widgets = self._side_panel_widgets or {}

	self._side_panel_widgets = widgets

	-- Calculate y_offset to place the new widget underneath existing widgets
	local calculated_y_offset = 0
	if widgets and #widgets > 0 then
		for i = 1, #widgets do
			local w = widgets[i]
			local widget_bottom = (w.offset and w.offset[2] or 0)
				+ (w.content and w.content.size and w.content.size[2] or 0)
			if widget_bottom > calculated_y_offset then
				calculated_y_offset = widget_bottom
			end
		end
	end
	-- If a y_offset is provided, add it as extra spacing
	if y_offset then
		calculated_y_offset = calculated_y_offset + y_offset
	end

	local widget_definition = UIWidget.create_definition(pass_template, scenegraph_id, nil, { max_width, 0 })
	local widget = self:_create_widget(string.format("side_panel_widget_%d", #widgets), widget_definition)

	widget.content.text = text
	widget.offset[2] = calculated_y_offset

	local widget_text_style = widget.style and widget.style.text
	local text_height = 0

	if widget_text_style then
		local _, measured_height = self:_text_size(text, widget_text_style, {
			max_width,
			1080,
		})

		text_height = measured_height or 0
	end

	if widget.content.size then
		widget.content.size[2] = text_height
	end

	widgets[#widgets + 1] = widget

	return widget
end

------------------------------------------------------------------------------------------------------
--- Grabs the current penance details (e.g. penance points)
------------------------------------------------------------------------------------------------------
mod._fetch_penance_track_account_state = function(self)
	local backend_manager = Managers.backend
	local backend_interface = backend_manager and backend_manager.interfaces
	local penance_track = backend_interface and backend_interface.tracks

	if not penance_track or not penance_track.get_track_state then
		return Promise.resolved(nil)
	end

	return penance_track:get_track_state(PENANCE_TRACK_ID)
end

local add_definitions = function(definitions)
	if not definitions then
		return
	end

	definitions.scenegraph_definition = definitions.scenegraph_definition or {}
	definitions.widget_definitions = definitions.widget_definitions or {}

	local info_box_size = { 1250, 200 }

	definitions.scenegraph_definition.side_panel_area = {
		horizontal_alignment = "left",
		parent = "canvas",
		vertical_alignment = "bottom",
		size = { 650, 0 },
		position = { 600, -260, 3 },
	}

	definitions.scenegraph_definition.info_box = {
		horizontal_alignment = "right",
		parent = "canvas",
		vertical_alignment = "bottom",
		size = info_box_size,
		position = { -70, -125, 3 },
	}

	definitions.scenegraph_definition.item_name_pivot = {
		horizontal_alignment = "right",
		parent = "canvas",
		vertical_alignment = "bottom",
		size = { 0, 0 },
		position = { -0, -260, 3 },
	}
end

mod:hook_require("scripts/ui/views/inventory_cosmetics_view/inventory_cosmetics_view_definitions", function(definitions)
	add_definitions(definitions)
end)
