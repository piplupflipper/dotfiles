-- Keep only your personal keybinding overrides here. Add new bindings or
-- unbind defaults before replacing them.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding by unbinding it first, then binding the key again.
-- This example changes SUPER+SPACE from the launcher to the Omarchy root menu.
-- hl.unbind("SUPER + SPACE")
-- o.bind("SUPER + SPACE", "Omarchy menu", "omarchy-menu toggle root")

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + SHIFT + S", nil, "omarchy-capture-screenshot")
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, "omarchy-shell shell toggle omarchy.emojis")

-- 電源ボタンでスリープする (Omarchy の既定はシステムメニューを開く)。
-- コマンドはシステムメニューの Suspend と同じ。終了はシステムメニュー
-- (SUPER + ESCAPE)、コマンド、電源ボタンの長押しで行う。
hl.unbind("XF86PowerOff")
o.bind("XF86PowerOff", "Suspend", "systemctl suspend", { locked = true })

-- 蓋を閉じてもロックしない (Omarchy の既定は omarchy-system-lid-close でロックする)。
-- 表示の調整 (外部モニタがあれば内蔵ディスプレイを切る) だけ残す。
-- ロックは SUPER + CTRL + L などで明示したときだけかける。
hl.unbind("switch:on:Lid Switch")
o.bind("switch:on:Lid Switch", nil, "omarchy-hyprland-monitor-clamshell", { locked = true })

-- vim 風に hjkl でウィンドウを操作する。既定の矢印キーの割り当て
-- (/usr/share/omarchy/default/hypr/bindings/tiling.lua) と同じ修飾キーの組み合わせにし、矢印キーも残す。
-- ALT 単独 + hjkl は tmux / nvim / herdr のペイン移動で使うので、Hyprland には SUPER を含む組み合わせだけを割り当てる。
-- 既定で SUPER + J / K / L と SUPER + ALT + K にある動作は、下で空いているキーへ移す。
hl.unbind("SUPER + J")
hl.unbind("SUPER + K")
hl.unbind("SUPER + L")
hl.unbind("SUPER + ALT + K")

local vim_directions = {
  { key = "H", dir = "l", name = "left" },
  { key = "J", dir = "d", name = "below" },
  { key = "K", dir = "u", name = "above" },
  { key = "L", dir = "r", name = "right" },
}
for _, d in ipairs(vim_directions) do
  o.bind("SUPER + " .. d.key, "Focus on " .. d.name .. " window", hl.dsp.focus({ direction = d.dir }))
  o.bind("SUPER + SHIFT + " .. d.key, "Swap window " .. d.name, hl.dsp.window.swap({ direction = d.dir }))
  o.bind("SUPER + ALT + " .. d.key, "Move window to group " .. d.name, hl.dsp.window.move({ into_group = d.dir }))
end

-- SUPER + J / K / L と SUPER + ALT + K から追い出した動作の移動先。
o.bind("SUPER + ALT + E", "Toggle window split", hl.dsp.layout("togglesplit"))
o.bind("SUPER + F1", "Keybindings", "omarchy-menu-keybindings")
o.bind("SUPER + ALT + F1", "Tmux keybindings", "omarchy-menu-tmux-keybindings")
o.bind("SUPER + Y", "Toggle workspace layout", "omarchy-hyprland-workspace-layout-toggle")

-- Windows と同じキー。SUPER + 矢印と SUPER + D は windows_like.lua にある。
-- SUPER + L (画面ロック) と SUPER + V (クリップボード履歴) は、上の hjkl と Omarchy の貼り付けを優先して変えない。
o.bind("ALT + F4", "Close window", hl.dsp.window.close())
o.bind("SUPER + E", "File manager", { omarchy = "files" })
o.rebind("SUPER + SHIFT + S", "Screenshot region", "omarchy-capture-screenshot region")

-- SUPER + F は、上のバーを残す最大化にする。バーも隠す全画面は SUPER + ALT + F へ移す (既定と逆)。
-- 最大化なら、画面の端にマウスを寄せると dock も出る。
o.rebind("SUPER + F", "Maximize", hl.dsp.window.fullscreen({ mode = "maximized" }))
o.rebind("SUPER + ALT + F", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))

-- SUPER だけを押して離すとアプリの一覧を開く。もう一度押すと閉じる。
-- 離したときに動くバインドは、間にほかのキーやマウスのボタンを使うと動かない。
-- 左 SUPER は名前 (SUPER_L) では反応しなかったので、キーコード 133 で指定する。
-- { ipc = "omarchy.dock.apps" } はキーを押したときにしか働かないので、コマンドで開く。
o.bind("SUPER + code:133", "Apps", "omarchy-shell -q omarchy.dock apps", { release = true })

require("hypr.windows_like")
