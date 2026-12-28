import QtQuick
import Quickshell
import "../../../reusables"
import "../../../"

UsageFaceBase {
    id: root

    property real rawTemp: isNaN(SysData.temp) ? 0.0 : SysData.temp
    property Suave suaveTempC: Suave { destino: root.rawTemp; activo: root.visible; umbral: 0.5 }
    readonly property real tempC: suaveTempC.valor

    SystemUsageCard {
        anchors.fill: parent
        blurred: true
        bgOpacity: ThemeBackend.elementOpacity
        value: Math.max(0.0, Math.min(1.0, root.tempC / 100.0))
        colorBase: ThemeBackend.surface0
        colorFill: ThemeBackend.mauve
        icon: String.fromCodePoint(0xF050F)
        title: I18n.t("quickactions.systemusage.temp")
        valueText: SysData.temp > 0 ? Math.round(root.tempC) + "°" : "--"
        isLive: root.visible
        compact: root.compactMode
        scaleFunc: Scaler.s
    }
}
