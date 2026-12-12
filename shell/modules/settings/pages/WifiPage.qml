import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

SettingsPage {
    id: page
    pageId: "wifi"

    property string uuid: ""
    property var v: ({})
    property string link: ""
    property bool busy: false

    readonly property var keys: ["connection.id", "802-11-wireless.band", "802-11-wireless.channel", "802-11-wireless.powersave",
        "802-11-wireless.cloned-mac-address", "connection.metered", "connection.autoconnect", "ipv4.dns", "ipv4.ignore-auto-dns", "ipv6.method"]
    readonly property var resolvers: [
        { id: "auto", label: Tr.t("Automatic"), dns: "" },
        { id: "cloudflare", label: "Cloudflare", dns: "1.1.1.1,1.0.0.1" },
        { id: "google", label: "Google", dns: "8.8.8.8,8.8.4.4" },
        { id: "quad9", label: "Quad9", dns: "9.9.9.9,149.112.112.112" }
    ]
    readonly property string resolver: v["ipv4.ignore-auto-dns"] !== "yes" ? "auto" : (resolvers.find(r => r.dns === v["ipv4.dns"])?.id ?? "custom")

    function read() {
        if (!probe.running) probe.running = true;
    }
    Component.onCompleted: read()

    Timer { id: settle; interval: 2500; onTriggered: { page.busy = false; page.read(); } }

    function apply(pairs, reconnect) {
        if (uuid === "" || busy) return;
        busy = true;
        const args = [];
        for (const k of Object.keys(pairs)) args.push(k, pairs[k]);
        Quickshell.execDetached(["sh", "-c",
            'u="$1"; r="$2"; shift 2; nmcli connection modify uuid "$u" "$@" || exit 1; '
            + '[ "$r" = 1 ] && { sleep 0.4; nmcli connection up uuid "$u" >/dev/null 2>&1 || notify-send -a Eroxis Wi-Fi "Could not reconnect. Connect again from the Wi-Fi panel."; }; exit 0',
            "sh", uuid, reconnect ? "1" : "0"].concat(args));
        settle.restart();
    }

    function forget() {
        if (uuid === "") return;
        Quickshell.execDetached(["nmcli", "connection", "delete", "uuid", uuid]);
        uuid = "";
        settle.restart();
    }

    Process {
        id: probe
        command: ["sh", "-c",
            'u=$(nmcli -t -f UUID,TYPE connection show --active | awk -F: \'$2=="802-11-wireless"{print $1; exit}\'); echo "uuid=$u"; [ -n "$u" ] || exit 0; '
            + 'for k in "$@"; do echo "$k=$(nmcli -g "$k" connection show uuid "$u" 2>/dev/null)"; done; '
            + 'echo "link=$(nmcli -g IN-USE,CHAN,FREQ,RATE,SIGNAL dev wifi list --rescan no 2>/dev/null | sed -n "s/^\\*://p" | head -n1)"',
            "sh"].concat(page.keys)
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0) out[line.slice(0, i)] = line.slice(i + 1).trim();
                }
                page.uuid = out.uuid ?? "";
                page.v = out;
                const [chan, freq, rate, signal] = (out.link ?? "").split(":");
                const mhz = parseInt(freq);
                page.link = !(mhz > 0) ? "" : [mhz >= 5925 ? "6 GHz" : mhz >= 5000 ? "5 GHz" : "2.4 GHz", chan ? "ch " + chan : "",
                    (rate ?? "").replace(" Mbit/s", " Mb/s"), signal ? signal + "%" : ""].filter(s => s !== "").join("  ·  ");
            }
        }
    }

    SettingsRow {
        title: uuid === "" ? Tr.t("Not connected") : v["connection.id"] ?? ""
        Caption { text: uuid === "" ? Tr.t("Connect to a network to change its settings") : page.link }
    }

    SettingsSection { visible: uuid !== ""; text: Tr.t("Radio") }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("Band")
        Choice {
            options: [{ value: "", label: Tr.t("Auto") }, { value: "bg", label: "2.4 GHz" }, { value: "a", label: "5 GHz" }]
            current: v["802-11-wireless.band"] ?? ""
            onPicked: val => page.apply({ "802-11-wireless.band": val, "802-11-wireless.channel": "0" }, true)
        }
    }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("Channel")
        Field {
            implicitWidth: 110
            mono: true
            placeholder: Tr.t("Auto")
            text: (v["802-11-wireless.channel"] ?? "0") === "0" ? "" : v["802-11-wireless.channel"]
            invalid: text !== "" && !(/^\d{1,3}$/.test(text))
            onCommitted: t => {
                const n = t === "" ? 0 : parseInt(t);
                if (!(n >= 0 && n <= 196)) return;
                const band = n === 0 ? (v["802-11-wireless.band"] ?? "") : n <= 14 ? "bg" : "a";
                page.apply({ "802-11-wireless.band": band, "802-11-wireless.channel": String(n) }, true);
            }
        }
    }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("Power saving")
        Choice {
            options: [{ value: "0", label: Tr.t("Default") }, { value: "2", label: Tr.t("Off") }, { value: "3", label: Tr.t("On") }]
            current: (v["802-11-wireless.powersave"] ?? "0").replace(/ .*/, "")
            onPicked: val => page.apply({ "802-11-wireless.powersave": val }, true)
        }
    }

    SettingsSection { visible: uuid !== ""; text: Tr.t("Network") }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("Hardware address")
        Choice {
            options: [{ value: "", label: Tr.t("Default") }, { value: "stable", label: Tr.t("Stable") }, { value: "random", label: Tr.t("Random") }, { value: "permanent", label: Tr.t("Real") }]
            current: v["802-11-wireless.cloned-mac-address"] ?? ""
            onPicked: val => page.apply({ "802-11-wireless.cloned-mac-address": val }, true)
        }
    }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("DNS")
        Choice {
            options: page.resolvers.map(r => ({ value: r.id, label: r.label }))
            current: page.resolver
            onPicked: id => {
                const r = page.resolvers.find(x => x.id === id);
                page.apply({ "ipv4.dns": r.dns, "ipv4.ignore-auto-dns": r.dns === "" ? "no" : "yes" }, true);
            }
        }
    }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("IPv6")
        Switch { checked: (v["ipv6.method"] ?? "auto") !== "disabled"; onToggled: on => page.apply({ "ipv6.method": on ? "auto" : "disabled" }, true) }
    }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("Metered connection")
        Choice {
            options: [{ value: "unknown", label: Tr.t("Auto") }, { value: "yes", label: Tr.t("Yes") }, { value: "no", label: Tr.t("No") }]
            current: (v["connection.metered"] ?? "unknown").replace(/ .*/, "")
            onPicked: val => page.apply({ "connection.metered": val }, false)
        }
    }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("Connect automatically")
        Switch { checked: (v["connection.autoconnect"] ?? "yes") === "yes"; onToggled: on => page.apply({ "connection.autoconnect": on ? "yes" : "no" }, false) }
    }
    SettingsRow {
        visible: uuid !== ""
        title: Tr.t("Forget this network")
        Button { danger: true; icon: "trash"; text: Tr.t("Forget"); onClicked: page.forget() }
    }
}
