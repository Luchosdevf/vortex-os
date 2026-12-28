#!/usr/bin/env python3
"""Los nombres que llegan de fuera (canción, artista, reproductor, red Wi-Fi) se pintan en una línea:
todo «text:» o «buttonText:» de un rótulo que los use pasa por Texto.unaLinea (reusables/Texto.js)."""
import pathlib
import re
import sys

raiz = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "shell/src")
ARCHIVOS = ["bar/faces/media/MediaFace.qml", "media/MusicTrackControls.qml", "popouts/SideMusicPopout.qml",
            "widgets/faces/music/MusicFace.qml", "network/NetworkCoreLayer.qml", "bar/faces/wifi/WifiFace.qml"]
NOMBRE = re.compile(r"\btrackTitle\b|\btrackArtist\b|\.identity\b|\.ssid\b|\bwifiSsid : ")
mal = []
for a in ARCHIVOS:
    for n, linea in enumerate((raiz / "quickshell" / a).read_text().splitlines(), 1):
        if re.match(r"\s*(text|buttonText|property string effectiveName):", linea) and NOMBRE.search(linea):
            if "Texto.unaLinea(" not in linea:
                mal.append(f"{a}:{n}: {linea.strip()[:100]}")
red = (raiz / "quickshell/network/NetworkPopup.qml").read_text()
for crudo in re.findall(r"^\s+name: (?:net\.)?name,$", red, re.M):
    mal.append(f"network/NetworkPopup.qml: {crudo.strip()}")
for m in mal:
    print("  MAL ", m)
print("nombres sin aplanar:", len(mal))
sys.exit(1 if mal else 0)
