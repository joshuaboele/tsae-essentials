-- Makes web links in the chat windows clickable.
local _, ns = ...

local Links, CopyBox, Window = ns.ChatLinks, ns.ChatLinksCopyBox, ns.ChatLinksWindow

local ChatLinks = ns:NewModule("ChatLinks", {
    command = "links",
    title = "Chat Links",
    description = "Click web links in chat to copy them",
    defaults = { enabled = true, copyBox = {} },
})

local hooked = {} -- by chat window

function ChatLinks:OnInitialize()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "HookChatWindows")
    self:RegisterEvent("PLAYER_REGEN_DISABLED", "OnCombatStart")
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
        self:HookChatWindows()
    end)
    EventRegistry:RegisterCallback("SetItemRef", self.OnLinkClick, self)
end

-- We only change the text on screen, each time the game has drawn it. A chat message
-- filter would be simpler, but then the game keeps values that passed through an addon,
-- such as who whispered you last, and those can break its chat in dungeons and raids.
local function OnDrawn(chatFrame)
    if not ChatLinks.db.enabled then
        return
    end
    for _, line in ipairs(chatFrame.visibleLines) do
        local text = line:GetText()
        if not issecretvalue(text) and text then
            local linked = Links:Add(text)
            if linked then
                line:SetText(linked)
            end
        end
    end
end

function ChatLinks:HookChatWindows()
    for _, name in pairs(CHAT_FRAMES) do
        local chatFrame = _G[name]
        if chatFrame and not hooked[chatFrame] and not IsCombatLog(chatFrame) then
            hooked[chatFrame] = true
            chatFrame:AddOnDisplayRefreshedCallback(OnDrawn)
            chatFrame:MarkDisplayDirty()
        end
    end
end

function ChatLinks:OnLinkClick(link)
    local url = Links:GetURL(link)
    if url then
        CopyBox:Open(url, self.db.copyBox)
    end
end

function ChatLinks:OnCombatStart()
    CopyBox:Close()
end

function ChatLinks:Set(enabled)
    self.db.enabled = enabled
    for chatFrame in pairs(hooked) do
        chatFrame:MarkDisplayDirty()
    end
    Window:Update(enabled)
end

function ChatLinks:OnCommand()
    if not Window.frame then
        Window:Create(self.db, function(enabled) self:Set(enabled) end)
    end
    Window.frame:SetShown(not Window.frame:IsShown())
    Window:Update(self.db.enabled)
end
