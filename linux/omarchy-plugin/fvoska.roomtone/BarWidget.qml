import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Roomtone in the bar: a baby-face icon (dimmed when Roomtone isn't
// monitoring, urgent when a camera is reconnecting or failed) and, on click,
// a card with each camera's status, volume slider and level meter.
//
// Talks to the running app over its private control socket
// ($XDG_RUNTIME_DIR/roomtone/control.sock): asks for status every 250 ms
// while the card is open and every 2 s while it's closed, and sends volume
// and mute changes. The app can be closed at any time; the widget then
// shows Off and tries to reconnect every 5 s.
BarWidget {
  id: root
  moduleName: "fvoska.roomtone"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property bool popupOpen: false
  function close() { popupOpen = false }

  property var camStatus: Model.emptyStatus()
  // Changes only when the set of cameras changes, so the card's rows (and a
  // slider being dragged) survive the 250 ms refreshes.
  property var cameraIds: []
  readonly property bool reachable: sock.connected
  readonly property var summary: Model.summarize(camStatus, reachable)

  readonly property color textColor: Commons.Color.popups.text
  readonly property color dimText: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.68)

  function statusColor(status) {
    if (status === "live") return Commons.Color.accent
    if (status === "connecting") return Commons.Color.warning
    if (Model.isTrouble(status)) return Commons.Color.urgent
    return Commons.Color.muted
  }

  function applyStatus(s) {
    camStatus = s
    if (!Model.sameIds(cameraIds, s.ids)) cameraIds = s.ids.slice()
  }

  function send(line) {
    if (!sock.connected) return
    sock.write(line + "\n")
    sock.flush()
  }

  function poll() { send(Model.statusRequest()) }

  function openApp() {
    root.close()
    // Omarchy's own helper: focuses the window by class (in whichever
    // dispatch syntax this Hyprland speaks) and launches only if there's none.
    root.bar.run("omarchy-launch-or-focus tech.voska.rtsp_mixer 'gtk-launch roomtone'")
  }

  onPopupOpenChanged: if (popupOpen) poll()

  Socket {
    id: sock
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/roomtone/control.sock"
    connected: false
    onConnectionStateChanged: {
      if (connected) root.poll()
      else root.applyStatus(Model.emptyStatus())
    }
    onError: sock.connected = false
    parser: SplitParser {
      onRead: function(line) {
        var s = Model.parseStatus(line)
        if (s) root.applyStatus(s)
      }
    }
  }

  // Status: fast while the card shows meters, slow otherwise.
  Timer {
    interval: root.popupOpen ? 250 : 2000
    running: sock.connected
    repeat: true
    onTriggered: root.poll()
  }

  // Reconnect while Roomtone isn't answering.
  Timer {
    interval: 5000
    running: !sock.connected
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      sock.connected = false
      sock.connected = true
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0E7D}"
    dimmed: root.summary.mode === "off"
    active: root.summary.mode === "problem"
    tooltipText: root.popupOpen ? ""
      : root.summary.mode === "off" ? strings.t("tooltip.off")
      : root.summary.mode === "problem" ? strings.t("tooltip.problem").arg(root.summary.troubled.join(", "))
      : strings.t("tooltip.live").arg(root.summary.names.join(", "))
    onPressed: function(mouseButton) { root.popupOpen = !root.popupOpen }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(column.implicitHeight, Style.space(640))

    Column {
      id: column
      width: parent.width
      spacing: Style.space(12)

      Item {
        width: parent.width
        implicitHeight: Math.max(title.implicitHeight, headline.implicitHeight)

        Text {
          id: title
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: strings.t("card.title")
          color: root.textColor
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
        Text {
          id: headline
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: root.summary.mode !== "off"
          textFormat: Text.PlainText
          text: root.summary.mode === "problem"
            ? strings.tn("card.problem", root.summary.troubled.length).arg(Commons.I18n.formatNumber(root.summary.troubled.length))
            : strings.t("card.live")
          color: root.summary.mode === "problem" ? Commons.Color.urgent : Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
      }

      Text {
        width: parent.width
        visible: root.summary.mode === "off"
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.reachable ? strings.t("card.idle") : strings.t("card.notRunning")
        color: root.dimText
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      Repeater {
        model: root.summary.mode === "off" ? [] : root.cameraIds

        delegate: Column {
          id: row
          required property string modelData
          readonly property var cam: root.camStatus.byId[modelData] || null
          readonly property bool present: cam !== null
          readonly property bool muted: present && cam.muted
          width: column.width
          spacing: Style.space(6)
          visible: present

          Rectangle {
            width: parent.width
            height: 1
            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
          }

          Item {
            width: parent.width
            implicitHeight: name.implicitHeight

            Row {
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(8)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(8); height: width; radius: width / 2
                color: row.present ? root.statusColor(row.cam.status) : Commons.Color.muted
              }
              Text {
                id: name
                textFormat: Text.PlainText
                text: row.present ? row.cam.name : ""
                color: root.textColor
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                font.bold: true
              }
            }
            Text {
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: row.present ? strings.t("status." + row.cam.status) : ""
              color: row.present ? root.statusColor(row.cam.status) : root.dimText
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          Row {
            width: parent.width
            spacing: Style.space(8)

            Button {
              id: muteButton
              anchors.verticalCenter: parent.verticalCenter
              iconText: row.muted ? "\u{F0581}" : "\u{F057E}"
              foreground: row.muted ? Commons.Color.warning : root.textColor
              tooltipText: row.present ? (row.muted ? strings.t("unmute") : strings.t("mute")).arg(row.cam.name) : ""
              Accessible.name: tooltipText
              onClicked: root.send(Model.toggleMuteRequest(row.modelData))
            }

            PanelSlider {
              id: slider
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - muteButton.width - volumeText.width - parent.spacing * 2
              bar: root.bar
              minimum: 0
              maximum: 100
              step: 1
              integer: true
              value: row.present ? row.cam.volume : 0
              opacity: row.muted ? 0.5 : 1
              Accessible.name: row.present ? strings.t("volume.label").arg(row.cam.name) : ""
              onMoved: function(v) { root.send(Model.setVolumeRequest(row.modelData, v)) }
              onReleased: function(v) { root.send(Model.setVolumeRequest(row.modelData, v)) }
              onRightClicked: root.send(Model.toggleMuteRequest(row.modelData))
            }

            Text {
              id: volumeText
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(52)
              horizontalAlignment: Text.AlignRight
              textFormat: Text.PlainText
              text: !row.present ? ""
                : row.muted ? strings.t("volume.muted")
                : strings.t("volume.percent").arg(Commons.I18n.formatNumber(Math.round(slider.liveValue)))
              color: row.muted ? Commons.Color.warning : root.dimText
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          // Level meter: how loud the room is right now, relative to its own
          // quiet (the app's noise-floor-relative level, 0–1).
          Rectangle {
            id: meterTrack
            width: parent.width
            height: Style.space(6)
            radius: height / 2
            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.10)

            Rectangle {
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              radius: parent.radius
              width: row.present ? Math.max(0, Math.min(1, row.cam.level)) * meterTrack.width : 0
              color: row.muted ? Commons.Color.muted : Commons.Color.accent
              Behavior on width {
                NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
              }
            }
          }
        }
      }

      Button {
        width: parent.width
        bordered: true
        text: strings.t("card.open")
        onClicked: root.openApp()
      }
    }
  }
}
