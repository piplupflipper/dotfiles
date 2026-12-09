// prefix (ctrl+b) の次の 1 打鍵と、実行するコマンドの対応。main.js が読む。
// herdr に依存しないので、node でも読める。
//
// keys: この打鍵に当てはまる名前。KeyEvent の key_char (打鍵が入力する文字) と keystroke
//       (keys.json と同じ書き方) のどちらかが一致すれば当てはまる。記号と大文字は、配列によって
//       key_char と keystroke のどちらで届くか分からないので両方を書く
// show: 一覧に出すキーの表記
// desc: 一覧に出す説明
// command / args: run() に渡すアプリのコマンドと引数
// sendKey: コマンドの代わりに、prefix を開く前のターミナルへ送るキー (keys.json の書き方)

const tab = [
  { keys: ["c"], show: "c", desc: "新規", command: "tab.new" },
  { keys: [",", "T", "shift-t"], show: ",", desc: "名前", command: "tab.rename" },
  { keys: ["p"], show: "p", desc: "前", command: "tab.prev" },
  { keys: ["n"], show: "n", desc: "次", command: "tab.next" },
  ...[1, 2, 3, 4, 5, 6, 7, 8, 9].map((i) => ({
    keys: [String(i)],
    show: i === 1 ? "1-9" : null,
    desc: "選択",
    command: "tab.select",
    args: { index: i },
  })),
  { keys: ["<", "shift-,"], show: "<", desc: "左へ", command: "tab.move", args: { by: -1 } },
  { keys: [">", "shift-."], show: ">", desc: "右へ", command: "tab.move", args: { by: 1 } },
  { keys: ["X", "shift-x"], show: "X", desc: "閉じる", command: "tab.close" },
];

const DIRECTIONS = [
  ["h", "left"],
  ["j", "down"],
  ["k", "up"],
  ["l", "right"],
];

const pane = [
  ...DIRECTIONS.map(([k, direction], i) => ({
    keys: [k],
    show: i === 0 ? "hjkl" : null,
    desc: "移動",
    command: "pane.go",
    args: { direction },
  })),
  ...DIRECTIONS.map(([k, direction], i) => ({
    keys: [k.toUpperCase(), `shift-${k}`],
    show: i === 0 ? "HJKL" : null,
    desc: "入れ替え",
    command: "pane.swap",
    args: { direction },
  })),
  { keys: ["%", "shift-5"], show: "%", desc: "左右に分割", command: "pane.split", args: { direction: "right" } },
  // shift-2 は JIS 配列、shift-' は US 配列の "
  { keys: ['"', "shift-2", "shift-'"], show: '"', desc: "上下に分割", command: "pane.split", args: { direction: "down" } },
  { keys: ["z"], show: "z", desc: "ズーム", command: "pane.zoom" },
  { keys: ["P", "shift-p"], show: "P", desc: "名前", command: "pane.rename" },
  { keys: ["x"], show: "x", desc: "閉じる", command: "pane.close" },
];

const space = [
  { keys: ["N", "shift-n"], show: "N", desc: "新規", command: "space.new" },
  { keys: ["W", "shift-w"], show: "W", desc: "名前", command: "space.rename" },
  { keys: ["D", "shift-d"], show: "D", desc: "閉じる", command: "space.close" },
];

const other = [
  { keys: ["b"], show: "b", desc: "sidebar", command: "layout.toggle", args: { id: "sidebar" } },
  { keys: ["["], show: "[", desc: "履歴を開く", command: "mod.open", args: { name: "copy-mode" } },
  { keys: ["?", "shift-/"], show: "?", desc: "キー一覧", command: "app.help" },
  { keys: ["s"], show: "s", desc: "設定", command: "app.settings" },
  { keys: ["ctrl-b"], show: "ctrl-b", desc: "ctrl-b を送る", sendKey: "ctrl-b" },
];

export const GROUPS = [
  { name: "tab", bindings: tab },
  { name: "pane", bindings: pane },
  { name: "space", bindings: space },
  { name: "他", bindings: other },
];

const BY_KEY = new Map();
for (const g of GROUPS) {
  for (const b of g.bindings) {
    for (const k of b.keys) {
      if (BY_KEY.has(k)) throw new Error(`prefix: キー ${k} が重複しています`);
      BY_KEY.set(k, b);
    }
  }
}

// 修飾キーだけの打鍵。shift を押した時点で閉じると、大文字のキーを押せなくなる
const MODIFIER_KEYS = new Set(["shift", "control", "ctrl", "alt", "platform", "cmd", "super", "win", "function", "fn", "capslock"]);

// isModifierOnly は、KeyEvent が修飾キーだけの打鍵かを判定する。
export function isModifierOnly(e) {
  const key = String(e?.key ?? "");
  return key === "" || MODIFIER_KEYS.has(key.toLowerCase());
}

// lookup は KeyEvent に当てはまる対応を返す。無ければ null を返す。
// key_char を先に見る。JIS 配列の shift-2 は key_char が " で、US 配列の shift-2 は @ なので、
// keystroke を先に見ると配列の違いを区別できない。
// ctrl や alt を押した打鍵は key_char を見ない (ctrl-b の key_char が b でも pane ではなく ctrl-b に当てる)。
export function lookup(e) {
  const m = e?.modifiers ?? {};
  const plain = !m.control && !m.alt && !m.platform && !m.function;
  if (plain && typeof e?.key_char === "string" && BY_KEY.has(e.key_char)) return BY_KEY.get(e.key_char);
  if (typeof e?.keystroke === "string" && BY_KEY.has(e.keystroke)) return BY_KEY.get(e.keystroke);
  return null;
}
