//! Las pestañas abiertas al cerrar la ventana. Al volver a abrir, regresan **dormidas** (solo se carga la
//! que estabas viendo): así abrir el navegador con 20 pestañas gasta lo mismo que con una.
//! También guarda la configuración pequeña: el buscador, las apps fijadas y los sitios sin bloqueo.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::path::Path;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PestanaGuardada {
    pub url: String,
    #[serde(default)]
    pub titulo: String,
    pub perfil: String,
    #[serde(default)]
    pub fijada: bool,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Sesion {
    pub pestanas: Vec<PestanaGuardada>,
    #[serde(default)]
    pub activa: usize,
}

impl Sesion {
    pub fn cargar(ruta: &Path) -> Self {
        let Some(v) = leer_json(ruta) else {
            return Self::default();
        };
        let lista = v.get("pestanas").and_then(Value::as_array);
        // Una pestaña rota no se lleva las demás.
        let mut pestanas: Vec<PestanaGuardada> = lista
            .into_iter()
            .flatten()
            .filter_map(|p| serde_json::from_value(p.clone()).ok())
            .collect();
        let activa = v.get("activa").map_or(Some(0), Value::as_u64);
        if activa.is_none() || lista.is_none_or(|l| l.len() != pestanas.len()) {
            apartar(ruta);
        }
        pestanas.retain(|p| !p.url.is_empty());
        let activa = (activa.unwrap_or(0) as usize).min(pestanas.len().saturating_sub(1));
        Sesion { pestanas, activa }
    }

    pub fn guardar(&self, ruta: &Path) -> std::io::Result<()> {
        guardar_json(ruta, self)
    }
}

/// Una app fijada a la izquierda de las pestañas (WhatsApp, Discord…).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AppFijada {
    pub nombre: String,
    pub url: String,
    /// Nombre del ícono (de la fuente de íconos del sistema): «whatsapp», «discord», o vacío.
    #[serde(default)]
    pub icono: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Ajustes {
    /// Índice en [`crate::omnibox::Buscador::todos`].
    #[serde(default)]
    pub buscador: usize,
    #[serde(default = "apps_de_fabrica")]
    pub apps: Vec<AppFijada>,
    /// Dominios donde no se bloquean anuncios.
    #[serde(default)]
    pub sin_bloqueo: Vec<String>,
    #[serde(default = "si")]
    pub bloquear: bool,
    /// Modo ligero: YouTube en H.264 y sin avisos de cookies, chats ni videos pegados. `None` = solo
    /// en las PC de 8 GB o menos.
    #[serde(default)]
    pub ligero: Option<bool>,
    /// Los sitios que agregaste a la pestaña nueva (van primero).
    #[serde(default)]
    pub sitios: Vec<String>,
    /// Los dominios que quitaste de la pestaña nueva (no vuelven aunque los visites).
    #[serde(default)]
    pub sitios_ocultos: Vec<String>,
}

fn si() -> bool {
    true
}

/// De fábrica: WhatsApp y Discord, para no tener que abrir sus apps de escritorio (Discord en Flatpak
/// gasta ~1 GB él solo). No se cargan hasta que las tocas.
pub fn apps_de_fabrica() -> Vec<AppFijada> {
    vec![
        AppFijada {
            nombre: "WhatsApp".into(),
            url: "https://web.whatsapp.com/".into(),
            icono: "whatsapp".into(),
        },
        AppFijada {
            nombre: "Discord".into(),
            url: "https://discord.com/app".into(),
            icono: "discord".into(),
        },
    ]
}

impl Default for Ajustes {
    fn default() -> Self {
        Self {
            buscador: 0,
            apps: apps_de_fabrica(),
            sin_bloqueo: Vec::new(),
            bloquear: true,
            ligero: None,
            sitios: Vec::new(),
            sitios_ocultos: Vec::new(),
        }
    }
}

impl Ajustes {
    pub fn cargar(ruta: &Path) -> Self {
        let Some(Value::Object(leido)) = leer_json(ruta) else {
            return Self::default();
        };
        let Ok(Value::Object(mut datos)) = serde_json::to_value(Self::default()) else {
            return Self::default();
        };
        // Clave por clave: la que viene con otro tipo toma su valor de fábrica y las demás se quedan.
        for (k, v) in leido {
            let antes = datos.insert(k.clone(), v);
            if serde_json::from_value::<Self>(Value::Object(datos.clone())).is_err() {
                apartar(ruta);
                match antes {
                    Some(a) => datos.insert(k, a),
                    None => datos.remove(&k),
                };
            }
        }
        serde_json::from_value(Value::Object(datos)).unwrap_or_default()
    }

    pub fn guardar(&self, ruta: &Path) -> std::io::Result<()> {
        guardar_json(ruta, self)
    }

    /// Pone un sitio al principio de la pestaña nueva.
    pub fn agregar_sitio(&mut self, url: &str) {
        let d = crate::omnibox::dominio(url);
        self.sitios.retain(|u| crate::omnibox::dominio(u) != d);
        self.sitios.insert(0, url.to_string());
        self.sitios_ocultos.retain(|x| *x != d);
    }

    /// Quita un sitio de la pestaña nueva (también los que salen del historial).
    pub fn quitar_sitio(&mut self, url: &str) {
        let d = crate::omnibox::dominio(url);
        self.sitios.retain(|u| crate::omnibox::dominio(u) != d);
        if !d.is_empty() && !self.sitios_ocultos.contains(&d) {
            self.sitios_ocultos.push(d);
        }
    }

    /// Los sitios de la pestaña nueva: los que agregaste y luego `candidatos` (los más visitados y los
    /// de fábrica), uno por dominio, sin los que quitaste, hasta `n`.
    pub fn tus_sitios(&self, candidatos: &[String], n: usize) -> Vec<String> {
        let mut vistos: Vec<String> = Vec::new();
        let mut out = Vec::new();
        for u in self.sitios.iter().chain(candidatos) {
            let d = crate::omnibox::dominio(u);
            if d.is_empty() || vistos.contains(&d) || self.sitios_ocultos.contains(&d) {
                continue;
            }
            vistos.push(d);
            out.push(u.clone());
            if out.len() >= n {
                break;
            }
        }
        out
    }

    /// ¿Va el modo ligero? Lo que eligió la persona o, si no eligió, sí con 8 GB de RAM o menos.
    pub fn ligero_activo(&self, ram_mb: u64) -> bool {
        self.ligero.unwrap_or(ram_mb <= 8_600)
    }

    pub fn buscador(&self) -> crate::omnibox::Buscador {
        crate::omnibox::Buscador::todos()
            .into_iter()
            .nth(self.buscador)
            .unwrap_or_default()
    }

    /// ¿Se bloquean anuncios en este dominio?
    pub fn bloquea_en(&self, dominio: &str) -> bool {
        self.bloquear
            && !self
                .sin_bloqueo
                .iter()
                .any(|d| dominio == d || dominio.ends_with(&format!(".{d}")))
    }

    /// Prende o apaga el bloqueo en un dominio. Devuelve si quedó bloqueando.
    pub fn alternar_bloqueo(&mut self, dominio: &str) -> bool {
        if let Some(i) = self.sin_bloqueo.iter().position(|d| d == dominio) {
            self.sin_bloqueo.remove(i);
            true
        } else if !dominio.is_empty() {
            self.sin_bloqueo.push(dominio.to_string());
            false
        } else {
            true
        }
    }
}

/// El JSON de `ruta`. Si está ahí pero no se entiende, queda copia antes de que se pise.
pub(crate) fn leer_json(ruta: &Path) -> Option<Value> {
    let texto = std::fs::read(ruta).ok()?;
    let v = serde_json::from_slice(&texto).ok();
    if v.is_none() && !texto.iter().all(u8::is_ascii_whitespace) {
        apartar(ruta);
    }
    v
}

/// Copia `ruta` a `ruta.danado` (una sola vez): lo que no se entendió no se pierde al volver a guardar.
pub(crate) fn apartar(ruta: &Path) {
    let mut copia = ruta.as_os_str().to_owned();
    copia.push(".danado");
    if !Path::new(&copia).exists() {
        let _ = std::fs::copy(ruta, copia);
    }
}

fn guardar_json<T: Serialize>(ruta: &Path, valor: &T) -> std::io::Result<()> {
    if let Some(p) = ruta.parent() {
        std::fs::create_dir_all(p)?;
    }
    let tmp = ruta.with_extension("tmp");
    std::fs::write(&tmp, serde_json::to_string_pretty(valor).unwrap_or_default())?;
    std::fs::rename(tmp, ruta)
}

#[cfg(test)]
mod pruebas {
    use super::*;

    /// Un valor con un tipo equivocado (editado a mano) o una entrada rota no se lleva lo demás.
    #[test]
    fn un_dato_malo_no_borra_lo_demas() {
        let d = tempfile::tempdir().unwrap();
        let r = d.path().join("ajustes.json");
        std::fs::write(
            &r,
            r#"{"buscador":"google","bloquear":false,"sitios":["https://mio.mx/"]}"#,
        )
        .unwrap();
        let a = Ajustes::cargar(&r);
        assert_eq!(a.buscador, 0);
        assert!(!a.bloquear);
        assert_eq!(a.sitios, ["https://mio.mx/"]);
        assert_eq!(a.apps, apps_de_fabrica());
        assert!(d.path().join("ajustes.json.danado").exists());

        let r = d.path().join("sesion.json");
        std::fs::write(
            &r,
            r#"{"pestanas":[{"url":"https://a.mx/","perfil":"personal"},{"url":5}],"activa":"x"}"#,
        )
        .unwrap();
        let s = Sesion::cargar(&r);
        assert_eq!(s.pestanas.len(), 1);
        assert_eq!(s.activa, 0);
        assert!(d.path().join("sesion.json.danado").exists());
    }

    #[test]
    fn cortado_deja_copia() {
        let d = tempfile::tempdir().unwrap();
        let r = d.path().join("sesion.json");
        std::fs::write(&r, r#"{"pestanas":[{"url":"https://a"#).unwrap();
        assert!(Sesion::cargar(&r).pestanas.is_empty());
        assert!(d.path().join("sesion.json.danado").exists());
    }

    #[test]
    fn sesion_y_ajustes() {
        let d = tempfile::tempdir().unwrap();
        let r = d.path().join("sesion.json");
        assert_eq!(Sesion::cargar(&r), Sesion::default());
        let s = Sesion {
            pestanas: vec![PestanaGuardada {
                url: "https://youtube.com/".into(),
                titulo: "YouTube".into(),
                perfil: "personal".into(),
                fijada: false,
            }],
            activa: 7,
        };
        s.guardar(&r).unwrap();
        assert_eq!(Sesion::cargar(&r).activa, 0);

        let mut a = Ajustes::cargar(&d.path().join("no-existe.json"));
        assert_eq!(a.apps.len(), 2);
        assert_eq!(a.buscador().nombre, "Google");
        assert!(a.bloquea_en("m.youtube.com"));
        assert!(!a.alternar_bloqueo("youtube.com"));
        assert!(!a.bloquea_en("m.youtube.com"));
        assert!(a.bloquea_en("notyoutube.com"));
        assert!(a.alternar_bloqueo("youtube.com"));
        // Un ajustes.json viejo sin «apps» trae las de fábrica.
        std::fs::write(d.path().join("a.json"), r#"{"buscador": 1}"#).unwrap();
        let b = Ajustes::cargar(&d.path().join("a.json"));
        assert_eq!(
            (b.buscador().nombre.as_str(), b.apps.len(), b.bloquear),
            ("DuckDuckGo", 2, true)
        );
    }

    #[test]
    fn tus_sitios() {
        let mut a = Ajustes::default();
        let cand: Vec<String> = [
            "https://www.youtube.com/",
            "https://youtube.com/watch?v=1",
            "https://github.com/",
        ]
        .iter()
        .map(|x| x.to_string())
        .collect();
        assert_eq!(a.tus_sitios(&cand, 6), vec![cand[0].clone(), cand[2].clone()]);
        a.agregar_sitio("https://classroom.google.com/");
        a.quitar_sitio("https://github.com/");
        assert_eq!(
            a.tus_sitios(&cand, 6),
            vec!["https://classroom.google.com/".to_string(), cand[0].clone()]
        );
        assert_eq!(a.tus_sitios(&cand, 1).len(), 1);
        // Volver a agregar uno que quitaste lo regresa.
        a.agregar_sitio("https://github.com/");
        assert_eq!(a.tus_sitios(&cand, 6)[0], "https://github.com/");
        a.quitar_sitio("https://classroom.google.com/");
        assert!(a.sitios.iter().all(|u| !u.contains("classroom")));
    }
}
