import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import "settings/components"

ColumnLayout {
    id: editor
    required property var theme
    property var blur: null
    required property var settings
    required property var design
    property var viewport: null
    property bool extended: false
    property color canvas: ["#151720", "#4b536b", "#e7e5df"][backdrop.currentIndex]
    spacing: 12

    function onScreen(item) {
        return editor.visible && (!viewport || viewport(item))
    }

    GridLayout {
        Layout.fillWidth: true
        columns: editor.width > 370 ? 3 : 1
        QQC.Label { text: qsTr("Live Preview"); font.bold: true; Layout.fillWidth: true }
        SettingsComboBox {
            theme: editor.design
            id: backdrop
            Layout.fillWidth: editor.width <= 370
            Layout.preferredWidth: 152
            Accessible.name: qsTr("Preview background")
            model: [qsTr("Dark background"), qsTr("Colored background"), qsTr("Light background")]
        }
        SettingsToggle {
            theme: editor.design
            text: qsTr("Expanded preview")
            checked: editor.extended
            onToggled: editor.extended = checked
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: ["compactScene", "expandedScene"]
            RowLayout {
                id: sceneRow
                required property string modelData
                Layout.fillWidth: true
                QQC.Label {
                    text: sceneRow.modelData === "compactScene" ? qsTr("Compact") : qsTr("Expanded")
                    Layout.preferredWidth: 74
                    font.pixelSize: 12
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: editor.width < 450 ? 2 : 4
                    Repeater {
                        model: [{key:"default",label:qsTr("Standard")},{key:"cosmos",label:qsTr("Cosmos")},{key:"hole",label:qsTr("Black hole")},{key:"aurora",label:qsTr("Aurora")}]
                        PillButton {
                            id: choice
                            required property var modelData
                            objectName: sceneRow.modelData + "-" + modelData.key
                            Layout.fillWidth: true
                            Layout.preferredWidth: 90
                            leftPadding: 4; rightPadding: 4
                            text: modelData.label
                            primary: editor.theme.store[sceneRow.modelData] === modelData.key
                            reducedMotion: !editor.theme.motionAllowed
                            onClicked: {
                                editor.extended = sceneRow.modelData === "expandedScene"
                                editor.theme.store[sceneRow.modelData] = modelData.key
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: liveCanvas
        Layout.fillWidth: true
        Layout.preferredHeight: editor.extended ? 138 : 62
        radius: 11
        color: editor.canvas
        IslandSurface {
            id: liveSurface
            objectName: "scenePreview"
            scene: (editor.extended ? editor.theme.store.expandedScene : editor.theme.store.compactScene) || "default"
            darkInk: Qt.color(material.ink).hslLightness < 0.5
            anchors.centerIn: parent
            width: Math.min(parent.width - 24, editor.extended ? editor.settings.prefs.shape.panelWidth : editor.settings.prefs.shape.idleWidth + 34)
            height: editor.extended ? 112 : editor.settings.prefs.shape.height
            pill: editor.settings.prefs.style.look === "pill" || editor.extended
            baseRadius: editor.settings.prefs.shape.radius
            material: editor.theme.material
            background: editor.theme.key === "animated" ? editor.theme.background : null
            library: editor.theme.library
            moving: editor.theme.motionAllowed && editor.onScreen(liveCanvas)
            fill: Qt.alpha(material.background, material.opacity / 100)
            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                QQC.Label {
                    text: Qt.formatTime(new Date(), "hh:mm")
                    color: liveSurface.material.ink
                    font.pixelSize: editor.settings.prefs.shape.textSize
                    font.family: liveSurface.material.font || Qt.application.font.family
                }
                Item { Layout.fillWidth: true }
                MiniPill {
                    win: editor.settings
                    style: editor.settings.prefs.character.style
                    drawCharacter: editor.settings.prefs.character.enabled && !previewGif.ready
                    animated: liveSurface.moving
                    color: "transparent"
                    border.width: 0
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 24
                    IslandGif {
                        id: previewGif
                        anchors.fill: parent
                        config: editor.theme.character
                        library: editor.theme.library
                        display: editor.onScreen(liveCanvas)
                        moving: liveSurface.moving
                    }
                }
                Item { Layout.fillWidth: true }
                WeatherGlyph {
                    code: editor.settings.weatherCode
                    temperature: editor.settings.weatherTemperature
                    fahrenheit: editor.settings.prefs.weather.fahrenheit
                    motion: liveSurface.moving
                }
                QQC.Label {
                    color: liveSurface.material.ink
                    text: Number.isFinite(editor.settings.weatherTemperature) ? editor.settings.weatherTemperature + "°" : ""
                }
            }
        }
    }

    QQC.Label { text: qsTr("Visual Styles"); font.bold: true }
    GridLayout {
        Layout.fillWidth: true
        columns: width >= 520 ? 4 : width >= 390 ? 3 : 2
        columnSpacing: 8
        rowSpacing: 8
        Repeater {
            model: editor.theme.styles
            delegate: QQC.ItemDelegate {
                id: card
                required property var modelData
                readonly property var appearance: editor.theme.resolve(modelData.key)
                Layout.fillWidth: true
                Layout.preferredWidth: 140
                implicitHeight: contentItem.implicitHeight + 20
                objectName: "islandStyle-" + modelData.key
                text: modelData.name
                highlighted: editor.theme.key === modelData.key
                Accessible.description: highlighted ? qsTr("Selected. %1").arg(modelData.description) : modelData.description
                onClicked: editor.theme.store.selected = modelData.key
                background: Rectangle {
                    radius: 10
                    color: card.highlighted ? editor.design.selection : editor.design.control
                    border.color: card.highlighted ? editor.design.accent : editor.design.line
                }
                contentItem: ColumnLayout {
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: editor.extended ? 80 : 48
                        color: editor.canvas
                        radius: 8

                        IslandSurface {
                            id: sample
                            width: parent.width - 18
                            height: editor.extended ? 60 : 27
                            anchors.centerIn: parent
                            material: card.appearance
                            background: card.modelData.key === "animated" ? editor.theme.background : null
                            library: editor.theme.library
                            moving: editor.theme.motionAllowed && (card.hovered || card.highlighted) && editor.onScreen(card)
                            fill: Qt.alpha(material.background, material.opacity / 100)
                        }
                        Column {
                            anchors.centerIn: sample
                            spacing: 3
                            QQC.Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "12:45   ••   −1°"
                                color: card.appearance.ink
                                font.pixelSize: 12
                                font.family: card.appearance.font || Qt.application.font.family
                            }
                            QQC.Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: editor.extended
                                text: qsTr("♫  Media  ·  05:00")
                                color: card.appearance.ink
                                font.pixelSize: 12
                                font.family: card.appearance.font || Qt.application.font.family
                            }
                        }
                    }
                    QQC.Label {
                        Layout.fillWidth: true
                        text: (card.highlighted ? "✓  " : "") + card.modelData.name
                        font.bold: card.highlighted
                        elide: Text.ElideRight
                    }
                    QQC.Label {
                        Layout.fillWidth: true
                        visible: false
                        text: card.modelData.description
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }

    SettingsExpandable {
        theme: editor.design
        title: qsTr("Personalization")
        expanded: editor.settings.revealAdvanced
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            Repeater {
                model: [
                    { key: "background", label: qsTr("Background colour") },
                    { key: "ink", label: qsTr("Text colour") },
                    { key: "accent", label: qsTr("Accent colour") },
                    { key: "border", label: qsTr("Border colour") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    QQC.Label { text: modelData.label; Layout.preferredWidth: 140 }
                    Rectangle {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: 5
                        color: editor.theme.material[modelData.key]
                    }
                    QQC.TextField {
                        Layout.fillWidth: true
                        Accessible.name: modelData.label
                        text: editor.theme.material[modelData.key]
                        validator: RegularExpressionValidator { regularExpression: /#[a-fA-F0-9]{6}/ }
                        onTextEdited: if (acceptableInput) editor.theme.customize(modelData.key, text)
                        onEditingFinished: text = editor.theme.material[modelData.key]
                    }
                }
            }
            Repeater {
                model: [
                    { key: "thickness", label: qsTr("Border thickness"), min: 0, max: 6, unit: " px" },
                    { key: "radius", label: qsTr("Corner radius"), min: -1, max: 64, unit: " px" },
                    { key: "opacity", label: qsTr("Opacity"), min: 0, max: 100, unit: "%" },
                    { key: "shadow", label: qsTr("Shadow intensity"), min: 0, max: 100, unit: "%" },
                    { key: "glow", label: qsTr("Glow intensity"), min: 0, max: 100, unit: "%" },
                    { key: "speed", label: qsTr("Edge animation speed"), min: 25, max: 250, unit: "%", style: "cyberpunk" },
                    { key: "contrast", label: qsTr("GIF contrast layer"), min: 0, max: 95, unit: "%", style: "animated" }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    visible: !modelData.style || modelData.style === editor.theme.key
                    QQC.Label { text: modelData.label; Layout.preferredWidth: 140 }
                    QQC.Slider {
                        id: adjustment
                        Layout.fillWidth: true
                        Accessible.name: modelData.label
                        from: modelData.min
                        to: modelData.max
                        stepSize: 1
                        value: editor.theme.material[modelData.key]
                        onMoved: editor.theme.customize(modelData.key, value)
                    }
                    QQC.Label {
                        text: adjustment.value < 0 ? qsTr("Layout default") : adjustment.value + modelData.unit
                        Layout.preferredWidth: 80
                    }
                }
            }
            QQC.CheckBox {
                Layout.columnSpan: 2
                text: qsTr("Animate neon border")
                visible: editor.theme.key === "cyberpunk"
                checked: editor.theme.material.animate
                onToggled: editor.theme.customize("animate", checked)
            }
            QQC.CheckBox {
                Layout.columnSpan: 2
                text: qsTr("Blur the desktop behind Glass")
                visible: editor.theme.key === "glass"
                checked: editor.theme.material.blur
                onToggled: editor.theme.customize("blur", checked)
            }
            QQC.Label { visible: editor.theme.key === "glass"; text: qsTr("KWin blur strength") }
            QQC.SpinBox {
                visible: editor.theme.key === "glass"
                enabled: !!editor.blur?.effect && editor.theme.material.blur
                from: 1; to: 15
                value: editor.blur?.strength ?? 12
                onValueModified: editor.blur.strength = value
            }
            QQC.Label {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                visible: editor.theme.key === "glass"
                text: editor.blur?.effect ? qsTr("KWin applies this strength to all blurred windows.")
                                          : qsTr("Glass uses a denser tint when KWin blur is unavailable.")
            }
        }

        QQC.Button { text: qsTr("Reset this style"); onClicked: editor.theme.resetStyle() }

        QQC.CheckBox {
            text: qsTr("Pause style animations on battery")
            checked: editor.theme.store.suspendOnBattery
            onToggled: editor.theme.store.suspendOnBattery = checked
        }

    }

    QQC.Label { text: qsTr("Saved presets"); font.bold: true }
    RowLayout {
        Layout.fillWidth: true
        QQC.TextField {
            id: presetName
            Layout.fillWidth: true
            placeholderText: qsTr("Preset name")
            maximumLength: 60
        }
        QQC.Button {
            text: qsTr("Save preset")
            enabled: presetName.text.trim() !== ""
            onClicked: {
                editor.theme.savePreset(presetName.text)
                presetName.clear()
            }
        }
    }
    Repeater {
        model: editor.theme.presets
        delegate: RowLayout {
            required property var modelData
            required property int index
            Layout.fillWidth: true
            QQC.TextField {
                id: presetLabel
                Layout.fillWidth: true
                text: modelData.name
                Accessible.name: qsTr("Preset name")
                onAccepted: editor.theme.renamePreset(index, text)
            }
            QQC.Button { text: qsTr("Rename"); onClicked: editor.theme.renamePreset(index, presetLabel.text) }
            QQC.Button { text: qsTr("Apply"); onClicked: editor.theme.applyPreset(index) }
            QQC.Button { text: qsTr("Delete"); onClicked: editor.theme.removePreset(index) }
        }
    }
    QQC.Button { text: qsTr("Restore original style"); onClicked: editor.theme.restore() }
}
