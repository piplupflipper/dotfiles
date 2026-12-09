-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

-- Omarchy の既定 (scale = "auto"、GDK_SCALE = 2) では、内蔵の 13.3 インチ 1920x1080 が 1.5 倍になり UI が大きすぎる。
-- 1.2 倍 (作業領域 1600x900) にして表示領域を広げる。等倍 (1) では小さすぎた。
-- Hyprland は解像度を割り切れない倍率を近い値に丸めるので、1920x1080 では 1 / 1.2 / 1.25 / 1.5 などから選ぶ。
local omarchy_gdk_scale = 1
local omarchy_monitor_scale = 1.2

hl.env("GDK_SCALE", tostring(omarchy_gdk_scale))
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = omarchy_monitor_scale })

-- Configure a specific monitor.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "0x0", scale = 1 })

-- Portrait/rotated secondary monitor (transform: 1 = 90°, 3 = 270°).
-- hl.monitor({ output = "DP-2", mode = "preferred", position = "auto", scale = 1, transform = 1 })
