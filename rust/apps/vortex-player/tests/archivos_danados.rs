//! Un archivo cortado (disco lleno, apagón) no se pisa sin dejar copia «.danado».

use vortex_player::biblioteca::Biblioteca;

#[test]
fn guardar_encima_de_un_archivo_cortado_deja_copia() {
    let d = tempfile::tempdir().unwrap();
    let cortado = r#"{"carpetas": ["/media/mi-disco"], "vol"#;
    for n in ["ajustes.json", "remoto.json"] {
        std::fs::write(d.path().join(n), cortado).unwrap();
    }
    Biblioteca::guardar_ajuste_en(d.path(), "volumen", 50.into()).unwrap();
    vortex_player::remoto::id_del_equipo(d.path());
    for n in ["ajustes.json", "remoto.json"] {
        let copia = d.path().join(format!("{n}.danado"));
        assert_eq!(std::fs::read_to_string(&copia).unwrap(), cortado, "{n}");
    }
}
