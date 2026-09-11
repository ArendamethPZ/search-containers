require('ISUI/ISInventoryPage')
require('ISUI/ISInventoryPane')

SearchContainers = SearchContainers or {}

local isFlatUI = getActivatedMods():contains("\\Driss")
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
        y = self:titleBarHeight() - 21
    end

    self.searchField = ISTextEntryBox:new("", 15, y, 100, 10)
    self.searchField:initialise()
    self.searchField.tooltip = getText("ContextMenu_searchTip")
    self.searchField.onTextChange = function ()
        local searchFilter = self.searchField:getInternalText()
        self:onSearchContainer(searchFilter)
    end

    -- Button that replaces the search icon once text is entered, letting the player clear the search.
    self.searchClearBtn = ISButton:new(85, isFlatUI and 3 or 7, 13, 13, "", self, ISInventoryPage.onClearSearch)
    self.searchClearBtn:initialise()
    self.searchClearBtn.borderColor.a = 0.0
    self.searchClearBtn.backgroundColor.a = 0.0
    self.searchClearBtn.backgroundColorMouseOver = { r = 1, g = 1, b = 1, a = 0.3 }
    self.searchClearBtn:setImage(getTexture("media/ui/x_icon.png"))
    self.searchClearBtn:forceImageSize(13, 13)
    self.searchClearBtn.tooltip = getText("ContextMenu_searchClearTip")
    self.searchField:addChild(self.searchClearBtn)
    self.searchClearBtn:setVisible(false)

    if isFlatUI then
        self.searchField.borderColor = { r = 0, g = 0, b = 0, a = 0.0 }
        self.searchField.backgroundColor = { r = 1, g = 1, b = 1, a = 0.1 }

        self.searchField.onMouseMove = function ()
            self.searchField.backgroundColor = { r = 1, g = 1, b = 1, a = 0.3 }
        end

        self.searchField.onMouseMoveOutside = function ()
            self.searchField.backgroundColor = { r = 1, g = 1, b = 1, a = 0.1 }
        end
    else
        self.searchField.backgroundColor = { r = 0, g = 0, b = 0, a = 1 }
    end
    self:addChild(self.searchField)
    self.searchField:setVisible(false) -- initially hide the search field
end

if isFlatUI then require('SUI/SUI_ISInventoryPage') end
local originalPrerender = ISInventoryPage.prerender
function ISInventoryPage:prerender()
    originalPrerender(self)

    -- Check if the conditions for the search are still met
    if self.title and self.inventory:getParent() and not self.onCharacter or (self.title and not self.onCharacter) then
        self.searchField:setVisible(true)
        self.searchField:setX(64)
    elseif self.title and self.inventory:getParent() and self.onCharacter then
        local x = getTextManager():MeasureStringX(UIFont.Small, self.title) + 60

        self.searchField:setVisible(true)
        self.searchField:setX(x)
    elseif self.title and self.inventory:getType() == "floor" then
        local x = nil

        if self.stackItemsButtonIcon then
            if self.stackItemsButtonIcon:getIsVisible() then
                x = self.lootAll:getRight() + 20
            end
        else
            x = self.lootAll:getRight() + 16
        end

        self.searchField:setVisible(true)
        self.searchField:setX(x)
    elseif self.title and self.inventory:getType():sub(1, #"Bag") and not self.onCharacter then
        -- Define a table to hold all visible buttons
        local visibleButtons = {}

        -- NFQualityOfLife mod
        if self.dropAllBtn and self.dropAllBtn:getIsVisible() then
            table.insert(visibleButtons, self.dropAllBtn)
        end

        self.searchField:setVisible(true)
        self.searchField:setX(32)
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
        if self.searchField:getInternalText() ~= "" then
            -- Something is typed in - show the clear button instead of the search icon.
            self.searchClearBtn:setVisible(true)
        else
            self.searchClearBtn:setVisible(false)

            local x
            local y

            if isFlatUI then
                x = 85
                y = 3
            else
                x = 85
                y = 7
            end
            self.searchField:drawTexture(getTexture("media/ui/search_icon.png"), x, y, 1, 1, 1, 1)
        end
    else
        self.searchClearBtn:setVisible(false)
    end
end

function ISInventoryPage:onClearSearch()
    self.searchField:setText("")
    self.searchField:unfocus()
    self:onSearchContainer("")
end

local _refreshContainer = ISInventoryPane.refreshContainer
function ISInventoryPane:refreshContainer()
    -- Capture this before _refreshContainer() runs, since it clears the flag as a side effect.
    local containerChanged = self.inventory:isDrawDirty()

    _refreshContainer(self)

    local searchField = self.inventoryPage and self.inventoryPage.searchField
    if searchField then
        local searchTerm = searchField:getInternalText()

        if searchTerm and searchTerm ~= "" then
            self:searchContainer(searchTerm, true, containerChanged)
        end
    end
end

function ISInventoryPage:onSearchContainer(searchString)
    self.inventoryPane:searchContainer(searchString)
end

SearchContainers.sortedIndex = {}
SearchContainers.isSortedIndexCreated = false

function ISInventoryPane:searchContainer(searchString, fromRefresh, containerChanged)
    local needsRecompute = containerChanged or self.searchContainersLastTerm ~= searchString
        or ISInventoryPane.sortedItemsOwner ~= self

    if needsRecompute then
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
        ISInventoryPane.sortedItemsOwner = self -- guards against another pane's search clobbering this one

        SearchContainers.isSortedIndexCreated = false -- Reset the flag when sorting the items
        self.searchContainersLastTerm = searchString
    end

    self.itemSortFunc = SearchContainers.itemSortBySearchContainer

    -- Prevent endless recursion by checking the guard variable
    if not fromRefresh and not ISInventoryPane.isRefreshing then
        ISInventoryPane.isRefreshing = true -- Set guard to true
        self:refreshContainer() -- Refresh the container
        ISInventoryPane.isRefreshing = false -- Reset guard
    end
end
