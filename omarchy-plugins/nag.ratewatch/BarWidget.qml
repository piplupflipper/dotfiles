import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Limits.js" as Limits

// コーディングエージェントのレートリミットを、アカウントごとに一番使用率の高い枠だけバーに出す。
// 左クリックで全部の枠を並べたカードを開く。右クリックで取り直す。
// 取得と保存は ratewatch (https://github.com/piplupflipper/ratewatch) に任せる。
BarWidget {
  id: root
  moduleName: "nag.ratewatch"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // 取得の間隔。取得先は非公開 API なので、ratewatch の TUI と同じ 5 分より短くしない。
  readonly property int fetchIntervalMs: 5 * 60 * 1000
  // これより古い値は薄く出す。
  readonly property int staleAfterMs: 15 * 60 * 1000

  property string configText: ""
  property string snapshotText: ""
  property var accounts: []
  property double now: Date.now()
  property double lastAttempt: 0
  property bool popupOpen: false

  function close() { popupOpen = false }

  function rebuild() {
    root.now = Date.now()
    var next = Limits.accountsFrom(root.configText, root.snapshotText, root.now)
    // 読めないときは前の表示を残す。
    if (next) root.accounts = next
  }

  function fetch(force) {
    if (fetcher.running) return
    var at = Date.now()
    // TUI など、ほかで取得した値が新しければ取りに行かない。
    if (!force && Math.max(root.lastAttempt, Limits.newestFetch(root.accounts)) > at - root.fetchIntervalMs) return
    root.lastAttempt = at
    fetcher.running = true
  }

  function colorFor(percent, fallback) {
    var level = Limits.level(percent)
    return level === "high" ? Commons.Color.urgent : level === "mid" ? Commons.Color.warning : fallback
  }

  function isStale(account) {
    return root.now - account.fetchedAt > root.staleAfterMs
  }

  function percentText(percent) {
    return percent < 0 ? "-" : Commons.I18n.formatNumber(Math.round(percent)) + "%"
  }

  function clockText(ms, format) {
    return Qt.formatDateTime(new Date(ms), format)
  }

  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/ratewatch/config.toml"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: { root.configText = text(); root.rebuild() }
  }

  FileView {
    id: snapshotFile
    path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/ratewatch/snapshots.json"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: { root.snapshotText = text(); root.rebuild() }
  }

  // モニタごとにバーがあるので、同時に取りに行かないよう flock で 1 つに絞る。
  Process {
    id: fetcher
    command: ["flock", "-n", Quickshell.env("XDG_RUNTIME_DIR") + "/nag.ratewatch.lock", "ratewatch", "--once"]
    onExited: snapshotFile.reload()
  }

  // 残り時間とリセット済みの判定を進め、間隔が過ぎていれば取得する。
  // 最初の 1 回は、保存データを読み終えてから判断する。
  Timer {
    interval: 30000
    running: true
    repeat: true
    onTriggered: { root.rebuild(); root.fetch(false) }
  }
  Timer {
    interval: 3000
    running: true
    onTriggered: root.fetch(false)
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: root.accounts.length > 0
    fixedWidth: root.vertical ? -1 : marks.implicitWidth + Style.space(14)
    fixedHeight: root.vertical ? marks.implicitHeight + Style.space(10) : -1
    tooltipText: ""
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.fetch(true)
      else root.popupOpen = !root.popupOpen
    }

    Grid {
      id: marks
      anchors.centerIn: parent
      scale: button.pressScale
      columns: root.vertical ? 1 : Math.max(1, root.accounts.length)
      columnSpacing: Style.space(10)
      rowSpacing: Style.space(4)

      Repeater {
        model: root.accounts

        Text {
          required property var modelData
          textFormat: Text.PlainText
          text: modelData.mark + (root.vertical ? "\n" : " ") + (modelData.worst ? root.percentText(modelData.worst.percent) : "-")
          horizontalAlignment: Text.AlignHCenter
          opacity: root.isStale(modelData) ? 0.55 : 1
          color: root.colorFor(modelData.worst ? modelData.worst.percent : -1, button.foreground)
          font.family: button.fontFamily
          font.pixelSize: root.vertical ? Style.font.caption : button.fontSize
        }
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(390))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      anchors.fill: parent
      spacing: Style.space(14)

      Repeater {
        model: root.accounts

        Column {
          id: accountBlock
          required property var modelData
          width: column.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            height: nameLabel.implicitHeight

            Text {
              id: nameLabel
              textFormat: Text.PlainText
              text: accountBlock.modelData.name + (accountBlock.modelData.plan ? "  " + accountBlock.modelData.plan : "")
              width: parent.width - fetchedLabel.implicitWidth - Style.space(8)
              elide: Text.ElideRight
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Text {
              id: fetchedLabel
              textFormat: Text.PlainText
              anchors.right: parent.right
              anchors.baseline: nameLabel.baseline
              text: root.clockText(accountBlock.modelData.fetchedAt, root.now - accountBlock.modelData.fetchedAt > 86400000 ? "M/d HH:mm" : "HH:mm") + " 取得"
              color: root.isStale(accountBlock.modelData) ? Commons.Color.warning : Commons.Util.alpha(Commons.Color.popups.text, 0.6)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }

          Repeater {
            model: accountBlock.modelData.windows

            Item {
              id: windowRow
              required property var modelData
              width: accountBlock.width
              height: windowLabel.implicitHeight

              Text {
                id: windowLabel
                textFormat: Text.PlainText
                text: windowRow.modelData.label
                width: Style.space(34)
                elide: Text.ElideRight
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              Rectangle {
                id: track
                anchors.left: windowLabel.right
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(90)
                height: Style.space(6)
                radius: height / 2
                color: Commons.Util.alpha(Commons.Color.popups.text, 0.18)

                Rectangle {
                  width: parent.width * Math.max(0, Math.min(100, windowRow.modelData.percent)) / 100
                  height: parent.height
                  radius: parent.radius
                  color: root.colorFor(windowRow.modelData.percent, Commons.Color.accent)
                }
              }

              Text {
                id: percentLabel
                textFormat: Text.PlainText
                anchors.left: track.right
                width: Style.space(44)
                horizontalAlignment: Text.AlignRight
                text: root.percentText(windowRow.modelData.percent)
                color: root.colorFor(windowRow.modelData.percent, Commons.Color.popups.text)
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              Text {
                textFormat: Text.PlainText
                anchors.left: percentLabel.right
                anchors.right: parent.right
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                text: windowRow.modelData.passed ? "リセット済み"
                  : windowRow.modelData.resetsAt <= 0 ? ""
                  : "あと " + Limits.remaining(windowRow.modelData.resetsAt, root.now)
                    + root.clockText(windowRow.modelData.resetsAt, " (M/d HH:mm)")
                color: Commons.Util.alpha(Commons.Color.popups.text, 0.75)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }
    }
  }
}
