-- ウィンドウ操作を Windows に近づける。bindings.lua の末尾から読み込む。
-- 前提は floating ワークスペース (omarchy hyprland workspace layout default floating)。
-- 経緯と確認方法は omarchy/README.md の「Windows 風のウィンドウ操作」。

local BORDER = 2
local MINIMIZED = "special:minimized"
local DESKTOP_TAG = "win-desktop-"

local function dispatch(dispatcher)
  hl.dispatch(dispatcher)
end

local function selector(window)
  return "address:" .. window.address
end

local function rect(window)
  return { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }
end

-- 1 px 単位の丸めの差は同じ位置とみなす。
local function same_rect(a, b)
  for _, key in ipairs({ "x", "y", "w", "h" }) do
    if math.abs(a[key] - b[key]) > 2 then
      return false
    end
  end
  return true
end

local function set_rect(window, r)
  dispatch(hl.dsp.window.resize({ x = r.w, y = r.h, relative = false, window = window }))
  dispatch(hl.dsp.window.move({ x = r.x, y = r.y, relative = false, window = window }))
end

local function set_maximized(window, on)
  dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = on and "set" or "unset", window = window }))
end

local function set_tag(window, tag, on)
  dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. tag, window = window }))
end

----------------------------------------------------------------------
-- 最大化・全画面をウィンドウごとに覚える。
-- Hyprland は 1 つのワークスペースに最大化・全画面のウィンドウを 1 枚しか持てず、別のウィンドウを
-- 最大化するか新しいウィンドウを開くと、前のウィンドウは元の大きさに戻る。
-- 状態をタグで残し、フォーカスが戻ったときに付け直す。タグは設定の再読み込みでも消えない。
----------------------------------------------------------------------

local REMEMBER_TAGS = { "win-maximized", "win-fullscreen" }
local MODES = { "maximized", "fullscreen" }

local function remembered(window)
  for state, tag in ipairs(REMEMBER_TAGS) do
    if o.has_tag(window, tag) then
      return state
    end
  end
end

-- state は window.fullscreen と同じ値 (0: なし、1: 最大化、2: 全画面)。
local function remember(window, state)
  for value, tag in ipairs(REMEMBER_TAGS) do
    if o.has_tag(window, tag) ~= (value == state) then
      set_tag(window, tag, value == state)
    end
  end
end

local function on_floating_workspace(window)
  return window.workspace and window.workspace.id >= 1 and o.has_tag(window, "omarchy-floating-workspace")
end

local function apply_remembered(window)
  dispatch(hl.dsp.window.fullscreen({ mode = MODES[remembered(window)], action = "set", window = window }))
end

-- フォーカスのあるウィンドウに合わせて、大きさと重なり順をそろえる。
--
-- 重なり順: Hyprland は、最大化・全画面のウィンドウにフォーカスを移しても、他の floating の
-- ウィンドウをその上に描き続け、クリックは下のウィンドウへ渡す。
-- 上流の omacom/omarchy の Issue 16241 と 17724 で、処理は PR 16404 に合わせた。
-- 上流で修正されたら、重なり順の処理を外す。
local function settle_window(window)
  local id = tostring(window.workspace.id)
  if window.fullscreen == 0 and remembered(window) then
    apply_remembered(window)
  elseif window.fullscreen == 0 then
    -- 小さいウィンドウの裏では、最後に使った最大化のウィンドウを最大化したままにする。
    local back
    for _, other in ipairs(hl.get_workspace_windows(id)) do
      if other.fullscreen ~= 0 then
        back = nil
        break
      elseif remembered(other) and (not back or other.focus_history_id < back.focus_history_id) then
        back = other
      end
    end
    if back then
      apply_remembered(back)
    end
  end

  local windows = hl.get_workspace_windows(id)
  if window.fullscreen ~= 0 then
    for i = #windows, 1, -1 do
      if windows[i].address ~= window.address then
        dispatch(hl.dsp.window.alter_zorder({ mode = "bottom", window = windows[i] }))
      end
    end
  elseif window.floating and not window.pinned then
    for _, other in ipairs(windows) do
      if other.fullscreen ~= 0 then
        dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
        break
      end
    end
  end

  -- 大きさや重なり順を変えると、他のウィンドウへフォーカスが移ることがある。
  local active = hl.get_active_window()
  if not active or active.address ~= window.address then
    dispatch(hl.dsp.focus({ window = selector(window) }))
  end
end

local settling = false

local function settle()
  local window = hl.get_active_window()
  if settling or not window or not on_floating_workspace(window) then
    return
  end
  -- 途中のフォーカス移動で呼び直されないようにする。失敗しても次の呼び出しは止めない。
  settling = true
  local ok, message = pcall(settle_window, window)
  settling = false
  if not ok then
    error(message, 0)
  end
end

hl.on("window.active", settle)

-- 新しいウィンドウを開くと Omarchy が他の最大化を解除するので、その後に付け直す。
hl.on("window.open", function()
  hl.timer(settle, { type = "oneshot", timeout = 1 })
end)

hl.on("window.fullscreen", function(window)
  if not window or not on_floating_workspace(window) then
    return
  end
  if window.fullscreen ~= 0 then
    remember(window, window.fullscreen)
    return
  end

  -- 解除された後もフォーカスが残っていれば、タイトルバーなどから自分で戻したとみなして忘れる。
  -- 別のウィンドウを開いたか最大化したせいなら、フォーカスはそちらへ移っている。
  local address = window.address
  hl.timer(function()
    local active = hl.get_active_window()
    if active and active.address == address and active.fullscreen == 0 and on_floating_workspace(active) then
      remember(active, 0)
      settle()
    end
  end, { type = "oneshot", timeout = 50 })
end)

----------------------------------------------------------------------
-- SUPER + 矢印: 左右半分・最大化・元に戻す / 最小化
-- タイル表示のウィンドウでは、Omarchy の既定どおり隣へフォーカスを移す。
----------------------------------------------------------------------

-- 半分に寄せる前の位置と、寄せた後の位置。設定の再読み込みで消える。
local snapped = {}

hl.on("window.close", function(window)
  if window then
    snapped[window.address] = nil
  end
end)

local function floating_active(direction)
  local window = hl.get_active_window()
  if window and window.floating then
    return window
  end
  dispatch(hl.dsp.focus({ direction = direction }))
end

local function snap(direction)
  return function()
    local window = floating_active(direction)
    if not window or window.fullscreen == 2 then
      return
    end

    if window.fullscreen == 1 then
      set_maximized(window, false)
    end
    local current = rect(window)
    local state = snapped[window.address]
    local original = state and same_rect(state.to, current) and state.from or current

    -- タイトルバーの有無で使える高さが変わるので、最大化したときの位置から測る。
    set_maximized(window, true)
    local area = rect(window)
    set_maximized(window, false)

    local width = math.floor(area.w / 2) - BORDER
    local target = { x = area.x, y = area.y, w = width, h = area.h }
    if direction == "r" then
      target.x = area.x + area.w - width
    end
    remember(window, 0)
    set_rect(window, target)
    snapped[window.address] = { from = original, to = target }
    settle()
  end
end

local function up()
  local window = floating_active("u")
  if window and window.fullscreen == 0 then
    set_maximized(window, true)
  end
end

local function down()
  local window = floating_active("d")
  if not window then
    return
  end

  if window.fullscreen ~= 0 then
    dispatch(hl.dsp.window.fullscreen({ mode = MODES[window.fullscreen], action = "unset", window = window }))
    remember(window, 0)
    settle()
    return
  end

  local state = snapped[window.address]
  snapped[window.address] = nil
  if state and same_rect(state.to, rect(window)) then
    set_rect(window, state.from)
  else
    hl.exec_cmd("omarchy-hyprland-window-minimize " .. window.address)
  end
end

o.rebind("SUPER + LEFT", "Snap window to the left half", snap("l"))
o.rebind("SUPER + RIGHT", "Snap window to the right half", snap("r"))
o.rebind("SUPER + UP", "Maximize window", up)
o.rebind("SUPER + DOWN", "Restore or minimize window", down)

----------------------------------------------------------------------
-- SUPER + D: デスクトップの表示。もう一度押すと元に戻す。
-- 隠したウィンドウは最小化と同じ場所に置くので、dock からも戻せる。
----------------------------------------------------------------------

local function show_desktop()
  local workspace = hl.get_active_workspace()
  if not workspace or workspace.id < 1 then
    return
  end
  local id = tostring(workspace.id)
  local tag = DESKTOP_TAG .. id
  local windows = hl.get_workspace_windows(id)

  if #windows > 0 then
    for _, window in ipairs(windows) do
      set_tag(window, tag, true)
      set_tag(window, "omarchy-minimized-from-" .. id, true)
      dispatch(hl.dsp.window.move({ workspace = MINIMIZED, follow = false, window = window }))
    end
    dispatch(hl.dsp.focus({ workspace = id }))
    return
  end

  local last
  for _, window in ipairs(hl.get_windows({ tag = tag })) do
    set_tag(window, tag, false)
    if window.workspace and window.workspace.name == MINIMIZED then
      dispatch(hl.dsp.window.move({ workspace = id, follow = false, window = window }))
      if not last or window.focus_history_id < last.focus_history_id then
        last = window
      end
    end
  end
  if last then
    dispatch(hl.dsp.focus({ window = selector(last) }))
    dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = last }))
  end
end

o.bind("SUPER + D", "Show desktop", show_desktop)

----------------------------------------------------------------------
-- 最小化したウィンドウを Alt+Tab などで選んだら、今のワークスペースへ戻す。
-- Hyprland は、最小化の置き場所 (special ワークスペース) を今の画面に重ねて開く。
-- 最小化やウィンドウを閉じたときのフォーカス移動では、この置き場所は開かない。
----------------------------------------------------------------------

hl.on("window.active", function(window)
  if not window or not window.workspace or window.workspace.name ~= MINIMIZED then
    return
  end
  local address = window.address

  -- フォーカスの処理が終わってから動かす。
  hl.timer(function()
    local special = hl.get_active_special_workspace()
    local target = hl.get_window("address:" .. address)
    local workspace = hl.get_active_workspace()
    if not special or special.name ~= MINIMIZED or not target or not workspace then
      return
    end
    dispatch(hl.dsp.window.move({ workspace = tostring(workspace.id), window = target }))
    dispatch(hl.dsp.focus({ window = selector(target) }))
    dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
  end, { type = "oneshot", timeout = 1 })
end)

----------------------------------------------------------------------
-- Alt+Tab を最近使った順にする (OmaSwitch プラグイン)。
-- プラグインが無いときは Omarchy の既定のまま残す。
--
-- OmaSwitch は、一覧が開いた後に Alt を離したときだけ選択を確定する。
-- 素早く押して一覧が開く前に離すと、一覧が開いたまま残る。
-- ここで Alt を見張り、離れていれば、一覧が開くのを待って Enter を送る。
----------------------------------------------------------------------

local SWITCHER = "piyush.omaswitch"
local SWITCHER_LAYER = "piyush-omaswitch"
local POLL_MS = 20
local OPEN_TIMEOUT_MS = 1500
-- OmaSwitch が自分で確定した場合に、一覧が閉じるのを待つ時間。
local SETTLE_MS = 60

local watching = false
-- 一覧の中を移動するキー。一覧を出している間だけ有効にする。
local step_binds = {}

local function set_step_binds(enabled)
  for _, bind in ipairs(step_binds) do
    bind:set_enabled(enabled)
  end
end

local function switcher_open()
  for _, layer in ipairs(hl.get_layers({ namespace = SWITCHER_LAYER })) do
    if layer.mapped then
      return true
    end
  end
  return false
end

local function press(key)
  dispatch(hl.dsp.send_key_state({ mods = "", key = key, state = "down" }))
  dispatch(hl.dsp.send_key_state({ mods = "", key = key, state = "up" }))
end

local function commit_on_release()
  if watching then
    return
  end
  watching = true
  set_step_binds(true)

  local seen, waited, settled = false, 0, 0
  local timer
  local function stop()
    watching = false
    set_step_binds(false)
    timer:set_enabled(false)
  end

  timer = hl.timer(function()
    local open = switcher_open()
    seen = seen or open
    waited = waited + POLL_MS
    -- Esc などで閉じられたか、開かなかった。
    if (seen and not open) or (not seen and waited > OPEN_TIMEOUT_MS) then
      stop()
      return
    end
    if not open or hl.is_key_down("Alt_L") or hl.is_key_down("Alt_R") then
      settled = 0
      return
    end
    settled = settled + POLL_MS
    if settled > SETTLE_MS then
      stop()
      press("Return")
    end
  end, { type = "repeat", timeout = POLL_MS })
end

local function cycle(direction)
  local command = string.format(
    "omarchy-shell shell summon %s '{\"mode\":\"cycle\",\"direction\":%d}'", SWITCHER, direction)
  return function()
    hl.exec_cmd(command)
    commit_on_release()
  end
end

-- 一覧へは矢印キーとして送る。コマンドで動かすと、直後に Alt を離したときに
-- 確定が先になり、閉じた一覧をもう一度開いてしまう。
local function step(key, direction)
  local open_and_step = cycle(direction)
  return function()
    if switcher_open() then
      press(key)
    else
      open_and_step()
    end
  end
end

local manifest = io.open(os.getenv("HOME") .. "/.config/omarchy/plugins/" .. SWITCHER .. "/manifest.json", "r")
if manifest then
  manifest:close()
  o.rebind("ALT + TAB", "Switch to next recent window", cycle(1))
  o.rebind("ALT + SHIFT + TAB", "Switch to previous recent window", cycle(-1))

  step_binds = {
    hl.bind("ALT + J", step("Down", 1), { description = "Next window in switcher", repeating = true }),
    hl.bind("ALT + K", step("Up", -1), { description = "Previous window in switcher", repeating = true }),
  }
  set_step_binds(false)
end
