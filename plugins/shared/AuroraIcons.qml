import QtQuick
import Quickshell
import Quickshell.Io

FileView {
    readonly property string current: Quickshell.env("HOME") + "/.local/state/omarchy/current/"
    path: current + "icons.name"
    watchChanges: true
    onFileChanged: reload()
    function resolve(app, fallback) {
        const id = app === "chromium-browser" && fallback.includes("browseros-neo") ? "browseros-neo" : app
        if (text().trim() === "whitesur") {
            const aliases = {
                "com.google.Chrome": "google-chrome", "google-chrome-stable": "google-chrome",
                "org.omarchy.agent": "omarchy-agent", "cmake-gui": "CMakeSetup",
                "fcitx5-configtool": "fcitx", "org.fcitx.Fcitx5.Configtool": "fcitx",
                "btop": "btop-cli", "SodaM": "sodam", "Blender": "blender", "org.omarchy.codex": "omarchy-agent-codex",
                "org.omarchy.claude": "omarchy-agent-claude", "org.omarchy.btop": "btop"
            }
            const allowed = ["sodam", "omarchy-agent", "hype", "footclient", "foot-server", "btop-cli", "qvidcap",
                "hwloc", "applications-system", "CMakeSetup", "aether", "blender", "btop", "clash-verge", "cliamp", "com.mitchellh.ghostty",
                "disktree", "fcitx", "folio", "foot", "gliff", "google-chrome",
                "libreoffice-base", "libreoffice-calc", "libreoffice-draw",
                "libreoffice-impress", "libreoffice-math", "libreoffice-startcenter",
                "libreoffice-writer", "localsend", "monologue", "mpv", "nvim", "obsidian",
                "omacalc", "omacut", "omarchy-agent-claude", "omarchy-agent-codex",
                "omarchy-browser", "omarchy-terminal", "omasnap", "omaview", "omawrite",
                "org.gnome.DiskUtility", "org.gnome.Papers", "plain", "printer", "wechat"]
            const key = aliases[id] || id
            const icon = allowed.includes(key) ? key : fallback
            if (allowed.includes(icon))
                return "file://" + current + "icons/" + icon + ".svg"
        }
        const names = ["browseros-neo", "cliamp", "folio", "foot", "hype", "obsidian",
                       "omacalc", "omarchy-agent", "omarchy-browser", "omarchy-terminal", "omaview", "omawrite"]
        if (text().trim() === "aurora" && names.includes(id))
            return "file://" + current + "icons/" + id + ".svg"
        return fallback.startsWith("/") ? "file://" + fallback : Quickshell.iconPath(fallback, true)
    }
}
