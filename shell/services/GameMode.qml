pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import QtQuick
import qs.config

Singleton {
    id: root

    property int forced: -1
    readonly property bool detected: Config.gameMode.auto
        && (Compositor.activeContentType === "game" || /^(steam_app_|gamescope|org\.vinegarhq\.sober|net\.minecraft|minecraft)/i.test(Compositor.activeClass))
    readonly property bool active: forced >= 0 ? forced === 1 : detected
    onDetectedChanged: forced = -1

    property int profileBefore: -1
    property bool silenced: false
    property bool dndBefore: false

    function toggle() { forced = active ? 0 : 1; }

    function hypr() {
        Quickshell.execDetached(["hyprctl", "eval",
            "hl.config({ animations = { enabled = false }, decoration = { rounding = 0, shadow = { enabled = false }, blur = { enabled = false } } })"]);
    }

    onActiveChanged: {
        Theme.quiet = active;
        if (active) {
            hypr();
            if (Config.gameMode.performance && Power.hasPerformance && Power.profile !== PowerProfile.Performance) {
                profileBefore = Power.profile;
                Power.set(PowerProfile.Performance);
            }
            if (Config.gameMode.silence && !Notifications.dnd) { silenced = true; Notifications.dnd = true; }
        } else {
            Quickshell.execDetached(["hyprctl", "reload", "config-only"]);
            if (profileBefore >= 0) { Power.set(profileBefore); profileBefore = -1; }
            if (silenced) { silenced = false; Notifications.dnd = false; }
        }
    }

    Timer { id: again; interval: 400; onTriggered: if (root.active) root.hypr() }
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (root.active && event.name === "configreloaded") again.restart(); }
    }
}
