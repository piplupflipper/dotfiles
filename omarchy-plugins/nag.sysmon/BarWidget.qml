import QtQuick
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui

// CPU と RAM の使用率を、電池残量と同じ見た目 (数字とアイコン) でバーに出す。
// /proc を読むだけで、プロセスは起動しない。クリックすると btop を開く。
BarWidget {
  id: root
  moduleName: "nag.sysmon"
  implicitWidth: vertical ? barSize : row.implicitWidth
  implicitHeight: vertical ? row.implicitHeight : barSize

  // 0 から 100。最初の値が出るまでは -1。
  property int cpuPercent: -1
  property int memPercent: -1
  property real memUsedGib: 0
  property real memTotalGib: 0

  // 前回の /proc/stat の累積値。CPU 使用率は前回との差から求める。
  property real lastTotal: 0
  property real lastIdle: 0

  function readCpu(raw) {
    // 先頭行: cpu user nice system idle iowait irq softirq steal guest guest_nice
    // guest は user に、guest_nice は nice に含まれるので足さない。
    var fields = String(raw || "").split("\n")[0].trim().split(/\s+/).slice(1, 9).map(Number)
    if (fields.length < 8 || fields.some(isNaN)) return
    var total = fields.reduce(function(sum, value) { return sum + value }, 0)
    var idle = fields[3] + fields[4]
    var elapsed = total - root.lastTotal
    if (root.lastTotal > 0 && elapsed > 0)
      root.cpuPercent = Math.max(0, Math.min(100, Math.round((1 - (idle - root.lastIdle) / elapsed) * 100)))
    root.lastTotal = total
    root.lastIdle = idle
  }

  function readMemory(raw) {
    var total = /^MemTotal:\s+(\d+)/m.exec(raw || "")
    var available = /^MemAvailable:\s+(\d+)/m.exec(raw || "")
    if (!total || !available || Number(total[1]) <= 0) return
    var used = Number(total[1]) - Number(available[1])
    root.memPercent = Math.round(used / Number(total[1]) * 100)
    root.memUsedGib = used / (1024 * 1024)
    root.memTotalGib = Number(total[1]) / (1024 * 1024)
  }

  // 1 桁と 2 桁で幅が変わり、隣のウィジェットが動くのを防ぐ。
  function percentLabel(value) {
    if (value < 0 || root.vertical) return ""
    return Commons.I18n.formatNumber(value).padStart(2, " ") + "%"
  }

  function openMonitor() {
    if (root.bar) root.bar.run("omarchy-launch-or-focus-tui btop")
  }

  FileView {
    id: statFile
    path: "/proc/stat"
    printErrors: false
    onLoaded: root.readCpu(text())
  }

  FileView {
    id: memoryFile
    path: "/proc/meminfo"
    printErrors: false
    onLoaded: root.readMemory(text())
  }

  Timer {
    interval: 2000
    running: true
    repeat: true
    onTriggered: {
      statFile.reload()
      memoryFile.reload()
    }
  }

  Grid {
    id: row
    anchors.centerIn: parent
    columns: root.vertical ? 1 : 2

    BarIconButton {
      bar: root.bar
      text: "󰻠"
      labelText: root.percentLabel(root.cpuPercent)
      tooltipText: root.cpuPercent < 0 ? "CPU" : "CPU " + root.cpuPercent + "%"
      onPressed: root.openMonitor()
    }

    BarIconButton {
      bar: root.bar
      text: "\uefc5"
      labelText: root.percentLabel(root.memPercent)
      tooltipText: root.memPercent < 0 ? "RAM"
        : "RAM " + Commons.I18n.formatNumber(root.memUsedGib, 1) + " / " + Commons.I18n.formatNumber(root.memTotalGib, 1) + " GiB"
      onPressed: root.openMonitor()
    }
  }
}
