import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons as Commons
import qs.Ui as Ui

Item {
  id: root

  property var shell: null
  property var manifest: null
  property bool opened: false
  property bool sample: false
  property var devices: []
  property string errorKey: ""
  property string pendingDevice: ""
  property var pendingSpeed: null
  property bool configured: false
  readonly property string settingsHelper: decodeURIComponent(
    Qt.resolvedUrl("settings.py").toString().replace(/^file:\/\//, ""))

  function open(payloadJson) {
    if (deviceReader.running || speedWriter.running) return
    let payload = {}
    try { payload = JSON.parse(payloadJson || "{}") || {} } catch (error) {}
    sample = payload.sample === true
    configured = sample
    errorKey = ""
    devices = sample ? [
      { name: "sample-mouse", label: "Logitech MX Master 3S", speed: -0.35, touchpad: false, transport: "bluetooth" },
      { name: "sample-touchpad", label: "Built-in touchpad", speed: null, touchpad: true, internal: true }
    ] : []
    opened = true
    if (!sample) deviceReader.running = true
    Qt.callLater(() => card.forceActiveFocus())
  }

  function close() {
    opened = false
  }

  function dismiss() {
    if (shell && manifest) shell.hide(manifest.id)
    else close()
  }

  function pointerStatus() {
    return JSON.stringify({ devices: devices.map(device =>
                              Object.assign({}, device, { label: deviceLabel(device) })),
                            configured: configured, error: errorKey, loading: deviceReader.running, applying: speedWriter.running })
  }

  function deviceLabel(device) {
    return device.touchpad && device.internal ? strings.t("trackpad") : device.label
  }

  function minimumSpeed(device) {
    return device.touchpad ? -1 : -2
  }

  function setSpeed(device, value) {
    if (!configured || speedWriter.running) return
    if (value !== null) {
      if (!Number.isFinite(value) || value < minimumSpeed(device) || value > 1) return
      value = Number(value.toFixed(2))
    }
    if (value === device.speed) return
    errorKey = ""
    if (sample) {
      recordSpeed(device.name, value)
      return
    }

    pendingDevice = device.name
    pendingSpeed = value
    speedWriter.command = value === null
      ? ["python", "-B", settingsHelper, "reset", "--", device.name]
      : ["python", "-B", settingsHelper, "set", "--", device.name, String(value)]
    speedWriter.running = true
  }

  function recordSpeed(name, value) {
    devices = devices.map(device => device.name === name
      ? Object.assign({}, device, { speed: value })
      : device)
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: deviceReader
    command: ["python", "-B", root.settingsHelper, "list"]
    stdout: StdioCollector {
      id: deviceOutput
      waitForEnd: true

      onStreamFinished: {
        try {
          const result = JSON.parse(deviceOutput.text)
          root.configured = result.configured
          root.devices = result.devices
        } catch (error) {
          console.warn("Invalid pointer device list:", error, deviceOutput.text.length)
          root.errorKey = "readError"
        }
      }
    }
    stderr: StdioCollector {
      waitForEnd: true

      onStreamFinished: {
        if (text.trim()) console.warn("Pointer device listing failed:", text.trim())
      }
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) root.errorKey = "readError"
    }
  }

  Process {
    id: speedWriter
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector { id: writeError; waitForEnd: true }

    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.recordSpeed(root.pendingDevice, root.pendingSpeed)
      } else {
        console.warn("Pointer sensitivity update failed:", exitCode, writeError.text.trim())
        root.errorKey = "applyError"
      }
    }
  }

  FontMetrics {
    id: deviceNameMetrics
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.body
  }

  component PanelText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.menu.text
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.body
  }

  component PanelIcon: Ui.OpticalGlyph {
    implicitWidth: Commons.Style.font.icon
    implicitHeight: implicitWidth
    width: implicitWidth
    height: implicitHeight
    paintedSize: implicitWidth
    color: Commons.Color.menu.text
    fontFamily: "JetBrainsMono Nerd Font"
    fontSize: Commons.Style.font.icon
  }

  Ui.OverlayWindow {
    shown: root.opened
    WlrLayershell.namespace: "ariel-pointer-speed"

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
      MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }

    Ui.BorderSurface {
      id: card
      anchors.centerIn: parent
      width: Math.min(parent.width - 2 * Commons.Style.gapsOut, Commons.Style.space(640))
      height: content.implicitHeight + contentTopInset + contentBottomInset
      color: Commons.Color.menu.background
      borderSpec: Commons.Border.surfaceSpec("menu", "border", Commons.Color.menu.border,
        Math.max(1, Commons.Style.space(2)))
      radius: Commons.Style.cornerRadius
      padding: Commons.Style.spacing.panelPadding + Commons.Style.spacing.md
      focus: true
      Keys.onEscapePressed: root.dismiss()

      MouseArea { anchors.fill: parent }

      ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.leftMargin: card.contentLeftInset
        anchors.rightMargin: card.contentRightInset
        anchors.topMargin: card.contentTopInset
        anchors.bottomMargin: card.contentBottomInset
        spacing: Commons.Style.spacing.panelGap

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Commons.Style.spacing.labelGap

          PanelText {
            text: strings.t("title")
            font.pixelSize: Commons.Style.font.title
            font.bold: true
          }

          PanelText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            visible: root.sample
            text: strings.t("sample")
            opacity: 0.75
          }
        }

        Controls.ScrollView {
          id: deviceList
          visible: root.devices.length > 0
          Layout.fillWidth: true
          Layout.preferredHeight: Math.min(rows.implicitHeight, Math.max(0, card.parent.height - Commons.Style.space(160)))
          clip: true
          contentWidth: availableWidth
          contentHeight: rows.implicitHeight
          rightPadding: Commons.Style.spacing.controlGap
          Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff
          Controls.ScrollBar.vertical.policy: Controls.ScrollBar.AsNeeded

          Column {
            id: rows
            width: deviceList.availableWidth
            spacing: Commons.Style.spacing.xl

            readonly property real nameColumnWidth: {
              const iconSpace = Commons.Style.font.icon + Commons.Style.spacing.md
              const widest = root.devices.reduce((width, device) => {
                const nameWidth = deviceNameMetrics.advanceWidth(root.deviceLabel(device))
                return Math.max(width, nameWidth + (device.transport ? iconSpace : 0))
              }, 0)
              return Math.min(width * 0.32, Math.ceil(widest))
            }

            Repeater {
              model: root.devices

              RowLayout {
                id: deviceRow
                required property var modelData
                width: rows.width
                height: implicitHeight + Commons.Style.spacing.rowPaddingX
                spacing: Commons.Style.spacing.xxl

                // Tick captions take space below the track. Give the other
                // controls the same bottom inset so their centers line up.
                readonly property real controlBottomInset: tickLabels.implicitHeight + sliderGroup.spacing

                RowLayout {
                  Layout.preferredWidth: rows.nameColumnWidth
                  Layout.maximumWidth: rows.nameColumnWidth
                  Layout.bottomMargin: deviceRow.controlBottomInset
                  spacing: Commons.Style.spacing.md

                  PanelIcon {
                    visible: text !== ""
                    text: {
                      switch (deviceRow.modelData.transport) {
                      case "bluetooth": return String.fromCodePoint(0xf00af)
                      case "usb": return String.fromCodePoint(0xf0553)
                      default: return ""
                      }
                    }
                    Accessible.name: visible ? strings.t(deviceRow.modelData.transport) : ""
                  }

                  PanelText {
                    Layout.fillWidth: true
                    text: root.deviceLabel(deviceRow.modelData)
                    wrapMode: Text.Wrap
                    Accessible.name: text
                  }
                }

                ColumnLayout {
                  id: sliderGroup
                  Layout.fillWidth: true
                  spacing: Commons.Style.spacing.sm

                  Item {
                    id: sliderTrack
                    Layout.fillWidth: true
                    implicitHeight: Math.max(slider.implicitHeight, turtle.implicitHeight, hare.implicitHeight)

                    PanelIcon {
                      id: turtle
                      anchors.left: parent.left
                      anchors.verticalCenter: slider.verticalCenter
                      text: String.fromCodePoint(0xf0cd7) // Nerd Fonts turtle
                      Accessible.name: strings.t("slower")
                    }

                    Ui.PanelSlider {
                      id: slider
                      anchors.left: turtle.right
                      anchors.right: hare.left
                      anchors.leftMargin: Commons.Style.spacing.controlGap
                      anchors.rightMargin: Commons.Style.spacing.controlGap
                      anchors.verticalCenter: parent.verticalCenter
                      height: implicitHeight
                      enabled: root.configured && !speedWriter.running
                      minimum: root.minimumSpeed(deviceRow.modelData)
                      maximum: 1
                      step: 0.05
                      tickCount: 5
                      tickColor: Commons.Color.menu.background
                      fillColor: Commons.Color.menu.text
                      knobColor: Commons.Color.menu.text
                      value: deviceRow.modelData.speed ?? 0
                      Accessible.role: Accessible.Slider
                      Accessible.name: root.deviceLabel(deviceRow.modelData)
                      onReleased: value => root.setSpeed(deviceRow.modelData, value)
                    }

                    PanelIcon {
                      id: hare
                      anchors.right: parent.right
                      anchors.verticalCenter: slider.verticalCenter
                      text: String.fromCodePoint(0xf0907) // Nerd Fonts rabbit
                      Accessible.name: strings.t("faster")
                    }
                  }

                  Item {
                    id: tickLabels
                    Layout.fillWidth: true
                    implicitHeight: Commons.Style.font.bodySmall + Commons.Style.space(4)

                    Repeater {
                      model: slider.tickCount

                      PanelText {
                        required property int index
                        readonly property real fraction: index / (slider.tickCount - 1)
                        readonly property real tickValue: slider.minimum + slider.range * fraction
                        x: sliderTrack.x + slider.x + slider.knobSize / 2 + (slider.width - slider.knobSize)
                           * (slider.mirrored ? 1 - fraction : fraction) - width / 2
                        text: Commons.I18n.formatNumber(tickValue,
                          Number.isInteger(tickValue) ? 0 : Number.isInteger(tickValue * 10) ? 1 : 2)
                        font.pixelSize: Commons.Style.font.bodySmall
                        opacity: 0.65
                      }
                    }
                  }
                }

                Ui.TextField {
                  id: speedField
                  foreground: Commons.Color.menu.text
                  property bool editing: false
                  readonly property var numberLocale: Qt.locale(Commons.I18n.formatLocale)
                  Layout.preferredWidth: Commons.Style.space(74)
                  Layout.bottomMargin: deviceRow.controlBottomInset
                  horizontalAlignment: TextInput.AlignHCenter
                  horizontalPadding: Commons.Style.space(6)
                  readOnly: !root.configured || speedWriter.running
                  placeholderText: strings.t("default")
                  selectByMouse: true
                  inputMethodHints: Qt.ImhFormattedNumbersOnly
                  Accessible.name: strings.t("deviceSpeed").arg(root.deviceLabel(deviceRow.modelData))

                  validator: DoubleValidator {
                    bottom: slider.minimum
                    top: slider.maximum
                    decimals: 2
                    notation: DoubleValidator.StandardNotation
                    locale: speedField.numberLocale.name
                  }

                  Binding on text {
                    when: !speedField.editing
                    value: deviceRow.modelData.speed === null && !slider.dragging
                      ? "" : Commons.I18n.formatNumber(slider.liveValue, 2)
                    restoreMode: Binding.RestoreNone
                  }

                  onTextEdited: editing = true
                  onActiveFocusChanged: {
                    if (!activeFocus) Qt.callLater(() => {
                      if (!speedField.activeFocus) speedField.editing = false
                    })
                  }
                  onEditingFinished: {
                    if (!editing || !acceptableInput) return
                    const value = Number.fromLocaleString(numberLocale, text)
                    editing = false
                    if (value !== deviceRow.modelData.speed)
                      root.setSpeed(deviceRow.modelData, value)
                  }
                }

                Ui.Button {
                  foreground: Commons.Color.menu.text
                  Layout.bottomMargin: deviceRow.controlBottomInset
                  enabled: root.configured && !speedWriter.running
                  focusable: true
                  text: strings.t("default")
                  onClicked: root.setSpeed(deviceRow.modelData, null)
                }
              }
            }
          }
        }

        PanelText {
          Layout.fillWidth: true
          visible: text !== ""
          wrapMode: Text.WordWrap
          text: {
            if (root.errorKey) return strings.t(root.errorKey)
            if (deviceReader.running) return strings.t("loading")
            if (!root.configured) return strings.t("setup")
            return root.devices.length === 0 ? strings.t("empty") : ""
          }
        }
      }
    }
  }
}
