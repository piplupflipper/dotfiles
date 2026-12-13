.pragma library

// ratewatch の設定と保存データを、バーとカードに出す形へ変える。表示には関わらない。

// ~/.config/ratewatch/config.toml の [[account]] から、名前と種類を並び順のまま取り出す。
// TOML 全体は解釈しない。ratewatch が使う `name = "..."` の形だけを読む。
function parseAccounts(toml) {
  return String(toml || "").split(/^\s*\[\[account\]\]\s*$/m).slice(1).map(function(block) {
    var name = /^\s*name\s*=\s*["']([^"']*)["']/m.exec(block)
    var kind = /^\s*kind\s*=\s*["']([^"']*)["']/m.exec(block)
    return { name: name ? name[1] : "", kind: kind ? kind[1] : "" }
  }).filter(function(account) { return account.name !== "" })
}

// ratewatch はマイクロ秒まで書く。QML の Date が読めるミリ秒に切り詰める。
function parseTime(value) {
  var ms = Date.parse(String(value || "").replace(/(\.\d{3})\d+/, "$1"))
  return isNaN(ms) ? 0 : ms
}

// 設定の順に、保存データのあるアカウントだけを返す。設定ファイルが無ければ保存データの順にする。
function accountsFrom(configText, snapshotText, now) {
  var snapshots
  try {
    snapshots = JSON.parse(snapshotText)
  } catch (e) {
    return null
  }
  if (!snapshots || typeof snapshots !== "object") return null

  var configured = parseAccounts(configText)
  if (configured.length === 0)
    configured = Object.keys(snapshots).map(function(name) { return { name: name, kind: "" } })

  var accounts = configured.filter(function(account) {
    return snapshots[account.name] && Array.isArray(snapshots[account.name].windows)
  }).map(function(account) {
    var snapshot = snapshots[account.name]
    var windows = snapshot.windows.map(function(win) {
      var resetsAt = parseTime(win.resets_at)
      var passed = resetsAt > 0 && resetsAt <= now
      var used = typeof win.used_percent === "number" ? win.used_percent : -1
      // リセット時刻を過ぎた枠は、次に取得できるまで 0% とみなす。
      return { label: String(win.label || ""), percent: passed && used >= 0 ? 0 : used, resetsAt: resetsAt, passed: passed }
    })
    return {
      name: account.name,
      kind: account.kind,
      plan: String(snapshot.plan || ""),
      fetchedAt: parseTime(snapshot.fetched_at),
      windows: windows,
      worst: worstOf(windows)
    }
  })
  var marks = marksFor(accounts)
  accounts.forEach(function(account, i) { account.mark = marks[i] })
  return accounts
}

function worstOf(windows) {
  return windows.reduce(function(worst, win) {
    return win.percent >= 0 && (!worst || win.percent > worst.percent) ? win : worst
  }, null)
}

// バーに出す短い名前。`claude-main` のように種類で始まる名前は、種類を除いた頭文字にする。
// 重なったら、区別がつくまで文字を増やす。
function marksFor(accounts) {
  var names = accounts.map(function(account) {
    var prefix = account.kind + "-"
    var rest = account.kind && account.name.indexOf(prefix) === 0 ? account.name.slice(prefix.length) : account.name
    return rest || account.name
  })
  return names.map(function(name, i) {
    for (var length = 1; length < name.length; length++) {
      var mark = name.slice(0, length).toLowerCase()
      var unique = names.every(function(other, j) { return j === i || other.slice(0, length).toLowerCase() !== mark })
      if (unique) return name.charAt(0).toUpperCase() + name.slice(1, length)
    }
    return name.charAt(0).toUpperCase() + name.slice(1)
  })
}

function newestFetch(accounts) {
  return accounts.reduce(function(newest, account) { return Math.max(newest, account.fetchedAt) }, 0)
}

// 残り時間。"2日5時間"、"4時間13分"、"8分"。
function remaining(resetsAt, now) {
  var minutes = Math.max(0, Math.ceil((resetsAt - now) / 60000))
  var days = Math.floor(minutes / 1440)
  var hours = Math.floor(minutes % 1440 / 60)
  if (days > 0) return days + "日" + hours + "時間"
  if (hours > 0) return hours + "時間" + (minutes % 60) + "分"
  return minutes + "分"
}

// 使用率の段階。境目は ratewatch の色分けに合わせる。
function level(percent) {
  return percent >= 90 ? "high" : percent >= 70 ? "mid" : "low"
}
