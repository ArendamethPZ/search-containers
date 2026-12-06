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

local MAX_FIELD_WIDTH = 100
local MIN_FIELD_WIDTH = 40
local FIELD_GAP = 10

-- Fits the search field into the free space of the title bar. Player pages draw the container name
-- left-aligned after the info button; loot pages draw it right-aligned, ending before the weight label.
local function placeSearchField(page)
    local field = page.searchField
    local textManager = getTextManager()
    local titleWidth = textManager:MeasureStringX(UIFont.Small, page.title)
    local weightWidth = textManager:MeasureStringX(UIFont.Small, "9999.99 / 9999") + 30
    local titleRight = page.width - 20 - weightWidth -- right edge of the loot page title, and the weight label's limit

    local x
    local rightLimit
    if page.onCharacter then
        x = page.infoButton:getRight() + (5 - getCore():getOptionFontSizeReal()) * 2 + titleWidth + FIELD_GAP
        rightLimit = titleRight
    else
        local leftLimit = page.infoButton:getRight()

        -- Vanilla keeps this "Take All" title bar button hidden, but move out of its way if anything shows it.
        if type(page.lootAll) == "table" and page.lootAll:getIsVisible() then
            leftLimit = math.max(leftLimit, page.lootAll:getRight())
        end

        x = math.max(64, leftLimit + FIELD_GAP)
        rightLimit = titleRight - titleWidth - FIELD_GAP
    end

    local width = math.min(MAX_FIELD_WIDTH, rightLimit - x)
    if width < MIN_FIELD_WIDTH then
        -- No room: hide it, unless a search is active (then keep it so it can still be cleared).
        if field:getInternalText() == "" then
            field:setVisible(false)
            return
        end
        width = MIN_FIELD_WIDTH
    end

    field:setVisible(true)
    field:setX(x)
    field:setWidth(width)
end

local originalPrerender = ISInventoryPage.prerender
function ISInventoryPage:prerender()
    originalPrerender(self)

    -- Check if the conditions for the search are still met
    if self.title then
        placeSearchField(self)
    else
        -- if conditions not applicable, hide the field
        self.searchField:setVisible(false)
    end
end

local originalRender = ISInventoryPage.render
function ISInventoryPage:render()
    originalRender(self)

    if self.searchField:isVisible() then
        -- The icon sits at the field's right edge, so it follows the field's width.
        local x = self.searchField:getWidth() - 15

        if self.searchField:getInternalText() ~= "" then
            -- Something is typed in - show the clear button instead of the search icon.
            self.searchClearBtn:setX(x)
            self.searchClearBtn:setVisible(true)
        else
            self.searchClearBtn:setVisible(false)

            local y

            if isFlatUI then
                y = 3
            else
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
