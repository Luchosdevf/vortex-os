import QtQuick
import "../../"

// Vortex: hace usable sin ratón lo que era solo un MouseArea. Va como hijo del botón: entra en la vuelta de
// Tab / Shift+Tab, Enter o espacio lo pulsan, se ve un marco y la lista se desplaza hasta él. Lo demás que se
// teclee sigue subiendo al panel (sus atajos) y Esc sigue cerrándolo.
Rectangle {
    id: foco
    property bool usaEnter: true
    signal activado()

    anchors.fill: parent
    anchors.margins: -3
    radius: parent && parent.radius !== undefined ? parent.radius + 3 : 6
    color: "transparent"
    border.width: activeFocus ? 2 : 0
    border.color: ThemeBackend.blue
    activeFocusOnTab: true

    Keys.onPressed: event => {
        if (!usaEnter || event.isAutoRepeat)
            return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            event.accepted = true;
            activado();
        }
    }

    onActiveFocusChanged: {
        if (!activeFocus)
            return;
        for (let p = parent; p; p = p.parent) {
            if (p.contentY === undefined || p.contentItem === undefined)
                continue;
            const r = foco.mapToItem(p.contentItem, 0, 0);
            if (r.y < p.contentY)
                p.contentY = Math.max(0, r.y);
            else if (r.y + foco.height > p.contentY + p.height)
                p.contentY = r.y + foco.height - p.height;
            if (r.x < p.contentX)
                p.contentX = Math.max(0, r.x);
            else if (r.x + foco.width > p.contentX + p.width)
                p.contentX = r.x + foco.width - p.width;
        }
    }
}
