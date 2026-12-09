# Herdr 設定メモ

このディレクトリは Herdr の設定と、端末環境ごとの補助設定を管理する。

## Windows Terminal で `Alt+[` / `Alt+]` を使う

調査日: 2026-08-12

対象経路は Windows Terminal → WSL → SSH → Linux 上の Herdr である。

Herdr の `config.toml` では、左側のエージェント一覧を移動するキーを次のように設定している。

```toml
previous_agent = ["alt+[", "ctrl+alt+["]
next_agent = ["alt+]", "ctrl+alt+]"]
```

### 症状

`config.toml` を再読み込みしても、Windows Terminal から `Alt+[` / `Alt+]` を押したときにエージェントが切り替わらない。

### 原因

従来の端末入力では、`Alt+[` は `ESC [`、`Alt+]` は `ESC ]` として送られる。

これらはそれぞれ CSI と OSC の開始列にもなるため、Herdr 0.7.3 は通常の Alt キー入力として一意に判別できない場合がある。

Windows Terminal のキーバインド競合ではないため、単に既存アクションを解除するだけでは解決しない。

### Windows Terminal の設定

Windows Terminal の `settings.json` で、該当キーを修飾情報付きの CSI-u 入力へ変換する。

既存の `actions` と `keybindings` を消さず、次の要素をそれぞれの配列へ追加する。

```jsonc
"actions": [
    {
        "command": {
            "action": "sendInput",
            "input": "\u001b[91;3u"
        },
        "id": "User.HerdrPreviousAgent",
        "name": "Herdr: previous agent"
    },
    {
        "command": {
            "action": "sendInput",
            "input": "\u001b[93;3u"
        },
        "id": "User.HerdrNextAgent",
        "name": "Herdr: next agent"
    }
],

"keybindings": [
    {
        "id": "User.HerdrPreviousAgent",
        "keys": "alt+["
    },
    {
        "id": "User.HerdrNextAgent",
        "keys": "alt+]"
    }
]
```

CSI-u のキーコードと修飾値は次の対応になる。

| 操作 | Windows Terminal が送る入力 | 意味 |
| --- | --- | --- |
| `Alt+[` | `ESC [ 91 ; 3 u` | Unicode 91 (`[`)、Alt 修飾 |
| `Alt+]` | `ESC [ 93 ; 3 u` | Unicode 93 (`]`)、Alt 修飾 |

Kitty keyboard protocol では修飾値を `1 + bit field` で表す。

Alt のビット値は `2` なので、Alt のみの修飾値は `3` になる。

### 反映と確認

Windows Terminal は通常、`settings.json` の保存後に設定を自動反映する。

反映されない場合は Windows Terminal を開き直す。

この変更は Windows Terminal 側だけの変更なので、Herdr の設定再読み込みは不要である。

Herdr の `config.toml` も変更した場合は、次を実行する。

```bash
herdr server reload-config
```

複数のエージェントが左側の一覧に表示された状態で、`Alt+[` が前、`Alt+]` が次へ移動することを確認する。

### 参考資料

- [Windows Terminal: Send input](https://learn.microsoft.com/en-us/windows/terminal/customize-settings/actions#send-input)
- [Kitty keyboard protocol: Disambiguate escape codes](https://sw.kovidgoyal.net/kitty/keyboard-protocol/#disambiguate-escape-codes)
- [Herdr: Configuration](https://herdr.dev/docs/configuration/)
