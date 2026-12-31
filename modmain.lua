GLOBAL.setmetatable(env, { __index = function(_, k) return GLOBAL.rawget(GLOBAL, k) end })

local TAG = "[SkilltreeAnywhere] "

local function Log(msg)
    print(TAG .. tostring(msg))
end

local ICON_ATLAS = "images/skilltree.xml"
local ICON_TEX = "skill_icon.tex"
local ICON_SIZE = 46

local BUTTON_SPACING = 70

----------------------------------------------------------------------
-- The skill tree screen (built lazily, the first time the button is used)
----------------------------------------------------------------------
local ViewerClass = nil

local function GetViewerClass()
    if ViewerClass ~= nil then
        return ViewerClass
    end

    local Screen = require "widgets/screen"
    local TEMPLATES = require "widgets/redux/templates"
    local SkillTreeWidget = require "widgets/redux/skilltreewidget"

    -- The online-sync notice is drawn in the screen corner by the game. Keep the
    -- information, but write it to the log instead of showing it.
    local function QuietSyncStatus(widget)
        local tree = widget.root ~= nil and widget.root.tree or nil
        if tree ~= nil and tree.sync_status ~= nil then
            tree.sync_status:Hide()
            tree.sync_status.Show = function() end -- the tree calls :Show() on refresh
            Log("Online skillset data is not synced; using offline data.")
        end
    end

    -- "Reset Insight" wipes every skill for the character, so ask first.
    local function ConfirmRespec(widget, charname)
        local original = widget.RespecSkills
        widget.RespecSkills = function()
            local ok, err = pcall(function()
                local PopupDialogScreen = require "screens/redux/popupdialog"
                TheFrontEnd:PushScreen(PopupDialogScreen(
                    STRINGS.SKILLTREE.RESPEC,
                    "Reset all skills for " .. charname .. "? The skill points are returned so you can spend them again.",
                    {
                        { text = STRINGS.UI.PAUSEMENU.YES, cb = function()
                            TheFrontEnd:PopScreen()
                            original(widget)
                        end },
                        { text = STRINGS.UI.PAUSEMENU.NO, cb = function()
                            TheFrontEnd:PopScreen()
                        end },
                    }
                ))
            end)
            if not ok then
                Log("could not show the reset confirmation: " .. tostring(err))
            end
        end
    end

    ViewerClass = Class(Screen, function(self, character)
        Screen._ctor(self, "SkillCustomizationScreen")
        self.character = character

        self.letterbox = self:AddChild(TEMPLATES.old.ForegroundLetterbox())
        self.root = self:AddChild(TEMPLATES.ScreenRoot())
        self.bg = self.root:AddChild(TEMPLATES.BrightMenuBackground())

        local charname = (STRINGS.CHARACTER_NAMES ~= nil and STRINGS.CHARACTER_NAMES[character]) or character
        self.title = self.root:AddChild(TEMPLATES.ScreenTitle(STRINGS.SKILLTREE.SKILLTREE, charname))

        local selection = TheSkillTree ~= nil and TheSkillTree.activatedskills ~= nil and TheSkillTree.activatedskills[character] or nil
        self.tree = self.root:AddChild(SkillTreeWidget(character, { skillseletion = selection }, true))
        self.tree:SetPosition(0, 40)
        QuietSyncStatus(self.tree)
        ConfirmRespec(self.tree, charname)

        local back_text = (STRINGS.UI ~= nil and STRINGS.UI.HELP ~= nil and STRINGS.UI.HELP.BACK) or "Back"
        self.back_button = self.root:AddChild(TEMPLATES.BackButton(function() self:Close() end, back_text))

        self.default_focus = self.back_button
    end)

    function ViewerClass:Close()
        TheFrontEnd:PopScreen(self)
    end

    function ViewerClass:OnControl(control, down)
        if ViewerClass._base.OnControl(self, control, down) then
            return true
        end
        if not down and control == CONTROL_CANCEL then
            self:Close()
            return true
        end
    end

    return ViewerClass
end

local function OpenViewer(character)
    local ok, result = pcall(function()
        local Viewer = GetViewerClass()
        return Viewer(character)
    end)
    if ok and result ~= nil then
        TheFrontEnd:PushScreen(result)
    else
        Log("could not open the skill tree: " .. tostring(result))
    end
end

----------------------------------------------------------------------
-- Add the button to the MAIN MENU wardrobe screen only
----------------------------------------------------------------------
AddClassPostConstruct("screens/redux/wardrobescreen", function(self)
    local ok, err = pcall(function()
        -- Only in the front end. In a running game the real wardrobe uses a
        -- different screen, and this mod must stay out of the way.
        if ThePlayer ~= nil then return end
        if TheSkillTree == nil then return end
        if TheInput:ControllerAttached() then return end -- keep controller UI untouched

        local skilltreedefs = require "prefabs/skilltree_defs"
        local character = self.currentcharacter
        if character == nil or skilltreedefs.SKILLTREE_DEFS == nil or skilltreedefs.SKILLTREE_DEFS[character] == nil then
            return
        end

        local TEMPLATES = require "widgets/redux/templates"
        local function onclick() OpenViewer(character) end

        -- Line the button up with the game's own presets (floppy disk) button.
        local x, y = -480, 212
        pcall(function()
            if self.presetsbutton ~= nil then
                local pos = self.presetsbutton:GetPosition()
                x, y = pos.x, pos.y
            end
        end)

        -- Same kind of icon button the game uses for its own presets button.
        -- The label ("Skillset") only appears as hover text.
        local ok_icon, icon_or_err = pcall(function()
            local b = TEMPLATES.IconButton(ICON_ATLAS, ICON_TEX, STRINGS.SKILLTREE.SKILLTREE, false, false, onclick)
            b:SetScale(0.77)
            b:SetPosition(x + BUTTON_SPACING, y)
            if b.icon ~= nil then
                b.icon:ScaleToSize(ICON_SIZE, ICON_SIZE) -- the default is a little small for a coloured icon
            end
            return b
        end)

        if ok_icon and icon_or_err ~= nil then
            self.skilltree_view_button = self.root:AddChild(icon_or_err)
        else
            Log("icon button failed, using a text button instead: " .. tostring(icon_or_err))
            self.skilltree_view_button = self.root:AddChild(TEMPLATES.StandardButton(onclick, STRINGS.SKILLTREE.SKILLTREE, { 160, 42 }))
            self.skilltree_view_button:SetPosition(x + BUTTON_SPACING + 40, y)
        end
    end)
    if not ok then
        Log("could not add the button: " .. tostring(err))
    end
end)
