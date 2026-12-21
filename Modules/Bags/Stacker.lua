-- Bags: stacking engine. One move at a time, re-planned from the live bags
-- after every move, so it never works from a stale picture.
--   Stack(bags)          merge partial stacks inside a set of bags
--   FillBank()           top up partial bank stacks with the same items from your bags
local _, R = ...
local D = R.BagData
local S = {}
R.Stacker = S

local MAX_STEPS, TIMEOUT = 400, 3

local function MaxStack(id)
  local _, _, _, _, _, _, _, max = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
  return max
end

local function Slots(bags)
  local list = {}
  for _, bag in ipairs(bags) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        table.insert(list, { bag = bag, slot = slot, id = info.itemID, count = info.stackCount or 1, locked = info.isLocked, link = info.hyperlink })
      end
    end
  end
  return list
end

-- Same item and safe to merge (links match, so suffix/enchant items never merge wrongly)
local function Same(a, b) return a.id == b.id and a.link == b.link end

-- Next move inside one set: last partial stack into the first partial stack
local function PlanStack(bags)
  local slots = Slots(bags)
  for i, target in ipairs(slots) do
    local max = MaxStack(target.id)
    if max and max > 1 and target.count < max then
      for j = #slots, i + 1, -1 do
        local src = slots[j]
        if Same(src, target) and src.count < (MaxStack(src.id) or 1) then
          return src, target, max
        end
      end
    end
  end
end

-- Next move from bags into a partial bank stack
local function PlanFill()
  local bank = Slots(D.BANK)
  local bags = Slots(D.BAGS)
  for _, target in ipairs(bank) do
    local max = MaxStack(target.id)
    if max and max > 1 and target.count < max then
      -- prefer the smallest stack in the bags so whole stacks empty out
      local best
      for _, src in ipairs(bags) do
        if Same(src, target) and (not best or src.count < best.count) then best = src end
      end
      if best then return best, target, max end
    end
  end
end

local function Locked(bag, slot)
  local info = C_Container.GetContainerItemInfo(bag, slot)
  return info and info.isLocked
end

local function DoMove(src, dst, max)
  if GetCursorInfo() then return false end
  if Locked(src.bag, src.slot) or Locked(dst.bag, dst.slot) then return false end
  local room = max - dst.count
  if src.count > room then
    C_Container.SplitContainerItem(src.bag, src.slot, room)
  else
    C_Container.PickupContainerItem(src.bag, src.slot)
  end
  if GetCursorInfo() then C_Container.PickupContainerItem(dst.bag, dst.slot) end
  if GetCursorInfo() then ClearCursor(); return false end
  return true
end

local runner = CreateFrame("Frame")
runner:Hide()

function S:Run(label, planner)
  if self.running then return end
  if InCombatLockdown() then R:Print("can't move items in combat."); return end
  if GetCursorInfo() then R:Print("put down the item on your cursor first."); return end
  self.running, self.steps, self.moved, self.label = true, 0, 0, label
  self.planner, self.wait, self.pending = planner, 0, nil
  R:Fire("STACKER", true)
  runner:Show()
end

function S:Stop(msg)
  runner:Hide()
  self.running = false
  if msg then R:Print(msg) end
  R:Fire("STACKER", false)
end

runner:SetScript("OnUpdate", R:Guard("stacker", function(_, elapsed)
  if InCombatLockdown() then S:Stop("stopped: you entered combat."); return end
  S.wait = S.wait + elapsed
  -- wait for the last move to settle
  if S.pending then
    local p = S.pending
    if Locked(p.src.bag, p.src.slot) or Locked(p.dst.bag, p.dst.slot) then
      if S.wait > TIMEOUT then S:Stop("stopped: the game didn't finish a move.") end
      return
    end
    S.pending = nil
  end
  if S.wait < 0.05 then return end
  S.wait = 0
  if S.steps >= MAX_STEPS then S:Stop("stopped after " .. MAX_STEPS .. " moves.") return end

  local src, dst, max = S.planner()
  if not src then
    S:Stop(S.moved > 0 and (S.label .. ": done (" .. S.moved .. " moves).") or (S.label .. ": nothing to do."))
    return
  end
  S.steps = S.steps + 1
  if DoMove(src, dst, max) then
    S.moved = S.moved + 1
    S.pending = { src = src, dst = dst }
  end
end))

function S:StackBags() self:Run("Stack bags", function() return PlanStack(D.BAGS) end) end
function S:StackBank() self:Run("Stack bank", function() return PlanStack(D.BANK) end) end
function S:FillBank()
  if not R.Bags.atBank then R:Print("open your bank first."); return end
  self:Run("Fill bank stacks", PlanFill)
end
