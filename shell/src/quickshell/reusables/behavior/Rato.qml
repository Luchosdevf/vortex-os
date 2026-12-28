import QtQuick

// Vortex: un adorno que se mueve un rato y se queda donde iba. `t` son los milisegundos que lleva moviéndose (no
// vuelve a cero, así no hay saltos). Corre `dura` ms al verse (`visto`) y cada vez que se llama a despierta().
// Sin verse no gasta nada.
//     property Rato adorno: Rato { visto: panel.visible }
//     x: 20 * Math.cos(adorno.t / 1000)
QtObject {
    id: rato
    property bool visto: false
    property int dura: 6000
    property int queda: 0
    property int t: 0
    readonly property bool despierto: queda > 0

    function despierta() { queda = dura; }
    onVistoChanged: if (visto) despierta()
    Component.onCompleted: despierta()

    property Timer paso: Timer {
        interval: 33
        repeat: true
        running: rato.visto && rato.despierto
        onTriggered: { rato.t += interval; rato.queda -= interval; }
    }
}
