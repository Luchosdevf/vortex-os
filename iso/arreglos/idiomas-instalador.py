#!/usr/bin/env python3
"""Completa los idiomas del instalador de la ISO (Calamares).

Calamares trae el español de México a medias: más de la mitad de sus textos salían en inglés, y los
nombres de los teclados salían en inglés en todos los idiomas. Aquí se arman los archivos que él busca
primero en /usr/share/calamares/lang:

  calamares_es_MX.qm  lo de México y, donde falta, lo de España (también es_PR; y pt_PT con pt_BR).
  kb_IDIOMA.qm        los nombres de teclados, con las traducciones que ya trae xkeyboard-config.

Uso (solo cuando cambie la versión de Calamares):
  iso/arreglos/idiomas-instalador.py CARPETA_DEL_CODIGO_DE_CALAMARES
Necesita lrelease (paquete qt6-tools). El resultado se guarda en iso/airootfs/usr/share/calamares/lang.
"""

import gettext
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as T
from pathlib import Path

LRELEASE = "/usr/lib/qt6/bin/lrelease"
SALIDA = Path(__file__).resolve().parent.parent / "airootfs/usr/share/calamares/lang"
MEZCLAS = {"es_MX": "es", "es_PR": "es", "pt_PT": "pt_BR"}
# Los idiomas del sistema (shell/src/assets/languages) que xkeyboard-config tiene traducidos.
TECLADOS = "ar bg de es fr id it ja ko nl pl pt pt_BR ru tr uk vi zh_CN zh_TW".split()
# Palabras de España que aquí no se usan.
AMERICA = [("ordenador", "computadora"), ("Ordenador", "Computadora")]
# Erratas de la traducción de España que se ven al instalar (el «%2» perdido salía como «2048MiB2 a FAT32»).
ERRATAS = {
    "%Regresar": "&Regresar",
    "Establecer indicador en la particion de %1MiB<strong>2</strong> a <strong>%3</strong>":
        "Establecer indicador en la partición <strong>%2</strong> de %1MiB a <strong>%3</strong>",
}


def listo(m):
    t = m.find("translation")
    return t.get("type") is None and "".join(t.itertext()).strip() != ""


def llave(contexto, m):
    return contexto, m.findtext("source"), m.findtext("comment") or ""


def mensajes(raiz):
    for c in raiz.iter("context"):
        for m in c.iter("message"):
            yield llave(c.findtext("name"), m), m


def compila(raiz, nombre, tmp):
    ts = Path(tmp) / f"{nombre}.ts"
    T.ElementTree(raiz).write(ts, encoding="utf-8", xml_declaration=True)
    subprocess.run([LRELEASE, "-silent", str(ts), "-qm", str(SALIDA / f"{nombre}.qm")], check=True)


def mezcla(lang, idioma, base, tmp):
    raiz = T.parse(lang / f"calamares_{idioma}.ts").getroot()
    otros = dict(mensajes(T.parse(lang / f"calamares_{base}.ts").getroot()))
    puestos = faltan = 0
    for k, m in mensajes(raiz):
        if listo(m):
            continue
        o = otros.get(k)
        if o is None or not listo(o):
            faltan += 1
            continue
        m.remove(m.find("translation"))
        m.append(o.find("translation"))
        puestos += 1
    if base == "es":
        for _, m in mensajes(raiz):
            for t in m.find("translation").iter():
                t.text = ERRATAS.get(t.text, t.text)
                for a, b in AMERICA:
                    if t.text and a in t.text:
                        t.text = genero(t.text.replace(a, b))
    compila(raiz, f"calamares_{idioma}", tmp)
    print(f"calamares_{idioma}: {puestos} textos de {base}, faltan {faltan}")


def genero(t):
    """«el computadora» → «la computadora»."""
    for a, b in (("Este", "Esta"), ("este", "esta"), ("El", "La"), ("el", "la"), ("un", "una"), ("Un", "Una")):
        t = re.sub(rf"\b{a} computadora", f"{b} computadora", t)
    return re.sub(r"\bal computadora", "a la computadora", re.sub(r"\bdel computadora", "de la computadora", t))


def teclados(codigo, tmp):
    textos = re.findall(
        r'tr\("((?:[^"\\]|\\.)*)", "(kb_\w+)"\)',
        (codigo / "src/modules/keyboard/KeyboardData_p.cxxtr").read_text(),
    )
    for idioma in TECLADOS:
        g = gettext.translation("xkeyboard-config", "/usr/share/locale", [idioma])
        raiz = T.Element("TS", version="2.1", language=idioma)
        contextos, vistos = {}, set()
        for t, c in textos:
            # Calamares pregunta por «kb_layouts», «kb_variants», «kb_models» y «kb_groups».
            c = "kb_groups" if c == "kb_group" else c
            t = t.replace('\\"', '"')
            tr = g.gettext(t)
            if tr == t or (c, t) in vistos:
                continue
            vistos.add((c, t))
            if c not in contextos:
                contextos[c] = T.SubElement(raiz, "context")
                T.SubElement(contextos[c], "name").text = c
            m = T.SubElement(contextos[c], "message")
            T.SubElement(m, "source").text = t
            T.SubElement(m, "translation").text = tr
        compila(raiz, f"kb_{idioma}", tmp)
        print(f"kb_{idioma}: {len(vistos)} nombres")


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    codigo = Path(sys.argv[1])
    SALIDA.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for idioma, base in MEZCLAS.items():
            mezcla(codigo / "lang", idioma, base, tmp)
        teclados(codigo, tmp)


main()
