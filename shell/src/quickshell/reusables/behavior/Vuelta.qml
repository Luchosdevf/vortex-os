import QtQuick

// Vortex: algo que gira, ondea o late mientras `activo`, con un temporizador (30 cuadros por segundo). Una animación
// de Qt sin fin redibuja todas las ventanas del shell a la frecuencia del monitor; así, solo la suya. Al parar se
// queda donde iba.
//     property Vuelta vuelta: Vuelta { ms: 24000; activo: sonando }
//     rotation: vuelta.fase * 360
QtObject {
    id: vuelta
    property bool activo: false
    property int ms: 1000
    property int cada: 33
    property real fase: 0       // de 0 a 1

    property Timer paso: Timer {
        interval: vuelta.cada
        repeat: true
        running: vuelta.activo
        onTriggered: vuelta.fase = (vuelta.fase + vuelta.cada / vuelta.ms) % 1
    }
}
