import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../"

// «¿Conservar?» encima de todo y en cada pantalla que quede. Enter conserva, Esc regresa.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: ventana
        required property var modelData
        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: Qt.rgba(0, 0, 0, 0.55)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Rectangle {
            anchors.centerIn: parent
            width: 440
            height: columna.implicitHeight + 48
            radius: 18
            color: ThemeBackend.base
            border.color: ThemeBackend.surface1
            border.width: 1
            focus: true
            Keys.onReturnPressed: DisplayCache.contestar(true)
            Keys.onEnterPressed: DisplayCache.contestar(true)
            Keys.onEscapePressed: DisplayCache.contestar(false)

            ColumnLayout {
                id: columna
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 24 }
                spacing: 14

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: I18n.t("guide.display.confirm.title", "Keep this change?")
                    color: ThemeBackend.text
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: 19
                    font.weight: Font.Bold
                }
                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: I18n.t("guide.display.confirm.desc", "The monitor comes back on its own in {n} s.").replace("{n}", DisplayCache.segundos)
                    color: ThemeBackend.subtext0
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: 14
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 10
                    Repeater {
                        model: [{ conservar: false, clave: "revert", texto: "Go back (Esc)" },
                                { conservar: true, clave: "keep", texto: "Keep (Enter)" }]
                        Rectangle {
                            required property var modelData
                            implicitWidth: rotulo.implicitWidth + 32
                            implicitHeight: 38
                            radius: 19
                            color: modelData.conservar ? ThemeBackend.mauve : ThemeBackend.surface1
                            Text {
                                id: rotulo
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: I18n.t("guide.display.confirm." + parent.modelData.clave, parent.modelData.texto)
                                color: parent.modelData.conservar ? ThemeBackend.crust : ThemeBackend.text
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DisplayCache.contestar(parent.modelData.conservar)
                            }
                        }
                    }
                }
            }
        }
    }
}
