-- Items attached to mail in the inbox (readable while the mailbox is open).
-- Only the mail the server has sent to the client (first 50) is visible.
local _, ns = ...

local mailOpen = false

function ns.CollectMail()
  if not mailOpen or not GetInboxNumItems then return end
  local items = {}
  local numMails = GetInboxNumItems() or 0
  local maxAttachments = tonumber(ATTACHMENTS_MAX_RECEIVE) or 16
  for i = 1, numMails do
    for j = 1, maxAttachments do
      local link = GetInboxItemLink and GetInboxItemLink(i, j)
      if link then
        local _, itemID, _, count = GetInboxItem(i, j)
        local itemKey = ns.ItemKeyFor(link, itemID)
        if itemKey then
          items[#items + 1] = { itemKey = itemKey, count = count or 1, bound = false }
          ns.NoteItem(itemKey, link, itemID)
        end
      end
    end
  end
  local c = ns.CurrentCharacter()
  c.locations.mail = { updatedAt = ns.Now(), items = items }
end

ns.On("MAIL_SHOW", function() mailOpen = true end)
ns.On("MAIL_INBOX_UPDATE", function() if ns.db then ns.CollectMail() end end)
ns.On("MAIL_CLOSED", function()
  if ns.db then ns.CollectMail() end
  mailOpen = false
end)
