// フォーカス中のターミナルの画面と履歴を $EDITOR で開き、タブの上に重ねて出す mod。tmux の prefix [ (コピーモード) の代わり。
// mod prefix が ctrl-b [ で mod.open する (mods/prefix/bindings.js)。
//
// 1. focused() のターミナルの番地 (別のマシンなら "<マシン>/<番地>") を読む
// 2. そのターミナルのマシンで、hc run で herdr-app-copy-mode <番地> を起動する (userhome/.local/bin/herdr-app-copy-mode)
//    --parent で元のターミナルの子にし、元のタブに属させる。--no-notify は元のターミナルへ知らせを打ち込ませないため、
//    --rm は $EDITOR を閉じたらターミナルを消すため
// 3. herdr-app の terminals() に起動したターミナルが現れるのを待つ。
//    hc run の直後に peek すると、herdr-app がまだ新しいターミナルを知らず「terminal.peek failed」になった。
//    失敗した run はトーストを出すので、peek を繰り返して待たずに terminals() を見て待つ
// 4. この mod の overlay を閉じてから peek する。peek のあとで閉じると、キーボードのフォーカスが
//    overlay を開く前のペインへ戻り、クリックするまで peek にキーが入らなかった
//
// mod のコマンド (<mod>.<command>) は表示中の写しにしか届かないので、キーには mod.open を割り当て、開いたときの init で処理する。
import { View, div } from "gpui-kit";
import { checking, closeOverlay, exec, focused, notify, props, run, terminals, theme } from "herdr";

const SCRIPT = "herdr-app-copy-mode";
const HC_TIMEOUT_MS = 15000;
// terminals() に現れるのを待つ長さ。待つ間隔は sleep を exec して作る (mod では setTimeout を使えない)
const APPEAR_TIMEOUT_MS = 5000;
const APPEAR_POLL_SEC = "0.1";

export default class CopyMode extends View {
  init(_props, cx) {
    if (checking()) return;
    const overlay = props()?.overlay;
    const from = focused()?.terminal;
    const close = () => {
      if (overlay == null) return;
      try {
        closeOverlay(overlay);
      } catch {
        // 既に閉じている
      }
    };
    cx.spawn(async (_cx) => {
      try {
        const target = await startCopyMode(from);
        close();
        // terminal.peek でタブの上に重ねて出す。overlay を閉じるとこの mod の未完了の処理は取り消されるが、
        // 閉じたのと同じ処理の中で間を置かずに呼べば peek は送られる (herdr-app_AGENTS.md の terminal_menu の例と同じ順)
        await run("terminal.peek", { terminal: target });
      } catch (e) {
        notify({ title: "copy-mode", body: String(e?.message ?? e), level: "error" });
      } finally {
        close();
      }
    });
  }

  render(_cx) {
    const t = theme();
    return div().size_full().bg(t.surface).text_color(t.muted).p(8).text_size(13).child("copy-mode: 開いています…");
  }
}

// startCopyMode は herdr-app-copy-mode を起動し、terminals() に現れるのを待って、peek に渡す番地を返す。
async function startCopyMode(from) {
  if (typeof from !== "string" || from === "") throw new Error("フォーカス中のターミナルがありません");
  const i = from.indexOf("/");
  const on = i > 0 ? from.slice(0, i) : undefined;
  const address = i > 0 ? from.slice(i + 1) : from;
  const opts = { timeout: HC_TIMEOUT_MS };
  if (on) opts.on = on;
  const args = ["run", "--bg", "--json", "--parent", address, "--no-notify", "--rm", "--", SCRIPT, address];
  const r = await exec("hc", args, opts);
  const code = r.code ?? r.status ?? r.exit_code ?? 0;
  if (code !== 0) throw new Error(`hc run: ${String(r.stderr ?? "").trim() || `exit ${code}`}`);
  let term = JSON.parse(String(r.stdout ?? ""))?.address;
  if (typeof term !== "string" || term === "") throw new Error("hc run: 起動したターミナルの番地がありません");
  // このコンピューター以外の hc は、番地にマシン名を付けて返すことがある (vi-imitation の mod の machineOf と同じ扱い)
  if (on && term.startsWith(`${on}/`)) term = term.slice(on.length + 1);
  const target = on ? `${on}/${term}` : term;
  await waitForTerminal(target, on);
  return target;
}

// waitForTerminal は、herdr-app の terminals() に target が現れるまで待つ。
// 時間内に現れなくても投げず、呼び出し側の peek に任せる (失敗すれば herdr-app がトーストを出す)。
// sleep はそのターミナルのマシンで実行する。このコンピューターの sleep は Windows に無いため (vi-imitation の mod と同じ)。
async function waitForTerminal(target, on) {
  const deadline = Date.now() + APPEAR_TIMEOUT_MS;
  const opts = { timeout: HC_TIMEOUT_MS };
  if (on) opts.on = on;
  while (Date.now() < deadline) {
    if (hasTerminal(target)) return;
    // sleep を実行できなければ (sleep の無いマシン) 待たずに抜ける。抜けないと待ち時間まで空回りする
    const ok = await exec("sleep", [APPEAR_POLL_SEC], opts).then(
      (r) => (r.code ?? r.status ?? r.exit_code ?? 0) === 0,
      () => false,
    );
    if (!ok) return;
  }
}

// hasTerminal は、terminals() の項目の address が target か判定する。読めなければ false を返す。
function hasTerminal(target) {
  try {
    return (terminals() ?? []).some((t) => t?.address === target);
  } catch {
    return false;
  }
}
