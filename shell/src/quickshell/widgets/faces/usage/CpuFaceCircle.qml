import QtQuick
import Quickshell
import "../../../reusables"
import "../../../"

UsageFaceCircleBase {
    id: root

    property real rawCpu: isNaN(SysData.cpu) ? 0.0 : SysData.cpu / 100.0
    property Suave suaveCpuUsage: Suave { destino: root.rawCpu; activo: root.visible }
    readonly property real cpuUsage: suaveCpuUsage.valor

    SystemUsageCircle {
        anchors.fill: parent
        value: root.cpuUsage
        accentColor: ThemeBackend.aclara(ThemeBackend.mauve, 1.35)
        icon: String.fromCodePoint(0xF035B)
        title: I18n.t("quickactions.systemusage.cpu")
        valueText: Math.round(root.cpuUsage * 100) + "%"
        useSineWave: root.sineWave
        lineThickness: root.lineThickness
        isLive: root.visible
        compact: root.compactMode
        scaleFunc: Scaler.s
    }
}
