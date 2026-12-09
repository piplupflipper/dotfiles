// prefix (ctrl+b) を押したことを画面に出し、次の 1 打鍵でコマンドを実行する mod。TUI 版 herdr の prefix の表示の代わり。
// keys.json の "ctrl-b": "mod.open:prefix" で開く。herdr-app には prefix の入力中であることを表示する設定が無い。
//
// 1. 開いたら「PREFIX」と、次に押せるキーの一覧 (bindings.js) を表示する
// 2. 次の 1 打鍵を on_key_down で受け取る。修飾キーだけの打鍵は待ち続ける
// 3. overlay を閉じてから、対応するコマンドを run() で実行する。対応の無いキーと Esc は、何も実行せずに閉じる。
//    閉じてから実行するのは、コマンドを overlay ではなく元のペインに対して実行させるため (copy-mode と同じ順)
//
// ctrl+b ctrl+b は、prefix を開く前にフォーカスのあったターミナルへ ctrl+b を送る。
// 2 回目の ctrl+b は keys.json の "mod:prefix" セクションの "ctrl-b": "prefix.send" (nextCommand で届く) でも受ける。
// "global" の "ctrl-b" (mod.open:prefix。開いている間に実行すると閉じる) が on_key_down より先に処理された場合に、
// ctrl+b を送らずに閉じてしまうのを避けるため。どちらで届いても 1 回だけ送る (this.done)。
import { View, div } from "gpui-kit";
import { h_flex, v_flex } from "gpui-base";
import { checking, closeOverlay, focused, nextCommand, notify, props, run, theme } from "herdr";
import { GROUPS, isModifierOnly, lookup } from "./bindings.js";

// 開いた直後にフォーカスを取り直す時刻 (ms)。同梱の help も、開いた 600 ms 後に取り直している
const REFOCUS_MS = [50, 200, 600];

export default class Prefix extends View {
  init(_props, cx) {
    this.done = false;
    // prefix を開く前のターミナル。overlay がフォーカスを持つ前に読む
    this.from = focused()?.terminal;
    this.handle = cx.focus_handle();
    if (checking()) return;
    this.handle.focus();
    for (const ms of REFOCUS_MS) {
      cx.timer.after(ms, () => {
        if (!this.done) this.handle.focus();
      });
    }
    cx.spawn(async (_cx) => {
      for (;;) {
        const c = await nextCommand();
        if (c === "send") this.sendPrefix();
      }
    });
  }

  // finish は overlay を閉じ、まだ何も実行していなければ act を実行する。
  finish(act) {
    if (this.done) return;
    this.done = true;
    const overlay = props()?.overlay;
    if (overlay != null) {
      try {
        closeOverlay(overlay);
      } catch {
        // 既に閉じている
      }
    }
    if (!act) return;
    try {
      act();
    } catch (e) {
      notify({ title: "prefix", body: String(e?.message ?? e), level: "error" });
    }
  }

  sendPrefix() {
    this.finish(() => {
      const args = { keys: "ctrl-b" };
      if (typeof this.from === "string" && this.from !== "") args.terminal = this.from;
      run("terminal.send_key", args);
    });
  }

  key(e, cx) {
    if (isModifierOnly(e)) return;
    cx.stop_propagation();
    const b = lookup(e);
    if (!b) return this.finish(null);
    if (b.sendKey) return this.sendPrefix();
    this.finish(() => run(b.command, b.args ?? {}));
  }

  render(_cx) {
    const t = theme();
    return v_flex()
      .id("prefix")
      .track_focus(this.handle)
      .on_key_down((e, cx) => this.key(e, cx))
      .size_full()
      .min_h(0)
      .p(12)
      .gap(6)
      .bg(t.popover)
      .text_size(12)
      .child(
        h_flex()
          .items_center()
          .gap(8)
          .child(div().px(8).py(2).rounded(5).bg(t.accent).text_color(t.accent_foreground).font_semibold().child("PREFIX"))
          .child(div().flex_1().text_color(t.muted).child("ctrl-b の次のキーを待っています"))
          .child(div().text_size(11).text_color(t.dim).child("Esc")),
      )
      .children(
        GROUPS.map((g) =>
          h_flex()
            .gap(10)
            .child(div().w(40).flex_none().text_color(t.dim).child(g.name))
            .child(
              h_flex()
                .flex_1()
                .flex_wrap()
                .gap(10)
                .children(
                  g.bindings
                    .filter((b) => b.show != null)
                    .map((b) =>
                      h_flex()
                        .gap(4)
                        .child(div().text_color(t.accent).child(b.show))
                        .child(div().text_color(t.foreground).child(b.desc)),
                    ),
                ),
            ),
        ),
      );
  }
}
