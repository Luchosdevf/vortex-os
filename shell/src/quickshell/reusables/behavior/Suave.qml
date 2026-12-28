import QtQuick

// Vortex: lleva un número a su destino con un temporizador, no con Behavior/NumberAnimation. Una animación de Qt
// redibuja todas las ventanas del shell a la frecuencia del monitor; con lo que se mide cada 2 s (procesador, RAM,
// red…) eso era casi la mitad del tiempo. Así solo se redibuja la ventana del dato, y unas 25 veces por segundo.
//     property Suave suaveCpu: Suave { destino: root.rawCpu; activo: root.visible }
//     readonly property real cpuUsage: suaveCpu.valor
QtObject {
    id: suave
    property real destino: 0
    property bool activo: true
    property int ms: 700
    // Lo que no alcanza a verse: más cerca que esto, llega de una vez.
    property real umbral: 0.005

    property real valor: 0
    property real desde: 0
    property real inicio: 0
    property bool listo: false

    function ponte() {
        if (!listo) return;
        if (!activo || isNaN(destino) || Math.abs(destino - valor) <= umbral) {
            paso.stop();
            valor = isNaN(destino) ? 0 : destino;
            return;
        }
        desde = valor;
        inicio = Date.now();
        paso.restart();
    }

    onDestinoChanged: ponte()
    onActivoChanged: ponte()
    Component.onCompleted: { valor = isNaN(destino) ? 0 : destino; listo = true; }

    property Timer paso: Timer {
        interval: 40
        repeat: true
        onTriggered: {
            const p = Math.min(1, (Date.now() - suave.inicio) / suave.ms);
            const v = suave.desde + (suave.destino - suave.desde) * (1 - Math.pow(1 - p, 5));
            if (p >= 1 || Math.abs(suave.destino - v) <= suave.umbral / 2) {
                stop();
                suave.valor = suave.destino;
            } else {
                suave.valor = v;
            }
        }
    }
}
