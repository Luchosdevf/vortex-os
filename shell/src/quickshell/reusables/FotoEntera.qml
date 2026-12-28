import QtQuick
import Quickshell.Io

// Con el disco lleno saveToFile puede decir que sí y dejar la imagen vacía o a medias: se mira el final del
// archivo (PNG acaba en IEND ae426082, JPG en ffd9) y lo incompleto se borra.
Item {
    function revisar(ruta, listo) {
        revision.createObject(this, { ruta: ruta, listo: listo, running: true });
    }

    Component {
        id: revision
        Process {
            property string ruta
            property var listo
            command: ["sh", "-c", "fin=$(tail -c 8 -- \"$1\" 2>/dev/null | od -An -tx1 | tr -d ' \\n'); case \"$1:$fin\" in *.[pP][nN][gG]:*ae426082|*.[jJ][pP]*[gG]:*ffd9) exit 0 ;; esac; rm -f -- \"$1\"; exit 1", "sh", ruta]
            onExited: code => {
                listo(code === 0);
                destroy();
            }
        }
    }
}
