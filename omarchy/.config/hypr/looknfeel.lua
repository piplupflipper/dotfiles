-- Omarchy の見た目の上書き。

-- 透けた背景の後ろをぼかす。ぼかしの強さは Omarchy の Glassy と同じにする。
require("default.hypr.glass")()

-- バー、メニュー、通知など、シェルが描く部品の後ろもぼかす。
-- メニューの外側を暗くする幕 (不透明度 0.5) はぼかさないよう、ignore_alpha をそれより上げる。
hl.layer_rule({
  match = {
    namespace = "^(omarchy-menu|omarchy-notifications|omarchy-osd|omarchy-polkit|omarchy-reminders|omarchy-clipboard|omarchy-emojis|omarchy-keyboard-panel|omarchy-network-qr|omarchy-dock-apps|piyush-omaswitch)$",
  },
  blur = true,
  ignore_alpha = 0.6,
})

-- バーから開くカード (メディア、nag.ratewatch など) の後ろもぼかす。
-- バー自体のぼかしは Omarchy の bar-glassy が掛ける。
hl.layer_rule({
  match = { namespace = "^omarchy-bar$" },
  blur_popups = true,
})
