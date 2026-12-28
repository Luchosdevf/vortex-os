//! Un archivo cortado (disco lleno, apagón) no se pisa sin dejar copia «.danado».

use std::os::unix::fs::PermissionsExt;
use vortex_local_ai::config::Config;
use vortex_local_ai::nube::{Formato, Nube, Proveedor};

#[test]
fn guardar_encima_de_un_archivo_cortado_deja_copia() {
    let d = tempfile::tempdir().unwrap();
    let cortado = r#"{"vault": "/home/yo/notas", "modelo": "#;
    for n in ["config.json", "nube.json", "llaves.json"] {
        std::fs::write(d.path().join(n), cortado).unwrap();
    }
    Config::new(d.path().join("config.json"))
        .poner("modelo", "otro".into())
        .unwrap();
    let p = Proveedor {
        nombre: "Mio".into(),
        formato: Formato::OpenAI,
        url: "https://api.example.invalid/v1".into(),
        modelos: vec!["uno".into()],
    };
    Nube::new(d.path()).guardar("", p, Some("sk-de-prueba")).unwrap();
    for n in ["config.json", "nube.json", "llaves.json"] {
        let copia = d.path().join(format!("{n}.danado"));
        assert_eq!(std::fs::read_to_string(&copia).unwrap(), cortado, "{n}");
    }
    // La copia de las llaves tampoco queda abierta a otros.
    let modo = std::fs::metadata(d.path().join("llaves.json.danado"))
        .unwrap()
        .permissions()
        .mode();
    assert_eq!(modo & 0o077, 0);
}

/// Con el disco lleno (/dev/full) «poner» lo dice, en vez de dar por guardado.
#[test]
fn con_el_disco_lleno_avisa() {
    let d = tempfile::tempdir().unwrap();
    let ruta = d.path().join("config.json");
    std::os::unix::fs::symlink("/dev/full", d.path().join("config.tmp")).unwrap();
    let mut c = Config::new(ruta.clone());
    let e = c.poner("modelo", "otro".into()).unwrap_err();
    assert_eq!(e.kind(), std::io::ErrorKind::StorageFull);
    assert!(!ruta.exists());
    assert_eq!(c.texto("modelo"), "otro");
}
