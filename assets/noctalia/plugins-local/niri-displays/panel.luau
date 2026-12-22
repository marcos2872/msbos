--!nonstrict
-- Interactive Niri output controls. Most changes use Niri's temporary `msg output`
-- IPC; the Persist button writes the current output state to the managed Niri
-- config so it survives a restart.

local MAX_DISPLAYS = 12
local COMMAND_TIMEOUT_MS = 8000
local SCALE_MARKS = { 0.5, 1, 1.5, 2, 2.5, 3 }
local TRANSFORM_OPTIONS = {
  { value = "normal", text = "Normal" },
  { value = "90", text = "90°" },
  { value = "180", text = "180°" },
  { value = "270", text = "270°" },
  { value = "flipped", text = "Flipped" },
  { value = "flipped-90", text = "Flipped 90°" },
  { value = "flipped-180", text = "Flipped 180°" },
  { value = "flipped-270", text = "Flipped 270°" },
}
local CENTERED_LAYOUT = { flexGrow = 1, align = "center", justify = "center", gap = 10, padding = 20 }

local snapshot = noctalia.state.get("display_snapshot") or {
  status = "loading",
  error_message = "",
  displays = {},
  updated_at = "",
}
local isOpen = false
local actionPending = false
local actionError = ""
local persistPending = false
local persistMessage = ""
local persistError = false
local scaleDraft = {}
local scaleEditing = {}
local lastEnabledByPort = {}
local layoutExpanded = false
local layoutAnchorPort = nil
local layoutOffsetPort = nil
local layoutSelection = nil
local layoutPreview = nil
local LAYOUT_DRAG_TYPE = "niri-displays/layout"

local render

local tr = noctalia.tr

local function quoteShellArgument(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function enabledPortsSignature(displays)
  local ports = {}
  for _, display in ipairs(displays or {}) do
    if display.enabled then
      table.insert(ports, display.port)
    end
  end
  table.sort(ports)
  return table.concat(ports, ",")
end

local function selectionStillValid(selection, displays)
  if selection == nil or selection.baseRects == nil then
    return false
  end
  if selection.signature ~= enabledPortsSignature(displays) then
    return false
  end
  local enabled = {}
  for _, display in ipairs(displays or {}) do
    if display.enabled then
      enabled[display.port] = display
    end
  end
  for _, rect in ipairs(selection.baseRects) do
    local display = enabled[rect.port]
    if display == nil then
      return false
    end
    local logicalWidth = tonumber(display.logical_width) or 0
    local logicalHeight = tonumber(display.logical_height) or 0
    if logicalWidth > 0 and logicalHeight > 0 then
      if math.floor(logicalWidth + 0.5) ~= rect.w or math.floor(logicalHeight + 0.5) ~= rect.h then
        return false
      end
    end
    local expected = selection.expected and selection.expected[rect.port]
    if expected == nil then
      return false
    end
    if expected.x ~= math.floor(display.x + 0.5) or expected.y ~= math.floor(display.y + 0.5) then
      return false
    end
  end
  return true
end

local function syncFromState()
  snapshot = noctalia.state.get("display_snapshot") or snapshot
  if snapshot.status ~= "loading" and snapshot.status ~= "refreshing" then
    layoutPreview = nil
    if layoutSelection ~= nil and not selectionStillValid(layoutSelection, snapshot.displays or {}) then
      layoutSelection = nil
    end
  end
  local presentPorts = {}
  for _, display in ipairs(snapshot.displays) do
    presentPorts[display.port] = true
    -- A re-enabled output keeps the placeholder 0,0 geometry it reported while
    -- disabled. Drop its drafts so they reseed from the values Niri just picked.
    if display.enabled and lastEnabledByPort[display.port] == false then
      scaleDraft[display.port] = nil
      scaleEditing[display.port] = nil
    end
    lastEnabledByPort[display.port] = display.enabled
    if scaleDraft[display.port] == nil or (not actionPending and not scaleEditing[display.port]) then
      scaleDraft[display.port] = display.scale
    end
  end
  for port, _ in pairs(scaleDraft) do
    if presentPorts[port] ~= true then
      scaleDraft[port] = nil
      scaleEditing[port] = nil
      lastEnabledByPort[port] = nil
    end
  end
end

local function formatRefresh(milliHz)
  local hz = milliHz / 1000
  local rounded = math.floor(hz + 0.5)
  if math.abs(hz - rounded) < 0.01 then
    return tostring(rounded) .. " Hz"
  end
  return string.format("%.3f Hz", hz)
end

local function formatScale(value)
  local text = string.format("%.4f", value)
  text = text:gsub("0+$", ""):gsub("%.$", "")
  return text
end

local function resolutionChoices(display)
  local choices = {}
  local seen = {}
  for _, mode in ipairs(display.modes) do
    local key = tostring(mode.width) .. "x" .. tostring(mode.height)
    if not seen[key] then
      seen[key] = true
      table.insert(choices, { width = mode.width, height = mode.height, text = key })
    end
  end
  return choices
end

local function refreshChoices(display, width, height)
  local choices = {}
  for _, mode in ipairs(display.modes) do
    if mode.width == width and mode.height == height then
      table.insert(choices, {
        refresh_rate = mode.refresh_rate,
        preferred = mode.preferred,
        text = formatRefresh(mode.refresh_rate),
      })
    end
  end
  return choices
end

local function selectedResolutionIndex(display, choices)
  for index, choice in ipairs(choices) do
    if choice.width == display.width and choice.height == display.height then
      return index - 1
    end
  end
  return 0
end

local function selectedRefreshIndex(display, choices)
  for index, choice in ipairs(choices) do
    if choice.refresh_rate == display.refresh_rate then
      return index - 1
    end
  end
  return 0
end

local function selectedTransformIndex(display)
  for index, choice in ipairs(TRANSFORM_OPTIONS) do
    if choice.value == display.transform then
      return index - 1
    end
  end
  return 0
end

local function optionsFromChoices(choices)
  local options = {}
  for _, choice in ipairs(choices) do
    table.insert(options, choice.text)
  end
  return options
end

local function presetFor(port, width, height)
  local rawPresets = noctalia.getConfig("scale_presets")
  local globalScale = nil
  local portScale = nil
  if type(rawPresets) ~= "table" then
    return nil
  end

  for _, raw in ipairs(rawPresets) do
    if type(raw) == "string" then
      local value = noctalia.string.trim(raw)
      local presetPort, presetWidth, presetHeight, presetScale =
        value:match("^([^:]+):(%d+)[xX](%d+)%s*=%s*(%d+%.?%d*)$")
      if presetPort ~= nil then
        if noctalia.string.trim(presetPort) == port
          and tonumber(presetWidth) == width
          and tonumber(presetHeight) == height
          and tonumber(presetScale) > 0 then
          portScale = tonumber(presetScale)
        end
      else
        presetWidth, presetHeight, presetScale =
          value:match("^(%d+)[xX](%d+)%s*=%s*(%d+%.?%d*)$")
        if tonumber(presetWidth) == width
          and tonumber(presetHeight) == height
          and tonumber(presetScale) > 0 then
          globalScale = tonumber(presetScale)
        end
      end
    end
  end
  return portScale or globalScale
end

local function bestRefresh(display, width, height)
  local choices = refreshChoices(display, width, height)
  if #choices == 0 then
    return nil
  end
  for _, choice in ipairs(choices) do
    if choice.refresh_rate == display.refresh_rate then
      return choice.refresh_rate
    end
  end
  for _, choice in ipairs(choices) do
    if choice.preferred then
      return choice.refresh_rate
    end
  end
  return choices[1].refresh_rate
end

local function runNiri(command)
  if actionPending then
    return
  end
  actionPending = true
  actionError = ""
  noctalia.log("niri-displays: running " .. command)
  render()

  local started = noctalia.runAsync(command, function(result)
    actionPending = false
    if result.exitCode ~= 0 then
      local message = noctalia.string.trim(result.stderr or ""):match("^[^\r\n]*") or ""
      actionError = message ~= "" and message or tr("error.command")
    else
      noctalia.log("niri-displays: display change applied")
      noctalia.state.set("refresh_requested", (noctalia.state.get("refresh_requested") or 0) + 1)
    end
    render()
  end, COMMAND_TIMEOUT_MS)
  if not started then
    actionPending = false
    actionError = tr("error.command")
    render()
  end
end

local function applyMode(display, width, height, refreshRate, automaticScale)
  local command = "niri msg output " .. quoteShellArgument(display.port)
    .. " mode " .. quoteShellArgument(string.format("%dx%d@%.3f", width, height, refreshRate / 1000))
  if automaticScale ~= nil then
    command ..= " && niri msg output " .. quoteShellArgument(display.port)
      .. " scale " .. quoteShellArgument(formatScale(automaticScale))
    scaleDraft[display.port] = automaticScale
  end
  runNiri(command)
end

local function changeResolution(display, choices, index)
  local choice = choices[index + 1]
  local refreshRate = bestRefresh(display, choice.width, choice.height)
  if refreshRate == nil then
    actionError = tr("error.mode_missing")
    render()
    return
  end
  local automaticScale = presetFor(display.port, choice.width, choice.height)
  applyMode(display, choice.width, choice.height, refreshRate, automaticScale)
end

local function changeRefresh(display, choices, index)
  local choice = choices[index + 1]
  applyMode(display, display.width, display.height, choice.refresh_rate, nil)
end

local function changeTransform(display, index)
  local choice = TRANSFORM_OPTIONS[index + 1]
  if choice == nil then
    return
  end
  local command = "niri msg output " .. quoteShellArgument(display.port)
    .. " transform " .. quoteShellArgument(choice.value)
  runNiri(command)
end

local function enabledCount()
  local count = 0
  for _, display in ipairs(snapshot.displays) do
    if display.enabled then
      count += 1
    end
  end
  return count
end

-- `niri msg output <port> on|off` is temporary like every other command here:
-- the compositor config still decides the state after a reload.
local function changeEnabled(display, on)
  local command = "niri msg output " .. quoteShellArgument(display.port)
    .. (on and " on" or " off")
  runNiri(command)
end

local function changeScaleDraft(display, value)
  scaleEditing[display.port] = true
  scaleDraft[display.port] = value
  render()
end

local function commitScale(display)
  local scale = scaleDraft[display.port] or display.scale
  scaleEditing[display.port] = false
  local command = "niri msg output " .. quoteShellArgument(display.port)
    .. " scale " .. quoteShellArgument(formatScale(scale))
  runNiri(command)
end

local displayLogicalSize
local field

local function displayArea(display)
  local size = displayLogicalSize(display)
  return size.width * size.height
end

local function referenceDisplay(displays, port)
  local best = nil
  for _, display in ipairs(displays) do
    if display.enabled and display.port ~= port and display.width > 0 and display.height > 0 then
      if best == nil or displayArea(display) > displayArea(best) then
        best = display
      end
    end
  end
  return best
end

local MAP_WIDTH = 320
local MAP_HEIGHT = 150
local MAP_COLORS = { "primary", "tertiary", "secondary", "error" }

local function isRotatedSideways(transform)
  return transform == "90" or transform == "270"
    or transform == "flipped-90" or transform == "flipped-270"
end

displayLogicalSize = function(display)
  local logicalWidth = tonumber(display.logical_width) or 0
  local logicalHeight = tonumber(display.logical_height) or 0
  if logicalWidth > 0 and logicalHeight > 0 then
    return { width = logicalWidth, height = logicalHeight }
  end
  local scale = display.scale > 0 and display.scale or 1
  local width = display.width / scale
  local height = display.height / scale
  if isRotatedSideways(display.transform) then
    return { width = height, height = width }
  end
  return { width = width, height = height }
end

local function currentRects(displays)
  local rects = {}
  for _, display in ipairs(displays) do
    if display.enabled and display.width > 0 and display.height > 0 then
      local size = displayLogicalSize(display)
      table.insert(rects, {
        port = display.port,
        x = math.floor(display.x + 0.5),
        y = math.floor(display.y + 0.5),
        w = math.max(1, math.floor(size.width + 0.5)),
        h = math.max(1, math.floor(size.height + 0.5)),
      })
    end
  end
  return rects
end

local function rectsOverlap(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function pushRect(rect, edge, direction)
  if direction == "top" then
    rect.y = edge.y - rect.h
  elseif direction == "bottom" then
    rect.y = edge.y + edge.h
  elseif direction == "left" then
    rect.x = edge.x - rect.w
  else
    rect.x = edge.x + edge.w
  end
end

local function offsetBounds(baseRects, movedPort, anchorPort, direction)
  local byPort = {}
  for _, rect in ipairs(baseRects) do
    byPort[rect.port] = rect
  end
  local moved = byPort[movedPort]
  local anchor = byPort[anchorPort]
  if moved == nil or anchor == nil then
    return nil, nil
  end
  local diff = 0
  if direction == "top" or direction == "bottom" then
    diff = anchor.w - moved.w
  else
    diff = anchor.h - moved.h
  end
  local centered = math.floor(diff / 2)
  local alignStart = -centered
  local alignEnd = diff - centered
  return math.min(alignStart, alignEnd), math.max(alignStart, alignEnd)
end

local function computeDropLayout(baseRects, movedPort, direction, anchorPort, offset)
  if direction ~= "top" and direction ~= "bottom" and direction ~= "left" and direction ~= "right" then
    return nil
  end
  local rects = {}
  local byPort = {}
  for _, base in ipairs(baseRects) do
    local rect = {
      port = base.port,
      x = base.x,
      y = base.y,
      w = base.w,
      h = base.h,
    }
    table.insert(rects, rect)
    byPort[rect.port] = rect
  end
  local moved = byPort[movedPort]
  local anchor = byPort[anchorPort]
  if moved == nil or anchor == nil or moved == anchor or #rects < 2 then
    return nil
  end
  local shift = tonumber(offset) or 0

  if direction == "top" then
    moved.x = anchor.x + math.floor((anchor.w - moved.w) / 2) + shift
    moved.y = anchor.y - moved.h
  elseif direction == "bottom" then
    moved.x = anchor.x + math.floor((anchor.w - moved.w) / 2) + shift
    moved.y = anchor.y + anchor.h
  elseif direction == "left" then
    moved.x = anchor.x - moved.w
    moved.y = anchor.y + math.floor((anchor.h - moved.h) / 2) + shift
  else
    moved.x = anchor.x + anchor.w
    moved.y = anchor.y + math.floor((anchor.h - moved.h) / 2) + shift
  end

  for _ = 1, 64 do
    local changed = false
    for i = 1, #rects do
      for j = i + 1, #rects do
        local a, b = rects[i], rects[j]
        if rectsOverlap(a, b) then
          changed = true
          if a == moved then
            pushRect(b, a, direction)
          elseif b == moved then
            pushRect(a, b, direction)
          elseif direction == "top" then
            if a.y > b.y then pushRect(a, b, direction) else pushRect(b, a, direction) end
          elseif direction == "bottom" then
            if a.y < b.y then pushRect(a, b, direction) else pushRect(b, a, direction) end
          elseif direction == "left" then
            if a.x > b.x then pushRect(a, b, direction) else pushRect(b, a, direction) end
          else
            if a.x < b.x then pushRect(a, b, direction) else pushRect(b, a, direction) end
          end
        end
      end
    end
    if not changed then
      break
    end
  end

  for i = 1, #rects do
    for j = i + 1, #rects do
      if rectsOverlap(rects[i], rects[j]) then
        return nil
      end
    end
  end

  local minX, minY = math.huge, math.huge
  for _, rect in ipairs(rects) do
    minX = math.min(minX, rect.x)
    minY = math.min(minY, rect.y)
  end
  local positions = {}
  for _, rect in ipairs(rects) do
    positions[rect.port] = { x = rect.x - minX, y = rect.y - minY }
  end
  return positions
end

local function inferDirection(moved, anchor)
  local movedCx = moved.x + moved.w / 2
  local movedCy = moved.y + moved.h / 2
  local anchorCx = anchor.x + anchor.w / 2
  local anchorCy = anchor.y + anchor.h / 2
  local dx = movedCx - anchorCx
  local dy = movedCy - anchorCy
  if math.abs(dy) >= math.abs(dx) then
    return dy >= 0 and "bottom" or "top"
  end
  return dx >= 0 and "right" or "left"
end

local function buildLayoutSelection(displays, preferredPort, preferredAnchorPort)
  local rects = currentRects(displays)
  if #rects < 2 then
    return nil
  end
  local byPort = {}
  for _, rect in ipairs(rects) do
    byPort[rect.port] = rect
  end

  local moved = byPort[preferredPort]
  if moved == nil then
    for _, rect in ipairs(rects) do
      if rect.port ~= preferredAnchorPort then
        if moved == nil
          or rect.w * rect.h < moved.w * moved.h
          or (rect.w * rect.h == moved.w * moved.h and rect.port < moved.port) then
          moved = rect
        end
      end
    end
  end
  if moved == nil then
    moved = rects[1]
  end

  local anchor = byPort[preferredAnchorPort]
  if anchor == nil or anchor == moved then
    anchor = nil
    for _, rect in ipairs(rects) do
      if rect.port ~= moved.port then
        if anchor == nil
          or rect.w * rect.h > anchor.w * anchor.h
          or (rect.w * rect.h == anchor.w * anchor.h and rect.port < anchor.port) then
          anchor = rect
        end
      end
    end
  end
  if anchor == nil then
    return nil
  end

  local direction = inferDirection(moved, anchor)
  local minOffset, maxOffset = offsetBounds(rects, moved.port, anchor.port, direction)
  if minOffset == nil then
    return nil
  end
  local rawOffset = 0
  if direction == "top" or direction == "bottom" then
    rawOffset = moved.x - (anchor.x + math.floor((anchor.w - moved.w) / 2))
  else
    rawOffset = moved.y - (anchor.y + math.floor((anchor.h - moved.h) / 2))
  end
  local offset = math.max(minOffset, math.min(maxOffset, rawOffset))
  local expected = {}
  for _, rect in ipairs(rects) do
    expected[rect.port] = { x = rect.x, y = rect.y }
  end

  layoutOffsetPort = moved.port
  layoutAnchorPort = anchor.port
  return {
    port = moved.port,
    anchorPort = anchor.port,
    direction = direction,
    offset = offset,
    minOffset = minOffset,
    maxOffset = maxOffset,
    baseRects = rects,
    expected = expected,
    signature = enabledPortsSignature(displays),
  }
end

local function ensureLayoutSelection(displays)
  if layoutSelection ~= nil then
    -- Enquanto uma aplicação está em voo ou há preview local, o snapshot
    -- ainda reflete o estado anterior; não compare posições esperadas agora.
    if actionPending or layoutPreview ~= nil or selectionStillValid(layoutSelection, displays) then
      layoutOffsetPort = layoutSelection.port
      layoutAnchorPort = layoutSelection.anchorPort
      return layoutSelection
    end
  end
  layoutSelection = buildLayoutSelection(displays, layoutOffsetPort, layoutAnchorPort)
  if layoutSelection ~= nil then
    layoutOffsetPort = layoutSelection.port
    layoutAnchorPort = layoutSelection.anchorPort
  end
  return layoutSelection
end

local function layoutMap(displays)
  local preview = layoutPreview
  local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
  local any = false
  for _, display in ipairs(displays) do
    if display.enabled and display.width > 0 and display.height > 0 then
      local size = displayLogicalSize(display)
      local x, y = display.x, display.y
      if preview ~= nil and preview[display.port] ~= nil then
        x = preview[display.port].x
        y = preview[display.port].y
      end
      minX = math.min(minX, x)
      minY = math.min(minY, y)
      maxX = math.max(maxX, x + size.width)
      maxY = math.max(maxY, y + size.height)
      any = true
    end
  end
  if not any then
    return nil
  end
  local totalW = math.max(1, maxX - minX)
  local totalH = math.max(1, maxY - minY)
  local scale = math.min(MAP_WIDTH / totalW, MAP_HEIGHT / totalH)

  local items = {}
  for index, display in ipairs(displays) do
    if display.enabled and display.width > 0 and display.height > 0 then
      local size = displayLogicalSize(display)
      local x, y = display.x, display.y
      if preview ~= nil and preview[display.port] ~= nil then
        x = preview[display.port].x
        y = preview[display.port].y
      end
      table.insert(items, {
        index = index,
        label = display.port,
        x = (x - minX) * scale,
        y = (y - minY) * scale,
        w = math.max(44, size.width * scale),
        h = math.max(18, size.height * scale),
      })
    end
  end

  table.sort(items, function(a, b) return a.y < b.y end)
  local rows = {}
  for _, item in ipairs(items) do
    local placed = false
    for _, row in ipairs(rows) do
      if item.y < row.bottom and row.top < item.y + item.h then
        table.insert(row.items, item)
        if item.y < row.top then row.top = item.y end
        if item.y + item.h > row.bottom then row.bottom = item.y + item.h end
        placed = true
        break
      end
    end
    if not placed then
      table.insert(rows, { top = item.y, bottom = item.y + item.h, items = { item } })
    end
  end
  table.sort(rows, function(a, b) return a.top < b.top end)
  for _, row in ipairs(rows) do
    table.sort(row.items, function(a, b) return a.x < b.x end)
  end

  local rowNodes = {}
  local previousBottom = 0
  for rowIndex, row in ipairs(rows) do
    if rowIndex > 1 then
      local gap = row.top - previousBottom
      if gap > 1 then
        table.insert(rowNodes, ui.spacer({ height = math.floor(gap + 0.5) }))
      end
    end
    local cols = {}
    local cursorX = 0
    for _, item in ipairs(row.items) do
      local offset = item.x - cursorX
      if offset > 1 then
        table.insert(cols, ui.spacer({ width = math.floor(offset + 0.5) }))
      end
      local color = MAP_COLORS[item.index % #MAP_COLORS + 1] or "primary"
      local cellW = math.floor(item.w + 0.5)
      local cellH = math.floor(item.h + 0.5)
      local cell = {}
      local topPad = item.y - row.top
      if topPad > 1 then
        table.insert(cell, ui.spacer({ height = math.floor(topPad + 0.5) }))
      end
      table.insert(cell, ui.dragSource({
        key = "layout-drag-" .. item.label,
        dragType = LAYOUT_DRAG_TYPE,
        payload = item.label,
        width = cellW,
        height = cellH,
      }, {
        ui.column({
          width = cellW,
          height = cellH,
          fill = color .. "/0.35",
          border = color .. "/0.6",
          borderWidth = 1,
          radius = 4,
          align = "center",
          justify = "center",
          paddingH = 2,
        }, {
          ui.label({
            text = item.label,
            fontSize = 8,
            fontWeight = "bold",
            color = "on_surface",
            maxLines = 1,
          }),
        }),
      }))
      table.insert(cols, ui.column({ gap = 0, align = "start" }, cell))
      cursorX = item.x + item.w
    end
    table.insert(rowNodes, ui.row({ gap = 0, align = "start" }, cols))
    previousBottom = row.bottom
  end

  return ui.column({ gap = 0, align = "start" }, rowNodes)
end

local function applyPositions(positions)
  local displays = snapshot.displays or {}
  local parts = {}
  for _, display in ipairs(displays) do
    if display.enabled then
      local pos = positions[display.port]
      if pos ~= nil then
        table.insert(parts, "niri msg output " .. quoteShellArgument(display.port)
          .. " position set -- " .. tostring(pos.x) .. " " .. tostring(pos.y))
      end
    end
  end
  if #parts == 0 then
    return false
  end
  if layoutSelection ~= nil then
    layoutSelection.expected = positions
  end
  layoutPreview = positions
  runNiri(table.concat(parts, " && "))
  return true
end

local function onLayoutDrop(payload, value)
  if actionPending or type(payload) ~= "string" then
    return
  end
  local direction = tostring(value or "")
  local displays = snapshot.displays or {}
  local anchor = nil
  for _, display in ipairs(displays) do
    if display.enabled and display.port == layoutAnchorPort then
      anchor = display
      break
    end
  end
  if anchor == nil or anchor.port == payload then
    anchor = referenceDisplay(displays, payload)
  end
  if anchor == nil then
    actionError = tr("error.layout")
    render()
    return
  end
  local baseRects = currentRects(displays)
  local minOffset, maxOffset = offsetBounds(baseRects, payload, anchor.port, direction)
  if minOffset == nil then
    actionError = tr("error.layout")
    render()
    return
  end
  local positions = computeDropLayout(baseRects, payload, direction, anchor.port, 0)
  if positions == nil then
    actionError = tr("error.layout")
    render()
    return
  end
  layoutSelection = {
    port = payload,
    anchorPort = anchor.port,
    direction = direction,
    offset = 0,
    minOffset = minOffset,
    maxOffset = maxOffset,
    baseRects = baseRects,
    expected = positions,
    signature = enabledPortsSignature(displays),
  }
  layoutOffsetPort = payload
  layoutAnchorPort = anchor.port
  applyPositions(positions)
end

local function changeLayoutOffset(value)
  local selection = layoutSelection
  if selection == nil or actionPending then
    return
  end
  local offset = tonumber(value) or selection.offset
  offset = math.floor(offset + 0.5)
  offset = math.max(selection.minOffset, math.min(selection.maxOffset, offset))
  selection.offset = offset
  local positions = computeDropLayout(
    selection.baseRects, selection.port, selection.direction, selection.anchorPort, offset)
  if positions ~= nil then
    layoutPreview = positions
  end
  render()
end

local function commitLayoutOffset()
  local selection = layoutSelection
  if selection == nil or actionPending then
    return
  end
  local positions = computeDropLayout(
    selection.baseRects, selection.port, selection.direction, selection.anchorPort, selection.offset)
  if positions == nil then
    actionError = tr("error.layout")
    render()
    return
  end
  applyPositions(positions)
end

local function directionZone(direction, glyph, labelKey)
  return ui.dropZone({
    key = "layout-zone-" .. direction,
    accepts = { LAYOUT_DRAG_TYPE },
    value = direction,
    onDrop = onLayoutDrop,
    width = 92,
    height = 34,
    padding = 4,
    radius = 8,
    fill = "surface_variant/0.18",
    border = "outline/0.34",
    borderWidth = 1,
  }, {
    ui.row({ gap = 4, align = "center", justify = "center" }, {
      ui.glyph({ name = glyph, size = 13, color = "on_surface_variant" }),
      ui.label({ text = tr(labelKey), fontSize = 10, color = "on_surface_variant" }),
    }),
  })
end

local function layoutSection(displays)
  local map = layoutMap(displays)
  if map == nil then
    return nil
  end

  local header = ui.column({
    fill = "surface_variant/0.18",
    border = "outline/0.42",
    borderWidth = 1,
    radius = 12,
    align = "stretch",
  }, {
    ui.button({
      text = tr("panel.layout"),
      glyph = layoutExpanded and "chevron-down" or "chevron-right",
      variant = "ghost",
      fontSize = 12,
      flexGrow = 1,
      onClick = function()
        layoutExpanded = not layoutExpanded
        render()
      end,
    }),
  })

  if not layoutExpanded then
    return ui.column({ gap = 4, align = "stretch" }, { header })
  end

  local selection = ensureLayoutSelection(displays)

  local mapBox = ui.column({
    fill = "surface_variant/0.18",
    border = "outline/0.34",
    borderWidth = 1,
    radius = 10,
    padding = 10,
    align = "center",
  }, { map })

  local children = {
    ui.column({ gap = 6, align = "center" }, {
      directionZone("top", "arrow-up", "panel.layout_above"),
      ui.row({ gap = 6, align = "center" }, {
        directionZone("left", "arrow-left", "panel.layout_left"),
        mapBox,
        directionZone("right", "arrow-right", "panel.layout_right"),
      }),
      directionZone("bottom", "arrow-down", "panel.layout_below"),
    }),
    ui.label({
      text = tr("panel.layout_hint"),
      fontSize = 10,
      color = "on_surface_variant",
      textAlign = "center",
      maxLines = 2,
    }),
  }

  if selection ~= nil then
    local horizontal = selection.direction == "top" or selection.direction == "bottom"
    local axisKey = horizontal and "panel.layout_offset_horizontal" or "panel.layout_offset_vertical"
    table.insert(children, 2, ui.column({
      gap = 4,
      align = "stretch",
      fill = "surface_variant/0.18",
      border = "outline/0.34",
      borderWidth = 1,
      radius = 8,
      padding = 8,
    }, {
      ui.row({ align = "center", justify = "space_between", gap = 8 }, {
        ui.label({
          text = tr("panel.layout_offset_title", { port = selection.port }),
          fontSize = 11,
          color = "on_surface_variant",
        }),
        ui.label({
          text = tr(axisKey) .. " · " .. tostring(selection.offset) .. " px",
          fontSize = 10,
          color = "on_surface_variant",
        }),
      }),
      ui.slider({
        min = selection.minOffset,
        max = selection.maxOffset,
        step = 1,
        value = selection.offset,
        enabled = not actionPending,
        onChange = function(value)
          changeLayoutOffset(value)
        end,
        onDragEnd = function()
          commitLayoutOffset()
        end,
      }),
      ui.row({ align = "center", justify = "space_between" }, {
        ui.label({ text = tostring(selection.minOffset) .. " px", fontSize = 9, color = "outline" }),
        ui.label({ text = tostring(selection.maxOffset) .. " px", fontSize = 9, color = "outline" }),
      }),
    }))
  end

  local enabledDisplays = {}
  for _, display in ipairs(displays) do
    if display.enabled then
      table.insert(enabledDisplays, display)
    end
  end
  if #enabledDisplays > 2 and selection ~= nil then
    local targetOptions = {}
    local targetIndex = 0
    local anchorOptions = {}
    local anchorPorts = {}
    local anchorIndex = 0
    for index, display in ipairs(enabledDisplays) do
      table.insert(targetOptions, display.name .. " · " .. display.port)
      if display.port == selection.port then
        targetIndex = index - 1
      else
        table.insert(anchorOptions, display.name .. " · " .. display.port)
        table.insert(anchorPorts, display.port)
        if display.port == selection.anchorPort then
          anchorIndex = #anchorPorts - 1
        end
      end
    end
    table.insert(children, ui.row({ gap = 8, align = "stretch" }, {
      field(tr("panel.layout_offset_target"), ui.select({
        options = targetOptions,
        selectedIndex = targetIndex,
        enabled = not actionPending,
        onChange = function(index)
          local display = enabledDisplays[index + 1]
          if display ~= nil then
            layoutOffsetPort = display.port
            if layoutAnchorPort == display.port then
              layoutAnchorPort = nil
            end
            layoutSelection = nil
            layoutPreview = nil
            render()
          end
        end,
      })),
      field(tr("panel.layout_reference"), ui.select({
        options = anchorOptions,
        selectedIndex = anchorIndex,
        enabled = not actionPending,
        onChange = function(index)
          local port = anchorPorts[index + 1]
          if port ~= nil then
            layoutAnchorPort = port
            layoutSelection = nil
            layoutPreview = nil
            render()
          end
        end,
      })),
    }))
  end

  return ui.column({ gap = 8, align = "stretch" }, {
    header,
    ui.column({
      gap = 10,
      align = "stretch",
      fill = "surface_variant/0.18",
      border = "outline/0.34",
      borderWidth = 1,
      radius = 10,
      padding = 10,
    }, children),
  })
end

local function badge(text, color)
  return ui.row({ fill = color .. "/0.16", radius = 8, paddingH = 7, paddingV = 2, align = "center" }, {
    ui.label({ text = text, fontSize = 11, fontWeight = "bold", color = color }),
  })
end

field = function(label, control)
  return ui.column({ gap = 5, flexGrow = 1, align = "stretch" }, {
    ui.label({ text = label, fontSize = 11, color = "on_surface_variant" }),
    control,
  })
end

local function scaleMarkers(scale)
  local markers = {}
  for _, value in ipairs(SCALE_MARKS) do
    local active = math.abs(scale - value) < 0.026
    table.insert(markers, ui.column({ gap = 0, align = "center" }, {
      ui.label({
        text = "┆",
        fontSize = 12,
        color = active and "primary" or "outline",
      }),
      ui.label({
        text = formatScale(value) .. "×",
        fontSize = 9,
        fontWeight = active and "bold" or "normal",
        color = active and "primary" or "on_surface_variant",
      }),
    }))
  end
  return ui.row({ justify = "space_between", align = "start", paddingH = 4 }, markers)
end

local function displayCard(display, position)
  local resolutions = resolutionChoices(display)
  for _, choice in ipairs(resolutions) do
    local automaticScale = presetFor(display.port, choice.width, choice.height)
    if automaticScale ~= nil then
      choice.text ..= "  →  " .. formatScale(automaticScale) .. "×"
    end
  end
  local refreshes = refreshChoices(display, display.width, display.height)

  local resolutionOptions = optionsFromChoices(resolutions)
  local refreshOptions = optionsFromChoices(refreshes)
  local transformOptions = optionsFromChoices(TRANSFORM_OPTIONS)
  local enabled = display.enabled and not actionPending and #resolutions > 0
  -- Refuse to black out the session: the final lit output cannot be switched off.
  local isLastEnabled = display.enabled and enabledCount() <= 1
  local presetScale = presetFor(display.port, display.width, display.height)
  local scale = scaleDraft[display.port] or display.scale
  local minScale = 0.5
  local maxScale = 3.0

  local headerChildren = {
    badge(tostring(position), display.focused and "primary" or "on_surface_variant"),
    ui.glyph({ name = "device-desktop", size = 18, color = display.focused and "primary" or "on_surface_variant" }),
    ui.column({ gap = 0, flexGrow = 1 }, {
      ui.label({ text = display.name, fontSize = 12, fontWeight = "bold", color = "on_surface", maxLines = 1 }),
      ui.label({ text = display.port, fontSize = 10, color = "on_surface_variant" }),
    }),
  }
  if display.focused then
    table.insert(headerChildren, badge(tr("panel.focused"), "primary"))
  end
  if not display.enabled then
    table.insert(headerChildren, badge(tr("panel.disabled"), "on_surface_variant"))
  end

  local body = {
    ui.row({ align = "center", justify = "space_between" }, {
      ui.label({
        text = tr(isLastEnabled and "panel.last_display" or "panel.enabled"),
        fontSize = 11,
        color = "on_surface_variant",
      }),
      ui.toggle({
        checked = display.enabled,
        enabled = not actionPending and not isLastEnabled,
        onChange = function(value)
          changeEnabled(display, value == "true")
        end,
      }),
    }),
    field(tr("panel.resolution"), ui.select({
      options = resolutionOptions,
      selectedIndex = selectedResolutionIndex(display, resolutions),
      enabled = enabled,
      onChange = function(index)
        changeResolution(display, resolutions, index)
      end,
    })),
    field(tr("panel.refresh_rate"), ui.select({
      options = refreshOptions,
      selectedIndex = selectedRefreshIndex(display, refreshes),
      enabled = enabled and #refreshes > 0,
      onChange = function(index)
        changeRefresh(display, refreshes, index)
      end,
    })),
    field(tr("panel.rotation"), ui.select({
      options = transformOptions,
      selectedIndex = selectedTransformIndex(display),
      enabled = enabled,
      onChange = function(index)
        changeTransform(display, index)
      end,
    })),
    ui.column({ gap = 4, align = "stretch" }, {
      ui.row({ align = "center", justify = "space_between" }, {
        ui.label({ text = tr("panel.scale"), fontSize = 11, color = "on_surface_variant" }),
        ui.label({ text = formatScale(scale) .. "×", fontWeight = "bold", color = "on_surface" }),
      }),
      ui.slider({
        min = minScale,
        max = maxScale,
        step = 0.05,
        value = scale,
        enabled = display.enabled and not actionPending,
        onChange = function(value)
          changeScaleDraft(display, value)
        end,
        onDragEnd = function()
          commitScale(display)
        end,
      }),
      scaleMarkers(scale),
    }),
  }

  if presetScale ~= nil then
    table.insert(body, ui.row({ gap = 6, align = "center" }, {
      ui.glyph({ name = "wand", size = 13, color = "primary" }),
      ui.label({
        text = tr("panel.preset_match", {
          resolution = tostring(display.width) .. "x" .. tostring(display.height),
          scale = formatScale(presetScale),
        }),
        fontSize = 10,
        color = "primary",
      }),
    }))
  end

  return ui.column({
    key = "display:" .. display.port,
    fill = display.focused and "primary/0.055" or "surface_variant/0.18",
    border = display.focused and "primary/0.75" or "outline/0.42",
    borderWidth = display.focused and 2 or 1,
    radius = 12,
    padding = 10,
    gap = 9,
    align = "stretch",
    flexGrow = 1,
    minWidth = 190,
  }, {
    ui.row({ gap = 8, align = "center" }, headerChildren),
    ui.column({ gap = 8, align = "stretch" }, body),
  })
end

local function body()
  local displays = snapshot.displays
  if #displays == 0 then
    if snapshot.status == "error" then
      return ui.column(CENTERED_LAYOUT, {
        ui.glyph({ name = "alert-circle", size = 38, color = "error" }),
        ui.label({ text = tr("error.title"), fontWeight = "bold", color = "error" }),
        ui.label({ text = snapshot.error_message, color = "on_surface_variant", textAlign = "center", maxLines = 4 }),
        ui.button({
          text = tr("panel.retry"),
          glyph = "refresh",
          variant = "primary",
          onClick = function()
            noctalia.state.set("refresh_requested", (noctalia.state.get("refresh_requested") or 0) + 1)
          end,
        }),
      })
    elseif snapshot.status == "ok" then
      return ui.column(CENTERED_LAYOUT, {
        ui.glyph({ name = "device-desktop-off", size = 38, color = "on_surface_variant" }),
        ui.label({ text = tr("panel.empty"), color = "on_surface_variant", textAlign = "center" }),
      })
    end
    return ui.column(CENTERED_LAYOUT, {
      ui.glyph({ name = "loader-2", size = 36, color = "primary" }),
      ui.label({ text = tr("panel.loading"), color = "on_surface_variant" }),
    })
  end

  local cards = {}
  for index, display in ipairs(displays) do
    if index <= MAX_DISPLAYS then
      table.insert(cards, displayCard(display, index))
    end
  end
  if #displays > MAX_DISPLAYS then
    table.insert(cards, ui.label({
      text = tr("panel.more_displays", { count = #displays - MAX_DISPLAYS }),
      color = "on_surface_variant",
      textAlign = "center",
    }))
  end

  local scrollChildren = {}

  local layout = layoutSection(displays)
  if layout ~= nil then
    table.insert(scrollChildren, layout)
  end

  local currentRow = {}
  for _, card in ipairs(cards) do
    table.insert(currentRow, card)
    if #currentRow == 2 then
      table.insert(scrollChildren, ui.row({ gap = 10, align = "start" }, currentRow))
      currentRow = {}
    end
  end
  if #currentRow > 0 then
    table.insert(scrollChildren, ui.row({ gap = 10, align = "start" }, currentRow))
  end

  return ui.scroll({ flexGrow = 1, gap = 10, align = "stretch" }, scrollChildren)
end

render = function()
  if not isOpen then
    return
  end
  local children = {
    ui.row({ align = "center", gap = 10 }, {
      ui.glyph({ name = "device-desktop", size = 22, color = "primary" }),
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = tr("title"), fontSize = 16, fontWeight = "bold", color = "on_surface" }),
        ui.label({ text = tr("panel.subtitle"), fontSize = 11, color = "on_surface_variant" }),
      }),
      ui.label({
        text = snapshot.updated_at ~= "" and tr("panel.updated", { time = snapshot.updated_at }) or "",
        fontSize = 11,
        color = "on_surface_variant",
      }),
      ui.button({ glyph = "close", onClick = panel.close }),
    }),
  }

  if actionError ~= "" then
    table.insert(children, ui.label({ text = actionError, color = "error", fontSize = 11, maxLines = 3 }))
  elseif snapshot.status == "error" and #snapshot.displays > 0 then
    table.insert(children, ui.label({ text = snapshot.error_message, color = "error", fontSize = 11, maxLines = 3 }))
  end

  table.insert(children, body())

  if persistMessage ~= "" then
    table.insert(children, ui.label({
      text = persistMessage,
      color = persistError and "error" or "primary",
      fontSize = 11,
      maxLines = 3,
    }))
  end

  table.insert(children, ui.row({
    gap = 8,
    align = "center",
    paddingH = 10,
    paddingV = 4,
    fill = "surface_variant/0.18",
    border = "outline/0.34",
    borderWidth = 1,
    radius = 10,
  }, {
    ui.glyph({ name = "info-circle", size = 13, color = "on_surface_variant" }),
    ui.label({ text = tr("panel.temporary_note"), fontSize = 10, color = "on_surface_variant", flexGrow = 1, maxLines = 2 }),
    ui.button({
      text = tr("panel.persist"),
      glyph = "device-floppy",
      variant = "primary",
      enabled = not actionPending and not persistPending and #snapshot.displays > 0,
      onClick = function()
        persistMessage = ""
        persistError = false
        persistPending = true
        noctalia.state.set("persist_requested", (noctalia.state.get("persist_requested") or 0) + 1)
        render()
      end,
    }),
  }))

  panel.render(ui.column({ flexGrow = 1, gap = 5, align = "stretch" }, children))
end

noctalia.state.watch("display_snapshot", function()
  syncFromState()
  render()
end)

noctalia.state.watch("persist_result", function(value)
  if type(value) == "table" then
    persistMessage = type(value.message) == "string" and value.message or ""
    persistError = value.ok ~= true
  end
  persistPending = false
  render()
end)

function onOpen(_context)
  scaleEditing = {}
  syncFromState()
  isOpen = true
  noctalia.state.set("refresh_requested", (noctalia.state.get("refresh_requested") or 0) + 1)
  render()
end

function onClose()
  isOpen = false
  scaleEditing = {}
  layoutPreview = nil
end

function onConfigChanged()
  render()
end
