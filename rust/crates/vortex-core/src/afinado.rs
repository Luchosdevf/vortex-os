//! Las apps se abren (por su script) con `MALLOC_ARENA_MAX=2` y `MALLOC_TRIM_THRESHOLD_` para gastar menos
//! memoria. glibc las lee antes de `main`; si se quedan en el entorno las hereda todo lo que la app abre, y un
//! juego o un programa ajeno con muchos hilos se frena esperando esas dos arenas.

/// Lo que ponen nuestros scripts. Con otro valor, lo puso la persona: se respeta.
const NUESTRAS: [(&str, &str); 2] = [("MALLOC_ARENA_MAX", "2"), ("MALLOC_TRIM_THRESHOLD_", "131072")];

/// Las quita del entorno propio (este proceso ya quedó afinado). Va al principio de `main`, antes de crear hilos.
#[allow(unsafe_code)]
pub fn soltar() {
    for (nombre, valor) in NUESTRAS {
        if std::env::var_os(nombre).is_some_and(|v| v == valor) {
            // SAFETY: se llama al principio de main, cuando todavía no hay más hilos que puedan leer el entorno.
            unsafe { std::env::remove_var(nombre) };
        }
    }
}
