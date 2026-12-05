require('ISUI/ISInventoryPage')
require('ISUI/ISInventoryPane')

SearchContainers = SearchContainers or {};

local isFlatUI = getActivatedMods():contains("Driss")
ISInventoryPane.isRefreshing = false -- Guard variable to track refresh state


local originalCreateChildren = ISInventoryPage.createChildren
function ISInventoryPage:createChildren()
    -- Call the original createChildren function first
    originalCreateChildren(self)

    -- Create a button to search in the container
    local weightWid = math.max(90, getTextManager():MeasureStringX(UIFont.Small, "99.99 / 99") + 10)

    local y
    if isFlatUI then
        y = self:titleBarHeight() - 20
    else
        y = self:titleBarHeight() - 23
    end

    self.searchField = ISTextEntryBox:new("", 15, y, 100, 10);
    self.searchField:initialise()
    self.searchField.tooltip = getText("ContextMenu_searchTip")
    self.searchField.onTextChange = function()
        local searchFilter = self.searchField:getInternalText()
        self:onSearchContainer(searchFilter)
    end
    if isFlatUI then
        self.searchField.borderColor = { r = 0, g = 0, b = 0, a = 0.0 };
        self.searchField.backgroundColor = { r = 1, g = 1, b = 1, a = 0.1 };

        self.searchField.onMouseMove = function()
            self.searchField.backgroundColor = { r = 1, g = 1, b = 1, a = 0.3 };
        end

        self.searchField.onMouseMoveOutside = function()
            self.searchField.backgroundColor = { r = 1, g = 1, b = 1, a = 0.1 };
        end
    else
        self.searchField.backgroundColor = { r = 0, g = 0, b = 0, a = 1 };
    end
    self:addChild(self.searchField)
    self.searchField:setVisible(false) -- initially hide the search field
end

if isFlatUI then require('SUI/SUI_ISInventoryPage') end

-- A page that never created one of these buttons (e.g. toggleStove, removeAll, lootAll) doesn't get nil for it:
-- the lookup falls through to the ISInventoryPage method of the same name, which is a function, not a UI element.
local function isUIElement(element)
    return type(element) == "table"
end

local function isVisibleElement(element)
    return isUIElement(element) and element:getIsVisible()
end

-- X position just right of the loot all button, or a fixed fallback when the page has none.
local function afterLootAll(page, gap)
    if isUIElement(page.lootAll) then
        return page.lootAll:getRight() + gap
    end
    return 64
end

local originalPrerender = ISInventoryPage.prerender
function ISInventoryPage:prerender()
    originalPrerender(self)

    -- Check if the conditions for the search are still met
    if self.title and self.inventory:getParent() and not self.onCharacter or (self.title and not self.onCharacter) then
        --Define a table to hold all visible buttons
        local visibleButtons = {}

        -- Turn on button for stove
        if isVisibleElement(self.toggleStove) then
            table.insert(visibleButtons, self.toggleStove)
        end

        -- Remove all button for trash bins
        if isVisibleElement(self.removeAll) then
            table.insert(visibleButtons, self.removeAll)
        end

        -- NFQualityOfLife mod
        if isVisibleElement(self.dropAllBtn) then
            table.insert(visibleButtons, self.dropAllBtn)
        end

        if isVisibleElement(self.washBtn) then
            table.insert(visibleButtons, self.washBtn)
        end

        -- Auto Loot Mod
        if isVisibleElement(self.stackItemsButtonIcon) then
            table.insert(visibleButtons, self.stackItemsButtonIcon)
        end

        -- Easy Drop'n'Loot mod
        if isVisibleElement(self.KAlootAllCompulsively) then
            table.insert(visibleButtons, self.KAlootAllCompulsively)
        end

        --Elgin's Street Sweeper mod
        if isVisibleElement(self.autoRemoveBtn) then
            table.insert(visibleButtons, self.autoRemoveBtn)
        end

        local x = afterLootAll(self, 16)
        for _, button in ipairs(visibleButtons) do
            local right = button:getRight()
            if right > x then
                x = right + 16
            end
        end

        -- update field
        self.searchField:setVisible(true)
        self.searchField:setX(x)
    elseif self.title and self.inventory:getParent() and self.onCharacter then
        local x = getTextManager():MeasureStringX(UIFont.Small, self.title) + 60

        self.searchField:setVisible(true)
        self.searchField:setX(x)
    elseif self.title and self.inventory:getType() == "floor" then
        local x = afterLootAll(self, isVisibleElement(self.stackItemsButtonIcon) and 20 or 16)

        self.searchField:setVisible(true)
        self.searchField:setX(x)
    elseif self.title and self.inventory:getType():sub(1, #"Bag") and not self.onCharacter then
        --Define a table to hold all visible buttons
        local visibleButtons = {}

        -- NFQualityOfLife mod
        if isVisibleElement(self.dropAllBtn) then
            table.insert(visibleButtons, self.dropAllBtn)
        end

        local x = afterLootAll(self, 16)
        for _, button in ipairs(visibleButtons) do
            local right = button:getRight()
            if right > x then
                x = right + 16
            end
        end

        self.searchField:setVisible(true)
        self.searchField:setX(x)
    elseif self.title and self.inventory:getType():sub(1, #"Bag") and self.onCharacter then
        local x = getTextManager():MeasureStringX(UIFont.Small, self.title) + 60

        self.searchField:setVisible(true)
        self.searchField:setX(x)
    else
        -- if conditions not applicable, hide the field
        self.searchField:setVisible(false)
    end
end

local originalRender = ISInventoryPage.render
function ISInventoryPage:render()
    originalRender(self)

    if self.searchField:isVisible() then
        local x
        local y

        if isFlatUI then
            x = 85
            y = 3
        else
            x = 85
            y = 7
        end
        self.searchField:drawTexture(getTexture("media/ui/searchicon.png"), x, y, 1, 1,
            1, 1)
    end
end

local _refreshContainer = ISInventoryPane.refreshContainer
function ISInventoryPane:refreshContainer()
    _refreshContainer(self)

    local searchField = self.inventoryPage and self.inventoryPage.searchField
    if searchField then
        local searchTerm = searchField:getInternalText()

        if searchTerm and searchTerm ~= "" then
            self:searchContainer(searchTerm)
        end
    end
end


function ISInventoryPage:onSearchContainer(searchString)
    self.inventoryPane:searchContainer(searchString)
end

SearchContainers.sortedIndex = {}
SearchContainers.isSortedIndexCreated = false

function ISInventoryPane:searchContainer(searchString)
    local items = {}
    local itemNames = {}

    local it = self.inventory:getItems()

    for i = 0, it:size() - 1 do
        local item = it:get(i)
        local itemName = item:getName()

        if not itemNames[itemName] then
            table.insert(items, item)
            itemNames[itemName] = true -- Mark the item name as added
        end
    end

    ISInventoryPane.sortedItems = SearchContainers.sortByStringMatch(items, searchString)

    SearchContainers.isSortedIndexCreated = false -- Reset the flag when sorting the items
    self.itemSortFunc = SearchContainers.itemSortBySearchContainer

    -- Prevent endless recursion by checking the guard variable
    if not ISInventoryPane.isRefreshing then
        ISInventoryPane.isRefreshing = true -- Set guard to true
        self:refreshContainer()            -- Refresh the container
        ISInventoryPane.isRefreshing = false -- Reset guard
    end
end
