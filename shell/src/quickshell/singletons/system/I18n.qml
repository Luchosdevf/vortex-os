pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

Item {
    id: root

    readonly property string i18nDir: {
        if (typeof Caching !== "undefined" && Caching.serpantinumDir && Caching.serpantinumDir.length > 0) {
            return Caching.serpantinumDir + "/assets/languages";
        }
        return Qt.resolvedUrl("../../../assets/languages").toString().replace(/^file:\/\//, "");
    }
    property string currentLang: systemLanguage()
    // Locale for dates: "ua" is not an ISO language code, Qt knows Ukrainian as uk_UA.
    readonly property string qtLocaleName: currentLang === "ua" ? "uk_UA" : currentLang
    readonly property var rtlLanguages: ["ar", "fa", "ur", "he", "iw", "ps", "ug", "ckb", "yi"]
    readonly property bool rtl: rtlLanguages.indexOf(currentLang) !== -1
    readonly property bool isRtl: rtl
    readonly property bool isRTL: rtl
    readonly property int layoutDirection: rtl ? Qt.RightToLeft : Qt.LeftToRight
    readonly property int textAlignment: rtl ? Text.AlignRight : Text.AlignLeft
    readonly property int horizontalAlignment: rtl ? Qt.AlignRight : Qt.AlignLeft
    property var translations: ({})
    property bool isReady: false
    property var fallbackData: null
    property var langData: null

    signal languageChanged()

    Connections {
        target: Config
        function onSettingsLoaded() {
            let gen = Config.getSetting("general", {});
            let lang = (gen && gen.language) ? gen.language : root.systemLanguage();
            if (lang !== root.currentLang) {
                root.currentLang = lang;
            }
        }
    }

    // Un archivo del sistema cortado (un apagón a media actualización): el shell sigue y lo dice.
    function archivoDanado(ruta) {
        console.warn("archivo dañado:", ruta);
        if (String(ruta).endsWith("/en.json")) {
            root.sinIngles = true;
            root.languageChanged();
        }
        avisoDanado.ruta = String(ruta);
        avisoDanado.restart();
    }
    Timer {
        id: avisoDanado
        property string ruta: ""
        interval: 1500   // que llegue el idioma antes de escribir el aviso
        onTriggered: Quickshell.execDetached(["notify-send", "-a", "Vortexine's OS",
            root.t("config.system_damaged", "A system file is damaged"), ruta])
    }

    FileView {
        id: fallbackFileView
        path: root.i18nDir + "/en.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let txt = typeof text === "function" ? text() : text;
            if (txt && txt.trim().length > 0) {
                try {
                    root.fallbackData = JSON.parse(txt);
                    root.updateTranslations();
                } catch(e) { root.archivoDanado(path); }
            }
        }
    }

    FileView {
        id: langFileView
        path: root.currentLang !== "en" ? (root.i18nDir + "/" + root.currentLang + ".json") : ""
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let txt = typeof text === "function" ? text() : text;
            if (txt && txt.trim().length > 0) {
                try {
                    root.langData = JSON.parse(txt);
                    root.updateTranslations();
                } catch(e) { root.archivoDanado(path); }
            }
        }
    }

    function updateTranslations() {
        if (!root.fallbackData && (root.currentLang === "en" || !root.langData)) {
            return;
        }

        let newTrans = Object.assign({}, root.translations);
        if (root.fallbackData) {
            newTrans["en"] = root.fallbackData;
        }
        if (root.currentLang !== "en" && root.langData) {
            newTrans[root.currentLang] = root.langData;
        }

        root.translations = newTrans;
        if (!root.isReady) {
            root.isReady = true;
        }
        root.languageChanged();
    }

    onCurrentLangChanged: {
        root.langData = null;
        if (root.currentLang !== "en") {
            langFileView.path = root.i18nDir + "/" + root.currentLang + ".json";
            langFileView.reload();
        } else {
            langFileView.path = "";
            root.updateTranslations();
        }
    }

    function systemLanguage() {
        let name = Qt.locale().name;
        let lang = name.split("_")[0].toLowerCase();
        if (lang === "zh" && /^zh_(TW|HK|MO)/i.test(name)) return "zh_tw";
        // Ukrainian ships as ua.json, not the ISO 639-1 "uk"
        return lang === "uk" ? "ua" : lang;
    }

    function resolveKey(lang, key) {
        if (!root.translations || !root.translations[lang]) return null;

        let parts = key.split('.');
        let current = root.translations[lang];

        for (let i = 0; i < parts.length; i++) {
            if (current === null || current === undefined || current[parts[i]] === undefined) {
                return null;
            }
            current = current[parts[i]];
        }

        return typeof current === "string" ? current : null;
    }

    // Vortex: muchas llamadas pasan un texto de respaldo como segundo argumento (I18n.t(clave, "Menu")).
    // Antes se ignoraba y, si la clave faltaba, se veía la clave cruda; ahora se muestra ese texto.
    // Con en.json cortado no hay de dónde sacar el texto: en vez de «guide.tabs.bar» se lee «Bar».
    property bool sinIngles: false
    function legible(key) {
        const partes = key.split(".");
        let ultima = partes.pop();
        if (["desc", "description", "subtitle"].indexOf(ultima) !== -1) return "";
        if (["title", "name", "label", "button", "text"].indexOf(ultima) !== -1 && partes.length) ultima = partes.pop();
        const texto = ultima.replace(/_/g, " ");
        return texto.charAt(0).toUpperCase() + texto.slice(1);
    }

    function t(key, args) {
        let fallback = typeof args === "string" ? args : (root.sinIngles ? legible(key) : key);
        if (!root.isReady) return fallback;

        let text = resolveKey(root.currentLang, key);
        if (text === null && root.currentLang !== "en") {
            text = resolveKey("en", key);
        }

        if (text === null) return fallback;

        if (args && typeof args === "object") {
            for (let k in args) {
                text = text.replace(new RegExp("\\{" + k + "\\}", "g"), args[k]);
            }
        }

        return text;
    }

    Component.onCompleted: {
        try {
            Object.defineProperty(root, "RTL", {
                get: () => root.rtl,
                configurable: true
            });
        } catch(e) {}
        let gen = Config.getSetting("general", {});
        if (gen && gen.language) {
            root.currentLang = gen.language;
        }
        fallbackFileView.reload();
        if (root.currentLang !== "en") {
            langFileView.reload();
        }
        let fb = typeof fallbackFileView.text === "function" ? fallbackFileView.text() : fallbackFileView.text;
        if (fb && fb.trim().length > 0) {
            try {
                root.fallbackData = JSON.parse(fb);
            } catch(e) {}
        }
        if (root.currentLang !== "en") {
            let lt = typeof langFileView.text === "function" ? langFileView.text() : langFileView.text;
            if (lt && lt.trim().length > 0) {
                try {
                    root.langData = JSON.parse(lt);
                } catch(e) {}
            }
        }
        root.updateTranslations();
    }
}
