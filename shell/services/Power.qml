pragma Singleton
import Quickshell
import Quickshell.Services.UPower
import QtQuick
import qs.config

Singleton {
    readonly property int profile: PowerProfiles.profile
    readonly property bool hasPerformance: PowerProfiles.hasPerformanceProfile
    readonly property var order: hasPerformance
        ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
        : [PowerProfile.PowerSaver, PowerProfile.Balanced]

    function name(p) {
        return (p === PowerProfile.PowerSaver ? Tr.t("Power saver")
             : p === PowerProfile.Performance ? Tr.t("Performance") : Tr.t("Balanced"));
    }

    function icon(p) {
        return (p === PowerProfile.PowerSaver ? "power-saver"
             : p === PowerProfile.Performance ? "power-performance" : "power-balanced");
    }

    readonly property var ids: ["power-saver", "balanced", "performance"]

    function set(p) {
        if (p === profile) return;
        PowerProfiles.profile = p;
        Quickshell.execDetached(["sh", "-c",
            'powerprofilesctl set "$1" 2>/dev/null || notify-send -a Eroxis "$2" "$3"',
            "sh", ids[p] ?? "balanced", Tr.t("Power mode"), Tr.t("power-profiles-daemon is not running")]);
    }

    function cycle() {
        const i = order.indexOf(profile);
        set(order[(i + 1) % order.length]);
    }
}
