function svcRef(svc) {
    return `"\${${svc.toUpperCase()}_SERVICE_NAME:-miner-control_${svc}.service}"`;
}
function svcUnit(svc) {
    return `\${${svc.toUpperCase()}_SERVICE_NAME:-miner-control_${svc}.service}`;
}
function svcRefPattern(svc) {
    return `(?:"\\$\\{${svc.toUpperCase()}_SERVICE_NAME:-[^}]*\\}"|(?:miner-control|docker_events)_${svc}(?:\\.service)?)`;
}
const TEMPLATES_CONFIG_URL = "./static/config/templates.json";
const TEMPLATES_CONFIG = {
    flightsheet: {
        cpu_template:
            "tee /etc/rigcontrol/rig-cpu.json > /dev/null <<'EOF'\n" +
            "%RIG_GPU_JSON%\n" +
            "EOF\n" +
            "sudo systemctl restart " + svcRef("cpu"),
        gpu_template:
            "tee /etc/rigcontrol/rig-gpu.json > /dev/null <<'EOF'\n" +
            "%RIG_GPU_JSON%\n" +
            "EOF\n" +
            "sudo systemctl restart " + svcRef("gpu"),
        aux_template:
            "tee /etc/rigcontrol/rig-aux.json > /dev/null <<'EOF'\n" +
            "%RIG_GPU_JSON%\n" +
            "EOF\n" +
            "sudo systemctl restart " + svcRef("aux"),
    },
    overclocking: {
        apply_script_header:
            "tee /usr/local/bin/gpu_apply_ocs.sh > /dev/null <<'EOF'\n" +
            "#!/bin/bash\n" +
            "# gpu_apply_ocs.sh <algo_name> / <custom miner name>\n" +
            "# Generated from the dashboard's Overclock module - edit there, not by hand.\n" +
            "# Note: a row's Algorithm field can list multiple comma-separated algo names\n" +
            "# (e.g. keryxhash,keryx-miner,keryx-minerx) - they're combined into one case\n" +
            "# pattern below, joined by '|', so they all share this row's OC settings.\n" +
            "\n" +
            "ALGO=\"${1:-}\"\n" +
            "if [[ -z \"$ALGO\" ]]; then\n" +
            "    echo \"Usage: $0 <algo_name>\"\n" +
            "    exit 1\n" +
            "fi\n" +
            "\n" +
            "ALGO_LOWER=$(echo \"$ALGO\" | tr '[:upper:]' '[:lower:]')\n" +
            "\n" +
            "case \"$ALGO_LOWER\" in\n",
        apply_script_algo_block:
            "    %ALGO%)\n" +
            "        CORE=%Lock Core Clock%\n" +
            "        CORE_OFFSET=%Core Clock Offset%\n" +
            "        MEM=%Lock Memory Clock%\n" +
            "        MEM_OFFSET=%Memory Clock Offset%\n" +
            "        POWER_LIMIT=%Power Limit%\n" +
            "        FAN_MODE=\"%Fan Mode%\"\n" +
            "        FAN_VALUE=\"%Fan Value%\"\n" +
            "        ;;\n",
        apply_script_footer:
            "    *)\n" +
            "        echo \"No OC profile defined for algo '$ALGO' - add a row for it in the dashboard's Overclock module\"\n" +
            "        exit 1\n" +
            "        ;;\n" +
            "esac\n" +
            "\n" +
            "echo \"Setting GPU OC for algo '$ALGO': core=$CORE (+$CORE_OFFSET) mem=$MEM (+$MEM_OFFSET) power_limit=$POWER_LIMIT fan=$FAN_MODE:$FAN_VALUE\"\n" +
            "py-nvtool --setmem \"$MEM\"\n" +
            "py-nvtool --setmemoffset \"$MEM_OFFSET\"\n" +
            "py-nvtool --setcore \"$CORE\"\n" +
            "py-nvtool --setcoreoffset \"$CORE_OFFSET\"\n" +
            "if [[ -n \"$POWER_LIMIT\" ]]; then\n" +
            "    py-nvtool --setpl \"$POWER_LIMIT\"\n" +
            "fi\n" +
            "if [[ \"$FAN_MODE\" == \"percent\" ]]; then\n" +
            "    # fan-curve.service polls temps and re-asserts its OWN fan speed on its own\n" +
            "    # schedule - left running, it fights (and eventually overrides) the static\n" +
            "    # percent we're about to set, so stop it first whenever this algo wants a\n" +
            "    # fixed percent instead of the curve. Waits (up to 5s, checking every 0.25s)\n" +
            "    # for systemd to actually report it inactive before running py-nvtool below -\n" +
            "    # `systemctl stop` returns as soon as the stop is REQUESTED, not once the\n" +
            "    # daemon has actually exited, so running --setfan immediately after could still\n" +
            "    # race a curve poll that's already in flight and get overwritten right after.\n" +
            "    if systemctl is-active --quiet fan-curve.service 2>/dev/null; then\n" +
            "        echo \"Fan mode is 'percent' - stopping fan-curve.service so it doesn't override the fan percent...\"\n" +
            "        systemctl stop fan-curve.service\n" +
            "        for _ in $(seq 1 20); do\n" +
            "            systemctl is-active --quiet fan-curve.service 2>/dev/null || break\n" +
            "            sleep 0.25\n" +
            "        done\n" +
            "    fi\n" +
            "fi\n" +
            "if [[ \"$FAN_MODE\" == \"percent\" ]]; then\n" +
            "    py-nvtool --setfan \"$FAN_VALUE\"\n" +
            "fi\n" +
            "\n" +
            "\n" +
            "if [[ \"$FAN_MODE\" == \"curve\" ]]; then\n" +
            "    FAN_SVC=/etc/systemd/system/fan-curve.service\n" +
            "    if [[ -f \"$FAN_SVC\" ]]; then\n" +
            "        CURRENT_CURVE=$(sed -n 's/.*--curve \"\\([^\"]*\\)\".*/\\1/p' \"$FAN_SVC\")\n" +
            "        if [[ \"$CURRENT_CURVE\" != \"$FAN_VALUE\" ]]; then\n" +
            "            echo \"Fan curve changed - updating fan-curve.service and restarting it...\"\n" +
            "            sed -i \"s|--curve \\\"[^\\\"]*\\\"|--curve \\\"$FAN_VALUE\\\"|\" \"$FAN_SVC\"\n" +
            "            systemctl daemon-reload\n" +
            "            systemctl restart fan-curve.service\n" +
            "        fi\n" +
            "    else\n" +
            "        echo \"WARNING: fan-curve.service is not installed - run Fan-control/py-nvtool/install_fan-curve.sh once to set it up, then re-apply OC\"\n" +
            "    fi\n" +
            "fi\n" +
            "EOF\n" +
            "sudo chmod +x /usr/local/bin/gpu_apply_ocs.sh",
    },
    watchdog: {
        conf_dir: "/etc/rigcontrol",
        conf_path: "/etc/rigcontrol/rigcontrol-watchdog.conf",
    },
    agentconf: {
        conf_dir: "/etc/rigcontrol",
        conf_path: "/etc/rigcontrol/rigcontrol-agent.conf",
        restart_command: "sudo systemctl restart rigcontrol-agent.service",
    },
    updates: {
        server_update: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_dashboard_server_pi/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --update; rc=$?; rm -f \"$f\"; (exit $rc)",
        server_update_all: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_dashboard_server_pi/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --update --all; rc=$?; rm -f \"$f\"; (exit $rc)",
        server_update_themes: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_dashboard_server_pi/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --update --themes; rc=$?; rm -f \"$f\"; (exit $rc)",
        server_update_caddy: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_dashboard_server_pi/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --update --caddy; rc=$?; rm -f \"$f\"; (exit $rc)",
        server_update_mos: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_dashboard_server_pi/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --update --mos; rc=$?; rm -f \"$f\"; (exit $rc)",
        agent_update: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_agent/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --update -y; rc=$?; rm -f \"$f\"; (exit $rc)",
        agent_update_pi: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_agent/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --update --pi -y; rc=$?; rm -f \"$f\"; (exit $rc)",
        agent_compare: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/compare-agent-files.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_agent/compare-agent-files.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\"; rc=$?; rm -f \"$f\"; (exit $rc)",
        server_compare: "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_dashboard_server_pi/scripts/compare-server-files.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\"; rc=$?; rm -f \"$f\"; (exit $rc)",
    },
    flightsheet_derivation: {
        algo_to_coin: {
            autolykos2: "ERG",
            btx: "BTX",
            dynex: "DNX",
            keryxhash: "KRX",
            pearlhash: "PRL",
            qhash: "QTC",
            qubic: "QUBIC",
            verushash: "VRSC",
            warthog: "WART",
            xelishashv3: "XEL",
        },
        pool_coin_hints: [
            ["xmr", "XMR"],
            ["zephyr", "ZEPH"],
            ["tari", "XTM"],
            ["xtm", "XTM"],
            ["quai", "QUAI"],
            ["ergo", "ERG"],
            ["warthog", "WART"],
            ["xelis", "XEL"],
            ["qtc", "QTC"],
            ["pearl", "PRL"],
            ["etica", "ETI"],
        ],
        ambiguous_algo_defaults: {
            "rx/0": null,
            kawpow: null,
        },
        pool_slug_overrides: {
            luckypool: "luckypoolio",
            vipor: "vipornet",
            pearlhash: "pearlhash.xyz",
        },
    },
    known_miners: {
        xmrig: {
            algo_flag: "-a",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "-o %POOL% -u %WALLET% -p %PASS%",
        },
        "wildrig-multi": {
            algo_flag: "--algo",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "--url %POOL% --user %WALLET% --pass %PASS%",
        },
        "wildrig-ng": {
            algo_flag: "--algo",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "--url %POOL% --user %WALLET% --pass %PASS%",
        },
        gminer: {
            algo_flag: "--algo",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "--server %POOL% --user %WALLET%",
            suffix_template: " --pass %PASS%",
        },
        trex: {
            algo_flag: "-a",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "-o %POOL% -u %WALLET% -p %PASS%",
        },
        "t-rex": {
            algo_flag: "-a",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "-o %POOL% -u %WALLET% -p %PASS%",
        },
        teamredminer: {
            algo_flag: "-a",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "-o %POOL% -u %WALLET% -p %PASS%",
        },
        rigel: {
            algo_flag: "-a",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "-o %POOL% -u %WALLET%",
            suffix_template: " -p %PASS%",
        },
        lolminer: {
            algo_flag: "--algo",
            url_mode: "full",
            pool_join: "repeat",
            pool_template: "--pool %POOL% --user %WALLET% --pass %PASS%",
        },
        srbminer: {
            algo_flag: "--algorithm",
            url_mode: "full",
            pool_join: "comma",
            pool_template: "--pool %POOL% --wallet %WALLET% --password %PASS%",
        },
        "srbminer-multi": {
            algo_flag: "--algorithm",
            url_mode: "full",
            pool_join: "comma",
            pool_template: "--pool %POOL% --wallet %WALLET% --password %PASS%",
        },
        "srbminer-cpu": {
            algo_flag: "--algorithm-cpu",
            url_mode: "full",
            pool_join: "comma",
            pool_template: "--pool %POOL% --wallet %WALLET% --password %PASS%",
        },
        "srbminer-multi-cpu": {
            algo_flag: "--algorithm-cpu",
            url_mode: "full",
            pool_join: "comma",
            pool_template: "--pool %POOL% --wallet %WALLET% --password %PASS%",
        },
        "srbminer-gpu": {
            algo_flag: "--algorithm-gpu",
            url_mode: "full",
            pool_join: "comma",
            pool_template: "--pool %POOL% --wallet %WALLET% --password %PASS%",
        },
        bzminer: {
            algo_flag: "-a",
            url_mode: "full",
            pool_join: "space",
            pool_template: "-p %POOL% -w %WALLET% --pool_password %PASS%",
        },
        onezerominer: {
            algo_flag: "--algo",
            url_mode: "full",
            pool_join: "comma",
            pool_template: "--pool %POOL% --wallet %WALLET% --pass %PASS%",
        },
    },
};
async function loadTemplatesConfig() {
    try {
        const res = await fetch(`${TEMPLATES_CONFIG_URL}?_=${Date.now()}`);
        if (!res.ok) return;
        const data = await res.json();
        for (const section of Object.keys(TEMPLATES_CONFIG)) {
            if (data[section] && typeof data[section] === "object") {
                Object.assign(TEMPLATES_CONFIG[section], data[section]);
            }
        }
    } catch (err) {
        console.error("Failed to load templates.json, using built-in defaults", err);
    }
}
loadTemplatesConfig();
let rigsState = {};
let popoverState = {};
let lastUpdateTs = 0;
let resetInProgress = false;
let selectedRigs = new Set();
let rigSearchQuery = "";
let minerDisplaySel = (() => {
    try { return new Set(JSON.parse(localStorage.getItem("minerDisplaySel") || "[]")); } catch (e) { return new Set(); }
})();
function minerEntryMatchesFilter(e) {
    if (!e || typeof e !== "object") return !!e;
    if (minerDisplaySel.size === 0) return true;
    return minerDisplaySel.has(e.kind) || minerDisplaySel.has("m:" + e.miner);
}
let currentActionMode = localStorage.getItem("actionMode") || "gpu";
let wdEnabled = false;
let isSavingFlightsheet = false;
let flightsheets = [];
let selectedFlightsheetId = null;
let selectedFlightsheetIds = new Set();
let overclocks = [];
let selectedOverclockId = null;
let selectedOverclockIds = new Set();
let ocApplyInvokeAlgo = "";
let wallets = [];
let selectedWalletId = null;
let hiddenColumns = new Set();
let API = "";
let renderScheduled = false;
let ws = null;
let wsReconnectTimer = null;
let renderQueue = [];
let isProcessingQueue = false;
let wsInitialized = false;
let currentInterval = 10;
let originalIntervalValue = currentInterval;
let viewOnlyMode = false;
let isLocalConnection = true;
const VIEW_ONLY_ENABLED_TABS = ["workers", "gpus", "cpus"];
function viewOnlyTabDisabled(tab) { return !VIEW_ONLY_ENABLED_TABS.includes(tab); }
const VIEW_ONLY_DISABLED_IDS = [
    "btn-send-cmd", "btn-cmd-send", "btn-cmd-clear-send",
    "btn-color-scheme", "btn-wallpaper-opacity-up", "btn-wallpaper-opacity-down", "btn-info-panel-image-opacity-up", "btn-info-panel-image-opacity-down", "btn-worker-list-opacity-up", "btn-worker-list-opacity-down",
    "btn-open-logs", "btn-logs-refresh",
    "btn-action-start", "btn-action-stop", "btn-action-restart", "btn-action-enable", "btn-action-disable", "btn-action-gpureset", "btn-action-reboot", "btn-action-shutdown", "btn-wd-enable", "btn-gpu-reset-yes", "btn-gpu-reset-no",
    "btn-update-agent", "btn-update-agent-yes", "btn-update-agent-no", "btn-update-server", "btn-update-server-run", "btn-update-server-compare",
    "btn-quick-a", "btn-quick-b", "btn-quick-c",
    "btn-reset",
    "btn-wd-send-gpu", "btn-wd-send-cpu", "btn-wd-send-aux",
    "btn-wd-save-gpu", "btn-wd-save-cpu", "btn-wd-save-aux", "btn-wd-send-oc", "btn-wd-oc-send-cmd",
    "btn-send-it-fs", "btn-save-fs", "btn-delete-fs", "btn-clear-fs",
    "btn-send-it-oc", "btn-save-oc", "btn-delete-oc", "btn-clear-oc", "btn-oc-add-row",
    "btn-save-wallet", "btn-delete-wallet", "btn-clear-wallet", "btn-fs-wallet-save-confirm",
    "btn-wdconfig-add-row", "btn-send-it-wd",
    "btn-save-wdconfig", "btn-delete-wdconfig", "btn-clear-wdconfig",
    "btn-save-saved-cmd", "btn-delete-saved-cmd",
    "btn-statuslog-clear", "btn-statuslog-delete-selected",
    "btn-backups-backup", "btn-backups-restore", "btn-backups-delete", "btn-backups-import-keys",
    "btn-qa-apply",
    "btn-refresh-now", "btn-offline-ping-now", "btn-test-notification", "btn-refresh-save",
    "btn-clear-pending-cmds",
    "btn-apply-stats-settings",
    "btn-agentconf-apply", "btn-agentconf-clear", "btn-agentconf-agent-restart", "btn-agentconf-reload",
    "btn-templates-config-apply",
    "btn-save-color-scheme", "btn-open-color-scheme-json", "btn-import-color-scheme-json",
    "btn-export-color-scheme-json",
];
const COLOR_SCHEME_STORAGE_KEY = "rigcontrol_color_scheme";
const COLOR_SCHEME_MAP = {
    "color-surface-app": ["--surface-app"],
    "color-surface-header": ["--surface-header"],
    "color-surface-tabs": ["--surface-tabs"],
    "color-nav-tab-text": ["--nav-tab-text"],
    "color-nav-tab-text-active": ["--nav-tab-text-active"],
    "color-nav-tab-text-hover": ["--nav-tab-text-hover"],
    "color-wallpaper-backdrop": ["--wallpaper-backdrop-color"],
    "color-action-output-bg": ["--action-output-bg", "--action-output-expanded-bg"],
    "color-surface-panel": ["--surface-panel"],
    "color-surface-row": ["--surface-row"],
    "color-surface-row-alt": ["--surface-row-alt"],
    "color-surface-row-header": ["--surface-row-header"],
    "color-surface-modal": ["--surface-modal", "--surface-modal-panel", "--surface-refresh-modal-panel"],
    "color-surface-flat": ["--surface-flat"],
    "color-bar-btn-bg": ["--bar-btn-bg"],
    "color-bar-btn-border": ["--bar-btn-border"],
    "color-panel-btn-bg": ["--panel-btn-bg"],
    "color-panel-btn-border": ["--panel-btn-border"],
    "color-stat-panel-value-text": ["--stat-panel-value-text"],
    "color-text-success": ["--text-success"],
    "color-text-warning": ["--text-warning"],
    "color-text-orange": ["--text-orange"],
    "color-text-danger": ["--text-danger"],
    "color-text-dim": ["--text-dim"],
    "color-console-text": ["--console-text"],
    "color-console-muted": ["--console-muted"],
    "color-console-link": ["--console-link"],
    "color-console-line": ["--console-line"],
    "color-console-line-strong": ["--console-line-strong"],
    "color-console-bar": ["--console-bar"],
    "color-console-menu": ["--console-menu"],
    "color-surface-popup": ["--surface-popover"],
    "color-border-modal": ["--border-modal", "--border-divider", "--border-divider-soft"],
    "color-border-panel": ["--border-panel", "--chart-border"],
    "color-border-frame": ["--border-frame"],
    "color-frame-fill": ["--frame-fill"],
    "color-border-list": ["--border-list", "--border-list-item", "--border-table-header", "--border-table-row", "--border-watchdog-table-header", "--border-watchdog-table-row"],
    "color-text-primary": ["--text-primary"],
    "color-text-secondary": ["--text-secondary"],
    "color-text-muted": ["--text-muted"],
    "color-text-accent": ["--text-accent"],
    "color-text-header": ["--list-header-text"],
    "color-text-worker-name": ["--text-accent-soft"],
    "color-text-list": ["--list-text"],
    "color-docker-header-text": ["--text-docker-header"],
    "color-text-white": ["--text-white"],
    "color-button-bg": ["--button-bg"],
    "color-button-border": ["--button-border"],
    "color-button-text": ["--button-text", "--tab-text"],
    "color-button-hover-bg": ["--button-hover-bg", "--button-active-bg"],
    "color-tab-bg": ["--tab-bg"],
    "color-tab-border": ["--tab-border"],
    "color-tab-hover-bg": ["--tab-hover-bg"],
    "color-tab-active-bg": ["--tab-active-bg"],
    "color-tab-active-border": ["--tab-active-border"],
    "color-tab-active-text": ["--tab-active-text"],
    "color-tab-active-hover-bg": ["--tab-active-hover-bg"],
    "color-button-send-bg": ["--button-send-bg"],
    "color-button-send-border": ["--button-send-border"],
    "color-button-send-text": ["--button-send-text"],
    "color-button-send-hover-bg": ["--button-send-hover-bg"],
    "color-button-unlock-request-bg": ["--button-unlock-request-bg"],
    "color-button-unlock-request-border": ["--button-unlock-request-border"],
    "color-button-unlock-request-text": ["--button-unlock-request-text"],
    "color-button-unlock-request-hover-bg": ["--button-unlock-request-hover-bg"],
    "color-button-unlock-submit-bg": ["--button-unlock-submit-bg"],
    "color-button-unlock-submit-border": ["--button-unlock-submit-border"],
    "color-button-unlock-submit-text": ["--button-unlock-submit-text"],
    "color-button-unlock-submit-hover-bg": ["--button-unlock-submit-hover-bg"],
    "color-button-apply-fs-bg": ["--button-apply-fs-bg"],
    "color-button-apply-fs-border": ["--button-apply-fs-border"],
    "color-button-apply-fs-text": ["--button-apply-fs-text"],
    "color-button-apply-fs-hover-bg": ["--button-apply-fs-hover-bg"],
    "color-button-apply-oc-bg": ["--button-apply-oc-bg"],
    "color-button-apply-oc-border": ["--button-apply-oc-border"],
    "color-button-apply-oc-text": ["--button-apply-oc-text"],
    "color-button-apply-oc-hover-bg": ["--button-apply-oc-hover-bg"],
    "color-button-stats-load-bg": ["--button-stats-load-bg"],
    "color-button-stats-load-border": ["--button-stats-load-border"],
    "color-button-stats-load-text": ["--button-stats-load-text"],
    "color-button-stats-load-hover-bg": ["--button-stats-load-hover-bg"],
    "color-button-apply-wd-bg": ["--button-apply-wd-bg"],
    "color-button-apply-wd-border": ["--button-apply-wd-border"],
    "color-button-apply-wd-text": ["--button-apply-wd-text"],
    "color-button-apply-wd-hover-bg": ["--button-apply-wd-hover-bg"],
    "color-button-apply-qa-bg": ["--button-apply-qa-bg"],
    "color-button-apply-qa-border": ["--button-apply-qa-border"],
    "color-button-apply-qa-text": ["--button-apply-qa-text"],
    "color-button-apply-qa-hover-bg": ["--button-apply-qa-hover-bg"],
    "color-button-save-bg": ["--button-save-bg"],
    "color-button-save-text": ["--button-save-text"],
    "color-button-save-hover-bg": ["--button-save-hover-bg"],
    "color-button-save-border": ["--button-save-border"],
    "color-button-apply-stats-bg": ["--button-apply-stats-bg"],
    "color-button-apply-stats-border": ["--button-apply-stats-border"],
    "color-button-apply-stats-text": ["--button-apply-stats-text"],
    "color-button-apply-stats-hover-bg": ["--button-apply-stats-hover-bg"],
    "color-button-apply-stats-hover-border": ["--button-apply-stats-hover-border"],
    "color-button-apply-server-bg": ["--button-apply-server-bg"],
    "color-button-apply-server-border": ["--button-apply-server-border"],
    "color-button-apply-server-text": ["--button-apply-server-text"],
    "color-button-apply-server-hover-bg": ["--button-apply-server-hover-bg"],
    "color-button-json-bg": ["--button-json-bg"],
    "color-button-json-border": ["--button-json-border"],
    "color-button-json-text": ["--button-json-text"],
    "color-button-json-hover-bg": ["--button-json-hover-bg"],
    "color-button-refresh-now-bg": ["--button-refresh-now-bg"],
    "color-button-refresh-now-border": ["--button-refresh-now-border"],
    "color-button-refresh-now-text": ["--button-refresh-now-text"],
    "color-button-refresh-now-hover-bg": ["--button-refresh-now-hover-bg"],
    "color-button-ping-now-bg": ["--button-ping-now-bg"],
    "color-button-ping-now-border": ["--button-ping-now-border"],
    "color-button-ping-now-text": ["--button-ping-now-text"],
    "color-button-ping-now-hover-bg": ["--button-ping-now-hover-bg"],
    "color-button-test-alert-bg": ["--button-test-alert-bg"],
    "color-button-test-alert-border": ["--button-test-alert-border"],
    "color-button-test-alert-text": ["--button-test-alert-text"],
    "color-button-test-alert-hover-bg": ["--button-test-alert-hover-bg"],
    "color-button-clear-bg": ["--button-clear-bg"],
    "color-button-clear-border": ["--button-clear-border"],
    "color-button-clear-text": ["--button-clear-text"],
    "color-button-clear-hover-bg": ["--button-clear-hover-bg"],
    "color-button-clear-hover-border": ["--button-clear-hover-border"],
    "color-button-close-unlock-bg": ["--button-close-unlock-bg"],
    "color-button-close-unlock-border": ["--button-close-unlock-border"],
    "color-button-close-unlock-text": ["--button-close-unlock-text"],
    "color-button-close-unlock-hover-bg": ["--button-close-unlock-hover-bg"],
    "color-button-saved-cmd-save-bg": ["--button-saved-cmd-save-bg"],
    "color-button-saved-cmd-save-border": ["--button-saved-cmd-save-border"],
    "color-button-saved-cmd-save-text": ["--button-saved-cmd-save-text"],
    "color-button-saved-cmd-save-hover-bg": ["--button-saved-cmd-save-hover-bg"],
    "color-button-saved-cmd-delete-bg": ["--button-saved-cmd-delete-bg"],
    "color-button-saved-cmd-delete-border": ["--button-saved-cmd-delete-border"],
    "color-button-saved-cmd-delete-text": ["--button-saved-cmd-delete-text"],
    "color-button-saved-cmd-delete-hover-bg": ["--button-saved-cmd-delete-hover-bg"],
    "color-button-cmd-clear-bg": ["--button-cmd-clear-bg"],
    "color-button-cmd-clear-border": ["--button-cmd-clear-border"],
    "color-button-cmd-clear-text": ["--button-cmd-clear-text"],
    "color-button-cmd-clear-hover-bg": ["--button-cmd-clear-hover-bg"],
    "color-button-close-cmd-bg": ["--button-close-cmd-bg"],
    "color-button-close-cmd-border": ["--button-close-cmd-border"],
    "color-button-close-cmd-text": ["--button-close-cmd-text"],
    "color-button-close-cmd-hover-bg": ["--button-close-cmd-hover-bg"],
    "color-button-close-refresh-bg": ["--button-close-refresh-bg"],
    "color-button-close-refresh-border": ["--button-close-refresh-border"],
    "color-button-close-refresh-text": ["--button-close-refresh-text"],
    "color-button-close-refresh-hover-bg": ["--button-close-refresh-hover-bg"],
    "color-button-close-qa-bg": ["--button-close-qa-bg"],
    "color-button-close-qa-border": ["--button-close-qa-border"],
    "color-button-close-qa-text": ["--button-close-qa-text"],
    "color-button-close-qa-hover-bg": ["--button-close-qa-hover-bg"],
    "color-button-close-themes-bg": ["--button-close-themes-bg"],
    "color-button-close-themes-border": ["--button-close-themes-border"],
    "color-button-close-themes-text": ["--button-close-themes-text"],
    "color-button-close-themes-hover-bg": ["--button-close-themes-hover-bg"],
    "color-button-close-themes-json-bg": ["--button-close-themes-json-bg"],
    "color-button-close-themes-json-border": ["--button-close-themes-json-border"],
    "color-button-close-themes-json-text": ["--button-close-themes-json-text"],
    "color-button-close-themes-json-hover-bg": ["--button-close-themes-json-hover-bg"],
    "color-button-danger-bg": ["--button-danger-bg", "--button-reset-bg"],
    "color-button-danger-border": ["--button-danger-border"],
    "color-button-danger-text": ["--button-danger-text"],
    "color-button-danger-hover-bg": ["--button-danger-hover-bg", "--button-reset-hover-bg", "--surface-remove-row-hover"],
    "color-button-danger-hover-border": ["--button-danger-hover-border"],
    "color-button-new-bg": ["--button-new-bg"],
    "color-button-new-border": ["--button-new-border"],
    "color-button-new-text": ["--button-new-text"],
    "color-button-new-hover-bg": ["--button-new-hover-bg"],
    "color-button-send-it": ["--text-send-it"],
    "color-button-send-it-bg": ["--button-send-it-bg"],
    "color-button-send-it-border": ["--button-send-it-border"],
    "color-button-send-it-hover-bg": ["--button-send-it-hover-bg"],
    "color-wd-toggle-bg": ["--wd-toggle-bg"],
    "color-wd-toggle-border": ["--wd-toggle-border"],
    "color-wd-toggle-text": ["--wd-toggle-text"],
    "color-wd-toggle-hover-bg": ["--wd-toggle-hover-bg"],
    "color-wd-dot-active": ["--wd-dot-active"],
    "color-info-label-bg": ["--info-label-bg"],
    "color-info-label-border": ["--info-label-border"],
    "color-wd-dot-standby": ["--wd-dot-standby"],
    "color-list-item-hover": ["--list-item-hover", "--surface-docker-detail", "--table-row-hover"],
    "color-list-item-selected": ["--list-item-selected"],
    "color-docker-popover-bg": ["--surface-docker-popover"],
    "color-status-uptime": ["--status-uptime-text"],
    "rngc-good": ["--text-success", "--status-shares-good-text", "--status-uptime-text"],
    "rngc-warm": ["--text-warning", "--status-warning-text"],
    "rngc-orange": ["--text-orange"],
    "rngc-hot": ["--text-danger", "--status-error-text"],
    "rngc-long": ["--uptime-long-text"],
    "rngc-legacy": ["--uptime-legacy-text"],
    "color-status-shares-good": ["--status-shares-good-text", "--status-shares-perfect-text"],
    "color-status-warning": ["--status-warning-text"],
    "color-status-error": ["--status-error-text"],
    "color-status-muted": ["--status-muted-text"],
    "color-input-bg": ["--input-bg"],
    "color-input-border": ["--input-border"],
    "color-search-bg": ["--search-bg"],
    "color-search-border": ["--search-border"],
    "color-editor-bg": ["--editor-bg"],
    "color-editor-border": ["--editor-border"],
    "color-toolbar-btn-text": ["--toolbar-btn-text"],
    "color-worker-toolbar-text": ["--worker-toolbar-text"],
    "color-gpu-table-text": ["--gpu-table-text"],
    "color-list-item-text": ["--list-item-text"],
    "color-list-item-title-text": ["--list-item-title-text"],
    "color-status-value-text": ["--status-value-text"],
    "color-status-label-text": ["--status-label-text"],
    "color-action-output-text": ["--action-output-text"],
};
const SIZE_SCHEME_MAP = {
    "size-toolbar-btn": ["--font-size-toolbar-btn"],
    "size-worker-toolbar": ["--font-size-worker-toolbar"],
    "size-tab": ["--font-size-tab"],
    "size-info-label": ["--font-size-info-label"],
    "size-status-value": ["--font-size-status-value-lg"],
    "size-status-label": ["--font-size-status-label"],
    "size-action-output": ["--font-size-action-output"],
    "size-worker-header": ["--font-size-worker-header"],
    "size-main-list": ["--font-size-main-list"],
    "size-row-pad": ["--worker-row-pad-y"],
    "size-label": ["--font-size-label", "--font-size-checkbox-label"],
    "size-section-header": ["--font-size-section-header"],
    "size-input": ["--font-size-input", "--font-size-input-lg"],
    "size-hint": ["--font-size-hint", "--font-size-hint-sm"],
    "size-popover": ["--font-size-popover", "--font-size-popover-label", "--font-size-popover-value"],
    "size-gpu-table": ["--font-size-main-list-table", "--font-size-main-list-table-header"],
    "size-list-header": ["--font-size-list-header"],
    "size-list-item": ["--font-size-list-item", "--font-size-list-item-compact", "--font-size-list-item-meta"],
    "size-worker-name": ["--font-size-worker-name"],
    "size-docker-header": ["--font-size-docker-header"],
};
function loadColorSchemeOverrides() {
    try {
        const raw = localStorage.getItem(COLOR_SCHEME_STORAGE_KEY);
        return raw ? JSON.parse(raw) : {};
    } catch (err) {
        console.error("Failed to parse saved theme, ignoring it", err);
        return {};
    }
}
function saveColorSchemeOverrides(overrides) {
    localStorage.setItem(COLOR_SCHEME_STORAGE_KEY, JSON.stringify(overrides));
}
function applyColorSchemeOverrides(overrides) {
    const root = document.documentElement;
    for (const [controlId, value] of Object.entries(overrides)) {
        const isSize = controlId in SIZE_SCHEME_MAP;
        const cssVars = isSize ? SIZE_SCHEME_MAP[controlId] : COLOR_SCHEME_MAP[controlId];
        if (!cssVars) continue;
        const cssValue = isSize ? `${value}px` : value;
        cssVars.forEach(varName => root.style.setProperty(varName, cssValue));
    }
}
function clearColorSchemeOverride(controlId) {
    const overrides = loadColorSchemeOverrides();
    if (!(controlId in overrides)) return;
    delete overrides[controlId];
    saveColorSchemeOverrides(overrides);
    const cssVars = COLOR_SCHEME_MAP[controlId] || SIZE_SCHEME_MAP[controlId];
    if (cssVars) {
        const root = document.documentElement;
        cssVars.forEach(varName => root.style.removeProperty(varName));
    }
    const el = document.getElementById(controlId);
    if (el && cssVars && cssVars.length > 0) {
        const computed = getComputedStyle(document.documentElement);
        const current = computed.getPropertyValue(cssVars[0]).trim();
        if (controlId in SIZE_SCHEME_MAP) {
            const parsed = parseInt(current, 10);
            if (!isNaN(parsed)) el.value = parsed;
        } else if (current) {
            el.value = normalizeHexColor(current);
        }
    }
}
function setColorSchemeOverrideTransparent(controlId) {
    const overrides = loadColorSchemeOverrides();
    overrides[controlId] = "transparent";
    saveColorSchemeOverrides(overrides);
    applyColorSchemeOverrides({ [controlId]: "transparent" });
    const el = document.getElementById(controlId);
    if (el) el.value = normalizeHexColor("transparent");
}
applyColorSchemeOverrides(loadColorSchemeOverrides());
const WALLPAPER_STORAGE_KEY = "rigcontrol_wallpaper";
const WALLPAPER_OPACITY_STEP = 0.05;
const WALLPAPER_OPACITY_MIN = 0;
const WALLPAPER_OPACITY_MAX = 1;
const WALLPAPER_OPACITY_DEFAULT = 0.45;
function loadWallpaperSettings() {
    try {
        const raw = localStorage.getItem(WALLPAPER_STORAGE_KEY);
        return raw ? JSON.parse(raw) : null;
    } catch (err) {
        console.error("Failed to parse saved wallpaper settings, ignoring it", err);
        return null;
    }
}
function saveWallpaperSettings(settings) {
    try {
        localStorage.setItem(WALLPAPER_STORAGE_KEY, JSON.stringify(settings));
        return true;
    } catch (err) {
        console.error("Failed to save wallpaper settings", err);
        return false;
    }
}
function applyWallpaperSettings(settings) {
    const root = document.documentElement;
    const image = settings?.image;
    const opacity = typeof settings?.opacity === "number" ? settings.opacity : WALLPAPER_OPACITY_DEFAULT;
    const fit = !!settings?.fit;
    const tile = !!settings?.tile;
    root.style.setProperty("--wallpaper-image", image ? `url("${image}")` : "none");
    root.style.setProperty("--wallpaper-opacity", String(opacity));
    root.style.setProperty("--wallpaper-size", fit ? "contain" : (tile ? "auto" : "cover"));
    root.style.setProperty("--wallpaper-repeat", tile ? "repeat" : "no-repeat");
    root.style.setProperty("--wallpaper-row-fade", image ? String(opacity) : "0");
    const fitCheckbox = document.getElementById("wallpaper-fit-checkbox");
    if (fitCheckbox) fitCheckbox.checked = fit;
    const tileCheckbox = document.getElementById("wallpaper-tile-checkbox");
    if (tileCheckbox) tileCheckbox.checked = tile;
}
function isHttpUrl(value) {
    return typeof value === "string" && /^https?:\/\//i.test(value.trim());
}
function applyThemeDataWallpaper(data) {
    const url = data?.wallpaperUrl;
    if (!isHttpUrl(url)) return;
    const existing = loadWallpaperSettings();
    const opacity = typeof data.wallpaperOpacity === "number" ? data.wallpaperOpacity : (existing?.opacity ?? WALLPAPER_OPACITY_DEFAULT);
    const fit = typeof data.wallpaperFit === "boolean" ? data.wallpaperFit : !!existing?.fit;
    const tile = typeof data.wallpaperTile === "boolean" ? data.wallpaperTile : !!existing?.tile;
    const settings = { image: url.trim(), opacity, fit, tile };
    applyWallpaperSettings(settings);
    saveWallpaperSettings(settings);
}
const STAT_PANEL_IMAGE_STORAGE_KEY = "rigcontrol_stat_panel_image";
const STAT_PANEL_IMAGE_OPACITY_STEP = 0.05;
const STAT_PANEL_IMAGE_OPACITY_MIN = 0;
const STAT_PANEL_IMAGE_OPACITY_MAX = 1;
const STAT_PANEL_IMAGE_OPACITY_DEFAULT = 0.3;
function loadStatPanelImageSettings() {
    try {
        const raw = localStorage.getItem(STAT_PANEL_IMAGE_STORAGE_KEY);
        return raw ? JSON.parse(raw) : null;
    } catch (err) {
        console.error("Failed to parse saved info panels background settings, ignoring it", err);
        return null;
    }
}
function saveStatPanelImageSettings(settings) {
    try {
        localStorage.setItem(STAT_PANEL_IMAGE_STORAGE_KEY, JSON.stringify(settings));
        return true;
    } catch (err) {
        console.error("Failed to save info panels background settings", err);
        return false;
    }
}
const STAT_PANEL_IMAGE_FIT_DEFAULT = "cover";
const STAT_PANEL_IMAGE_FIT_MAP = {
    cover: { size: "cover", repeat: "no-repeat" },
    contain: { size: "contain", repeat: "no-repeat" },
    stretch: { size: "100% 100%", repeat: "no-repeat" },
    center: { size: "auto", repeat: "no-repeat" },
    tile: { size: "auto", repeat: "repeat" },
    "tile-contain": { size: "contain", repeat: "repeat" },
};
function applyStatPanelImageSettings(settings) {
    const root = document.documentElement;
    const image = settings?.image;
    const opacity = typeof settings?.opacity === "number" ? settings.opacity : STAT_PANEL_IMAGE_OPACITY_DEFAULT;
    const fit = STAT_PANEL_IMAGE_FIT_MAP[settings?.fit] ? settings.fit : STAT_PANEL_IMAGE_FIT_DEFAULT;
    const fitCss = STAT_PANEL_IMAGE_FIT_MAP[fit];
    root.style.setProperty("--stat-panel-image", image ? `url("${image}")` : "none");
    root.style.setProperty("--stat-panel-image-opacity", String(opacity));
    root.style.setProperty("--stat-panel-image-size", fitCss.size);
    root.style.setProperty("--stat-panel-image-repeat", fitCss.repeat);
    const fitSelect = document.getElementById("info-panel-image-fit-select");
    if (fitSelect) fitSelect.value = fit;
}
function applyThemeDataStatPanelImage(data) {
    const url = data?.infoPanelImageUrl ?? data?.statPanelImageUrl;
    if (!isHttpUrl(url)) return;
    const existing = loadStatPanelImageSettings();
    const opacity = typeof (data.infoPanelImageOpacity ?? data.statPanelImageOpacity) === "number" ? (data.infoPanelImageOpacity ?? data.statPanelImageOpacity) : (existing?.opacity ?? STAT_PANEL_IMAGE_OPACITY_DEFAULT);
    const fit = typeof (data.infoPanelImageFit ?? data.statPanelImageFit) === "string" ? (data.infoPanelImageFit ?? data.statPanelImageFit) : (existing?.fit ?? STAT_PANEL_IMAGE_FIT_DEFAULT);
    const settings = { image: url.trim(), opacity, fit };
    applyStatPanelImageSettings(settings);
    saveStatPanelImageSettings(settings);
}
const WORKER_LIST_OPACITY_STORAGE_KEY = "rigcontrol_worker_list_opacity";
const WORKER_LIST_OPACITY_STEP = 0.1;
const WORKER_LIST_OPACITY_DEFAULT = 1;
function applyWorkerListOpacity(value) {
    const v = typeof value === "number" ? value : WORKER_LIST_OPACITY_DEFAULT;
    document.documentElement.style.setProperty("--worker-list-mix", String(Math.round(v * 100)) + "%");
}
function applyThemeDataWorkerList(data) {
    const v = typeof data?.workerListOpacity === "number" ? Math.min(1, Math.max(0, data.workerListOpacity)) : WORKER_LIST_OPACITY_DEFAULT;
    applyWorkerListOpacity(v);
    try { localStorage.setItem(WORKER_LIST_OPACITY_STORAGE_KEY, String(v)); } catch (e) {}
}
function loadWorkerListOpacity() {
    try {
        const v = parseFloat(localStorage.getItem(WORKER_LIST_OPACITY_STORAGE_KEY));
        return isNaN(v) ? null : Math.min(1, Math.max(0, v));
    } catch (e) { return null; }
}
function currentWorkerListOpacity() {
    const saved = loadWorkerListOpacity();
    return saved !== null ? saved : WORKER_LIST_OPACITY_DEFAULT;
}
function nudgeWorkerListOpacity(delta) {
    const next = Math.min(1, Math.max(0, Math.round((currentWorkerListOpacity() + delta) * 100) / 100));
    applyWorkerListOpacity(next);
    try { localStorage.setItem(WORKER_LIST_OPACITY_STORAGE_KEY, String(next)); } catch (e) {}
}
const STAT_PANEL_STYLE_STORAGE_KEY = "rigcontrol_stat_panel_style";
const STAT_PANEL_STYLE_DEFAULT = { shape: "rounded", size: "compact", layout: "stacked", title: "bottom" };
const STAT_PANEL_SHAPE_RADIUS = { square: "4px", rounded: "10px", pill: "999px" };
const STAT_PANEL_SIZE_METRICS = {
    compact: { paddingY: "6px", paddingX: "10px", minWidth: "70px", gap: "2px" },
    normal: { paddingY: "10px", paddingX: "16px", minWidth: "90px", gap: "4px" },
    large: { paddingY: "14px", paddingX: "22px", minWidth: "110px", gap: "6px" },
};
function loadStatPanelStyle() {
    try {
        const raw = localStorage.getItem(STAT_PANEL_STYLE_STORAGE_KEY);
        const saved = raw ? JSON.parse(raw) : null;
        return { ...STAT_PANEL_STYLE_DEFAULT, ...(saved || {}) };
    } catch (err) {
        console.error("Failed to parse saved panel style, ignoring it", err);
        return { ...STAT_PANEL_STYLE_DEFAULT };
    }
}
function saveStatPanelStyle(settings) {
    localStorage.setItem(STAT_PANEL_STYLE_STORAGE_KEY, JSON.stringify(settings));
}
function applyStatPanelStyle(settings) {
    const root = document.documentElement;
    const shape = STAT_PANEL_SHAPE_RADIUS[settings?.shape] ? settings.shape : STAT_PANEL_STYLE_DEFAULT.shape;
    const size = STAT_PANEL_SIZE_METRICS[settings?.size] ? settings.size : STAT_PANEL_STYLE_DEFAULT.size;
    const layout = settings?.layout === "horizontal" ? "horizontal" : "stacked";
    const title = settings?.title === "top" ? "top" : "bottom";
    root.style.setProperty("--stat-panel-radius", STAT_PANEL_SHAPE_RADIUS[shape]);
    const metrics = STAT_PANEL_SIZE_METRICS[size];
    root.style.setProperty("--stat-panel-padding-y", metrics.paddingY);
    root.style.setProperty("--stat-panel-padding-x", metrics.paddingX);
    root.style.setProperty("--stat-panel-min-width", metrics.minWidth);
    root.style.setProperty("--stat-panel-gap", metrics.gap);
    document.getElementById("action-stats-bar")?.classList.toggle("stat-panels-horizontal", layout === "horizontal");
    document.getElementById("action-stats-bar")?.classList.toggle("stat-panels-title-top", title === "top");
    const shapeSelect = document.getElementById("info-panel-shape-select");
    if (shapeSelect) shapeSelect.value = shape;
    const sizeSelect = document.getElementById("info-panel-size-select");
    if (sizeSelect) sizeSelect.value = size;
    const layoutSelect = document.getElementById("info-panel-layout-select");
    if (layoutSelect) layoutSelect.value = layout;
    const titleSelect = document.getElementById("info-panel-title-select");
    if (titleSelect) titleSelect.value = title;
}
function applyThemeDataStatPanelStyle(data) {
    if (!data || ((data.infoPanelShape ?? data.statPanelShape) === undefined && (data.infoPanelSize ?? data.statPanelSize) === undefined && (data.infoPanelLayout ?? data.statPanelLayout) === undefined && data.infoPanelTitle === undefined)) return;
    const existing = loadStatPanelStyle();
    const settings = {
        shape: typeof (data.infoPanelShape ?? data.statPanelShape) === "string" ? (data.infoPanelShape ?? data.statPanelShape) : existing.shape,
        size: typeof (data.infoPanelSize ?? data.statPanelSize) === "string" ? (data.infoPanelSize ?? data.statPanelSize) : existing.size,
        layout: typeof (data.infoPanelLayout ?? data.statPanelLayout) === "string" ? (data.infoPanelLayout ?? data.statPanelLayout) : existing.layout,
        title: typeof data.infoPanelTitle === "string" ? data.infoPanelTitle : existing.title,
    };
    applyStatPanelStyle(settings);
    saveStatPanelStyle(settings);
}
const TOOLBAR_BTN_STYLE_STORAGE_KEY = "rigcontrol_toolbar_btn_style";
const TOOLBAR_BTN_STYLE_DEFAULT = { shape: "rounded", size: "compact" };
const TOOLBAR_BTN_LOCK_STORAGE_KEY = "rigcontrol_toolbar_btn_lock";
function loadToolbarBtnLock() {
    return localStorage.getItem(TOOLBAR_BTN_LOCK_STORAGE_KEY) === "1";
}
function saveToolbarBtnLock(locked) {
    if (locked) {
        localStorage.setItem(TOOLBAR_BTN_LOCK_STORAGE_KEY, "1");
    } else {
        localStorage.removeItem(TOOLBAR_BTN_LOCK_STORAGE_KEY);
    }
}
const TOOLBAR_BTN_SHAPE_RADIUS = { square: "4px", rounded: "6px", pill: "999px", circle: "50%" };
const TOOLBAR_BTN_SIZE_METRICS = {
    compact: { height: "2.2em", paddingX: "0.6em", minWidth: "3em" },
    normal: { height: "2.3em", paddingX: "0.7em", minWidth: "3.3em" },
    large: { height: "2.6em", paddingX: "0.85em", minWidth: "3.7em" },
};
function loadToolbarBtnStyle() {
    try {
        const raw = localStorage.getItem(TOOLBAR_BTN_STYLE_STORAGE_KEY);
        const saved = raw ? JSON.parse(raw) : null;
        return { ...TOOLBAR_BTN_STYLE_DEFAULT, ...(saved || {}) };
    } catch (err) {
        console.error("Failed to parse saved toolbar button style, ignoring it", err);
        return { ...TOOLBAR_BTN_STYLE_DEFAULT };
    }
}
function saveToolbarBtnStyle(settings) {
    localStorage.setItem(TOOLBAR_BTN_STYLE_STORAGE_KEY, JSON.stringify(settings));
}
function applyToolbarBtnStyle(settings) {
    const root = document.documentElement;
    const shape = TOOLBAR_BTN_SHAPE_RADIUS[settings?.shape] ? settings.shape : TOOLBAR_BTN_STYLE_DEFAULT.shape;
    const size = TOOLBAR_BTN_SIZE_METRICS[settings?.size] ? settings.size : TOOLBAR_BTN_STYLE_DEFAULT.size;
    root.style.setProperty("--toolbar-btn-radius", TOOLBAR_BTN_SHAPE_RADIUS[shape]);
    const metrics = TOOLBAR_BTN_SIZE_METRICS[size];
    root.style.setProperty("--toolbar-btn-height", metrics.height);
    root.style.setProperty("--toolbar-btn-padding-x", metrics.paddingX);
    root.style.setProperty("--toolbar-btn-min-width", metrics.minWidth);
    const shapeSelect = document.getElementById("toolbar-btn-shape-select");
    if (shapeSelect) shapeSelect.value = shape;
    const sizeSelect = document.getElementById("toolbar-btn-size-select");
    if (sizeSelect) sizeSelect.value = size;
}
function applyThemeDataToolbarBtnStyle(data) {
    if (!data || (data.toolbarBtnShape === undefined && data.toolbarBtnSize === undefined)) return;
    const existing = loadToolbarBtnStyle();
    const settings = {
        shape: typeof data.toolbarBtnShape === "string" ? data.toolbarBtnShape : existing.shape,
        size: typeof data.toolbarBtnSize === "string" ? data.toolbarBtnSize : existing.size,
    };
    applyToolbarBtnStyle(settings);
    saveToolbarBtnStyle(settings);
}
const TOOLBAR_BTN_ICON_STORAGE_KEY = "rigcontrol_toolbar_btn_icons";
const POWER_ICON_DATA_URI = "data:image/svg+xml;utf8," + encodeURIComponent(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#ff8f8f" stroke-width="2.4" stroke-linecap="round">' +
    '<path d="M12 3.5v8"/><path d="M7.2 6.9a7.6 7.6 0 1 0 9.6 0"/></svg>'
);
const GPU_RESET_ICON_DATA_URI = "data:image/svg+xml;utf8," + encodeURIComponent(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#ff8f8f" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">' +
    '<rect x="2" y="6" width="20" height="12" rx="2"/><circle cx="8.5" cy="12" r="2.4"/><path d="M14 10.5h5M14 13.5h5"/></svg>'
);
const REBOOT_ICON_DATA_URI = "data:image/svg+xml;utf8," + encodeURIComponent(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#ff8f8f" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">' +
    '<path d="M18.2 8.6A7.4 7.4 0 1 1 12 4.6"/><path d="M11.4 1.6L15.2 4.6L11.4 7.6Z" fill="#ff8f8f"/></svg>'
);
const ENABLE_ICON_DATA_URI = "data:image/svg+xml;utf8," + encodeURIComponent(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#7ddc8a" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">' +
    '<circle cx="12" cy="12" r="9"/><path d="M7.8 12.3l3 3 5.4-6"/></svg>'
);
const DISABLE_ICON_DATA_URI = "data:image/svg+xml;utf8," + encodeURIComponent(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#ff8f8f" stroke-width="2.4" stroke-linecap="round">' +
    '<circle cx="12" cy="12" r="9"/><path d="M5.8 5.8L18.2 18.2"/></svg>'
);
const TOOLBAR_BTN_ICON_DEFAULTS = {
    "btn-mode-all": "ALL",
    "btn-mode-cpu": "CPU",
    "btn-mode-gpu": "GPU",
    "btn-mode-aux": "AUX",
    "btn-wd-enable": "WD",
    "btn-action-start": "\u25B6",
    "btn-action-stop": "\u25A0",
    "btn-action-restart": "\u21BB",
    "btn-action-enable": ENABLE_ICON_DATA_URI,
    "btn-action-disable": DISABLE_ICON_DATA_URI,
    "btn-action-gpureset": GPU_RESET_ICON_DATA_URI,
    "btn-action-reboot": REBOOT_ICON_DATA_URI,
    "btn-action-shutdown": POWER_ICON_DATA_URI,
    "btn-quick-a": "A",
    "btn-quick-b": "B",
    "btn-quick-c": "C",
};
const TAB_ICON_STORAGE_KEY = "rigcontrol_tab_icons";
const TAB_ICON_DEFAULTS = {
    "workers": "\uD83D\uDDA5\uFE0F",
    "gpus": "\uD83C\uDFAE",
    "cpus": "\uD83E\uDDE0",
    "stats": "\uD83D\uDCCA",
    "wallets": "\uD83D\uDCB0",
    "flightsheets": "\uD83D\uDCCB",
    "scheduler": "\uD83D\uDD53",
    "overclocking": "\u26A1",
    "watchdog": "\uD83D\uDC15",
    "statuslog": "\uD83D\uDCDC",
    "settings": "\u2699\uFE0F",
};
const TOOLBAR_CUSTOM_ICONS_STORAGE_KEY = "rigcontrol_toolbar_custom_icons";
function loadToolbarCustomIcons() {
    try {
        const raw = localStorage.getItem(TOOLBAR_CUSTOM_ICONS_STORAGE_KEY);
        const saved = raw ? JSON.parse(raw) : null;
        return Array.isArray(saved) ? saved : [];
    } catch (err) {
        console.error("Failed to parse saved custom toolbar icons, ignoring them", err);
        return [];
    }
}
function saveToolbarCustomIcons(list) {
    localStorage.setItem(TOOLBAR_CUSTOM_ICONS_STORAGE_KEY, JSON.stringify(list || []));
}
function addToolbarCustomIconOption(src, label) {
    const picker = document.getElementById("toolbar-icon-picker-select");
    if (!picker) return;
    const pickerLabel = document.getElementById("toolbar-icon-picker-selected-label");
    const existingOption = Array.from(picker.options).find(o => o.value === src);
    if (existingOption) {
        picker.value = src;
        if (pickerLabel) pickerLabel.textContent = existingOption.textContent;
        return;
    }
    const option = document.createElement("option");
    option.value = src;
    option.textContent = label;
    picker.appendChild(option);
    picker.value = src;
    if (pickerLabel) pickerLabel.textContent = label;
    const list = loadToolbarCustomIcons();
    if (!list.some(entry => entry.src === src)) {
        list.push({ src, label });
        saveToolbarCustomIcons(list);
    }
}
function loadToolbarBtnIcons() {
    try {
        const raw = localStorage.getItem(TOOLBAR_BTN_ICON_STORAGE_KEY);
        const saved = raw ? JSON.parse(raw) : null;
        return (saved && typeof saved === "object") ? saved : {};
    } catch (err) {
        console.error("Failed to parse saved toolbar button icons, ignoring them", err);
        return {};
    }
}
function saveToolbarBtnIcons(overrides) {
    localStorage.setItem(TOOLBAR_BTN_ICON_STORAGE_KEY, JSON.stringify(overrides || {}));
}
function loadTabIcons() {
    try {
        const raw = localStorage.getItem(TAB_ICON_STORAGE_KEY);
        const saved = raw ? JSON.parse(raw) : null;
        return (saved && typeof saved === "object") ? saved : {};
    } catch (err) {
        console.error("Failed to parse saved tab icons, ignoring them", err);
        return {};
    }
}
function saveTabIcons(overrides) {
    localStorage.setItem(TAB_ICON_STORAGE_KEY, JSON.stringify(overrides || {}));
}
function applyTabIcons(overrides) {
    const map = overrides || {};
    const customIcons = loadToolbarCustomIcons();
    for (const key of Object.keys(TAB_ICON_DEFAULTS)) {
        const el = document.getElementById(`view-tab-icon-${key}`);
        const label = typeof map[key] === "string" && map[key].trim() !== "" ? map[key] : TAB_ICON_DEFAULTS[key];
        if (el) {
            if (isImageIconValue(label)) {
                el.textContent = "";
                const img = document.createElement("img");
                img.className = "toolbar-btn-icon-img";
                img.src = label;
                img.alt = "";
                el.appendChild(img);
            } else {
                el.textContent = label;
            }
        }
        const input = document.getElementById(`tab-icon-input-${key}`);
        if (input) {
            const rawVal = typeof map[key] === "string" ? map[key] : TAB_ICON_DEFAULTS[key];
            if (isImageIconValue(rawVal)) {
                const known = customIcons.find(entry => entry.src === rawVal);
                input.value = known ? known.label : (rawVal.length > 28 ? `${rawVal.slice(0, 25)}...` : rawVal);
                input.dataset.srcValue = rawVal;
            } else {
                input.value = rawVal;
                delete input.dataset.srcValue;
            }
        }
        const preview = document.getElementById(`tab-icon-preview-${key}`);
        if (preview) {
            if (isImageIconValue(label)) {
                preview.src = label;
                preview.style.display = "inline-block";
            } else {
                preview.removeAttribute("src");
                preview.style.display = "none";
            }
        }
    }
}
function isImageIconValue(val) {
    return typeof val === "string" && (val.startsWith("http://") || val.startsWith("https://") || val.startsWith("data:image/"));
}
function applyToolbarBtnIcons(overrides) {
    const map = overrides || {};
    const customIcons = loadToolbarCustomIcons();
    for (const id of Object.keys(TOOLBAR_BTN_ICON_DEFAULTS)) {
        const el = document.getElementById(id);
        const label = typeof map[id] === "string" && map[id].trim() !== "" ? map[id] : TOOLBAR_BTN_ICON_DEFAULTS[id];
        if (el) {
            if (isImageIconValue(label)) {
                el.textContent = "";
                const img = document.createElement("img");
                img.className = "toolbar-btn-icon-img";
                img.src = label;
                img.alt = "";
                el.appendChild(img);
            } else {
                el.textContent = label;
            }
        }
        const input = document.getElementById(`toolbar-icon-input-${id}`);
        if (input) {
            const rawVal = typeof map[id] === "string" ? map[id] : TOOLBAR_BTN_ICON_DEFAULTS[id];
            if (isImageIconValue(rawVal)) {
                const known = customIcons.find(entry => entry.src === rawVal);
                input.value = known ? known.label : (rawVal.length > 28 ? `${rawVal.slice(0, 25)}...` : rawVal);
                input.dataset.srcValue = rawVal;
            } else {
                input.value = rawVal;
                delete input.dataset.srcValue;
            }
        }
        const preview = document.getElementById(`toolbar-icon-preview-${id}`);
        if (preview) {
            if (isImageIconValue(label)) {
                preview.src = label;
                preview.style.display = "inline-block";
            } else {
                preview.removeAttribute("src");
                preview.style.display = "none";
            }
        }
    }
}
function applyThemeDataToolbarBtnIcons(data) {
    if (loadToolbarBtnLock()) return;
    if (!data) return;
    const overrides = (data.toolbarBtnIcons && typeof data.toolbarBtnIcons === "object") ? data.toolbarBtnIcons : {};
    applyToolbarBtnIcons(overrides);
    saveToolbarBtnIcons(overrides);
}
applyWallpaperSettings(loadWallpaperSettings());
applyStatPanelImageSettings(loadStatPanelImageSettings());
applyWorkerListOpacity(loadWorkerListOpacity());
applyStatPanelStyle(loadStatPanelStyle());
applyToolbarBtnStyle(loadToolbarBtnStyle());
const BASE_PATH = location.pathname.replace(/\/$/, "");
const v = id => document.querySelector(id)?.value ?? "";
const c = id => document.querySelector(id)?.checked ?? false;
const FS_FIELD_DEFAULTS = {
    "fs-field-coin": "",
    "fs-field-target-image": "",
    "fs-field-ignore-image": "",
    "fs-field-ignore-container": "",
    "fs-field-target-container": "",
    "fs-field-podman-docker": "",
    "fs-field-mc-engine": "",
    "fs-field-mc-start-script": "",
    "fs-field-mc-stop-script": "",
    "fs-field-mc-always-logs": "",
    "fs-field-mc-screen-session": "",
    "fs-field-ignore-container-starts-with": "",
    "fs-field-ignore-image-starts-with": "",
    "fs-field-target-container-starts-with": "",
    "fs-field-target-image-starts-with": "",
    "fs-field-mc-miner-start-stop": "",
    "fs-field-mc-reset-oc-on-idle": "",
    "fs-field-mc-oc-algo": "",
    "fs-field-mc-reset-power-limit": "",
    "fs-field-service-type": "gpu",
    "fs-field-custom-miner-url": "",
    "fs-field-custom-miner": "",
    "fs-field-miner": "",
    "fs-field-algo": "",
    "fs-field-pool": "",
    "fs-field-wallet": "",
    "fs-field-template": "",
    "fs-field-pass": "",
    "fs-field-args": "",
    "fs-field-miner-version": ""
};
const FS_CHECKBOX_FIELD_DEFAULTS = {
    "fs-field-reset-oc": true,
    "fs-field-apply-oc": false,
    "fs-field-ssl": false,
    "fs-field-tls": false,
    "fs-field-args-only": false,
    "fs-field-disable": false,
    "fs-field-enable": false,
    "fs-field-restart": false
};
const FS_RAW_KEY_MAP = {
    "COIN": { id: "fs-field-coin", type: "text" },
    "TARGET_IMAGE": { id: "fs-field-target-image", type: "text" },
    "TARGET_CONTAINER": { id: "fs-field-target-container", type: "text" },
    "PODMAN_DOCKER": { id: "fs-field-podman-docker", type: "text" },
    "MC_ENGINE": { id: "fs-field-mc-engine", type: "text" },
    "MC_START_SCRIPT": { id: "fs-field-mc-start-script", type: "text" },
    "MC_STOP_SCRIPT": { id: "fs-field-mc-stop-script", type: "text" },
    "MC_ALWAYS_LOGS": { id: "fs-field-mc-always-logs", type: "text" },
    "MC_SCREEN_SESSION": { id: "fs-field-mc-screen-session", type: "text" },
    "IGNORE_CONTAINER_STARTS_WITH": { id: "fs-field-ignore-container-starts-with", type: "text" },
    "IGNORE_IMAGE_STARTS_WITH": { id: "fs-field-ignore-image-starts-with", type: "text" },
    "TARGET_CONTAINER_STARTS_WITH": { id: "fs-field-target-container-starts-with", type: "text" },
    "TARGET_IMAGE_STARTS_WITH": { id: "fs-field-target-image-starts-with", type: "text" },
    "MC_MINER_START_STOP": { id: "fs-field-mc-miner-start-stop", type: "text" },
    "MC_RESET_OC_ON_IDLE": { id: "fs-field-mc-reset-oc-on-idle", type: "text" },
    "MC_OC_ALGO": { id: "fs-field-mc-oc-algo", type: "text" },
    "MC_RESET_POWER_LIMIT": { id: "fs-field-mc-reset-power-limit", type: "text" },
    "IGNORE_IMAGE": { id: "fs-field-ignore-image", type: "text" },
    "IGNORE_CONTAINER": { id: "fs-field-ignore-container", type: "text" },
    "RESET_OC": { id: "fs-field-reset-oc", type: "checkbox" },
    "APPLY_OC": { id: "fs-field-apply-oc", type: "checkbox" },
    "DISABLE": { id: "fs-field-disable", type: "checkbox" },
    "ENABLE": { id: "fs-field-enable", type: "checkbox" },
    "RESTART": { id: "fs-field-restart", type: "checkbox" },
    "VERSION": { id: "fs-field-miner-version", type: "text" },
    "SERVICE_TYPE": { id: "fs-field-service-type", type: "text" },
    "CUSTOM_MINER_URL": { id: "fs-field-custom-miner-url", type: "text" },
    "CUSTOM_MINER": { id: "fs-field-custom-miner", type: "text" },
    "MINER": { id: "fs-field-miner", type: "text" },
    "ALGO": { id: "fs-field-algo", type: "text" },
    "POOL": { id: "fs-field-pool", type: "text" },
    "WALLET": { id: "fs-field-wallet", type: "text" },
    "TEMPLATE": { id: "fs-field-template", type: "text" },
    "PASS": { id: "fs-field-pass", type: "text" },
    "ARGS": { id: "fs-field-args", type: "text" }
};
const FS_FIELD_ID_TO_KEY = {};
const FS_KEY_ORDER = [
    "SERVICE_TYPE", "MC_ENGINE", "MC_ALWAYS_LOGS", "MC_SCREEN_SESSION", "MC_MINER_START_STOP", "MC_OC_ALGO", "MC_RESET_OC_ON_IDLE", "MC_RESET_POWER_LIMIT", "PODMAN_DOCKER", "IGNORE_CONTAINER", "IGNORE_IMAGE", "TARGET_CONTAINER", "TARGET_IMAGE", "IGNORE_CONTAINER_STARTS_WITH", "IGNORE_IMAGE_STARTS_WITH", "TARGET_CONTAINER_STARTS_WITH", "TARGET_IMAGE_STARTS_WITH", "MC_START_SCRIPT", "MC_STOP_SCRIPT", "APPLY_OC", "RESET_OC", "DISABLE", "ENABLE", "RESTART", "VERSION",
    "MINER", "ALGO", "PASS", "POOL", "WALLET", "TEMPLATE", "ARGS",
    "CUSTOM_MINER", "CUSTOM_MINER_URL"
];
const MAX_ACTION_OUTPUT_ROWS = 50;
const NOTES_URL_REGEX = /(https?:\/\/[^\s<]+)/g;
const FS_WALLET_SUGGESTIONS_MAX = 8;
const FS_MINER_LIST = [
    "custom",
    "xmrig", "wildrig-multi", "wildrig-ng", "bzminer", "srbminer", "srbminer-gpu", "srbminer-cpu", "rigel",
    "lolMiner", "onezerominer", "gminer", "teamredminer", "t-rex"
];
const FS_PASS_LIST = ["x", "%WORKER_NAME%"];
let pendingStatsRequests = {};
let statsCharts = {};
const STATS_CHART_COLORS = ["#4fc3f7", "#ff8a65", "#aed581", "#ba68c8", "#ffd54f", "#4db6ac", "#f06292", "#90a4ae"];
let wdAlgoSuggestionsList = [];
let wdRowSettings = new Map();
let selectedWdRowId = null;
let wdRowIdCounter = 0;
const WD_HASHRATE_UNITS = ["H/s", "KH/s", "MH/s", "GH/s", "TH/s"];
const HASHRATE_UNIT_MULTIPLIERS = {
    "H/s": 1,
    "KH/s": 1e3,
    "MH/s": 1e6,
    "GH/s": 1e9,
    "TH/s": 1e12,
    "PH/s": 1e15,
};
let _lastStatsResp = null;
let wdHashrateUnit = "MH/s";
const WD_STOP_AFTER_FAILS_DEFAULT = 5;
const WD_LOG_WATCHER_SLOT_IDS = ["cpu", "gpu", "aux"];
const WD_LOG_WATCHER_INTERVAL_DEFAULT = 10;
const WD_MINING_INTERVAL_DEFAULT = 30;
const WD_DOCKER_RESUME_DELAY_DEFAULT = 30;
const WD_GLOBAL_NUMBER_FIELDS = [
    ["wdconfig-no-stats-checks", "NO_STATS_CHECKS", 10],
    ["wdconfig-miner-resume-delay", "MINER_RESUME_DELAY_SECONDS", WD_DOCKER_RESUME_DELAY_DEFAULT],
    ["wdconfig-docker-resume-delay", "DOCKER_RESUME_DELAY_SECONDS", WD_DOCKER_RESUME_DELAY_DEFAULT],
    ["wdconfig-log-stale-seconds", "LOG_WATCHER_STALE_SECONDS", 300],
];
function resetWdGlobalNumberFields() {
    for (const [id, , def] of WD_GLOBAL_NUMBER_FIELDS) {
        const el = document.getElementById(id);
        if (el) el.value = def;
    }
}
function wdGlobalNumberValue(id, def) {
    const el = document.getElementById(id);
    const n = el ? Math.floor(Number(el.value)) : NaN;
    return Number.isFinite(n) && n >= 0 ? n : def;
}
function loadWdGlobalNumberFields(rawText) {
    for (const [id, key, def] of WD_GLOBAL_NUMBER_FIELDS) {
        const el = document.getElementById(id);
        if (!el) continue;
        const m = rawText.match(new RegExp("^" + key + "\\s+\"(\\d+)\"\\s*$", "m"));
        el.value = m ? Number(m[1]) : def;
    }
}
const WD_LOG_WATCHER_SEVERITIES = ["good", "warn", "important", "critical"];
const WD_LOG_WATCHER_SEVERITY_LABELS = { good: "Good", warn: "Warn", important: "Important", critical: "Critical" };
const WD_LOG_TERM_ACTION_DEFS = [
    ["cpu", "ACTION_RESTART_CPU", "CPU"],
    ["gpu", "ACTION_RESTART_GPU", "GPU"],
    ["aux", "ACTION_RESTART_AUX", "AUX"],
    ["fan", "ACTION_RESTART_FAN", "Fan"],
    ["email", "ACTION_EMAIL_NOTIFY", "Email"],
    ["sms", "ACTION_SMS_NOTIFY", "SMS"],
    ["reboot", "ACTION_REBOOT_RIG", "Reboot"],
    ["script", "ACTION_CUSTOM_SCRIPT", "Script"],
];
const WD_LOGTERM_ACTION_CHECKBOX_DEFS = [
    ["wdconfig-logterm-action-restart-cpu", "ACTION_RESTART_CPU"],
    ["wdconfig-logterm-action-restart-gpu", "ACTION_RESTART_GPU"],
    ["wdconfig-logterm-action-restart-fan", "ACTION_RESTART_FAN"],
    ["wdconfig-logterm-action-restart-aux", "ACTION_RESTART_AUX"],
    ["wdconfig-logterm-action-email-notify", "ACTION_EMAIL_NOTIFY"],
    ["wdconfig-logterm-action-sms-notify", "ACTION_SMS_NOTIFY"],
    ["wdconfig-logterm-action-reboot-rig", "ACTION_REBOOT_RIG"],
    ["wdconfig-logterm-action-custom-script", "ACTION_CUSTOM_SCRIPT"],
];
let wdLogTermRowIdCounter = 0;
let selectedWdLogTermRowId = null;
let wdLogTermScripts = new Map();
let wdLogTermActions = new Map();
let wdLogTermTakenCounts = new Map();
let pendingLogWatcherCountsFetchRig = null;
let pendingMiningCountsFetchRig = null;
let selectedStatusLogIds = new Set();
let watchdogProfiles = [];
let selectedWatchdogProfileId = null;
let savedCommands = [];
let selectedSavedCommandId = null;
let selectedSavedCommandIds = new Set();
let cmdHistoryEntries = [];
let selectedCmdHistoryIds = new Set();
let selectedCmdHistoryEntryId = null;
let cmdActiveTab = "send";
const WD_ACTION_CHECKBOX_DEFAULTS = {
    "wdconfig-action-restart-cpu": false,
    "wdconfig-action-restart-gpu": false,
    "wdconfig-action-reboot-rig": false,
    "wdconfig-action-email-notify": true,
    "wdconfig-action-sms-notify": false,
    "wdconfig-action-restart-fan": false,
    "wdconfig-action-restart-aux": false,
    "wdconfig-action-restart-docker": false,
    "wdconfig-action-custom-script": false
};
const WD_ACTION_RAW_KEYS = [
    ["wdconfig-action-restart-cpu", "ACTION_RESTART_CPU"],
    ["wdconfig-action-restart-gpu", "ACTION_RESTART_GPU"],
    ["wdconfig-action-reboot-rig", "ACTION_REBOOT_RIG"],
    ["wdconfig-action-email-notify", "ACTION_EMAIL_NOTIFY"],
    ["wdconfig-action-sms-notify", "ACTION_SMS_NOTIFY"],
    ["wdconfig-action-restart-fan", "ACTION_RESTART_FAN"],
    ["wdconfig-action-restart-aux", "ACTION_RESTART_AUX"],
    ["wdconfig-action-restart-docker", "ACTION_RESTART_DOCKER"],
    ["wdconfig-action-custom-script", "ACTION_CUSTOM_SCRIPT"],
];
let pendingWdConfigFetchRig = null;
let pendingAgentConfFetchRig = null;
let pendingAgentConfApplyRigs = new Set();
let pendingAgentConfApplyLabel = "";
let selectedConfEditType = "agent.conf";
const AGENT_CONF_DEFAULT_TEMPLATE =
    "# ===== SERVER SETTINGS (dashboard server MQTT broker) =====\n" +
    "BROKER_HOST=10.10.0.10\n" +
    "BROKER_PORT=1883\n" +
    "BROKER_USER=admin\n" +
    "BROKER_PASS=\n" +
    "# --- BASIC TLS: encrypted connection on the broker's TLS port. for verified TLS copy ca.crt to the worker and uncomment MQTT_CA_FILE (mosquitto-tls-setup.md) ---\n" +
    "#MQTT_TLS=1\n" +
    "#MQTT_CA_FILE=/etc/rigcontrol/ca.crt\n" +
    "# --- END BASIC TLS ---\n" +
    "# --- ADVANCED TLS: client certificate (mutual TLS), uncomment when the broker has require_certificate true (mosquitto-tls-advanced.md) ---\n" +
    "#MQTT_CLIENT_CERT=/etc/rigcontrol/client.crt\n" +
    "#MQTT_CLIENT_KEY=/etc/rigcontrol/client.key\n" +
    "# --- END ADVANCED TLS ---\n" +
    "# --- TEST TLS: skip certificate and hostname verification, no ca.crt needed on the worker. set to 0 when verified TLS is used ---\n" +
    "#MQTT_TLS_INSECURE=1\n" +
    "# --- END TEST TLS ---\n" +
    "# ===== END SERVER SETTINGS =====\n" +
    "# --- telemetry ---\n" +
    "MIN_TELEMETRY_PULL_INTERVAL_SECONDS=5\n" +
    "TELEMETRY_SHARE_SECONDS=5\n" +
    "OSN_PRIMARY=0\n" +
    "#OSN_ALLOW_MISSING_GPU_STATS=1\n" +
    "#DOCKER_SKIP_GPU_STATS=0\n" +
    "DOCKER_STATS=1\n" +
    "DOCKER_STATS_SECONDS=30\n" +
    "OVERRIDE_LIST=\"miner/miner:latest\"\n" +
    "BLOCK_LIST=\"\"\n" +
    "# --- local stats history ---\n" +
    "STATS_DB_ENABLED=true\n" +
    "STATS_DB_MAX_HISTORY_DAYS=7\n" +
    "STATS_DB_INTERVAL_SECONDS=30\n" +
    "# --- services ---\n" +
    "#CPU_SERVICE_NAME=miner-control_cpu.service\n" +
    "#GPU_SERVICE_NAME=miner-control_gpu.service\n" +
    "#AUX_SERVICE_NAME=keryxd.service\n" +
    "#WATCHDOG_SERVICE_NAME=rigcontrol_watchdog.service\n" +
    "# --- custom miners ---\n" +
    "#CUSTOM_MINER_BIN_GPU=/opt/miners/my-custom-miner/current/my-custom-miner\n" +
    "#CUSTOM_MINER_BIN_CPU=/opt/miners/my-custom-miner/current/my-custom-miner\n" +
    "#CUSTOM_MINER_BIN_AUX=/opt/miners/my-custom-miner/current/my-custom-miner\n" +
    "# --- per-miner api / binary / log ---\n" +
    "#KERYX_MINER_BIN=/opt/miners/custom/keryx-miner/current/keryx-miner\n" +
    "KERYX_MINER_API_HOST=127.0.0.1\n" +
    "KERYX_MINER_API_PORT=3338\n" +
    "#KERYX_MINER_SUPR_BIN=/opt/miners/custom/keryx-miner-supr/current/keryx-miner-supr\n" +
    "KERYX_MINER_SUPR_API_HOST=127.0.0.1\n" +
    "KERYX_MINER_SUPR_API_PORT=3338\n" +
    "#KERYXD_BIN=/opt/miners/keryx-node/keryxd\n" +
    "#KERYXD_LOG_PATH=/run/rigcontrol/aux_miner.log\n" +
    "#KERYXD_LOG_STYLE=blocks\n" +
    "# ===== USER FLAG DESCRIPTION (rigcontrol-agent.conf, read live) =====\n" +
    "# --- connection ---\n" +
    "# BROKER_HOST: MQTT broker (dashboard server) address the agent connects to\n" +
    "# BROKER_PORT: broker port (8883 = TLS, 1883 = plain MQTT)\n" +
    "# BROKER_USER: MQTT user\n" +
    "# BROKER_PASS: MQTT password\n" +
    "# MQTT_TLS: (default 1) 1 = encrypted connection to the broker (BROKER_PORT = broker TLS port, 8883), 0 = plain MQTT (BROKER_PORT 1883)\n" +
    "# MQTT_CA_FILE: CA certificate that signed the broker certificate (copy the broker's ca.crt to this path once; empty = /etc/rigcontrol/ca.crt if present, else system CAs)\n" +
    "# MQTT_CLIENT_CERT: client certificate, only if the broker requires one\n" +
    "# MQTT_CLIENT_KEY: client key, only if the broker requires a client certificate\n" +
    "# MQTT_TLS_INSECURE: (default 0) 1 = skip certificate/hostname verification (testing only)\n" +
    "# --- telemetry ---\n" +
    "# MIN_TELEMETRY_PULL_INTERVAL_SECONDS: minimum seconds between telemetry pulls\n" +
    "# TELEMETRY_SHARE_SECONDS: (default 5, 0 = off) the agent and the watchdog share one telemetry collection newer than this many seconds, one lock so only one of them runs the GPU tools at a time\n" +
    "# OSN_PRIMARY: (default 0) 1 = GPU + CPU/memory from OctaSpace osn only, no local GPU fallback; 0 = ignore osn, collect locally\n" +
    "# OSN_ALLOW_MISSING_GPU_STATS: (default 1) with osn, also fetch what it leaves out without nvidia-smi (mem temp, lspci/proc); the start-up read happens regardless\n" +
    "# DOCKER_SKIP_GPU_STATS: (default 0) 1 = skip GPU stats while a non-miner docker container is running\n" +
    "# DOCKER_STATS: (default 1) 1 = add cpu %, memory, network io and block io ( disk read / write since the container started ) of each docker container to the telemetry, shown in the docker details, 0 = off\n" +
    "# DOCKER_STATS_SECONDS: (default 30) seconds one `docker stats` read ( 1-2 s ) is reused, 0 = read at every telemetry collection\n" +
    "# OVERRIDE_LIST: docker image keywords that are GPU-stats safe (keyword match anywhere in the image name)\n" +
    "# BLOCK_LIST: docker image keywords that ALWAYS skip GPU stats while running (same match, values report 0)\n" +
    "# --- local stats history ---\n" +
    "# STATS_DB_ENABLED: (default true) local stats history on/off\n" +
    "# STATS_DB_MAX_HISTORY_DAYS: (default 7) days of local stats history kept\n" +
    "# STATS_DB_INTERVAL_SECONDS: (default 30) seconds between local stats samples\n" +
    "# --- services ---\n" +
    "# CPU_SERVICE_NAME: service the dashboard controls as the CPU miner\n" +
    "# GPU_SERVICE_NAME: service the dashboard controls as the GPU miner\n" +
    "# AUX_SERVICE_NAME: service the dashboard controls as the AUX miner\n" +
    "# WATCHDOG_SERVICE_NAME: service the dashboard controls as the watchdog\n" +
    "# --- custom miners ---\n" +
    "# CUSTOM_MINER_BIN_GPU: custom miner binary for the GPU slot\n" +
    "# CUSTOM_MINER_BIN_CPU: custom miner binary for the CPU slot\n" +
    "# CUSTOM_MINER_BIN_AUX: custom miner binary for the AUX slot\n" +
    "# --- per-miner api / binary / log ---\n" +
    "# KERYX_MINER_BIN: keryx-miner binary path\n" +
    "# KERYX_MINER_API_HOST: keryx-miner stats api host (must match its --api-bind)\n" +
    "# KERYX_MINER_API_PORT: keryx-miner stats api port\n" +
    "# KERYX_MINER_SUPR_BIN: keryx-miner-supr binary path\n" +
    "# KERYX_MINER_SUPR_API_HOST: keryx-miner-supr stats api host (must match its --api-bind)\n" +
    "# KERYX_MINER_SUPR_API_PORT: keryx-miner-supr stats api port\n" +
    "# KERYXD_BIN: keryxd binary path\n" +
    "# KERYXD_LOG_PATH: keryxd log file path\n" +
    "# KERYXD_LOG_STYLE: keryxd log style (blocks counts \"Accepted N blocks\")\n" +
    "# <NAME>_BIN / _API_HOST / _API_PORT / _LOG_PATH / _LOG_STYLE: any other custom miner, NAME = miner name as A-Z0-9_\n" +
    "# ===== END USER FLAG DESCRIPTION =====\n";
let pendingLogsFetchRig = null;
let lastSyncedLogsRig = null;
let logsAutoRefreshTimer = null;
let logsRawText = "";
const LOGS_TYPE_LABELS = {
    "cpu.log": "CPU log",
    "gpu.log": "GPU log",
    "aux.log": "AUX log",
    "cpu.svclog": "CPU service log",
    "gpu.svclog": "GPU service log",
    "aux.svclog": "AUX service log",
    "cpu.api": "CPU API call",
    "gpu.api": "GPU API call",
    "aux.api": "AUX API call",
    "cpu.conf": "CPU rig conf",
    "cpu.svc": "CPU service file",
    "gpu.conf": "GPU rig conf",
    "gpu.svc": "GPU service file",
    "aux.conf": "AUX rig conf",
    "aux.svc": "AUX service file",
    "mc.conf": "Miner-control conf",
    "agent.conf": "Agent conf",
    "agent.svclog": "Agent log",
    "watchdog.conf": "Watchdog conf",
    "watchdog.svclog": "Watchdog log",
    "fancurve.conf": "Fan curve conf",
    "fancurve.svclog": "Fan curve log",
    "oc.conf": "Overclock script",
    "gpureset.conf": "GPU reset script",
    "sys.nvidiasmi": "nvidia-smi",
    "sys.rocmsmi": "rocm-smi",
    "sys.df": "Disk usage (df -h)",
    "sys.top": "Processes (ps, by CPU)",
};
const LOGS_TYPES_WITHOUT_LINES = new Set(["cpu.api", "gpu.api", "aux.api", "cpu.conf", "gpu.conf", "aux.conf", "cpu.svc", "gpu.svc", "aux.svc", "agent.conf", "mc.conf", "watchdog.conf", "fancurve.conf", "oc.conf", "gpureset.conf", "sys.nvidiasmi", "sys.rocmsmi", "sys.df"]);
const LOGS_TYPES_PRESERVE_SCROLL = new Set(["sys.top"]);
const LOGS_COMMAND_BUILDERS = {
    "cpu.log": (n) => `tail -n ${n} /run/rigcontrol/cpu_miner.log`,
    "gpu.log": (n) => `tail -n ${n} /run/rigcontrol/gpu_miner.log`,
    "aux.log": (n) => `tail -n ${n} /run/rigcontrol/aux_miner.log`,
    "cpu.svclog": (n) => `journalctl -u ${svcRef("cpu")} -n ${n} --no-pager`,
    "gpu.svclog": (n) => `journalctl -u ${svcRef("gpu")} -n ${n} --no-pager`,
    "aux.svclog": (n) => `journalctl -u ${svcRef("aux")} -n ${n} --no-pager`,
    "cpu.api": () => "cpu.api",
    "gpu.api": () => "gpu.api",
    "aux.api": () => "aux.api",
    "cpu.conf": () => "cat /etc/rigcontrol/rig-cpu.json",
    "gpu.conf": () => "cat /etc/rigcontrol/rig-gpu.json",
    "aux.conf": () => "cat /etc/rigcontrol/rig-aux.json",
    "cpu.svc": () => "cat /etc/systemd/system/" + svcUnit("cpu"),
    "gpu.svc": () => "cat /etc/systemd/system/" + svcUnit("gpu"),
    "aux.svc": () => "cat /etc/systemd/system/" + svcUnit("aux"),
    "mc.conf": () => "cat /etc/rigcontrol/miner-control.conf",
    "agent.conf": () => "cat /etc/rigcontrol/rigcontrol-agent.conf",
    "agent.svclog": (n) => `journalctl -u rigcontrol-agent.service -n ${n} --no-pager`,
    "watchdog.conf": () => "cat /etc/rigcontrol/rigcontrol-watchdog.conf",
    "watchdog.svclog": (n) => `journalctl -u "\${WATCHDOG_SERVICE_NAME:-rigcontrol_watchdog.service}" -n ${n} --no-pager`,
    "fancurve.conf": () => "cat /etc/systemd/system/fan-curve.service",
    "fancurve.svclog": (n) => `journalctl -u fan-curve.service -n ${n} --no-pager`,
    "oc.conf": () => "cat /usr/local/bin/gpu_apply_ocs.sh",
    "gpureset.conf": () => "cat /usr/local/bin/gpu_reset_poststop.sh",
    "sys.nvidiasmi": () => "nvidia-smi",
    "sys.rocmsmi": () => "rocm-smi",
    "sys.df": () => "df -h",
    "sys.top": (n) => `ps -eo pid,user,pri,ni,vsz,rss,stat,pcpu,pmem,time,args --sort=-pcpu | head -n ${n}`,
};
const CONF_EDIT_TYPES = {
    "agent.conf": {
        dir: () => TEMPLATES_CONFIG.agentconf.conf_dir,
        path: () => TEMPLATES_CONFIG.agentconf.conf_path,
        restartCmd: () => TEMPLATES_CONFIG.agentconf.restart_command,
        isAgent: true,
    },
    "cpu.conf": {
        dir: () => "/etc/rigcontrol",
        path: () => "/etc/rigcontrol/rig-cpu.json",
        restartCmd: () => "sudo systemctl restart " + svcRef("cpu"),
    },
    "gpu.conf": {
        dir: () => "/etc/rigcontrol",
        path: () => "/etc/rigcontrol/rig-gpu.json",
        restartCmd: () => "sudo systemctl restart " + svcRef("gpu"),
    },
    "aux.conf": {
        dir: () => "/etc/rigcontrol",
        path: () => "/etc/rigcontrol/rig-aux.json",
        restartCmd: () => "sudo systemctl restart " + svcRef("aux"),
    },
    "cpu.svc": {
        dir: () => "/etc/systemd/system",
        path: () => "/etc/systemd/system/" + svcUnit("cpu"),
        reloadCmd: () => "sudo systemctl daemon-reload",
        restartCmd: () => "sudo systemctl restart " + svcRef("cpu"),
    },
    "gpu.svc": {
        dir: () => "/etc/systemd/system",
        path: () => "/etc/systemd/system/" + svcUnit("gpu"),
        reloadCmd: () => "sudo systemctl daemon-reload",
        restartCmd: () => "sudo systemctl restart " + svcRef("gpu"),
    },
    "aux.svc": {
        dir: () => "/etc/systemd/system",
        path: () => "/etc/systemd/system/" + svcUnit("aux"),
        reloadCmd: () => "sudo systemctl daemon-reload",
        restartCmd: () => "sudo systemctl restart " + svcRef("aux"),
    },
    "mc.conf": {
        dir: () => "/etc/rigcontrol",
        path: () => "/etc/rigcontrol/miner-control.conf",
    },
    "watchdog.conf": {
        dir: () => TEMPLATES_CONFIG.watchdog.conf_dir,
        path: () => TEMPLATES_CONFIG.watchdog.conf_path,
        restartCmd: () => "sudo systemctl restart \"${WATCHDOG_SERVICE_NAME:-rigcontrol_watchdog.service}\"",
    },
    "fancurve.conf": {
        dir: () => "/etc/systemd/system",
        path: () => "/etc/systemd/system/fan-curve.service",
        reloadCmd: () => "sudo systemctl daemon-reload",
        restartCmd: () => "sudo systemctl restart fan-curve.service",
    },
    "oc.conf": {
        dir: () => "/usr/local/bin",
        path: () => "/usr/local/bin/gpu_apply_ocs.sh",
        postCmd: () => "sudo chmod +x /usr/local/bin/gpu_apply_ocs.sh",
    },
    "gpureset.conf": {
        dir: () => "/usr/local/bin",
        path: () => "/usr/local/bin/gpu_reset_poststop.sh",
        postCmd: () => "sudo chmod +x /usr/local/bin/gpu_reset_poststop.sh",
    },
};
const DEFAULT_QUICK_ACTIONS = { a: "", b: "", c: "" };
let quickActionsConfig = { ...DEFAULT_QUICK_ACTIONS };
const RANGE_DEFS = [
    { id: "temp", label: "CPU / GPU core temp", unit: "\u00b0C", thresholds: [60, 65, 75], bands: ["good", "warm", "orange", "hot"], min: 0 },
    { id: "memtemp", label: "GPU memory temp", unit: "\u00b0C", thresholds: [95, 100, 105], bands: ["good", "warm", "orange", "hot"], min: 0 },
    { id: "fan", label: "Fan speed", unit: "%", thresholds: [50, 70, 80], bands: ["good", "warm", "orange", "hot"], min: 0 },
    { id: "power", label: "Power / limit (draw as % of limit)", unit: "%", thresholds: [60, 70, 85], bands: ["good", "warm", "orange", "hot"], min: 0 },
    { id: "reject", label: "Rejected shares (% of all shares)", unit: "%", thresholds: [1, 2, 3], bands: ["good", "warm", "orange", "hot"], min: 0 },
    { id: "uptime", label: "Uptime (hours)", unit: "h", thresholds: [4, 24, 168, 720], bands: ["uptime-fresh", "uptime-good", "uptime-stable", "uptime-long", "uptime-legacy"], min: 0 },
];
let rangeOverridesCache = null;
function invalidateRangeCache() { rangeOverridesCache = null; }
function rangeKey(id, i) { return `rng-${id}-${i}`; }
function rejectShareClass(pctRej) {
    const [rw, ro, rh] = getRangeThresholds("reject");
    if (pctRej < rw) return "shares-good";
    if (pctRej < ro) return "shares-warning";
    if (pctRej < rh) return "shares-orange";
    return "shares-bad";
}
function getRangeThresholds(id) {
    const def = RANGE_DEFS.find((d) => d.id === id);
    if (!def) return [];
    if (!rangeOverridesCache) {
        try { rangeOverridesCache = JSON.parse(localStorage.getItem("rigcontrol_color_scheme") || "{}") || {}; } catch (e) { rangeOverridesCache = {}; }
    }
    return def.thresholds.map((dflt, i) => {
        const v = Number(rangeOverridesCache[rangeKey(id, i)]);
        return Number.isFinite(v) ? v : dflt;
    });
}
function fmtDifficulty(v) {
    const n = Number(v);
    if (!isFinite(n) || n < 1e6) return n.toLocaleString();
    const units = ["K", "M", "G", "T", "P", "E"];
    let i = -1;
    let x = n;
    while (x >= 1000 && i < units.length - 1) { x /= 1000; i++; }
    return `${Number(x.toPrecision(4))}${units[i]}`;
}
const DataHelper = {
    getCpuTemp: (data) => {
        return data.cpu_temp !== null ? Number(data.cpu_temp) : null;
    },
    getCpuUsage: (data) => {
        return data.cpu_usage !== undefined ? data.cpu_usage : "--";
    },
    getLoad: (data, interval = "1m") => {
        return data.load?.[interval] ?? "--";
    },
    getMemory: (data) => {
        if (data.memory?.total_mb && data.memory.used_mb !== undefined) {
            return {
                used_gb: (data.memory.used_mb / 1024).toFixed(1),
                total_gb: (data.memory.total_mb / 1024).toFixed(1),
                string: `${(data.memory.used_mb / 1024).toFixed(1)} / ${(data.memory.total_mb / 1024).toFixed(1)}`,
                percent: data.memory.percent || 0
            };
        }
        return { used_gb: "--", total_gb: "--", string: "--", percent: 0 };
    },
    getSystemUptime: (data) => {
        return data.system_uptime_seconds || 0;
    },
    getFormattedSystemUptime: (seconds) => {
        if (!seconds) {
            return {
                value: "--",
                class: "uptime-unknown",
                seconds: 0
            };
        }
        if (seconds < 60) {
            return {
                value: "0m",
                class: "uptime-unknown",
                seconds: seconds
            };
        }
        const days = Math.floor(seconds / 86400);
        const hours = Math.floor((seconds % 86400) / 3600);
        const minutes = Math.floor((seconds % 3600) / 60);
        let value;
        if (days > 0) {
            if (hours > 0) {
                value = `${days}d ${hours}h`;
            } else {
                value = `${days}d`;
            }
        } else if (hours > 0) {
            if (minutes > 0) {
                value = `${hours}h ${minutes}m`;
            } else {
                value = `${hours}h`;
            }
        } else {
            value = `${minutes}m`;
        }
        let className = "uptime-unknown";
        if (seconds > 0) {
            const hoursValue = seconds / 3600;
            const daysValue = seconds / 86400;
            const ut = getRangeThresholds("uptime");
            if (hoursValue < ut[0]) className = "uptime-fresh";
            else if (hoursValue < ut[1]) className = "uptime-good";
            else if (hoursValue < ut[2]) className = "uptime-stable";
            else if (hoursValue < ut[3]) className = "uptime-long";
            else className = "uptime-legacy";
        }
        return {
            value,
            class: className,
            seconds: seconds
        };
    },
    getGpus: (data) => {
        return Array.isArray(data.gpus) ? data.gpus : [];
    },
    getGpuCount: (data) => {
        return typeof data.gpu_count === "number" ? data.gpu_count : DataHelper.getGpus(data).length;
    },
    getAllGpus: (data) => {
        const systemGpus = DataHelper.getGpus(data);
        const minerGpus = [];
        DataHelper.getActiveMiners(data).forEach(miner => {
            if (miner.data.gpus && Array.isArray(miner.data.gpus)) {
                miner.data.gpus.forEach(gpu => {
                    minerGpus.push({
                        ...gpu,
                        source: miner.name,
                        minerKey: miner.key
                    });
                });
            }
        });
        return [...systemGpus, ...minerGpus];
    },
    getGpuHashrateMap: (data) => {
        const map = {};
        DataHelper.getActiveMiners(data).forEach(miner => {
            const minerGpus = miner.data && miner.data.gpus;
            if (Array.isArray(minerGpus)) {
                minerGpus.forEach((gpu, i) => {
                    const idx = gpu.index ?? gpu.id ?? gpu.gpu_id ?? i;
                    const hr = gpu.hashrate_hs;
                    if (typeof hr === "number" && hr > 0) {
                        map[idx] = (map[idx] || 0) + hr;
                    }
                });
            }
        });
        return map;
    },
    getGpuAlgoHashrateMap: (data) => {
        const map = {};
        DataHelper.getActiveMiners(data).forEach(miner => {
            const minerGpus = miner.data && miner.data.gpus;
            if (Array.isArray(minerGpus)) {
                minerGpus.forEach((gpu, i) => {
                    const idx = gpu.index ?? gpu.id ?? gpu.gpu_id ?? i;
                    const ah = gpu.algo_hashrates;
                    if (ah && typeof ah === "object") {
                        Object.entries(ah).forEach(([algo, hs]) => {
                            if (typeof hs === "number" && hs > 0) {
                                if (!map[idx]) map[idx] = {};
                                map[idx][algo] = (map[idx][algo] || 0) + hs;
                            }
                        });
                    }
                });
            }
        });
        return map;
    },
    getGpuPowerMap: (data) => {
        const map = {};
        DataHelper.getActiveMiners(data).forEach(miner => {
            const minerGpus = miner.data && miner.data.gpus;
            if (Array.isArray(minerGpus)) {
                minerGpus.forEach((gpu, i) => {
                    const idx = gpu.index ?? gpu.id ?? gpu.gpu_id ?? i;
                    const p = DataHelper.getGpuPowerNumber(gpu);
                    if (p > 0) {
                        map[idx] = (map[idx] || 0) + p;
                    }
                });
            }
        });
        return map;
    },
    getGpuAcceptedSharesMap: (data) => {
        const map = {};
        DataHelper.getActiveMiners(data).forEach(miner => {
            const minerGpus = miner.data && miner.data.gpus;
            if (Array.isArray(minerGpus)) {
                minerGpus.forEach((gpu, i) => {
                    const idx = gpu.index ?? gpu.id ?? gpu.gpu_id ?? i;
                    const shares = gpu.accepted_shares;
                    if (typeof shares === "number") {
                        map[idx] = (map[idx] || 0) + shares;
                    }
                });
            }
        });
        return map;
    },
    getGpuRejectedSharesMap: (data) => {
        const map = {};
        DataHelper.getActiveMiners(data).forEach(miner => {
            const minerGpus = miner.data && miner.data.gpus;
            if (Array.isArray(minerGpus)) {
                minerGpus.forEach((gpu, i) => {
                    const idx = gpu.index ?? gpu.id ?? gpu.gpu_id ?? i;
                    const shares = gpu.rejected_shares;
                    if (typeof shares === "number") {
                        map[idx] = (map[idx] || 0) + shares;
                    }
                });
            }
        });
        return map;
    },
    getPrimaryGpu: (data) => {
        const gpus = DataHelper.getAllGpus(data);
        return gpus[0] || {};
    },
    gpuVal: (v) => (v === -1 || v === "-1") ? undefined : v,
    getGpuTemp: (gpu) => {
        const t = DataHelper.gpuVal(gpu.temp);
        return (t !== undefined && t !== null) ? Number(t) : DataHelper.gpuVal(gpu.temperature) || null;
    },
    getGpuMemTemp: (gpu) => {
        const t = DataHelper.gpuVal(gpu.mem_temp);
        if (t !== undefined && t !== null) return Number(t);
        return DataHelper.gpuVal(gpu.memory_temperature) ?? null;
    },
    getGpuUtil: (gpu) => {
        return DataHelper.gpuVal(gpu.util) ?? DataHelper.gpuVal(gpu.utilization) ?? "--";
    },
    getGpuMemUtil: (gpu) => {
        return DataHelper.gpuVal(gpu.mem_util) ?? DataHelper.gpuVal(gpu.memory_utilization) ?? "--";
    },
    getGpuFan: (gpu) => {
        return DataHelper.gpuVal(gpu.fan_percent) ?? DataHelper.gpuVal(gpu.fan_speed) ?? "--";
    },
    getGpuCoreClock: (gpu) => {
        return DataHelper.gpuVal(gpu.sm_clock) ?? DataHelper.gpuVal(gpu.core_clock) ?? "--";
    },
    getGpuCoreOffset: (gpu) => {
        const v = gpu.coreoffset;
        return (v === undefined || v === null || !Number.isFinite(Number(v))) ? null : Number(v);
    },
    formatCoreOffset: (v) => (v === null || v === undefined) ? "--" : (v > 0 ? `+${v}` : String(v)),
    getGpuMemClock: (gpu) => {
        return DataHelper.gpuVal(gpu.mem_clock) ?? DataHelper.gpuVal(gpu.memory_clock) ?? "--";
    },
    getGpuVram: (gpu) => {
        if (gpu.vram_used === -1 || gpu.vram_total === -1) {
            return { used_gb: "--", total_gb: "--", percent: 0, string: "--" };
        }
        if (gpu.vram_used != null && gpu.vram_total != null) {
            return {
                used_gb: (gpu.vram_used / 1024).toFixed(1),
                total_gb: (gpu.vram_total / 1024).toFixed(1),
                percent: (gpu.vram_used / gpu.vram_total * 100).toFixed(1),
                string: `${(gpu.vram_used / 1024).toFixed(1)} / ${(gpu.vram_total / 1024).toFixed(1)}`
            };
        }
        return { used_gb: "--", total_gb: "--", percent: 0, string: "--" };
    },
    getGpuDriverVersion: (gpu) => {
        return gpu.driver_version || "--";
    },
    getNvidiaDriverVersion: (data) => {
        const gpus = DataHelper.getAllGpus(data);
        if (gpus.length > 0 && gpus[0].driver_version) {
            return gpus[0].driver_version;
        }
        return "--";
    },
    getGpuName: (gpu) => {
        return gpu.name || "Unknown GPU";
    },
    getGpuVendor: (gpu) => {
        return gpu.board_partner || gpu.vendor || "--";
    },
    getGpuPower: (gpu) => {
        const power =
            gpu.power_watts !== undefined ? gpu.power_watts :
            gpu.power_usage !== undefined ? gpu.power_usage :
            gpu.power !== undefined ? gpu.power :
            gpu.Power !== undefined ? gpu.Power :
            (gpu.power_consumption && gpu.power_consumption.watt !== undefined) ? gpu.power_consumption.watt :
            null;
        if (power === -1) return "--";
        if (power !== null && typeof power === 'number' && !isNaN(power)) {
            const lim = gpu.power_limit;
            if (typeof lim === 'number' && !isNaN(lim) && lim > 0) {
                return `${Math.round(power)}/${Math.round(lim)}`;
            }
            return power.toFixed(1);
        }
        return "--";
    },
    getGpuPowerNumber: (gpu) => {
        const power =
            gpu.power_watts !== undefined ? gpu.power_watts :
            gpu.power_usage !== undefined ? gpu.power_usage :
            gpu.power !== undefined ? gpu.power :
            gpu.Power !== undefined ? gpu.Power :
            (gpu.power_consumption && gpu.power_consumption.watt !== undefined) ? gpu.power_consumption.watt :
            0;
        return typeof power === 'number' && !isNaN(power) ? power : 0;
    },
    getTotalGpuPower: (data) => {
        const systemGpus = DataHelper.getGpus(data);
        const minerPowerMap = DataHelper.getGpuPowerMap(data);
        const usedIndices = new Set();
        let total = 0;
        systemGpus.forEach((gpu, i) => {
            const idx = gpu.index ?? i;
            usedIndices.add(idx);
            const sysPower = DataHelper.getGpuPowerNumber(gpu);
            total += sysPower > 0 ? sysPower : (minerPowerMap[idx] || 0);
        });
        Object.keys(minerPowerMap).forEach(idxKey => {
            const idx = Number.isNaN(Number(idxKey)) ? idxKey : Number(idxKey);
            if (!usedIndices.has(idx)) {
                total += minerPowerMap[idx];
            }
        });
        return total;
    },
    getGpuAggregate: (data) => {
        const gpus = DataHelper.getGpus(data);
        const totalPower = DataHelper.getTotalGpuPower(data);
        if (gpus.length === 0) {
            return {
                count: 0, temp: null, memTemp: null, util: "--", power: totalPower, powerLimit: 0, fan: "--",
                coreClock: "--", coreOffset: "--", memClock: "--",
                vram: { used_gb: "--", total_gb: "--", percent: 0, string: "--" }
            };
        }
        const numOrNull = (v) => {
            if (v === null || v === undefined) return null;
            const n = Number(v);
            return Number.isFinite(n) ? n : null;
        };
        const maxOf = (values) => {
            const nums = values.map(numOrNull).filter(v => v !== null);
            return nums.length ? Math.max(...nums) : null;
        };
        const temp = maxOf(gpus.map(gpu => DataHelper.getGpuTemp(gpu)));
        const memTemp = maxOf(gpus.map(gpu => DataHelper.getGpuMemTemp(gpu)));
        const util = maxOf(gpus.map(gpu => DataHelper.getGpuUtil(gpu)));
        const fan = maxOf(gpus.map(gpu => DataHelper.getGpuFan(gpu)));
        const coreClock = maxOf(gpus.map(gpu => DataHelper.getGpuCoreClock(gpu)));
        const memClock = maxOf(gpus.map(gpu => DataHelper.getGpuMemClock(gpu)));
        const coreOffsets = [...new Set(gpus.map(gpu => DataHelper.getGpuCoreOffset(gpu)).filter(v => v !== null))];
        const coreOffset = coreOffsets.length ? coreOffsets.map(v => DataHelper.formatCoreOffset(v)).join("/") : "--";
        let vram = DataHelper.getGpuVram(gpus[0]);
        let bestUsed = numOrNull(vram.used_gb);
        for (let i = 1; i < gpus.length; i++) {
            const v = DataHelper.getGpuVram(gpus[i]);
            const used = numOrNull(v.used_gb);
            if (used !== null && (bestUsed === null || used > bestUsed)) {
                vram = v;
                bestUsed = used;
            }
        }
        return {
            count: gpus.length,
            temp,
            memTemp,
            util: util !== null ? util : "--",
            power: totalPower,
            powerLimit: gpus.reduce((a, gpu) => a + ((typeof gpu.power_limit === "number" && gpu.power_limit > 0) ? gpu.power_limit : 0), 0),
            fan: fan !== null ? fan : "--",
            coreClock: coreClock !== null ? coreClock : "--",
            coreOffset,
            memClock: memClock !== null ? memClock : "--",
            vram
        };
    },
    getServiceStatus: (data, service) => {
        const serviceData = data[service];
        return {
            state: serviceData?.state || "unknown",
            isActive: serviceData?.state === "active",
            uptime: serviceData?.uptime || 0,
            name: serviceData?.service || "",
            wdMode: serviceData?.wd_mode || "",
            wdNote: serviceData?.wd_note || ""
        };
    },
    getDockerContainers: (data) => {
        return Array.isArray(data.docker) ? data.docker : [];
    },
    MINER_NAMES: {
        "miner_bzminer": "BzMiner",
        "miner_xmrig": "XMRig",
        "miner_rabid_miner_cpu": "rabid-miner-cpu",
        "miner_rigel": "Rigel",
        "miner_lolminer": "lolMiner",
        "miner_srbminer": "SRBMiner",
        "miner_wildrig": "WildRig",
        "miner_wildrig_ng": "WildRig-NG",
        "miner_onezerominer": "OneZeroMiner",
        "miner_gminer": "GMiner",
        "miner_teamredminer": "TeamRedMiner",
        "miner_trex": "T-Rex",
		"miner_peakminer": "PeakMiner"
    },
    isCpuMinerKey: (minerKey) => minerKey === "miner_xmrig" || minerKey === "miner_rabid_miner_cpu",
    getMinerDisplayName: (minerKey, minerData) => {
        if (DataHelper.MINER_NAMES[minerKey]) {
            return DataHelper.MINER_NAMES[minerKey];
        }
        if (minerData && typeof minerData.miner === "string" && minerData.miner.trim()) {
            return minerData.miner;
        }
        return minerKey.replace('miner_', '');
    },
    getMiner: (data, minerKey) => {
        return data[minerKey] || null;
    },
    isMinerActive: (data, minerKey) => {
        const miner = DataHelper.getMiner(data, minerKey);
        return miner && miner.status === "ok" && miner.algorithms && miner.algorithms.length > 0;
    },
    getActiveMiners: (data) => {
        if (!data || typeof data !== "object") return [];
        return Object.keys(data)
            .filter(key => key.startsWith("miner_") && DataHelper.isMinerActive(data, key))
            .map(key => {
                const minerData = DataHelper.getMiner(data, key);
                return {
                    key: key,
                    name: DataHelper.getMinerDisplayName(key, minerData),
                    data: minerData
                };
            });
    },
    getMinerAlgorithms: (data, minerKey) => {
        const miner = DataHelper.getMiner(data, minerKey);
        if (!miner || miner.status !== "ok") return [];
        return miner.algorithms || [];
    },
    getAllAlgorithms: (data) => {
        const algorithms = [];
        const activeMiners = DataHelper.getActiveMiners(data);
        activeMiners.forEach(miner => {
            if (miner.data.algorithms) {
                miner.data.algorithms.forEach(algo => {
                    algorithms.push({
                        ...algo,
                        minerKey: miner.key,
                        minerName: miner.name,
                        minerUptime: miner.data.uptime_s,
                        minerVersion: miner.data.miner_version,
                        cudaDriver: miner.data.cuda_driver || miner.data.cuda_driver_version,
                        rigName: miner.data.rig_name || miner.data.worker_id || data.rig,
                        gpuCount: miner.data.gpus ? miner.data.gpus.length : 0
                    });
                });
            }
        });
        return algorithms;
    },
    getAlgorithmName: (algo) => {
        return algo.algorithm || "--";
    },
    getHashrateHS: (algo) => {
        return algo.hashrate_hs || 0;
    },
    getCpuHashrateHS: (algo) => {
        return algo.cpu_hashrate_hs || 0;
    },
    getGpuHashrateHS: (algo) => {
        return algo.gpu_hashrate_hs || 0;
    },
    getTotalHashrateHS: (algo) => {
        const baseHashrate = DataHelper.getHashrateHS(algo);
        if (baseHashrate > 0) return baseHashrate;
        const cpuHashrate = DataHelper.getCpuHashrateHS(algo);
        const gpuHashrate = DataHelper.getGpuHashrateHS(algo);
        return cpuHashrate + gpuHashrate;
    },
    getAcceptedShares: (algo) => {
        return algo.accepted_shares || 0;
    },
    getRejectedShares: (algo) => {
        return algo.rejected_shares || 0;
    },
    getInvalidShares: (algo) => {
        return algo.invalid_shares || algo.error_shares || 0;
    },
    getStaleShares: (algo) => {
        return algo.stale_shares || 0;
    },
    getHardwareErrors: (algo) => {
        return algo.hardware_errors || 0;
    },
    getUtility: (algo) => {
        return algo.utility || null;
    },
    getPool: (algo) => {
        return algo.pool || "";
    },
    getPoolUrl: (algo) => {
        return algo.pool_url || algo.server || "";
    },
    getPoolStatus: (algo) => {
        return algo.pool_status || "unknown";
    },
    getPoolLatency: (algo) => {
        return algo.pool_latency_ms || null;
    },
    getWorkers: (algo) => {
        return algo.workers;
    },
    getCpuWorkers: (algo) => {
        return algo.cpu_workers;
    },
    getGpuWorkers: (algo) => {
        return algo.gpu_workers;
    },
    getPoolHashrateHS: (algo) => {
        return algo.pool_hashrate_hs || 0;
    },
    getCpuThreads: (algo) => {
        return algo.cpu_threads || 0;
    },
    getThreadHashrates: (algo) => {
        return algo.thread_hashrates || {};
    },
    getDifficulty: (algo) => {
        return algo.difficulty || 0;
    },
    getMiningType: (algo) => {
        return algo.mining_type || (algo.cpu_hashrate_hs > 0 ? "CPU" : "GPU");
    },
    getMinerVersion: (minerData) => {
        return minerData?.miner_version || "--";
    },
    getMinerVersionByKey: (data, minerKey) => {
        const miner = DataHelper.getMiner(data, minerKey);
        return DataHelper.getMinerVersion(miner);
    },
    getCudaDriverVersion: (minerData) => {
        return minerData?.cuda_driver_version || minerData?.cuda_driver || "--";
    },
    getMinerRigName: (minerData) => {
        return minerData?.rig_name || "--";
    },
    getMinerTotalDevices: (minerData) => {
        return minerData?.total_devices || 0;
    },
    getMinerUptime: (minerData) => {
        return minerData?.uptime_s || 0;
    },
    getTotalHashrateAllMiners: (data) => {
        return DataHelper.getAllAlgorithms(data).reduce((total, algo) => {
            return total + DataHelper.getTotalHashrateHS(algo);
        }, 0);
    },
    getHashrateByAlgorithm: (data) => {
        const algoMap = {};
        DataHelper.getAllAlgorithms(data).forEach(algo => {
            const algoName = DataHelper.getAlgorithmName(algo);
            const hashrate = DataHelper.getTotalHashrateHS(algo);
            if (!algoMap[algoName]) {
                algoMap[algoName] = {
                    totalHashrate: 0,
                    miners: [],
                    pools: new Set(),
                    perThreadData: [],
                    totalAccepted: 0,
                    totalRejected: 0
                };
            }
            algoMap[algoName].totalHashrate += hashrate;
            algoMap[algoName].totalAccepted += DataHelper.getAcceptedShares(algo);
            algoMap[algoName].totalRejected += DataHelper.getRejectedShares(algo);
            if (algo.pool) {
                algoMap[algoName].pools.add(algo.pool);
            }
            const minerName = algo.minerName;
            const minerVersion = algo.minerVersion || "--";
            const poolName = algo.pool || "Unknown Pool";
            if (algo.minerKey === "miner_srbminer") {
                const cpuHashrate = DataHelper.getCpuHashrateHS(algo);
                const gpuHashrate = DataHelper.getGpuHashrateHS(algo);
                if (cpuHashrate > 0) {
                    algoMap[algoName].miners.push(`CPU ${fmtRateHs(cpuHashrate, "")} ${minerName} v${minerVersion} (${poolName})`);
                    const threadHashrates = DataHelper.getThreadHashrates(algo);
                    Object.entries(threadHashrates).forEach(([threadName, threadRate]) => {
                        algoMap[algoName].perThreadData.push({
                            thread: threadName,
                            hashrate: threadRate,
                            type: "CPU",
                            miner: minerName,
                            pool: poolName
                        });
                    });
                }
                if (gpuHashrate > 0) {
                    algoMap[algoName].miners.push(`GPU ${fmtRateHs(gpuHashrate, "")} ${minerName} v${minerVersion} (${poolName})`);
                }
            } else {
                const displayText = `${fmtRateHs(hashrate, "")} ${minerName} v${minerVersion} (${poolName})`;
                algoMap[algoName].miners.push(displayText);
                const threadHashrates = DataHelper.getThreadHashrates(algo);
                Object.entries(threadHashrates).forEach(([threadName, threadRate]) => {
                    algoMap[algoName].perThreadData.push({
                        thread: threadName,
                        hashrate: threadRate,
                        type: DataHelper.isCpuMinerKey(algo.minerKey) ? "CPU" : "GPU",
                        miner: minerName,
                        pool: poolName
                    });
                });
            }
        });
        Object.keys(algoMap).forEach(algoName => {
            algoMap[algoName].pools = Array.from(algoMap[algoName].pools);
        });
        return algoMap;
    },
    getMinerSummary: (data) => {
        const summary = [];
        DataHelper.getActiveMiners(data).forEach(miner => {
            const minerData = miner.data;
            const algorithms = DataHelper.getMinerAlgorithms(data, miner.key);
            algorithms.forEach(algo => {
                const totalHashrate = DataHelper.getTotalHashrateHS(algo);
                const pool = DataHelper.getPool(algo);
                const accepted = DataHelper.getAcceptedShares(algo) || 0;
                const rejected = DataHelper.getRejectedShares(algo) || 0;
                const invalid = DataHelper.getInvalidShares(algo) || 0;
                const stale = DataHelper.getStaleShares(algo) || 0;
                const difficulty = DataHelper.getDifficulty(algo) || 0;
                const miningType = DataHelper.getMiningType(algo);
                summary.push({
                    miner: miner.name,
                    version: DataHelper.getMinerVersion(minerData),
                    algorithm: DataHelper.getAlgorithmName(algo),
                    hashrate: totalHashrate,
                    formattedHashrate: fmtRateHs(totalHashrate, ""),
                    pool: pool,
                    accepted: accepted,
                    rejected: rejected,
                    invalid: invalid,
                    stale: stale,
                    totalShares: accepted + rejected + invalid + stale,
                    uptime: minerData.uptime_s || 0,
                    threadCount: DataHelper.getCpuThreads(algo) || Object.keys(DataHelper.getThreadHashrates(algo)).length,
                    cudaDriver: DataHelper.getCudaDriverVersion(minerData),
                    rigName: minerData.rig_name || data.rig,
                    miningType: miningType,
                    difficulty: difficulty,
                    poolStatus: DataHelper.getPoolStatus(algo),
                    poolLatency: DataHelper.getPoolLatency(algo)
                });
            });
        });
        return summary;
    },
    getMiningStats: (data) => {
        const algorithms = DataHelper.getAllAlgorithms(data);
        const stats = {
            totalHashrate: 0,
            totalAccepted: 0,
            totalRejected: 0,
            totalInvalid: 0,
            totalStale: 0,
            activeMiners: 0,
            activeAlgorithms: new Set(),
            activePools: new Set(),
            totalPower: 0,
            minerCounts: {}
        };
        algorithms.forEach(algo => {
            stats.totalHashrate += DataHelper.getTotalHashrateHS(algo);
            stats.totalAccepted += DataHelper.getAcceptedShares(algo);
            stats.totalRejected += DataHelper.getRejectedShares(algo);
            stats.totalInvalid += DataHelper.getInvalidShares(algo);
            stats.totalStale += DataHelper.getStaleShares(algo);
            stats.activeAlgorithms.add(DataHelper.getAlgorithmName(algo));
            if (algo.pool) stats.activePools.add(algo.pool);
            const minerName = algo.minerName;
            stats.minerCounts[minerName] = (stats.minerCounts[minerName] || 0) + 1;
        });
        stats.activeMiners = DataHelper.getActiveMiners(data).length;
        stats.activeAlgorithms = Array.from(stats.activeAlgorithms);
        stats.activePools = Array.from(stats.activePools);
        stats.totalPower = DataHelper.getTotalGpuPower(data);
        const totalShares = stats.totalAccepted + stats.totalRejected + stats.totalInvalid;
        stats.rejectionRate = totalShares > 0 ? ((stats.totalRejected + stats.totalInvalid) / totalShares) * 100 : 0;
        return stats;
    },
    getCpuThreadAnalysis: (data) => {
        const analysis = [];
        const algorithms = DataHelper.getAllAlgorithms(data);
        algorithms.forEach(algo => {
            const threadHashrates = DataHelper.getThreadHashrates(algo);
            if (Object.keys(threadHashrates).length > 0) {
                Object.entries(threadHashrates).forEach(([threadName, threadRate]) => {
                    analysis.push({
                        algorithm: DataHelper.getAlgorithmName(algo),
                        miner: algo.minerName,
                        thread: threadName,
                        hashrate: threadRate,
                        formatted: fmtRateHs(threadRate, ""),
                        pool: algo.pool || "",
                        miningType: DataHelper.getMiningType(algo)
                    });
                });
            } else if (DataHelper.getCpuThreads(algo) > 0) {
                analysis.push({
                    algorithm: DataHelper.getAlgorithmName(algo),
                    miner: algo.minerName,
                    thread: `${DataHelper.getCpuThreads(algo)} threads`,
                    hashrate: DataHelper.getTotalHashrateHS(algo),
                    formatted: fmtRateHs(DataHelper.getTotalHashrateHS(algo), ""),
                    pool: algo.pool || "",
                    miningType: DataHelper.getMiningType(algo)
                });
            }
        });
        return analysis;
    },
    getThreadStatistics: (data) => {
        const threadData = DataHelper.getCpuThreadAnalysis(data);
        if (threadData.length === 0) return null;
        const rates = threadData.map(t => t.hashrate);
        const total = rates.reduce((sum, rate) => sum + rate, 0);
        const avg = total / rates.length;
        return {
            totalThreads: threadData.length,
            totalHashrate: total,
            avgPerThread: avg,
            minPerThread: Math.min(...rates),
            maxPerThread: Math.max(...rates),
            algorithms: [...new Set(threadData.map(t => t.algorithm))]
        };
    },
    getFormattedTemp: (temp, type = "cpu") => {
        if (temp === null || temp === undefined) return { value: "--", class: "status-good" };
        const value = temp.toFixed(0);
        let className = "status-good";
        if (type === "cpu" || type === "gpu") {
            const [w, o, h] = getRangeThresholds("temp");
            if (temp >= h) className = "status-hot";
            else if (temp >= o) className = "status-orange";
            else if (temp >= w) className = "status-warm";
        } else if (type === "gpu_mem") {
            const [w, o, h] = getRangeThresholds("memtemp");
            if (temp >= h) className = "status-hot";
            else if (temp >= o) className = "status-orange";
            else if (temp >= w) className = "status-warm";
        }
        return { value, class: className };
    },
    getFormattedFan: (fanPercent) => {
        if (fanPercent === "--" || fanPercent === undefined) {
            return { value: "--", class: "status-good" };
        }
        let className = "status-good";
        const [fw, fo, fh] = getRangeThresholds("fan");
        if (fanPercent >= fh) className = "status-hot";
        else if (fanPercent >= fo) className = "status-orange";
        else if (fanPercent >= fw) className = "status-warm";
        return { value: fanPercent, class: className };
    },
    getFormattedService: (serviceStatus, serviceType = "cpu") => {
        const label = serviceType.toUpperCase();
        return {
            text: label,
            class: serviceStatus.isActive ? "service-ok" : "service-bad",
            tooltip: serviceStatus.name
                ? `${label} service: ${serviceStatus.name} (${serviceStatus.state})`
                : `${label} service (${serviceStatus.state})`
        };
    },
    getFormattedVersion: (version) => {
        if (!version || version === "--") return "Unknown";
        const match = version.match(/(\d+\.\d+(\.\d+)*)/);
        if (match) {
            return `v${match[1]}`;
        }
        return version;
    },
    getFormattedDriver: (driverVersion) => {
        if (!driverVersion || driverVersion === "--") return "Unknown";
        const driverStr = String(driverVersion);
        let clean = driverStr.replace(/\.0$/, '');
        if (/^\d+\.\d+$/.test(clean) && Number(clean.split(".")[0]) < 100) {
            return `CUDA ${clean}`;
        }
        return clean;
    },
    getFormattedShares: (accepted, rejected, invalid = 0, stale = 0) => {
        const total = accepted + rejected + invalid + stale;
        if (total === 0) return { value: "0/0/0/0", class: "status-unknown" };
        const rejectionRate = (rejected + invalid) / total;
        let className = "shares-perfect";
        if (rejectionRate === 0) className = "shares-perfect";
        else {
            className = rejectShareClass(rejectionRate * 100);
        }
        return {
            value: `${fmtShareCount(accepted)}/${fmtShareCount(rejected)}/${fmtShareCount(invalid)}/${fmtShareCount(stale)}`,
            class: className,
            rejectionRate: (rejectionRate * 100).toFixed(2) + '%'
        };
    }
};
DataHelper.getCpuShares = (data) => {
    let accepted = 0;
    let rejected = 0;
    let invalid = 0;
    let stale = 0;
    const algorithms = DataHelper.getAllAlgorithms(data);
    algorithms.forEach(algo => {
        const isCpuTyped =
            (algo.minerKey === "miner_srbminer" || algo.minerKey === "miner_bzminer") &&
            algo.mining_type === "CPU";
        const isCpu =
            DataHelper.isCpuMinerKey(algo.minerKey) ||
            isCpuTyped;
        if (isCpu) {
            accepted += DataHelper.getAcceptedShares(algo) || 0;
            rejected += DataHelper.getRejectedShares(algo) || 0;
            invalid += DataHelper.getInvalidShares(algo) || 0;
            stale += DataHelper.getStaleShares(algo) || 0;
        }
    });
    return {
        accepted: accepted,
        rejected: rejected,
        invalid: invalid,
        stale: stale,
        ratio: (rejected + invalid) > 0 ? ((rejected + invalid) / (accepted + rejected + invalid)).toFixed(4) : 0,
        string: `${accepted}/${rejected}/${invalid}/${stale}`
    };
};
DataHelper.getGpuShares = (data) => {
    let accepted = 0;
    let rejected = 0;
    let invalid = 0;
    let stale = 0;
    const algorithms = DataHelper.getAllAlgorithms(data);
    algorithms.forEach(algo => {
        if (DataHelper.isCpuMinerKey(algo.minerKey)) return;
        if (algo.minerKey === "miner_srbminer" && algo.mining_type !== "GPU") return;
        if (algo.minerKey === "miner_bzminer" && algo.mining_type !== "GPU") return;
        if (algo.minerKey.startsWith("miner_custom_log_") && algo.minerKey !== "miner_custom_log_gpu") return;
        accepted += DataHelper.getAcceptedShares(algo) || 0;
        rejected += DataHelper.getRejectedShares(algo) || 0;
        invalid += DataHelper.getInvalidShares(algo) || 0;
        stale += DataHelper.getStaleShares(algo) || 0;
    });
    return {
        accepted: accepted,
        rejected: rejected,
        invalid: invalid,
        stale: stale,
        ratio: (rejected + invalid) > 0 ? ((rejected + invalid) / (accepted + rejected + invalid)).toFixed(4) : 0,
        string: `${accepted}/${rejected}/${invalid}/${stale}`
    };
};
DataHelper.getAuxShares = (data) => {
    let accepted = 0;
    let rejected = 0;
    let invalid = 0;
    let stale = 0;
    const algorithms = DataHelper.getAllAlgorithms(data);
    algorithms.forEach(algo => {
        if (algo.minerKey !== "miner_custom_log_aux") return;
        accepted += DataHelper.getAcceptedShares(algo) || 0;
        rejected += DataHelper.getRejectedShares(algo) || 0;
        invalid += DataHelper.getInvalidShares(algo) || 0;
        stale += DataHelper.getStaleShares(algo) || 0;
    });
    return {
        accepted: accepted,
        rejected: rejected,
        invalid: invalid,
        stale: stale,
        ratio: (rejected + invalid) > 0 ? ((rejected + invalid) / (accepted + rejected + invalid)).toFixed(4) : 0,
        string: `${accepted}/${rejected}/${invalid}/${stale}`
    };
};
DataHelper.getSharesClass = (sharesData) => {
    if (!sharesData || (sharesData.accepted === 0 && sharesData.rejected === 0)) {
        return "status-unknown";
    }
    const rejectionRate = sharesData.rejected > 0 ?
        (sharesData.rejected / (sharesData.accepted + sharesData.rejected)) : 0;
    if (rejectionRate === 0) return "shares-perfect";
    return rejectShareClass(rejectionRate * 100);
};
DataHelper.getFormattedSharesDisplay = (sharesData, type = "cpu") => {
    if (!sharesData || (sharesData.accepted === 0 && sharesData.rejected === 0 && sharesData.invalid === 0)) {
        return {
            value: "0/0/0/0",
            class: "status-unknown",
            tooltip: `${type.toUpperCase()} Shares (Accepted/Rejected/Invalid/Stale)`
        };
    }
    const sharesClass = DataHelper.getSharesClass(sharesData);
    return {
        value: `${sharesData.accepted}/${sharesData.rejected}/${sharesData.invalid}/${sharesData.stale}`,
        class: sharesClass,
        tooltip: `${type.toUpperCase()} Shares (Accepted/Rejected/Invalid/Stale) - ${(sharesData.ratio * 100).toFixed(2)}% rejection`
    };
};
DataHelper.getCpuColumnContent = (data) => {
    const cpuService = DataHelper.getServiceStatus(data, "cpu_service");
    const formattedService = DataHelper.getFormattedService(cpuService, "cpu");
    const cpuShares = DataHelper.getCpuShares(data);
    if (cpuShares.accepted > 0 || cpuShares.rejected > 0) {
        const sharesClass = DataHelper.getSharesClass(cpuShares);
        return {
            html: `<span class="shares ${sharesClass}" title="${formattedService.tooltip}">${fmtShareCount(cpuShares.accepted)}/${fmtShareCount(cpuShares.rejected)}</span>`,
            class: sharesClass
        };
    }
    return {
        html: `<span class="${formattedService.class}" title="${formattedService.tooltip}">CPU</span>`,
        class: formattedService.class
    };
};
DataHelper.getGpuColumnContent = (data) => {
    const gpuService = DataHelper.getServiceStatus(data, "gpu_service");
    const formattedService = DataHelper.getFormattedService(gpuService, "gpu");
    const gpuShares = DataHelper.getGpuShares(data);
    if (gpuShares.accepted > 0 || gpuShares.rejected > 0) {
        const sharesClass = DataHelper.getSharesClass(gpuShares);
        return {
            html: `<span class="shares ${sharesClass}" title="${formattedService.tooltip}">${fmtShareCount(gpuShares.accepted)}/${fmtShareCount(gpuShares.rejected)}</span>`,
            class: sharesClass
        };
    }
    return {
        html: `<span class="${formattedService.class}" title="${formattedService.tooltip}">GPU</span>`,
        class: formattedService.class
    };
};
DataHelper.getAuxColumnContent = (data) => {
    const auxService = DataHelper.getServiceStatus(data, "aux_service");
    const formattedService = DataHelper.getFormattedService(auxService, "aux");
    const auxShares = DataHelper.getAuxShares(data);
    if (auxShares.accepted > 0 || auxShares.rejected > 0) {
        const sharesClass = DataHelper.getSharesClass(auxShares);
        return {
            html: `<span class="shares ${sharesClass}" title="${formattedService.tooltip}">${fmtShareCount(auxShares.accepted)}/${fmtShareCount(auxShares.rejected)}</span>`,
            class: sharesClass
        };
    }
    return {
        html: `<span class="${formattedService.class}" title="${formattedService.tooltip}">AUX</span>`,
        class: formattedService.class
    };
};
if (typeof module !== 'undefined' && module.exports) {
    module.exports = DataHelper;
}
function applyViewOnlyMode() {
    const banner = document.getElementById("view-only-banner");
    if (banner) banner.style.display = viewOnlyMode ? "flex" : "none";
    const actionStatus = document.querySelector("#header-bar .action-status");
    if (actionStatus) actionStatus.style.display = viewOnlyMode ? "none" : "";
    VIEW_ONLY_DISABLED_IDS.forEach(id => {
        const el = document.getElementById(id);
        if (!el) return;
        el.classList.toggle("view-only-disabled", viewOnlyMode);
        if ("disabled" in el) el.disabled = viewOnlyMode;
        if (viewOnlyMode) {
            el.dataset.viewOnlyTitle = el.title || "";
            el.title = "View-only mode - remote connection, this control is disabled";
        } else if (el.dataset.viewOnlyTitle !== undefined) {
            el.title = el.dataset.viewOnlyTitle;
            delete el.dataset.viewOnlyTitle;
        }
    });
    document.querySelectorAll("#sms-primary-number, #sms-secondary-number").forEach((inp) => {
        const sec = inp.closest(".settings-section");
        if (sec) sec.style.display = viewOnlyMode ? "none" : "";
        if (viewOnlyMode) inp.value = "";
    });
    document.querySelectorAll(".view-tab").forEach((tab) => {
        if (!viewOnlyTabDisabled(tab.dataset.tabPanel)) return;
        tab.classList.toggle("view-only-disabled", viewOnlyMode);
        if (viewOnlyMode) {
            tab.dataset.viewOnlyTitle = tab.title || "";
            tab.title = "View-only mode - remote connection, this tab is disabled";
        } else if (tab.dataset.viewOnlyTitle !== undefined) {
            tab.title = tab.dataset.viewOnlyTitle;
            delete tab.dataset.viewOnlyTitle;
        }
    });
    if (viewOnlyMode) {
        const active = document.querySelector(".view-tab.active")?.dataset.tabPanel;
        if (active && viewOnlyTabDisabled(active)) switchViewTab("workers");
    }
    updateRemoteLogoutVisibility();
}
function updateRemoteLogoutVisibility() {
    const btn = document.getElementById("btn-remote-logout");
    if (!btn) return;
    const remoteUnlocked = !isLocalConnection && !viewOnlyMode;
    btn.style.display = remoteUnlocked ? "" : "none";
}
function syncHeaderBarHeightVar() {
    const wrap = document.getElementById("sticky-top-wrap");
    if (wrap) {
        document.documentElement.style.setProperty("--header-bar-height", `${wrap.offsetHeight}px`);
    }
    const actionBar = document.getElementById("action-bar");
    const filterBar = document.getElementById("filter-bar");
    document.documentElement.style.setProperty("--action-bar-height", `${(actionBar ? actionBar.offsetHeight : 0) + (filterBar ? filterBar.offsetHeight : 0)}px`);
}
function setupHeaderBarHeightSync() {
    const wrap = document.getElementById("sticky-top-wrap");
    if (!wrap) return;
    syncHeaderBarHeightVar();
    if (window.ResizeObserver) {
        const observer = new ResizeObserver(syncHeaderBarHeightVar);
        observer.observe(wrap);
        const actionBar = document.getElementById("action-bar");
        if (actionBar) observer.observe(actionBar);
        const fb = document.getElementById("filter-bar");
        if (fb) observer.observe(fb);
    } else {
        window.addEventListener("resize", syncHeaderBarHeightVar);
    }
}
function syncActionOutputWidthVar() {
    document.documentElement.style.setProperty("--action-output-width", "100%");
}
function setupActionOutputWidthSync() {
    syncActionOutputWidthVar();
}
const SIDE_NAV_COLLAPSED_KEY = "sideNavCollapsed";
function applySideNavCollapsed(collapsed) {
    document.body.classList.toggle("nav-collapsed", collapsed);
    const btn = document.getElementById("side-nav-toggle");
    if (btn) {
        const label = collapsed ? "Expand sidebar" : "Collapse sidebar";
        btn.title = label;
        btn.setAttribute("aria-label", label);
        btn.setAttribute("aria-expanded", collapsed ? "false" : "true");
    }
    window.dispatchEvent(new Event("resize"));
}
function initSideNav() {
    const btn = document.getElementById("side-nav-toggle");
    if (!btn || btn.dataset.wired) return;
    btn.dataset.wired = "1";
    let collapsed = false;
    try { collapsed = localStorage.getItem(SIDE_NAV_COLLAPSED_KEY) === "1"; } catch (e) {}
    document.querySelectorAll("#view-tabs .view-tab").forEach((tab) => {
        const text = tab.querySelector(".view-tab-text");
        if (text) tab.title = text.textContent.trim();
    });
    const nav = document.getElementById("side-nav");
    if (nav) {
        nav.addEventListener("mouseenter", () => {
            if (document.body.classList.contains("nav-collapsed")) document.body.classList.add("nav-peek");
        });
        nav.addEventListener("mouseleave", () => document.body.classList.remove("nav-peek"));
    }
    if (nav && window.ResizeObserver) {
        let lastW = 0;
        new ResizeObserver(() => {
            if (document.body.classList.contains("nav-peek")) return;
            const w = Math.ceil(nav.getBoundingClientRect().width);
            if (w && w !== lastW) {
                lastW = w;
                document.body.style.setProperty("--side-nav-width", `${w}px`);
                window.dispatchEvent(new Event("resize"));
            }
        }).observe(nav);
    }
    applySideNavCollapsed(collapsed);
    btn.addEventListener("click", () => {
        const next = !document.body.classList.contains("nav-collapsed");
        try { localStorage.setItem(SIDE_NAV_COLLAPSED_KEY, next ? "1" : "0"); } catch (e) {}
        document.body.classList.remove("nav-peek");
        applySideNavCollapsed(next);
    });
}
const WORKER_LIST_WIDTH_KEY = "rigcontrol_worker_list_width";
let lastWorkerListWidth = 0;
function setWorkerListWidthVar(widthPx) {
    document.documentElement.style.setProperty("--worker-list-width", `${widthPx}px`);
}
function syncWorkerListWidthVar() {
    const grid = document.querySelector(".rig-header-grid");
    const items = grid ? grid.querySelectorAll(".header-item") : [];
    let width = 0;
    if (grid && items.length) {
        const first = items[0].getBoundingClientRect();
        let last = items[items.length - 1].getBoundingClientRect();
        const badgeSlot = document.querySelector(".rig-header .rig-row-badges");
        const slotRect = badgeSlot ? badgeSlot.getBoundingClientRect() : null;
        if (slotRect && slotRect.width > 0) last = slotRect;
        width = Math.max(0, last.right - first.left);
    }
    if (width > 1) {
        lastWorkerListWidth = width;
        try { localStorage.setItem(WORKER_LIST_WIDTH_KEY, String(Math.round(width))); } catch (e) {}
        setWorkerListWidthVar(width);
        return;
    }
    if (!lastWorkerListWidth) {
        let saved = 0;
        try { saved = Number(localStorage.getItem(WORKER_LIST_WIDTH_KEY)) || 0; } catch (e) {}
        if (saved > 1) lastWorkerListWidth = saved;
    }
    if (lastWorkerListWidth > 1) {
        setWorkerListWidthVar(lastWorkerListWidth);
    } else {
        document.documentElement.style.setProperty("--worker-list-width", "100%");
    }
}
function setupWorkerListWidthSync() {
    const grid = document.querySelector(".rig-header-grid");
    if (!grid) return;
    syncWorkerListWidthVar();
    if (window.ResizeObserver) {
        const observer = new ResizeObserver(syncWorkerListWidthVar);
        observer.observe(grid);
    } else {
        window.addEventListener("resize", syncWorkerListWidthVar);
    }
}
const CMD_INPUT_HEIGHT_KEY = "rigcontrol_cmd_input_height";
function restoreCmdAreaHeights() {
    const input = document.getElementById("cmd-input");
    if (!input) return;
    const saved = localStorage.getItem(CMD_INPUT_HEIGHT_KEY);
    if (saved) input.style.height = saved;
}
function setupCmdAreaResizeSaving() {
    const divider = document.getElementById("cmd-resize-divider");
    const input = document.getElementById("cmd-input");
    if (!divider || !input) return;
    let dragging = false;
    let startY = 0;
    let startHeight = 0;
    divider.addEventListener("mousedown", (e) => {
        dragging = true;
        startY = e.clientY;
        startHeight = input.offsetHeight;
        divider.classList.add("dragging");
        document.body.style.cursor = "row-resize";
        document.body.style.userSelect = "none";
        e.preventDefault();
    });
    document.addEventListener("mousemove", (e) => {
        if (!dragging) return;
        const delta = e.clientY - startY;
        const minHeight = 40;
        const maxHeight = Math.round(window.innerHeight * 0.7);
        const newHeight = Math.min(maxHeight, Math.max(minHeight, startHeight + delta));
        input.style.height = `${newHeight}px`;
    });
    document.addEventListener("mouseup", () => {
        if (!dragging) return;
        dragging = false;
        divider.classList.remove("dragging");
        document.body.style.cursor = "";
        document.body.style.userSelect = "";
        localStorage.setItem(CMD_INPUT_HEIGHT_KEY, input.style.height);
    });
}
const CMD_OUTPUT_HEIGHT_KEY = "rigcontrol_cmd_output_height";
function restoreCmdOutputHeight() {
    const output = document.getElementById("cmd-output");
    if (!output) return;
    const saved = localStorage.getItem(CMD_OUTPUT_HEIGHT_KEY);
    if (saved) output.style.height = saved;
}
function setupCmdOutputResizeSaving() {
    const divider = document.getElementById("cmd-output-resize-divider");
    const output = document.getElementById("cmd-output");
    if (!divider || !output) return;
    let dragging = false;
    let startY = 0;
    let startHeight = 0;
    divider.addEventListener("mousedown", (e) => {
        dragging = true;
        startY = e.clientY;
        startHeight = output.offsetHeight;
        divider.classList.add("dragging");
        document.body.style.cursor = "row-resize";
        document.body.style.userSelect = "none";
        e.preventDefault();
    });
    document.addEventListener("mousemove", (e) => {
        if (!dragging) return;
        const delta = e.clientY - startY;
        const minHeight = 60;
        const maxHeight = Math.round(window.innerHeight * 0.8);
        const newHeight = Math.min(maxHeight, Math.max(minHeight, startHeight + delta));
        output.style.height = `${newHeight}px`;
    });
    document.addEventListener("mouseup", () => {
        if (!dragging) return;
        dragging = false;
        divider.classList.remove("dragging");
        document.body.style.cursor = "";
        document.body.style.userSelect = "";
        localStorage.setItem(CMD_OUTPUT_HEIGHT_KEY, output.style.height);
    });
}
const CMD_MODAL_SIZE_KEY = "rigcontrol_cmd_modal_size";
function restoreCmdModalSize() {
    const modal = document.getElementById("cmd-modal");
    if (!modal) return;
    try {
        const raw = localStorage.getItem(CMD_MODAL_SIZE_KEY);
        const saved = raw ? JSON.parse(raw) : null;
        if (saved && saved.width) modal.style.width = saved.width;
        if (saved && saved.height) modal.style.height = saved.height;
    } catch (err) {
        console.error("Failed to parse saved Send Cmd panel size, ignoring it", err);
    }
}
function applyCmdModalDefaultWidth() {
    const modal = document.getElementById("cmd-modal");
    if (!modal) return;
    try {
        if (!localStorage.getItem("rigcontrol_cmd_default_v2")) {
            localStorage.removeItem(CMD_MODAL_SIZE_KEY);
            localStorage.setItem("rigcontrol_cmd_default_v2", "1");
        }
        if (localStorage.getItem(CMD_MODAL_SIZE_KEY)) return;
    } catch (e) {}
    if (modal.dataset.userSized) return;
    const tabsW = mainTabsWidth();
    if (!tabsW) return;
    const w = tabsW + 20;
    const h = Math.round(window.innerHeight * 0.7);
    modal.style.width = `${w}px`;
    modal.style.height = `${h}px`;
    modal.dataset.autoSize = String(w);
    modal.dataset.autoSizeH = String(h);
}
function setupCmdModalSizeSaving() {
    const modal = document.getElementById("cmd-modal");
    if (!modal || typeof ResizeObserver === "undefined") return;
    let saveTimer = null;
    const observer = new ResizeObserver(() => {
        if (modal.classList.contains("hidden")) return;
        if (modal.dataset.autoSize) {
            if (Math.abs(modal.offsetWidth - Number(modal.dataset.autoSize)) <= 2
                && Math.abs(modal.offsetHeight - Number(modal.dataset.autoSizeH || modal.offsetHeight)) <= 2) return;
            delete modal.dataset.autoSize;
        }
        clearTimeout(saveTimer);
        saveTimer = setTimeout(() => {
            localStorage.setItem(CMD_MODAL_SIZE_KEY, JSON.stringify({
                width: modal.style.width || `${modal.offsetWidth}px`,
                height: modal.style.height || `${modal.offsetHeight}px`,
            }));
        }, 300);
    });
    observer.observe(modal);
}
const LOGS_MODAL_SIZE_KEY = "rigcontrol_logs_modal_size";
function restoreLogsModalSize() {
    const modal = document.getElementById("logs-modal");
    if (!modal) return;
    try {
        const raw = localStorage.getItem(LOGS_MODAL_SIZE_KEY);
        const saved = raw ? JSON.parse(raw) : null;
        if (saved && saved.width) modal.style.width = saved.width;
        if (saved && saved.height) modal.style.height = saved.height;
    } catch (err) {
        console.error("Failed to parse saved Logs panel size, ignoring it", err);
    }
}
function setupLogsModalSizeSaving() {
    const modal = document.getElementById("logs-modal");
    if (!modal || typeof ResizeObserver === "undefined") return;
    let saveTimer = null;
    const observer = new ResizeObserver(() => {
        if (modal.classList.contains("hidden")) return;
        clearTimeout(saveTimer);
        saveTimer = setTimeout(() => {
            localStorage.setItem(LOGS_MODAL_SIZE_KEY, JSON.stringify({
                width: modal.style.width || `${modal.offsetWidth}px`,
                height: modal.style.height || `${modal.offsetHeight}px`,
            }));
        }, 300);
    });
    observer.observe(modal);
}
function restoreResizableDialogWidth(containerId, storageKey) {
    const dialog = document.querySelector(`#${containerId} .cmd-dialog`);
    if (!dialog) return;
    try {
        const saved = localStorage.getItem(storageKey);
        if (saved && parseFloat(saved) > 0) { dialog.style.width = saved; dialog.dataset.userWidth = "1"; }
    } catch (err) {
        console.error(`Failed to restore saved width for #${containerId}, ignoring it`, err);
    }
}
function setupResizableDialogWidthSaving(containerId, storageKey) {
    const container = document.getElementById(containerId);
    const dialog = document.querySelector(`#${containerId} .cmd-dialog`);
    if (!container || !dialog || typeof ResizeObserver === "undefined") return;
    let saveTimer = null;
    const observer = new ResizeObserver(() => {
        if (container.classList.contains("hidden") || !dialog.offsetWidth) return;
        clearTimeout(saveTimer);
        saveTimer = setTimeout(() => {
            if (!dialog.offsetWidth || dialog.dataset.autoWidth || !dialog.dataset.userWidth) return;
            localStorage.setItem(storageKey, dialog.style.width || `${dialog.offsetWidth}px`);
        }, 300);
    });
    observer.observe(dialog);
}
function restoreResizableDialogSize(containerId, storageKey) {
    const dialog = document.querySelector(`#${containerId} .cmd-dialog`);
    if (!dialog) return;
    try {
        const saved = JSON.parse(localStorage.getItem(storageKey) || "null");
        if (saved && saved.width) dialog.style.width = saved.width;
        if (saved && saved.height) dialog.style.height = saved.height;
    } catch (err) {
        console.error(`Failed to restore saved size for #${containerId}, ignoring it`, err);
    }
}
function setupResizableDialogSizeSaving(containerId, storageKey) {
    const container = document.getElementById(containerId);
    const dialog = document.querySelector(`#${containerId} .cmd-dialog`);
    if (!container || !dialog || typeof ResizeObserver === "undefined") return;
    let saveTimer = null;
    const observer = new ResizeObserver(() => {
        if (container.classList.contains("hidden")) return;
        clearTimeout(saveTimer);
        saveTimer = setTimeout(() => {
            localStorage.setItem(storageKey, JSON.stringify({
                width: dialog.style.width || `${dialog.offsetWidth}px`,
                height: dialog.style.height || `${dialog.offsetHeight}px`,
            }));
        }, 300);
    });
    observer.observe(dialog);
}
const DEFAULT_WIDTH_TABS = [
    ["workers-modal", "rigcontrol_overview_modal_width", true],
    ["gpus-modal", "rigcontrol_gpus_modal_width", true],
    ["cpus-modal", "rigcontrol_cpus_modal_width", true],
    ["stats-modal", "rigcontrol_stats_modal_width", false],
    ["wallet-modal", "rigcontrol_wallet_modal_width", false],
    ["fs-modal", "rigcontrol_fs_modal_width", false],
    ["scheduler-modal", "rigcontrol_scheduler_modal_width", false],
    ["oc-modal", "rigcontrol_oc_modal_width", false],
    ["wdconfig-modal", "rigcontrol_wdconfig_modal_width", false],
    ["refresh-modal", "rigcontrol_refresh_modal_width", false],
    ["statuslog-modal", "rigcontrol_statuslog_modal_width", false],
    ["worker-detail", "rigcontrol_worker_detail_width", false],
];
let defaultWidthFontsReady = !(typeof document !== "undefined" && document.fonts && document.fonts.ready);
if (!defaultWidthFontsReady) {
    document.fonts.ready.then(() => {
        defaultWidthFontsReady = true;
        try { autoSizeRigColumns(); } catch (e) {}
        requestAnimationFrame(() => applyActiveTabDefaultWidth(true));
    }).catch(() => { defaultWidthFontsReady = true; });
}
function resetSavedTabWidthsOnce() {
    try {
        if (!localStorage.getItem("rigcontrol_width_defaults_v2")) {
            DEFAULT_WIDTH_TABS.forEach(([, key]) => localStorage.removeItem(key));
            localStorage.setItem("rigcontrol_width_defaults_v2", "1");
        }
        if (!localStorage.getItem("rigcontrol_width_defaults_v3")) {
            DEFAULT_WIDTH_TABS.forEach(([, key]) => localStorage.removeItem(key));
            localStorage.setItem("rigcontrol_width_defaults_v3", "1");
        }
        if (!localStorage.getItem("rigcontrol_width_defaults_v2b")) {
            localStorage.removeItem("rigcontrol_worker_detail_width");
            localStorage.setItem("rigcontrol_width_defaults_v2b", "1");
        }
    } catch (e) {}
}
function mainTabsWidth() {
    const tabs = Array.from(document.querySelectorAll("#view-tabs .view-tab")).filter((t) => t.offsetParent !== null);
    if (!tabs.length) return 0;
    const lefts = tabs.map((t) => t.getBoundingClientRect().left);
    const rights = tabs.map((t) => t.getBoundingClientRect().right);
    return Math.ceil(Math.max(...rights) - Math.min(...lefts));
}
function applyDefaultTabWidth(containerId) {
    const entry = DEFAULT_WIDTH_TABS.find((x) => x[0] === containerId);
    if (!entry) return;
    const [, key, measureContent] = entry;
    const container = document.getElementById(containerId);
    const dialog = container && container.querySelector(".cmd-dialog");
    if (!dialog || container.classList.contains("hidden")) return;
    if (dialog.dataset.userWidth) return;
    try { if (localStorage.getItem(key)) return; } catch (e) {}
    const tabsW = mainTabsWidth();
    if (!tabsW) return;
    let w = tabsW + 20;
    let lock = false;
    if (measureContent) {
        if (dialog.dataset.autoWidthLocked) return;
        const hasData = Object.keys(rigsState || {}).some((n) => n !== "rigs" && rigsState[n] && rigsState[n].data);
        if (!hasData || !defaultWidthFontsReady) {
            if (dialog.dataset.autoWidth) { dialog.style.width = ""; delete dialog.dataset.autoWidth; }
            return;
        }
        const prev = dialog.style.width;
        dialog.style.width = "max-content";
        const natural = Math.ceil(dialog.getBoundingClientRect().width);
        dialog.style.width = prev;
        let needed = natural;
        const inner = dialog.querySelector(".wd-info");
        if (inner && inner.scrollWidth > inner.clientWidth) needed = Math.max(needed, inner.scrollWidth + (dialog.clientWidth - inner.clientWidth));
        w = Math.max(w, needed + 20);
        const datas = Object.keys(rigsState || {}).filter((n) => n !== "rigs").map((n) => rigsState[n] && rigsState[n].data).filter(Boolean);
        if (datas.length) {
            if (!dialog.dataset.firstRowAt) dialog.dataset.firstRowAt = String(Date.now());
            const haveMiner = datas.some((d) => { try { return DataHelper.getAllAlgorithms(d).length > 0; } catch (e) { return false; } });
            lock = haveMiner || Date.now() - Number(dialog.dataset.firstRowAt) > 8000;
        }
    }
    dialog.dataset.autoWidth = "1";
    dialog.style.width = `${w}px`;
    if (lock) dialog.dataset.autoWidthLocked = "1";
}
function initDialogResizeHandles() {
    document.querySelectorAll(".dialog-resize-handle-right").forEach(handle => {
        handle.addEventListener("mousedown", (e) => {
            e.preventDefault();
            const dialog = handle.parentElement;
            if (!dialog) return;
            delete dialog.dataset.autoWidth;
            dialog.dataset.userWidth = "1";
            const startX = e.clientX;
            const startWidth = dialog.getBoundingClientRect().width;
            handle.classList.add("dragging");
            document.body.style.userSelect = "none";
            function onMouseMove(moveEvent) {
                const delta = moveEvent.clientX - startX;
                dialog.style.width = `${startWidth + delta}px`;
            }
            function onMouseUp() {
                handle.classList.remove("dragging");
                document.body.style.userSelect = "";
                document.removeEventListener("mousemove", onMouseMove);
                document.removeEventListener("mouseup", onMouseUp);
            }
            document.addEventListener("mousemove", onMouseMove);
            document.addEventListener("mouseup", onMouseUp);
        });
    });
    document.querySelectorAll(".dialog-resize-handle-corner").forEach(handle => {
        handle.addEventListener("mousedown", (e) => {
            e.preventDefault();
            const dialog = handle.closest(".cmd-dialog");
            if (!dialog) return;
            delete dialog.dataset.autoWidth;
            dialog.dataset.userWidth = "1";
            const startX = e.clientX;
            const startY = e.clientY;
            const rect = dialog.getBoundingClientRect();
            const startWidth = rect.width;
            const startHeight = rect.height;
            handle.classList.add("dragging");
            document.body.style.userSelect = "none";
            function onMouseMove(moveEvent) {
                const deltaX = moveEvent.clientX - startX;
                const deltaY = moveEvent.clientY - startY;
                dialog.style.width = `${startWidth + deltaX}px`;
                dialog.style.height = `${startHeight + deltaY}px`;
            }
            function onMouseUp() {
                handle.classList.remove("dragging");
                document.body.style.userSelect = "";
                document.removeEventListener("mousemove", onMouseMove);
                document.removeEventListener("mouseup", onMouseUp);
            }
            document.addEventListener("mousemove", onMouseMove);
            document.addEventListener("mouseup", onMouseUp);
        });
    });
}
const STATUSLOG_LIST_WIDTH_KEY = "rigcontrol_statuslog_list_width";
function initStatuslogColResizer() {
    const handle = document.getElementById("statuslog-col-resizer");
    const listPanel = document.querySelector("#statuslog-modal .fs-list-panel");
    if (!handle || !listPanel) return;
    handle.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const startX = e.clientX;
        const startWidth = listPanel.getBoundingClientRect().width;
        handle.classList.add("dragging");
        document.body.style.userSelect = "none";
        function onMouseMove(moveEvent) {
            const delta = moveEvent.clientX - startX;
            listPanel.style.width = `${startWidth + delta}px`;
        }
        function onMouseUp() {
            handle.classList.remove("dragging");
            document.body.style.userSelect = "";
            document.removeEventListener("mousemove", onMouseMove);
            document.removeEventListener("mouseup", onMouseUp);
            if (listPanel.style.width) localStorage.setItem(STATUSLOG_LIST_WIDTH_KEY, listPanel.style.width);
        }
        document.addEventListener("mousemove", onMouseMove);
        document.addEventListener("mouseup", onMouseUp);
    });
}
function restoreStatuslogListWidth() {
    const listPanel = document.querySelector("#statuslog-modal .fs-list-panel");
    const saved = localStorage.getItem(STATUSLOG_LIST_WIDTH_KEY);
    if (listPanel && saved) listPanel.style.width = saved;
}
let rawContentPortalRecord = null;
function openRawContentModal(textareaId, title) {
    const textarea = document.getElementById(textareaId);
    const slot = document.getElementById("raw-content-slot");
    const modal = document.getElementById("raw-content-modal");
    if (!textarea || !slot || !modal) return;
    rawContentPortalRecord = { el: textarea, parent: textarea.parentNode, nextSibling: textarea.nextSibling };
    slot.appendChild(textarea);
    const titleEl = document.getElementById("raw-content-title");
    if (titleEl) titleEl.textContent = title || "Raw Content";
    const tabsEl = document.getElementById("raw-content-service-tabs");
    if (tabsEl) tabsEl.classList.toggle("hidden", textareaId !== "fs-raw");
    if (textareaId === "fs-raw") fsSyncServiceTabsUI();
    modal.classList.remove("hidden");
    textarea.focus();
}
function getFsMinerCommandText() {
    const values = collectFsFieldValues();
    const item = buildRigGpuItemObject(values, snapshotFsLiveStash());
    let text = "";
    const mc = item.miner_config || {};
    text = String(item.miner_command || "").trim() || String(mc.user_config || "").trim();
    const walletAddr = (values.WALLET || "").trim();
    if (text && walletAddr) {
        const template = (values.TEMPLATE || "").trim() || "%WALLET%";
        const resolved = template.split("%WALLET%").join(walletAddr).split("%WAL%").join(walletAddr);
        text = text.split("%WALLET%").join(resolved);
    }
    return text;
}
function copyFsMinerCommand() {
    const btn = document.getElementById("btn-fs-copy-miner-cmd");
    const text = getFsMinerCommandText();
    if (!text) {
        alert("No miner command - select a miner in this flightsheet first.");
        return;
    }
    wdCopyText(text, btn);
}
function syncFsMinerCmdIcon() {
    const tabIcon = document.getElementById("view-tab-icon-flightsheets");
    const iconEl = document.getElementById("fs-copy-miner-cmd-icon");
    if (tabIcon && iconEl && tabIcon.innerHTML.trim() && iconEl.innerHTML !== tabIcon.innerHTML) iconEl.innerHTML = tabIcon.innerHTML;
}
function closeRawContentModal() {
    const modal = document.getElementById("raw-content-modal");
    if (!modal) return;
    if (rawContentPortalRecord && rawContentPortalRecord.parent) {
        rawContentPortalRecord.parent.insertBefore(rawContentPortalRecord.el, rawContentPortalRecord.nextSibling);
    }
    rawContentPortalRecord = null;
    modal.classList.add("hidden");
}
function initRawContentTriggers() {
    document.querySelectorAll(".fs-raw-label-clickable").forEach((btn) => {
        btn.addEventListener("click", () => {
            openRawContentModal(btn.dataset.rawTarget, btn.dataset.rawTitle || "Raw Content");
        });
    });
    document.getElementById("btn-raw-content-close-x")?.addEventListener("click", closeRawContentModal);
    document.getElementById("btn-fs-copy-miner-cmd")?.addEventListener("click", copyFsMinerCommand);
    syncFsMinerCmdIcon();
    {
        const tabIcon = document.getElementById("view-tab-icon-flightsheets");
        if (tabIcon && typeof MutationObserver !== "undefined") {
            new MutationObserver(syncFsMinerCmdIcon).observe(tabIcon, { childList: true, characterData: true, subtree: true });
        }
    }
    document.getElementById("btn-raw-content-close")?.addEventListener("click", closeRawContentModal);
    document.getElementById("raw-content-service-tabs")?.addEventListener("click", (e) => {
        const btn = e.target.closest(".fs-service-tab");
        if (!btn) return;
        fsSwitchServiceTab(btn.dataset.service);
    });
}
function normalizeHexColor(value) {
    const v = (value || "").trim();
    if (/^#[0-9a-fA-F]{6}$/.test(v)) return v.toLowerCase();
    const probe = document.createElement("span");
    probe.style.color = "";
    probe.style.color = v;
    if (!probe.style.color) return "#000000";
    document.body.appendChild(probe);
    const resolved = getComputedStyle(probe).color;
    document.body.removeChild(probe);
    const m = /^rgba?\(\s*(\d+),\s*(\d+),\s*(\d+)/.exec(resolved);
    if (!m) return "#000000";
    const toHex = n => Math.max(0, Math.min(255, Number(n))).toString(16).padStart(2, "0");
    return `#${toHex(m[1])}${toHex(m[2])}${toHex(m[3])}`;
}
function refreshColorSchemeInputsFromOverrides() {
    invalidateRangeCache();
    if (document.getElementById("color-ranges-container")?.offsetParent) buildRangesTab();
    const overrides = loadColorSchemeOverrides();
    const computed = getComputedStyle(document.documentElement);
    Object.entries(COLOR_SCHEME_MAP).forEach(([id, cssVars]) => {
        const el = document.getElementById(id);
        if (!el) return;
        if (Object.prototype.hasOwnProperty.call(overrides, id)) {
            el.value = normalizeHexColor(overrides[id]);
        } else {
            const current = computed.getPropertyValue(cssVars[0]).trim();
            if (current) el.value = normalizeHexColor(current);
        }
    });
    Object.entries(SIZE_SCHEME_MAP).forEach(([id, cssVars]) => {
        const el = document.getElementById(id);
        if (!el) return;
        if (Object.prototype.hasOwnProperty.call(overrides, id)) {
            el.value = overrides[id];
        } else {
            const current = parseInt(computed.getPropertyValue(cssVars[0]), 10);
            if (!isNaN(current)) el.value = current;
        }
    });
}
function initColorSchemeControls() {
    refreshColorSchemeInputsFromOverrides();
    initColorSchemeTabs();
    initColorSchemeCollapseToggle();
    if (selectedServerSchemeName) {
        const label = document.getElementById("color-scheme-selected-label");
        if (label) label.textContent = selectedServerSchemeName;
    }
    Object.entries(COLOR_SCHEME_MAP).forEach(([id, cssVars]) => {
        const el = document.getElementById(id);
        if (!el) return;
        el.addEventListener("input", () => {
            const current = loadColorSchemeOverrides();
            current[id] = el.value;
            saveColorSchemeOverrides(current);
            applyColorSchemeOverrides({ [id]: el.value });
        });
    });
    Object.entries(SIZE_SCHEME_MAP).forEach(([id, cssVars]) => {
        const el = document.getElementById(id);
        if (!el) return;
        el.addEventListener("input", () => {
            const val = parseInt(el.value, 10);
            if (isNaN(val)) return;
            const current = loadColorSchemeOverrides();
            current[id] = val;
            saveColorSchemeOverrides(current);
            applyColorSchemeOverrides({ [id]: val });
        });
    });
    document.getElementById("btn-reset-color-scheme")?.addEventListener("click", () => {
        if (!confirm("Reset all theme settings back to the defaults?")) return;
        localStorage.removeItem(COLOR_SCHEME_STORAGE_KEY);
        localStorage.removeItem(WALLPAPER_STORAGE_KEY);
        localStorage.removeItem(STAT_PANEL_IMAGE_STORAGE_KEY);
        localStorage.removeItem(WORKER_LIST_OPACITY_STORAGE_KEY);
        localStorage.removeItem(STAT_PANEL_STYLE_STORAGE_KEY);
        localStorage.removeItem(TOOLBAR_BTN_STYLE_STORAGE_KEY);
        localStorage.removeItem(TOOLBAR_BTN_ICON_STORAGE_KEY);
        localStorage.removeItem(TOOLBAR_BTN_LOCK_STORAGE_KEY);
        localStorage.removeItem(TAB_LAYOUT_STORAGE_KEY);
        localStorage.removeItem(SUBTAB_STYLE_STORAGE_KEY);
        localStorage.removeItem(INFO_LABEL_STORAGE_KEY);
        localStorage.removeItem(TAB_ICON_STORAGE_KEY);
        localStorage.removeItem(TOOLBAR_CUSTOM_ICONS_STORAGE_KEY);
        localStorage.removeItem(ACTIVE_THEME_NAME_KEY);
        localStorage.removeItem("rigcloud_color_scheme");
        localStorage.removeItem("rigcloud_wallpaper");
        localStorage.removeItem("rigcloud_stat_panel_image");
        localStorage.removeItem("rigcloud_stat_panel_style");
        localStorage.removeItem("rigcloud_toolbar_btn_style");
        localStorage.removeItem("rigcloud_toolbar_btn_icons");
        localStorage.removeItem("rigcloud_toolbar_btn_lock");
        localStorage.removeItem("rigcloud_toolbar_custom_icons");
        localStorage.removeItem("rigcloud_active_theme_name");
        location.reload();
    });
    document.getElementById("btn-color-scheme-list-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleColorSchemeListDropdown();
    });
    document.getElementById("btn-clear-color-surface-header")?.addEventListener("click", () => {
        setColorSchemeOverrideTransparent("color-surface-header");
    });
    document.getElementById("btn-reset-color-wd-dot-active")?.addEventListener("click", () => {
        clearColorSchemeOverride("color-wd-dot-active");
    });
    document.getElementById("btn-clear-color-surface-row-alt")?.addEventListener("click", () => {
        clearColorSchemeOverride("color-surface-row-alt");
    });
    document.getElementById("btn-clear-color-surface-tabs")?.addEventListener("click", () => {
        setColorSchemeOverrideTransparent("color-surface-tabs");
    });
    document.getElementById("btn-clear-color-surface-app")?.addEventListener("click", () => {
        setColorSchemeOverrideTransparent("color-surface-app");
    });
    document.getElementById("btn-clear-color-action-output-bg")?.addEventListener("click", () => {
        setColorSchemeOverrideTransparent("color-action-output-bg");
    });
    document.getElementById("btn-clear-color-surface-panel")?.addEventListener("click", () => {
        setColorSchemeOverrideTransparent("color-surface-panel");
    });
    document.getElementById("btn-save-color-scheme")?.addEventListener("click", saveCurrentColorSchemeToServer);
    document.getElementById("btn-load-color-scheme")?.addEventListener("click", loadSelectedColorSchemeFromServer);
    document.getElementById("btn-open-color-scheme-json")?.addEventListener("click", () => {
        document.getElementById("color-scheme-json-modal")?.classList.remove("hidden");
        document.getElementById("color-scheme-json-paste")?.focus();
    });
    document.getElementById("btn-close-color-scheme-json")?.addEventListener("click", () => {
        document.getElementById("color-scheme-json-modal")?.classList.add("hidden");
    });
    document.getElementById("btn-color-scheme-json-close-x")?.addEventListener("click", () => {
        document.getElementById("color-scheme-json-modal")?.classList.add("hidden");
    });
    document.getElementById("btn-import-color-scheme-json")?.addEventListener("click", async () => {
        if (await applyPastedColorSchemeJson()) {
            document.getElementById("color-scheme-json-modal")?.classList.add("hidden");
        }
    });
    document.getElementById("btn-export-color-scheme-json")?.addEventListener("click", exportCurrentColorSchemeToFile);
    const colorSchemeJsonFileInput = document.getElementById("color-scheme-json-file-input");
    document.getElementById("btn-browse-color-scheme-json")?.addEventListener("click", () => {
        colorSchemeJsonFileInput?.click();
    });
    colorSchemeJsonFileInput?.addEventListener("change", () => {
        const file = colorSchemeJsonFileInput.files?.[0];
        colorSchemeJsonFileInput.value = "";
        if (!file) return;
        if (!/\.json$/i.test(file.name)) {
            alert("Please choose a .json file.");
            return;
        }
        const reader = new FileReader();
        reader.onload = () => {
            const textarea = document.getElementById("color-scheme-json-paste");
            if (textarea) {
                textarea.value = String(reader.result || "");
                textarea.focus();
            }
        };
        reader.onerror = () => {
            alert("Couldn't read that file.");
        };
        reader.readAsText(file);
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("color-scheme-list-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeColorSchemeListDropdown();
        }
    });
}
function initWallpaperControls() {
    const fileInput = document.getElementById("wallpaper-file-input");
    const targetChoiceText =
        "Click OK to set the Main Page wallpaper (behind the worker list).\n" +
        "Click Cancel to set the Info Panels background (the info panel row) instead.";
    const applyPickedImage = (image, target) => {
        if (target === "tiles") {
            const existing = loadStatPanelImageSettings();
            const settings = {
                image,
                opacity: typeof existing?.opacity === "number" ? existing.opacity : STAT_PANEL_IMAGE_OPACITY_DEFAULT,
                fit: STAT_PANEL_IMAGE_FIT_MAP[existing?.fit] ? existing.fit : STAT_PANEL_IMAGE_FIT_DEFAULT,
            };
            applyStatPanelImageSettings(settings);
            if (!saveStatPanelImageSettings(settings)) {
                alert("Info panels background applied, but couldn't be saved for next time.");
            }
            return;
        }
        const existing = loadWallpaperSettings();
        const settings = {
            image,
            opacity: typeof existing?.opacity === "number" ? existing.opacity : WALLPAPER_OPACITY_DEFAULT,
            fit: !!existing?.fit,
            tile: !!existing?.tile,
        };
        applyWallpaperSettings(settings);
        if (!saveWallpaperSettings(settings)) {
            alert("Wallpaper applied, but couldn't be saved for next time.");
        }
        clearColorSchemeOverride("color-wallpaper-backdrop");
    };
    document.getElementById("btn-wallpaper")?.addEventListener("click", () => {
        const useUrl = confirm(
            "Click OK to paste an image URL.\n" +
            "Click Cancel to browse for a local image file instead."
        );
        if (!useUrl) {
            fileInput?.click();
            return;
        }
        const url = (prompt("Paste an image URL:") || "").trim();
        if (!url) return;
        if (!isHttpUrl(url)) {
            alert("That doesn't look like a valid http(s) URL.");
            return;
        }
        const target = confirm(targetChoiceText) ? "main" : "tiles";
        applyPickedImage(url, target);
    });
    fileInput?.addEventListener("change", () => {
        const file = fileInput.files?.[0];
        if (!file) return;
        const reader = new FileReader();
        reader.onload = () => {
            const target = confirm(targetChoiceText) ? "main" : "tiles";
            applyPickedImage(reader.result, target);
        };
        reader.onerror = () => {
            console.error("Failed to read wallpaper file", reader.error);
            alert("Failed to read that image file.");
        };
        reader.readAsDataURL(file);
        fileInput.value = "";
    });
    const nudgeOpacity = (delta) => {
        const current = loadWallpaperSettings();
        if (!current?.image) {
            alert("Browse for a wallpaper image first (WP button).");
            return;
        }
        const nextOpacity = Math.min(
            WALLPAPER_OPACITY_MAX,
            Math.max(WALLPAPER_OPACITY_MIN, Math.round((current.opacity + delta) * 100) / 100)
        );
        const settings = { ...current, opacity: nextOpacity };
        applyWallpaperSettings(settings);
        saveWallpaperSettings(settings);
    };
    document.getElementById("btn-wallpaper-opacity-up")?.addEventListener("click", () => {
        nudgeOpacity(WALLPAPER_OPACITY_STEP);
    });
    document.getElementById("btn-wallpaper-opacity-down")?.addEventListener("click", () => {
        nudgeOpacity(-WALLPAPER_OPACITY_STEP);
    });
    document.getElementById("btn-wallpaper-clear-themes")?.addEventListener("click", () => {
        applyWallpaperSettings(null);
        localStorage.removeItem(WALLPAPER_STORAGE_KEY);
        clearColorSchemeOverride("color-wallpaper-backdrop");
    });
    const fitCheckbox = document.getElementById("wallpaper-fit-checkbox");
    const tileCheckbox = document.getElementById("wallpaper-tile-checkbox");
    fitCheckbox?.addEventListener("change", () => {
        const current = loadWallpaperSettings();
        if (!current?.image) {
            fitCheckbox.checked = false;
            alert("Browse for a wallpaper image first (WP button).");
            return;
        }
        const settings = { ...current, fit: fitCheckbox.checked };
        applyWallpaperSettings(settings);
        saveWallpaperSettings(settings);
    });
    tileCheckbox?.addEventListener("change", () => {
        const current = loadWallpaperSettings();
        if (!current?.image) {
            tileCheckbox.checked = false;
            alert("Browse for a wallpaper image first (WP button).");
            return;
        }
        const settings = { ...current, tile: tileCheckbox.checked };
        applyWallpaperSettings(settings);
        saveWallpaperSettings(settings);
    });
    const savedWallpaper = loadWallpaperSettings();
    if (fitCheckbox) fitCheckbox.checked = !!savedWallpaper?.fit;
    if (tileCheckbox) tileCheckbox.checked = !!savedWallpaper?.tile;
    const nudgeStatPanelImageOpacity = (delta) => {
        const current = loadStatPanelImageSettings();
        if (!current?.image) {
            alert("Set an info panels background image first (WP button, then choose Info Panels).");
            return;
        }
        const nextOpacity = Math.min(
            STAT_PANEL_IMAGE_OPACITY_MAX,
            Math.max(STAT_PANEL_IMAGE_OPACITY_MIN, Math.round((current.opacity + delta) * 100) / 100)
        );
        const settings = { ...current, opacity: nextOpacity };
        applyStatPanelImageSettings(settings);
        saveStatPanelImageSettings(settings);
    };
    document.getElementById("btn-info-panel-image-opacity-up")?.addEventListener("click", () => {
        nudgeStatPanelImageOpacity(STAT_PANEL_IMAGE_OPACITY_STEP);
    });
    document.getElementById("btn-info-panel-image-opacity-down")?.addEventListener("click", () => {
        nudgeStatPanelImageOpacity(-STAT_PANEL_IMAGE_OPACITY_STEP);
    });
    document.getElementById("btn-worker-list-opacity-up")?.addEventListener("click", () => nudgeWorkerListOpacity(WORKER_LIST_OPACITY_STEP));
    document.getElementById("btn-worker-list-opacity-down")?.addEventListener("click", () => nudgeWorkerListOpacity(-WORKER_LIST_OPACITY_STEP));
    document.getElementById("btn-info-panel-image-clear")?.addEventListener("click", () => {
        applyStatPanelImageSettings(null);
        localStorage.removeItem(STAT_PANEL_IMAGE_STORAGE_KEY);
    });
    const statPanelImageFitSelect = document.getElementById("info-panel-image-fit-select");
    statPanelImageFitSelect?.addEventListener("change", () => {
        const current = loadStatPanelImageSettings();
        if (!current?.image) {
            statPanelImageFitSelect.value = STAT_PANEL_IMAGE_FIT_DEFAULT;
            alert("Set an info panels background image first (WP button, then choose Info Panels).");
            return;
        }
        const settings = { ...current, fit: statPanelImageFitSelect.value };
        applyStatPanelImageSettings(settings);
        saveStatPanelImageSettings(settings);
    });
    if (statPanelImageFitSelect) {
        const savedStatPanelImage = loadStatPanelImageSettings();
        statPanelImageFitSelect.value = STAT_PANEL_IMAGE_FIT_MAP[savedStatPanelImage?.fit] ? savedStatPanelImage.fit : STAT_PANEL_IMAGE_FIT_DEFAULT;
    }
}
function initStatPanelStyleControls() {
    const readAndApply = () => {
        const settings = {
            shape: document.getElementById("info-panel-shape-select")?.value || STAT_PANEL_STYLE_DEFAULT.shape,
            size: document.getElementById("info-panel-size-select")?.value || STAT_PANEL_STYLE_DEFAULT.size,
            layout: document.getElementById("info-panel-layout-select")?.value || STAT_PANEL_STYLE_DEFAULT.layout,
            title: document.getElementById("info-panel-title-select")?.value || STAT_PANEL_STYLE_DEFAULT.title,
        };
        applyStatPanelStyle(settings);
        saveStatPanelStyle(settings);
    };
    document.getElementById("info-panel-shape-select")?.addEventListener("change", readAndApply);
    document.getElementById("info-panel-size-select")?.addEventListener("change", readAndApply);
    document.getElementById("info-panel-layout-select")?.addEventListener("change", readAndApply);
    document.getElementById("info-panel-title-select")?.addEventListener("change", readAndApply);
    applyStatPanelStyle(loadStatPanelStyle());
}
const PAGE_ALIGN_STORAGE_KEY = "rigcontrol_page_align";
const PAGE_ALIGN_DEFAULT = "centered";
function loadPageAlign() {
    const saved = localStorage.getItem(PAGE_ALIGN_STORAGE_KEY);
    return saved === "left" ? "left" : PAGE_ALIGN_DEFAULT;
}
function savePageAlign(align) {
    localStorage.setItem(PAGE_ALIGN_STORAGE_KEY, align);
}
function applyPageAlign(align) {
    const value = align === "left" ? "left" : PAGE_ALIGN_DEFAULT;
    document.body.classList.toggle("layout-left", value === "left");
    const select = document.getElementById("page-align-select");
    if (select) select.value = value;
}
const TAB_ALIGN_STORAGE_KEY = "rigcontrol_tab_align";
function loadTabAlign() {
    try { return localStorage.getItem(TAB_ALIGN_STORAGE_KEY) === "left" ? "left" : "centered"; } catch (e) { return "centered"; }
}
function applyTabAlign(mode) {
    const value = mode === "left" ? "left" : "centered";
    document.body.classList.toggle("tabs-align-left", value === "left");
    const select = document.getElementById("tab-align-select");
    if (select) select.value = value;
}
function applyThemeDataTabAlign(data) {
    if (!data || (data.tabAlign !== "centered" && data.tabAlign !== "left")) return;
    try { localStorage.setItem(TAB_ALIGN_STORAGE_KEY, data.tabAlign); } catch (e) {}
    applyTabAlign(data.tabAlign);
}
function initTabAlignControl() {
    const select = document.getElementById("tab-align-select");
    select?.addEventListener("change", () => {
        const value = select.value === "left" ? "left" : "centered";
        applyTabAlign(value);
        try { localStorage.setItem(TAB_ALIGN_STORAGE_KEY, value); } catch (e) {}
    });
    applyTabAlign(loadTabAlign());
}
const TOOLBAR_ALIGN_STORAGE_KEY = "rigcontrol_toolbar_align";
function loadToolbarAlign() {
    try { return localStorage.getItem(TOOLBAR_ALIGN_STORAGE_KEY) === "left" ? "left" : "centered"; } catch (e) { return "centered"; }
}
function applyToolbarAlign(mode) {
    const value = mode === "left" ? "left" : "centered";
    document.body.classList.toggle("toolbar-align-left", value === "left");
    const select = document.getElementById("toolbar-align-select");
    if (select) select.value = value;
}
function applyThemeDataToolbarAlign(data) {
    if (!data || (data.toolbarAlign !== "centered" && data.toolbarAlign !== "left")) return;
    try { localStorage.setItem(TOOLBAR_ALIGN_STORAGE_KEY, data.toolbarAlign); } catch (e) {}
    applyToolbarAlign(data.toolbarAlign);
}
function initToolbarAlignControl() {
    const select = document.getElementById("toolbar-align-select");
    select?.addEventListener("change", () => {
        const value = select.value === "left" ? "left" : "centered";
        applyToolbarAlign(value);
        try { localStorage.setItem(TOOLBAR_ALIGN_STORAGE_KEY, value); } catch (e) {}
    });
    applyToolbarAlign(loadToolbarAlign());
}
const WORKERS_ALIGN_STORAGE_KEY = "rigcontrol_workers_align";
function loadWorkersAlign() {
    try {
        const saved = localStorage.getItem(WORKERS_ALIGN_STORAGE_KEY);
        if (saved) return saved === "left" ? "left" : "centered";
        return localStorage.getItem(PAGE_ALIGN_STORAGE_KEY) === "workers-left" ? "left" : "centered";
    } catch (e) { return "centered"; }
}
function applyWorkersAlign(mode) {
    const value = mode === "left" ? "left" : "centered";
    document.body.classList.toggle("layout-workers-left", value === "left");
    const select = document.getElementById("workers-align-select");
    if (select) select.value = value;
}
function applyThemeDataWorkersAlign(data) {
    if (!data || (data.workersAlign !== "centered" && data.workersAlign !== "left")) return;
    try { localStorage.setItem(WORKERS_ALIGN_STORAGE_KEY, data.workersAlign); } catch (e) {}
    applyWorkersAlign(data.workersAlign);
}
function initWorkersAlignControl() {
    const select = document.getElementById("workers-align-select");
    select?.addEventListener("change", () => {
        const value = select.value === "left" ? "left" : "centered";
        applyWorkersAlign(value);
        try { localStorage.setItem(WORKERS_ALIGN_STORAGE_KEY, value); } catch (e) {}
    });
    applyWorkersAlign(loadWorkersAlign());
}
const INFO_ALIGN_STORAGE_KEY = "rigcontrol_info_align";
function loadInfoAlign() {
    try { return localStorage.getItem(INFO_ALIGN_STORAGE_KEY) === "left" ? "left" : "centered"; } catch (e) { return "centered"; }
}
function applyInfoAlign(mode) {
    const value = mode === "left" ? "left" : "centered";
    document.body.classList.toggle("info-align-left", value === "left");
    const select = document.getElementById("info-align-select");
    if (select) select.value = value;
}
function applyThemeDataInfoAlign(data) {
    if (!data || (data.infoAlign !== "centered" && data.infoAlign !== "left")) return;
    try { localStorage.setItem(INFO_ALIGN_STORAGE_KEY, data.infoAlign); } catch (e) {}
    applyInfoAlign(data.infoAlign);
}
function initInfoAlignControl() {
    const select = document.getElementById("info-align-select");
    select?.addEventListener("change", () => {
        const value = select.value === "left" ? "left" : "centered";
        applyInfoAlign(value);
        try { localStorage.setItem(INFO_ALIGN_STORAGE_KEY, value); } catch (e) {}
    });
    applyInfoAlign(loadInfoAlign());
}
const TAB_LAYOUT_STORAGE_KEY = "rigcontrol_tab_layout";
const TAB_LAYOUT_DEFAULT = "top";
function loadTabLayout() {
    try {
        const saved = localStorage.getItem(TAB_LAYOUT_STORAGE_KEY);
        return saved === "top" || saved === "side" ? saved : TAB_LAYOUT_DEFAULT;
    } catch (e) {
        return TAB_LAYOUT_DEFAULT;
    }
}
function saveTabLayout(mode) {
    try { localStorage.setItem(TAB_LAYOUT_STORAGE_KEY, mode); } catch (e) {}
}
function placeWorkerDetailBar() {
    const bar = document.getElementById("worker-detail-bar");
    const wrap = document.getElementById("sticky-top-wrap");
    const tabs = document.getElementById("view-tabs");
    if (!bar || !wrap) return;
    if (tabs && tabs.parentElement === wrap) tabs.insertAdjacentElement("afterend", bar);
    else wrap.appendChild(bar);
}
function applyTabLayout(mode) {
    const value = mode === "side" ? "side" : mode === "top" ? "top" : TAB_LAYOUT_DEFAULT;
    document.body.classList.toggle("tabs-top", value === "top");
    const tabs = document.getElementById("view-tabs");
    if (tabs) {
        const target = document.getElementById(value === "top" ? "sticky-top-wrap" : "side-nav");
        if (target && tabs.parentElement !== target) target.appendChild(tabs);
    }
    placeWorkerDetailBar();
    const select = document.getElementById("tab-layout-select");
    if (select) select.value = value;
    window.dispatchEvent(new Event("resize"));
}
const INFO_LABEL_STORAGE_KEY = "rigcontrol_info_label_style";
const INFO_LABEL_DEFAULT = { style: "default", border: "none" };
const INFO_LABEL_STYLES = ["default", "normal", "bold", "italic"];
const INFO_LABEL_BORDERS = ["none", "line", "box", "rounded"];
function loadInfoLabelStyle() {
    try {
        const saved = JSON.parse(localStorage.getItem(INFO_LABEL_STORAGE_KEY) || "null") || {};
        return {
            style: INFO_LABEL_STYLES.includes(saved.style) ? saved.style : INFO_LABEL_DEFAULT.style,
            border: INFO_LABEL_BORDERS.includes(saved.border) ? saved.border : INFO_LABEL_DEFAULT.border,
        };
    } catch (e) {
        return { ...INFO_LABEL_DEFAULT };
    }
}
function saveInfoLabelStyle(settings) {
    try { localStorage.setItem(INFO_LABEL_STORAGE_KEY, JSON.stringify(settings)); } catch (e) {}
}
function applyInfoLabelStyle(settings) {
    const style = INFO_LABEL_STYLES.includes(settings?.style) ? settings.style : INFO_LABEL_DEFAULT.style;
    const border = INFO_LABEL_BORDERS.includes(settings?.border) ? settings.border : INFO_LABEL_DEFAULT.border;
    document.body.dataset.infoLabelStyle = style;
    document.body.dataset.infoLabelBorder = border;
    const styleSelect = document.getElementById("info-label-style-select");
    if (styleSelect) styleSelect.value = style;
    const borderSelect = document.getElementById("info-label-border-select");
    if (borderSelect) borderSelect.value = border;
}
function applyThemeDataInfoLabel(data) {
    if (!data || (data.infoLabelStyle === undefined && data.infoLabelBorder === undefined)) return;
    const existing = loadInfoLabelStyle();
    const settings = {
        style: typeof data.infoLabelStyle === "string" ? data.infoLabelStyle : existing.style,
        border: typeof data.infoLabelBorder === "string" ? data.infoLabelBorder : existing.border,
    };
    applyInfoLabelStyle(settings);
    saveInfoLabelStyle(settings);
}
const TAB_DEFAULT_STATUS = {
    "wallet-status": () => `${wallets.length} wallet${wallets.length === 1 ? "" : "s"}`,
    "stats-status": () => _lastStatsResp ? `${_lastStatsResp.count ?? (_lastStatsResp.entries || []).length} entries` : "Choose a worker and press Load",
    "statuslog-status": () => "No entries loaded",
};
function refreshTabDefaultStatus(id) {
    const el = document.getElementById(id);
    const fn = TAB_DEFAULT_STATUS[id];
    if (!el || !fn) return;
    if (el.textContent !== "" && !(el.dataset.defaultStatus && el.textContent.startsWith(el.dataset.defaultStatus))) return;
    const text = fn();
    el.dataset.defaultStatus = text;
    if (el.textContent !== text) el.textContent = text;
}
function initTabDefaultStatus() {
    Object.keys(TAB_DEFAULT_STATUS).forEach((id) => {
        const el = document.getElementById(id);
        if (!el) return;
        new MutationObserver(() => { if (el.textContent === "") refreshTabDefaultStatus(id); })
            .observe(el, { childList: true, characterData: true, subtree: true });
        refreshTabDefaultStatus(id);
    });
}
function initInfoLabelControls() {
    const readAndApply = () => {
        const settings = {
            style: document.getElementById("info-label-style-select")?.value || INFO_LABEL_DEFAULT.style,
            border: document.getElementById("info-label-border-select")?.value || INFO_LABEL_DEFAULT.border,
        };
        applyInfoLabelStyle(settings);
        saveInfoLabelStyle(settings);
    };
    document.getElementById("info-label-style-select")?.addEventListener("change", readAndApply);
    document.getElementById("info-label-border-select")?.addEventListener("change", readAndApply);
    document.getElementById("btn-clear-color-info-label-bg")?.addEventListener("click", () => setColorSchemeOverrideTransparent("color-info-label-bg"));
    applyInfoLabelStyle(loadInfoLabelStyle());
}
const SUBTAB_STYLE_STORAGE_KEY = "rigcontrol_subtab_style";
const SUBTAB_STYLE_DEFAULT = "underline";
function loadSubTabStyle() {
    try {
        const saved = localStorage.getItem(SUBTAB_STYLE_STORAGE_KEY);
        return saved === "pill" || saved === "underline" ? saved : SUBTAB_STYLE_DEFAULT;
    } catch (e) {
        return SUBTAB_STYLE_DEFAULT;
    }
}
function applySubTabStyle(mode) {
    const value = mode === "pill" ? "pill" : SUBTAB_STYLE_DEFAULT;
    document.body.classList.toggle("subtabs-pill", value === "pill");
    const select = document.getElementById("subtab-style-select");
    if (select) select.value = value;
}
function applyThemeDataSubTabStyle(data) {
    if (!data || (data.subTabStyle !== "underline" && data.subTabStyle !== "pill")) return;
    try { localStorage.setItem(SUBTAB_STYLE_STORAGE_KEY, data.subTabStyle); } catch (e) {}
    applySubTabStyle(data.subTabStyle);
}
function initSubTabStyleControl() {
    const select = document.getElementById("subtab-style-select");
    select?.addEventListener("change", () => {
        const value = select.value === "pill" ? "pill" : SUBTAB_STYLE_DEFAULT;
        applySubTabStyle(value);
        try { localStorage.setItem(SUBTAB_STYLE_STORAGE_KEY, value); } catch (e) {}
    });
    applySubTabStyle(loadSubTabStyle());
}
function applyThemeDataPageAlign(data) {
    if (!data || (data.pageAlign !== "centered" && data.pageAlign !== "left")) return;
    savePageAlign(data.pageAlign);
    applyPageAlign(data.pageAlign);
}
function applyThemeDataTabLayout(data) {
    if (!data || (data.tabLayout !== "top" && data.tabLayout !== "side")) return;
    saveTabLayout(data.tabLayout);
    applyTabLayout(data.tabLayout);
}
function initTabLayoutControl() {
    const select = document.getElementById("tab-layout-select");
    select?.addEventListener("change", () => {
        const value = select.value === "side" ? "side" : "top";
        applyTabLayout(value);
        saveTabLayout(value);
    });
    applyTabLayout(loadTabLayout());
}
function initPageAlignControl() {
    const select = document.getElementById("page-align-select");
    select?.addEventListener("change", () => {
        const value = select.value === "left" ? "left" : PAGE_ALIGN_DEFAULT;
        applyPageAlign(value);
        savePageAlign(value);
    });
    applyPageAlign(loadPageAlign());
}
function initToolbarBtnStyleControls() {
    const readAndApplyStyle = () => {
        const settings = {
            shape: document.getElementById("toolbar-btn-shape-select")?.value || TOOLBAR_BTN_STYLE_DEFAULT.shape,
            size: document.getElementById("toolbar-btn-size-select")?.value || TOOLBAR_BTN_STYLE_DEFAULT.size,
        };
        applyToolbarBtnStyle(settings);
        saveToolbarBtnStyle(settings);
    };
    document.getElementById("toolbar-btn-shape-select")?.addEventListener("change", readAndApplyStyle);
    document.getElementById("toolbar-btn-size-select")?.addEventListener("change", readAndApplyStyle);
    applyToolbarBtnStyle(loadToolbarBtnStyle());
    const lockCheckbox = document.getElementById("toolbar-style-lock-checkbox");
    if (lockCheckbox) {
        lockCheckbox.checked = loadToolbarBtnLock();
        lockCheckbox.addEventListener("change", () => {
            saveToolbarBtnLock(lockCheckbox.checked);
        });
    }
    const savedIcons = loadToolbarBtnIcons();
    applyToolbarBtnIcons(savedIcons);
    let lastFocusedToolbarIconInput = null;
    for (const id of Object.keys(TOOLBAR_BTN_ICON_DEFAULTS)) {
        const input = document.getElementById(`toolbar-icon-input-${id}`);
        if (!input) continue;
        input.addEventListener("focus", () => { lastFocusedToolbarIconInput = input; });
        input.addEventListener("input", () => { delete input.dataset.srcValue; });
        input.addEventListener("change", () => {
            const current = loadToolbarBtnIcons();
            const val = input.dataset.srcValue || input.value;
            if (val.trim() === "" || val === TOOLBAR_BTN_ICON_DEFAULTS[id]) {
                delete current[id];
            } else {
                current[id] = val;
            }
            saveToolbarBtnIcons(current);
            applyToolbarBtnIcons(current);
        });
    }
    const savedTabIcons = loadTabIcons();
    applyTabIcons(savedTabIcons);
    for (const key of Object.keys(TAB_ICON_DEFAULTS)) {
        const input = document.getElementById(`tab-icon-input-${key}`);
        if (!input) continue;
        input.addEventListener("focus", () => { lastFocusedToolbarIconInput = input; });
        input.addEventListener("input", () => { delete input.dataset.srcValue; });
        input.addEventListener("change", () => {
            const current = loadTabIcons();
            const val = input.dataset.srcValue || input.value;
            if (val.trim() === "" || val === TAB_ICON_DEFAULTS[key]) {
                delete current[key];
            } else {
                current[key] = val;
            }
            saveTabIcons(current);
            applyTabIcons(current);
        });
    }
    document.getElementById("btn-tab-icons-reset-all")?.addEventListener("click", () => {
        if (!confirm("Restore every tab icon back to its default?")) return;
        localStorage.removeItem(TAB_ICON_STORAGE_KEY);
        applyTabIcons({});
    });
    document.getElementById("btn-toolbar-icon-picker-apply")?.addEventListener("click", () => {
        const picker = document.getElementById("toolbar-icon-picker-select");
        if (!picker) return;
        const target = lastFocusedToolbarIconInput
            || document.getElementById(document.getElementById("toolbar-icon-field-select")?.value || "")
            || document.getElementById(`toolbar-icon-input-${Object.keys(TOOLBAR_BTN_ICON_DEFAULTS)[0]}`);
        if (!target) return;
        const rawVal = picker.value;
        if (isImageIconValue(rawVal)) {
            const selectedOption = picker.options[picker.selectedIndex];
            target.value = selectedOption ? selectedOption.textContent : rawVal;
            target.dataset.srcValue = rawVal;
        } else {
            target.value = rawVal;
            delete target.dataset.srcValue;
        }
        target.dispatchEvent(new Event("change"));
        target.focus();
    });
    for (const entry of loadToolbarCustomIcons()) {
        const option = document.createElement("option");
        option.value = entry.src;
        option.textContent = entry.label;
        document.getElementById("toolbar-icon-picker-select")?.appendChild(option);
    }
    initToolbarIconPickerList();
    initIconFieldSelect(".color-scheme-group-toolbar-icons", "toolbar-icon-field-select");
    initIconFieldSelect(".color-scheme-group-tab-icons", "tab-icon-field-select");
}
function initIconFieldSelect(groupSelector, selectId) {
    const group = document.querySelector(groupSelector);
    if (!group || document.getElementById(selectId)) return;
    const fields = Array.from(group.querySelectorAll(".toolbar-icon-field")).filter((f) => f.querySelector(".toolbar-icon-input"));
    if (!fields.length) return;
    const select = document.createElement("select");
    select.id = selectId;
    select.className = "cmd-select toolbar-icon-field-select";
    select.title = "Pick which one to edit";
    fields.forEach((f) => {
        const input = f.querySelector(".toolbar-icon-input");
        const opt = document.createElement("option");
        opt.value = input.id;
        opt.textContent = (f.querySelector("label")?.textContent || input.id).trim();
        select.appendChild(opt);
    });
    fields.forEach((f) => f.classList.add("toolbar-icon-field-managed"));
    const show = () => {
        fields.forEach((f) => f.classList.toggle("toolbar-icon-field-hidden", f.querySelector(".toolbar-icon-input").id !== select.value));
    };
    select.addEventListener("change", () => {
        show();
        document.getElementById(select.value)?.focus();
    });
    show();
    fields[0].parentElement.insertBefore(select, fields[0]);
}
function renderToolbarIconPickerList() {
    const picker = document.getElementById("toolbar-icon-picker-select");
    const list = document.getElementById("toolbar-icon-picker-list");
    if (!picker || !list) return;
    list.innerHTML = "";
    const customSrcs = new Set(loadToolbarCustomIcons().map(entry => entry.src));
    Array.from(picker.options).forEach(option => {
        const item = document.createElement("div");
        item.className = "toolbar-icon-picker-list-item";
        const nameEl = document.createElement("span");
        nameEl.className = "toolbar-icon-picker-list-item-name";
        nameEl.textContent = option.textContent;
        item.appendChild(nameEl);
        nameEl.addEventListener("click", () => {
            picker.value = option.value;
            const label = document.getElementById("toolbar-icon-picker-selected-label");
            if (label) label.textContent = option.textContent;
            closeToolbarIconPickerDropdown();
        });
        if (customSrcs.has(option.value)) {
            const deleteBtn = document.createElement("button");
            deleteBtn.type = "button";
            deleteBtn.className = "toolbar-icon-picker-list-item-delete";
            deleteBtn.title = `Delete "${option.textContent}"`;
            deleteBtn.textContent = "✕";
            item.appendChild(deleteBtn);
            deleteBtn.addEventListener("click", (evt) => {
                evt.stopPropagation();
                if (!confirm(`Delete custom icon "${option.textContent}"?`)) return;
                const wasSelected = picker.value === option.value;
                const remaining = loadToolbarCustomIcons().filter(entry => entry.src !== option.value);
                saveToolbarCustomIcons(remaining);
                option.remove();
                if (wasSelected) {
                    picker.selectedIndex = 0;
                    const label = document.getElementById("toolbar-icon-picker-selected-label");
                    if (label) label.textContent = picker.options[0]?.textContent || "Pick icon...";
                }
                renderToolbarIconPickerList();
            });
        }
        list.appendChild(item);
    });
}
function openToolbarIconPickerDropdown() {
    document.getElementById("toolbar-icon-picker-list")?.classList.remove("hidden");
    renderToolbarIconPickerList();
}
function closeToolbarIconPickerDropdown() {
    document.getElementById("toolbar-icon-picker-list")?.classList.add("hidden");
}
function toggleToolbarIconPickerDropdown() {
    const list = document.getElementById("toolbar-icon-picker-list");
    if (!list) return;
    if (list.classList.contains("hidden")) {
        openToolbarIconPickerDropdown();
    } else {
        closeToolbarIconPickerDropdown();
    }
}
function initToolbarIconPickerList() {
    const picker = document.getElementById("toolbar-icon-picker-select");
    const label = document.getElementById("toolbar-icon-picker-selected-label");
    if (picker && label) label.textContent = picker.options[picker.selectedIndex]?.textContent || "Pick icon...";
    document.getElementById("btn-toolbar-icon-picker-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleToolbarIconPickerDropdown();
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("toolbar-icon-picker-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeToolbarIconPickerDropdown();
        }
    });
    const toolbarIconFileInput = document.getElementById("toolbar-icon-file-input");
    document.getElementById("btn-toolbar-icon-load")?.addEventListener("click", () => {
        const useUrl = confirm(
            "Click OK to paste an image URL.\n" +
            "Click Cancel to browse for a local image file instead."
        );
        if (!useUrl) {
            toolbarIconFileInput?.click();
            return;
        }
        const url = (prompt("Paste an icon image URL:") || "").trim();
        if (!url) return;
        if (!isHttpUrl(url)) {
            alert("That doesn't look like a valid http(s) URL.");
            return;
        }
        const urlFallbackName = (url.split("/").pop() || url).split("?")[0] || url;
        const urlLabel = (prompt("Name this icon (shown in the dropdown list):", urlFallbackName) || "").trim();
        if (!urlLabel) return;
        addToolbarCustomIconOption(url, urlLabel);
    });
    toolbarIconFileInput?.addEventListener("change", () => {
        const file = toolbarIconFileInput.files?.[0];
        if (!file) return;
        const reader = new FileReader();
        reader.onload = () => {
            const fileLabel = (prompt("Name this icon (shown in the dropdown list):", file.name) || "").trim();
            if (!fileLabel) return;
            addToolbarCustomIconOption(reader.result, fileLabel);
        };
        reader.onerror = () => {
            console.error("Failed to read icon file", reader.error);
            alert("Failed to read that image file.");
        };
        reader.readAsDataURL(file);
        toolbarIconFileInput.value = "";
    });
    document.getElementById("btn-toolbar-icons-reset-all")?.addEventListener("click", () => {
        if (!confirm("Reset all toolbar button icons/text back to the defaults?")) return;
        saveToolbarBtnIcons({});
        applyToolbarBtnIcons({});
    });
}
let serverColorSchemes = {};
const ACTIVE_THEME_NAME_KEY = "rigcontrol_active_theme_name";
function setActiveThemeName(name) {
    selectedServerSchemeName = name || null;
    if (name) localStorage.setItem(ACTIVE_THEME_NAME_KEY, name);
    else localStorage.removeItem(ACTIVE_THEME_NAME_KEY);
}
let selectedServerSchemeName = localStorage.getItem(ACTIVE_THEME_NAME_KEY) || null;
async function fetchServerColorSchemes() {
    try {
        const res = await fetch(`${BASE_PATH}/api/color-schemes`);
        if (!res.ok) throw new Error(`Failed to load themes (${res.status})`);
        serverColorSchemes = await res.json();
    } catch (err) {
        console.error("Failed to load saved themes from server", err);
        serverColorSchemes = {};
    }
    renderColorSchemeList();
}
function renderColorSchemeList() {
    const list = document.getElementById("color-scheme-list");
    if (!list) return;
    list.innerHTML = "";
    const names = Object.keys(serverColorSchemes).sort((a, b) => a.localeCompare(b));
    if (names.length === 0) {
        const empty = document.createElement("div");
        empty.className = "color-scheme-list-empty";
        empty.textContent = "No saved themes yet";
        list.appendChild(empty);
        return;
    }
    names.forEach(name => {
        const item = document.createElement("div");
        item.className = "color-scheme-list-item";
        if (name === selectedServerSchemeName) item.classList.add("selected");
        const nameEl = document.createElement("span");
        nameEl.className = "color-scheme-list-item-name";
        nameEl.textContent = name;
        nameEl.title = "Click to select, double-click to load";
        item.appendChild(nameEl);
        const deleteBtn = document.createElement("button");
        deleteBtn.type = "button";
        deleteBtn.className = "color-scheme-list-item-delete";
        deleteBtn.title = `Delete "${name}"`;
        deleteBtn.textContent = "\u2715";
        item.appendChild(deleteBtn);
        nameEl.addEventListener("click", () => {
            setActiveThemeName(name);
            const label = document.getElementById("color-scheme-selected-label");
            if (label) label.textContent = name;
            list.querySelectorAll(".color-scheme-list-item.selected")
                .forEach(el => el.classList.remove("selected"));
            item.classList.add("selected");
        });
        nameEl.addEventListener("dblclick", (evt) => {
            evt.stopPropagation();
            setActiveThemeName(name);
            const label = document.getElementById("color-scheme-selected-label");
            if (label) label.textContent = name;
            loadSelectedColorSchemeIntoCurrentSession();
            closeColorSchemeListDropdown();
        });
        deleteBtn.addEventListener("click", async (evt) => {
            evt.stopPropagation();
            if (!confirm(`Delete saved theme "${name}"?`)) return;
            try {
                const res = await fetch(`${BASE_PATH}/api/color-schemes/${encodeURIComponent(name)}`, {
                    method: "DELETE",
                });
                if (!res.ok) {
                    let detail = `HTTP ${res.status}`;
                    try {
                        const body = await res.json();
                        if (body?.detail) detail = body.detail;
                    } catch (_) { }
                    throw new Error(detail);
                }
                if (selectedServerSchemeName === name) {
                    setActiveThemeName(null);
                    const label = document.getElementById("color-scheme-selected-label");
                    if (label) label.textContent = "Select theme...";
                }
                await fetchServerColorSchemes();
            } catch (err) {
                console.error("Failed to delete theme", err);
                alert(`Failed to delete "${name}":\n${err.message || err}`);
            }
        });
        list.appendChild(item);
    });
}
function openColorSchemeListDropdown() {
    document.getElementById("color-scheme-list")?.classList.remove("hidden");
    fetchServerColorSchemes();
}
function closeColorSchemeListDropdown() {
    document.getElementById("color-scheme-list")?.classList.add("hidden");
}
function toggleColorSchemeListDropdown() {
    const list = document.getElementById("color-scheme-list");
    if (!list) return;
    if (list.classList.contains("hidden")) {
        openColorSchemeListDropdown();
    } else {
        closeColorSchemeListDropdown();
    }
}
async function saveColorSchemeToServerAndConfirm(name, data) {
    const res = await fetch(`${BASE_PATH}/api/color-schemes`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name, data }),
    });
    if (!res.ok) throw new Error(`Failed to save (${res.status})`);
    await fetchServerColorSchemes();
    const confirmedSaved = Object.prototype.hasOwnProperty.call(serverColorSchemes, name);
    if (!confirmedSaved) {
        alert(`Save request succeeded, but "${name}" was not found when re-checking the server. Please try again.`);
        return false;
    }
    setActiveThemeName(name);
    const label = document.getElementById("color-scheme-selected-label");
    if (label) label.textContent = name;
    return true;
}
const INVALID_FILENAME_CHARS_RE = /[\\/:*?"<>|\x00-\x1f]/;
function getInvalidFilenameChars(name) {
    const found = new Set();
    for (const ch of name) {
        if (INVALID_FILENAME_CHARS_RE.test(ch)) found.add(ch);
    }
    return Array.from(found);
}
async function saveCurrentColorSchemeToServer() {
    let name = prompt("Save current theme as:", selectedServerSchemeName || "");
    if (!name) return;
    while (true) {
        const trimmed = name.trim();
        const badChars = trimmed ? getInvalidFilenameChars(trimmed) : [];
        if (!trimmed) {
            name = prompt("Theme name can't be empty. Save current theme as:", "");
        } else if (badChars.length) {
            name = prompt(
                `That name can't contain ${badChars.map(c => `"${c}"`).join(", ")} (not allowed in filenames). Save current theme as:`,
                trimmed.split("").filter(c => !INVALID_FILENAME_CHARS_RE.test(c)).join("")
            );
        } else {
            name = trimmed;
            break;
        }
        if (!name) return;
    }
    try {
        const data = buildCurrentColorSchemeData();
        await saveColorSchemeToServerAndConfirm(name, data);
    } catch (err) {
        console.error("Failed to save theme to server", err);
        alert("Failed to save theme to the server.");
    }
}
function buildCurrentColorSchemeData() {
    const data = loadColorSchemeOverrides();
    const wallpaper = loadWallpaperSettings();
    if (isHttpUrl(wallpaper?.image)) {
        data.wallpaperUrl = wallpaper.image;
        if (typeof wallpaper.opacity === "number") data.wallpaperOpacity = wallpaper.opacity;
        if (typeof wallpaper.fit === "boolean") data.wallpaperFit = wallpaper.fit;
        if (typeof wallpaper.tile === "boolean") data.wallpaperTile = wallpaper.tile;
    }
    data.workerListOpacity = currentWorkerListOpacity();
    const statPanelImage = loadStatPanelImageSettings();
    if (isHttpUrl(statPanelImage?.image)) {
        data.infoPanelImageUrl = statPanelImage.image;
        if (typeof statPanelImage.opacity === "number") data.infoPanelImageOpacity = statPanelImage.opacity;
        if (typeof statPanelImage.fit === "string") data.infoPanelImageFit = statPanelImage.fit;
    }
    const panelStyle = loadStatPanelStyle();
    data.infoPanelShape = panelStyle.shape;
    data.infoPanelSize = panelStyle.size;
    data.infoPanelLayout = panelStyle.layout;
    data.infoPanelTitle = panelStyle.title;
    const toolbarBtnStyle = loadToolbarBtnStyle();
    data.toolbarBtnShape = toolbarBtnStyle.shape;
    data.toolbarBtnSize = toolbarBtnStyle.size;
    data.actionOutputIndicatorOff = isActionOutputIndicatorOff();
    data.tabLayout = loadTabLayout();
    data.subTabStyle = loadSubTabStyle();
    const infoLabel = loadInfoLabelStyle();
    data.infoLabelStyle = infoLabel.style;
    data.infoLabelBorder = infoLabel.border;
    data.pageAlign = loadPageAlign();
    data.tabAlign = loadTabAlign();
    data.toolbarAlign = loadToolbarAlign();
    data.workersAlign = loadWorkersAlign();
    data.infoAlign = loadInfoAlign();
    data.infoPanelsHidden = Array.from(loadHiddenInfoPanels());
    const toolbarBtnIcons = loadToolbarBtnIcons();
    if (Object.keys(toolbarBtnIcons).length > 0) data.toolbarBtnIcons = toolbarBtnIcons;
    return data;
}
function exportCurrentColorSchemeToFile() {
    let name = prompt("Export current theme as:", selectedServerSchemeName || "");
    if (!name) return;
    while (true) {
        const trimmed = name.trim();
        const badChars = trimmed ? getInvalidFilenameChars(trimmed) : [];
        if (!trimmed) {
            name = prompt("Theme name can't be empty. Export current theme as:", "");
        } else if (badChars.length) {
            name = prompt(
                `That name can't contain ${badChars.map(c => `"${c}"`).join(", ")} (not allowed in filenames). Export current theme as:`,
                trimmed.split("").filter(c => !INVALID_FILENAME_CHARS_RE.test(c)).join("")
            );
        } else {
            name = trimmed;
            break;
        }
        if (!name) return;
    }
    try {
        const data = buildCurrentColorSchemeData();
        const json = JSON.stringify({ [name]: data }, null, 2);
        const blob = new Blob([json], { type: "application/json" });
        const url = URL.createObjectURL(blob);
        const link = document.createElement("a");
        link.href = url;
        link.download = `${name}.json`;
        document.body.appendChild(link);
        link.click();
        link.remove();
        URL.revokeObjectURL(url);
    } catch (err) {
        console.error("Failed to export theme to file", err);
        alert("Failed to export the theme to a file.");
    }
}
function parsePastedColorSchemeJson(raw) {
    let parsed;
    try {
        parsed = JSON.parse(raw);
    } catch (err) {
        throw new Error("That's not valid JSON - check for missing commas/quotes/braces.");
    }
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        throw new Error("Expected a JSON object.");
    }
    if (parsed.data && typeof parsed.data === "object" && !Array.isArray(parsed.data)) {
        return { name: typeof parsed.name === "string" ? parsed.name : null, data: parsed.data };
    }
    const topKeys = Object.keys(parsed);
    const looksBare = topKeys.some(k => k.startsWith("color-") || k.startsWith("size-"));
    if (looksBare) {
        return { name: null, data: parsed };
    }
    if (topKeys.length === 1 && parsed[topKeys[0]] && typeof parsed[topKeys[0]] === "object") {
        return { name: topKeys[0], data: parsed[topKeys[0]] };
    }
    throw new Error("Unrecognized JSON shape - expected a theme name mapped to color/size keys.");
}
function resetThemeCustomizationsForLoad() {
    localStorage.removeItem(WALLPAPER_STORAGE_KEY);
    localStorage.removeItem(STAT_PANEL_IMAGE_STORAGE_KEY);
    localStorage.removeItem(STAT_PANEL_STYLE_STORAGE_KEY);
    localStorage.removeItem(WORKER_LIST_OPACITY_STORAGE_KEY);
    applyWorkerListOpacity(null);
    applyWallpaperSettings(null);
    applyStatPanelImageSettings(null);
    applyStatPanelStyle(STAT_PANEL_STYLE_DEFAULT);
    localStorage.removeItem(TOOLBAR_BTN_STYLE_STORAGE_KEY);
    applyToolbarBtnStyle(TOOLBAR_BTN_STYLE_DEFAULT);
    if (!loadToolbarBtnLock()) {
        localStorage.removeItem(TOOLBAR_BTN_ICON_STORAGE_KEY);
        applyToolbarBtnIcons({});
    }
    [PAGE_ALIGN_STORAGE_KEY, TAB_ALIGN_STORAGE_KEY, TOOLBAR_ALIGN_STORAGE_KEY, WORKERS_ALIGN_STORAGE_KEY, INFO_ALIGN_STORAGE_KEY, TAB_LAYOUT_STORAGE_KEY, SUBTAB_STYLE_STORAGE_KEY, INFO_LABEL_STORAGE_KEY, INFO_PANELS_STORAGE_KEY].forEach(k => { try { localStorage.removeItem(k); } catch (e) {} });
    applyPageAlign(PAGE_ALIGN_DEFAULT);
    applyTabAlign("centered");
    applyToolbarAlign("centered");
    applyWorkersAlign("centered");
    applyInfoAlign("centered");
    applyTabLayout(TAB_LAYOUT_DEFAULT);
    applySubTabStyle(SUBTAB_STYLE_DEFAULT);
    applyInfoLabelStyle(INFO_LABEL_DEFAULT);
    renderInfoPanelsList();
    updateActionStats();
    setActionOutputIndicatorOff(false);
    const root = document.documentElement;
    Object.values(COLOR_SCHEME_MAP).flat().forEach(varName => root.style.removeProperty(varName));
    Object.values(SIZE_SCHEME_MAP).flat().forEach(varName => root.style.removeProperty(varName));
}
function promptValidThemeName(message, initial) {
    let name = prompt(message, initial || "");
    if (!name) return null;
    while (true) {
        const trimmed = name.trim();
        const badChars = trimmed ? getInvalidFilenameChars(trimmed) : [];
        if (!trimmed) {
            name = prompt("Theme name can't be empty. " + message, "");
        } else if (badChars.length) {
            name = prompt(
                `That name can't contain ${badChars.map(c => `"${c}"`).join(", ")} (not allowed in filenames). ${message}`,
                trimmed.split("").filter(c => !INVALID_FILENAME_CHARS_RE.test(c)).join("")
            );
        } else {
            return trimmed;
        }
        if (!name) return null;
    }
}
async function applyPastedColorSchemeJson() {
    const textarea = document.getElementById("color-scheme-json-paste");
    const raw = (textarea?.value || "").trim();
    if (!raw) {
        alert("Paste a theme JSON blob first.");
        return false;
    }
    let parsedResult;
    try {
        parsedResult = parsePastedColorSchemeJson(raw);
    } catch (err) {
        alert(err.message || "Could not parse that JSON.");
        return false;
    }
    let { name, data } = parsedResult;
    if (!data || typeof data !== "object" || Array.isArray(data) || Object.keys(data).length === 0) {
        alert("That theme has no color/size entries to apply.");
        return false;
    }
    if (typeof name === "string") name = name.trim();
    if (!name || getInvalidFilenameChars(name).length) {
        name = promptValidThemeName("Save this imported theme on the server as:", name || "");
        if (!name) return false;
    }
    if (Object.prototype.hasOwnProperty.call(serverColorSchemes, name) && !confirm(`"${name}" already exists on the server. Overwrite it?`)) {
        return false;
    }
    try {
        await saveColorSchemeToServerAndConfirm(name, data);
    } catch (err) {
        console.error("Failed to save imported theme to server", err);
        alert("Couldn't save the imported theme to the server, it is applied on this browser only.");
    }
    resetThemeCustomizationsForLoad();
    saveColorSchemeOverrides(data);
    applyThemeDataWallpaper(data);
    applyThemeDataWorkerList(data);
    applyThemeDataStatPanelImage(data);
    applyThemeDataStatPanelStyle(data);
    applyThemeDataToolbarBtnStyle(data);
    applyThemeDataActionOutputIndicator(data);
    applyThemeDataTabLayout(data);
    applyThemeDataSubTabStyle(data);
    applyThemeDataInfoLabel(data);
    applyThemeDataPageAlign(data);
    applyThemeDataTabAlign(data);
    applyThemeDataToolbarAlign(data);
    applyThemeDataWorkersAlign(data);
    applyThemeDataInfoAlign(data);
    applyThemeDataInfoPanels(data);
    applyThemeDataToolbarBtnIcons(data);
    setActiveThemeName(name);
    if (textarea) textarea.value = "";
    location.reload();
    return true;
}
async function loadSelectedColorSchemeFromServer() {
    if (!selectedServerSchemeName) {
        alert("Select a saved theme first.");
        return;
    }
    try {
        const data = serverColorSchemes[selectedServerSchemeName];
        if (!data) throw new Error("Selected theme not found");
        resetThemeCustomizationsForLoad();
        saveColorSchemeOverrides(data);
        applyThemeDataWallpaper(data);
        applyThemeDataWorkerList(data);
        applyThemeDataStatPanelImage(data);
        applyThemeDataStatPanelStyle(data);
        applyThemeDataToolbarBtnStyle(data);
        applyThemeDataActionOutputIndicator(data);
        applyThemeDataTabLayout(data);
        applyThemeDataSubTabStyle(data);
        applyThemeDataInfoLabel(data);
        applyThemeDataPageAlign(data);
        applyThemeDataTabAlign(data);
        applyThemeDataToolbarAlign(data);
        applyThemeDataWorkersAlign(data);
        applyThemeDataInfoAlign(data);
        applyThemeDataInfoPanels(data);
        applyThemeDataToolbarBtnIcons(data);
        location.reload();
    } catch (err) {
        console.error("Failed to load color scheme", err);
        alert("Failed to load theme.");
    }
}
function loadSelectedColorSchemeIntoCurrentSession() {
    if (!selectedServerSchemeName) {
        alert("Select a saved theme first.");
        return;
    }
    try {
        const data = serverColorSchemes[selectedServerSchemeName];
        if (!data) throw new Error("Selected theme not found");
        resetThemeCustomizationsForLoad();
        saveColorSchemeOverrides(data);
        applyColorSchemeOverrides(data);
        applyThemeDataWallpaper(data);
        applyThemeDataWorkerList(data);
        applyThemeDataStatPanelImage(data);
        applyThemeDataStatPanelStyle(data);
        applyThemeDataToolbarBtnStyle(data);
        applyThemeDataActionOutputIndicator(data);
        applyThemeDataTabLayout(data);
        applyThemeDataSubTabStyle(data);
        applyThemeDataInfoLabel(data);
        applyThemeDataPageAlign(data);
        applyThemeDataTabAlign(data);
        applyThemeDataToolbarAlign(data);
        applyThemeDataWorkersAlign(data);
        applyThemeDataInfoAlign(data);
        applyThemeDataInfoPanels(data);
        applyThemeDataToolbarBtnIcons(data);
        refreshColorSchemeInputsFromOverrides();
    } catch (err) {
        console.error("Failed to load color scheme", err);
        alert("Failed to load theme.");
    }
}
async function loadConfig() {
    console.log("Trying to fetch from:", `${BASE_PATH}/api/config`);
    const res = await fetch(`${BASE_PATH}/api/config`);
    if (!res.ok) {
        throw new Error("Failed to load app config");
    }
    const cfg = await res.json();
    API = cfg.basePath || "";
    viewOnlyMode = !!cfg.view_only;
    isLocalConnection = cfg.is_local !== false;
    if (viewOnlyMode) {
        console.log("[Config] view_only = true (remote connection detected)");
    }
    if (cfg.broadcast_interval) {
        const parsedInterval = parseInt(cfg.broadcast_interval, 10);
        if (!isNaN(parsedInterval) && parsedInterval >= 1 && parsedInterval <= 3600) {
            currentInterval = parsedInterval;
            localStorage.setItem("refreshInterval", currentInterval.toString());
			console.log(`Loaded broadcast interval from server: ${currentInterval}s`);
        } else {
            console.warn(`Invalid broadcast interval from server: ${cfg.broadcast_interval}`);
        }
    }
    if (cfg.offline_ping_interval) {
        const offlinePingInterval = parseFloat(cfg.offline_ping_interval);
        if (!isNaN(offlinePingInterval) && offlinePingInterval >= 10 && offlinePingInterval <= 86400) {
            localStorage.setItem("offlinePingInterval", offlinePingInterval.toString());
            console.log(`Loaded offline ping interval from server: ${offlinePingInterval}s`);
        } else {
            console.warn(`Invalid offline ping interval from server: ${cfg.offline_ping_interval}`);
        }
    }
    if (cfg.offline_threshold) {
        const offlineThreshold = parseFloat(cfg.offline_threshold);
        if (!isNaN(offlineThreshold) && offlineThreshold >= 30 && offlineThreshold <= 86400) {
            localStorage.setItem("offlineThreshold", offlineThreshold.toString());
            console.log(`Loaded offline threshold from server: ${offlineThreshold}s`);
        } else {
            console.warn(`Invalid offline threshold from server: ${cfg.offline_threshold}`);
        }
    }
    if (cfg.ws_push_min_interval !== undefined && cfg.ws_push_min_interval !== null) {
        const wsPushInput = document.getElementById("ws-push-min-interval");
        if (wsPushInput) wsPushInput.value = cfg.ws_push_min_interval;
    }
    if (cfg.missed_refresh_threshold !== undefined && cfg.missed_refresh_threshold !== null) {
        const missedRefreshInput = document.getElementById("missed-refresh-threshold");
        if (missedRefreshInput) missedRefreshInput.value = cfg.missed_refresh_threshold;
    }
    if (cfg.cmd_ack_timeout !== undefined && cfg.cmd_ack_timeout !== null) {
        const cmdAckInput = document.getElementById("cmd-ack-timeout");
        if (cmdAckInput) cmdAckInput.value = cfg.cmd_ack_timeout;
    }
    if (cfg.cmd_retry_max_age !== undefined && cfg.cmd_retry_max_age !== null) {
        const cmdRetryInput = document.getElementById("cmd-retry-max-age");
        if (cmdRetryInput) cmdRetryInput.value = cfg.cmd_retry_max_age;
    }
    if (cfg.notification_settings) {
        localStorage.setItem("notificationSettings", JSON.stringify(cfg.notification_settings));
        console.log("Loaded notification settings from server:", cfg.notification_settings);
    }
    return cfg;
}
function initAfterConfig() {
    console.log('Initializing WebSocket connection...');
    if (wsInitialized) {
        console.log('WebSocket already initialized');
        return;
    }
    wsInitialized = true;
    fetchStatusLogCounts();
    fetchStatusLogSeverity();
    setTimeout(function() {
        initWebSocket();
    }, 500);
}
function hasPositiveRate(hs) {
    return typeof hs === "number" && hs > 0;
}
function pickHashrateUnitForChart(maxHs) {
    if (!maxHs || maxHs <= 0) return { unit: "H/s", divisor: 1 };
    if (maxHs >= HASHRATE_UNIT_MULTIPLIERS["TH/s"]) return { unit: "TH/s", divisor: HASHRATE_UNIT_MULTIPLIERS["TH/s"] };
    if (maxHs >= HASHRATE_UNIT_MULTIPLIERS["GH/s"]) return { unit: "GH/s", divisor: HASHRATE_UNIT_MULTIPLIERS["GH/s"] };
    if (maxHs >= HASHRATE_UNIT_MULTIPLIERS["MH/s"]) return { unit: "MH/s", divisor: HASHRATE_UNIT_MULTIPLIERS["MH/s"] };
    if (maxHs >= HASHRATE_UNIT_MULTIPLIERS["KH/s"]) return { unit: "kH/s", divisor: HASHRATE_UNIT_MULTIPLIERS["KH/s"] };
    return { unit: "H/s", divisor: 1 };
}
function fmtRateHs(totalHs, label) {
    if (!totalHs || totalHs <= 0) {
        return null;
    }
    if (totalHs >= HASHRATE_UNIT_MULTIPLIERS["PH/s"]) {
        return `${(totalHs / HASHRATE_UNIT_MULTIPLIERS["PH/s"]).toFixed(2)} PH/s ${label}`;
    }
    if (totalHs >= HASHRATE_UNIT_MULTIPLIERS["TH/s"]) {
        return `${(totalHs / HASHRATE_UNIT_MULTIPLIERS["TH/s"]).toFixed(2)} TH/s ${label}`;
    }
    if (totalHs >= HASHRATE_UNIT_MULTIPLIERS["GH/s"]) {
        return `${(totalHs / HASHRATE_UNIT_MULTIPLIERS["GH/s"]).toFixed(2)} GH/s ${label}`;
    }
    if (totalHs >= HASHRATE_UNIT_MULTIPLIERS["MH/s"]) {
        return `${(totalHs / HASHRATE_UNIT_MULTIPLIERS["MH/s"]).toFixed(2)} MH/s ${label}`;
    }
    if (totalHs >= HASHRATE_UNIT_MULTIPLIERS["KH/s"]) {
        return `${(totalHs / HASHRATE_UNIT_MULTIPLIERS["KH/s"]).toFixed(2)} kH/s ${label}`;
    }
    return `${totalHs.toFixed(0)} H/s ${label}`;
}
function fmtEfficiency(hsPerW, algoName) {
    if (!(hsPerW > 0)) return "--";
    const rate = hsPerW >= 1 ? fmtRateHs(hsPerW, "").trim() : `${hsPerW.toFixed(2)} H/s`;
    return `${rate}/W ${algoName || ""}`.trim();
}
function singleGpuAlgoOf(d) {
    const algos = DataHelper.getAllAlgorithms(d).filter((a) => {
        if (DataHelper.isCpuMinerKey(a.minerKey) || a.mining_type === "CPU") return false;
        if (a.minerKey && a.minerKey.startsWith("miner_custom_log_") && a.minerKey !== "miner_custom_log_gpu") return false;
        return true;
    });
    const names = [...new Set(algos.map((a) => DataHelper.getAlgorithmName(a)).filter((n) => n && n !== "--"))];
    if (names.length !== 1) return null;
    const hs = algos.reduce((s, a) => s + (DataHelper.getGpuHashrateHS(a) || DataHelper.getHashrateHS(a) || 0), 0);
    return { name: names[0], hs };
}
function stripAnsi(str) {
    if (!str) return str;
    return str.replace(
        /[\u001b\u009b][[()#;?]*(?:[0-9]{1,4}(?:;[0-9]{0,4})*)?[0-9A-ORZcf-nqry=><]/g,
        ""
    );
}
function stripBlankLines(text) {
    if (!text) return text;
    return text
        .split("\n")
        .filter((line) => line.trim() !== "")
        .join("\n");
}
function fmtShareCount(n) {
    if (typeof n !== "number" || !isFinite(n)) return n;
    const abs = Math.abs(n);
    if (abs < 1e6) return String(n);
    const units = [[1e12, "T"], [1e9, "B"], [1e6, "M"]];
    for (const [unitValue, suffix] of units) {
        if (abs >= unitValue) return (n / unitValue).toFixed(2) + suffix;
    }
    return String(n);
}
function fmtShares(accepted, rejected) {
    if (accepted === undefined && rejected === undefined) return "--";
    if (accepted !== undefined && rejected !== undefined) {
        return `${fmtShareCount(accepted)}/${fmtShareCount(rejected)}`;
    }
    if (accepted !== undefined) {
        return fmtShareCount(accepted);
    }
    return "--";
}
function fmtXmrig(hs) {
    return hs > 0
        ? `${(hs / HASHRATE_UNIT_MULTIPLIERS["KH/s"]).toFixed(1)} kH/s`
        : null;
}
function fmtBytesIec(n) {
    if (typeof n !== "number" || !isFinite(n)) return "--";
    const u = ["B", "KiB", "MiB", "GiB", "TiB"];
    let i = 0;
    while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
    return (i === 0 ? String(Math.round(n)) : n.toFixed(n >= 100 ? 0 : n >= 10 ? 1 : 2)) + " " + u[i];
}
function fmtUptime(sec) {
    if (!sec || sec <= 0) return "--";
    sec = Math.floor(sec);
    const d = Math.floor(sec / 86400);
    const h = Math.floor((sec % 86400) / 3600);
    const m = Math.floor((sec % 3600) / 60);
    if (d > 0) return `${d}d ${h}h`;
    if (h > 0) return `${h}h ${m}m`;
    return `${m}m`;
}
const STATUS_TIMESTAMP_IDS = [
    "fs-status", "oc-status", "wdconfig-status",
    "saved-cmd-status", "backups-status", "statuslog-status",
    "agentconf-status", "templates-config-status", "general-settings-status",
    "stats-status",
];
const NATIVE_TEXT_CONTENT_DESC = Object.getOwnPropertyDescriptor(Node.prototype, "textContent");
function initStatusTimestamps() {
    STATUS_TIMESTAMP_IDS.forEach((id) => {
        const el = document.getElementById(id);
        if (!el || el.dataset.tsWired) return;
        el.dataset.tsWired = "1";
        Object.defineProperty(el, "textContent", {
            configurable: true,
            get() {
                return NATIVE_TEXT_CONTENT_DESC.get.call(this);
            },
            set(value) {
                const raw = value || "";
                if (!raw) {
                    NATIVE_TEXT_CONTENT_DESC.set.call(this, "");
                    return;
                }
                NATIVE_TEXT_CONTENT_DESC.set.call(this, `${raw} ${new Date().toLocaleTimeString()}`);
            }
        });
    });
}
function escapeHtml(str) {
    return String(str)
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;");
}
function naturalCompare(a, b) {
    const ax = [], bx = [];
    a.replace(/(\d+)|(\D+)/g, (_, $1, $2) => {
        ax.push([$1 || Infinity, $2 || ""]);
    });
    b.replace(/(\d+)|(\D+)/g, (_, $1, $2) => {
        bx.push([$1 || Infinity, $2 || ""]);
    });
    while (ax.length && bx.length) {
        const an = ax.shift();
        const bn = bx.shift();
        const nn = (an[0] - bn[0]) || an[1].localeCompare(bn[1]);
        if (nn) return nn;
    }
    return ax.length - bx.length;
}
function formatLocalDateForInput(date) {
    const y = date.getFullYear();
    const m = String(date.getMonth() + 1).padStart(2, "0");
    const d = String(date.getDate()).padStart(2, "0");
    return `${y}-${m}-${d}`;
}
function stableColorForName(name) {
    let hash = 0;
    for (let i = 0; i < name.length; i++) {
        hash = (hash * 31 + name.charCodeAt(i)) | 0;
    }
    return STATS_CHART_COLORS[Math.abs(hash) % STATS_CHART_COLORS.length];
}
function statsTimestampToLocalLabel(ts) {
    if (!ts) return ts;
    const iso = ts.replace(" ", "T") + "Z";
    const d = new Date(iso);
    if (isNaN(d.getTime())) return ts;
    const pad = (n) => String(n).padStart(2, "0");
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} `
         + `${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
}
function startDateInputToIso(startDateStr) {
    const now = new Date();
    const hh = String(now.getHours()).padStart(2, "0");
    const mm = String(now.getMinutes()).padStart(2, "0");
    const ss = String(now.getSeconds()).padStart(2, "0");
    return new Date(`${startDateStr}T${hh}:${mm}:${ss}`).toISOString();
}
function formatStatsRangeLabel(startDateStr, days) {
    if (days < 1 || days !== Math.floor(days)) return `last ${formatStatsSpan(days)}`;
    const start = new Date(`${startDateStr}T00:00:00`);
    const lastDayIncluded = new Date(start);
    lastDayIncluded.setDate(lastDayIncluded.getDate() + days - 1);
    const fmt = (d) => d.toLocaleDateString(undefined, { month: "short", day: "numeric" });
    return days === 1 ? fmt(start) : `${fmt(start)} - ${fmt(lastDayIncluded)}`;
}
function scheduleRender() {
    if (renderScheduled) return;
    renderScheduled = true;
    requestAnimationFrame(() => {
        render();
        renderScheduled = false;
    });
}
function getWebSocketUrl() {
    const proto = location.protocol === "https:" ? "wss://" : "ws://";
    return proto + location.host + `${API}/ws`;
}
function initWebSocket() {
    if (ws && ws.readyState === WebSocket.OPEN) {
        console.log('WebSocket already connected, skipping reconnection');
        return;
    }
    if (ws && (ws.readyState === WebSocket.CLOSING || ws.readyState === WebSocket.CLOSED)) {
        console.log('Closing stale WebSocket connection');
        ws.close();
        ws = null;
    }
    if (wsReconnectTimer) {
        clearTimeout(wsReconnectTimer);
        wsReconnectTimer = null;
    }
    const wsUrl = getWebSocketUrl();
    console.log(`WebSocket: Connecting to ${wsUrl}`);
    try {
        ws = new WebSocket(wsUrl);
        ws.onopen = function() {
            console.log('WebSocket: Connected');
            if (wsReconnectTimer) {
                clearTimeout(wsReconnectTimer);
                wsReconnectTimer = null;
            }
        };
        ws.onmessage = function(event) {
            try {
                const msg = JSON.parse(event.data);
                if (msg.cmd_response) {
                    handleCommandResponse(msg.cmd_response);
                    return;
                }
                if (msg.action_notice) {
                    const noticeAge = msg.ts ? Date.now() / 1000 - msg.ts : 0;
                    setActionOutput(noticeAge > 60 ? `[${new Date(msg.ts * 1000).toLocaleString()}] ${msg.action_notice}` : msg.action_notice, !!msg.fail);
                    return;
                }
                if (msg.stats_response) {
                    handleStatsResponse(msg.stats_response);
                    return;
                }
                if (msg.stats_response_progress) {
                    handleStatsResponseProgress(msg.stats_response_progress);
                    return;
                }
                if (msg.status_log_event) {
                    if (!msg.status_log_event.no_link) showStatusLogLink(msg.status_log_event);
                    const evtRig = /\[HISTORY\]/.test(msg.status_log_event?.title || "") ? "" : msg.status_log_event?.rig;
                    if (evtRig) {
                        statusLogCounts[evtRig] = (statusLogCounts[evtRig] || 0) + 1;
                        const evtSevMatch = /\[(WARN|CRITICAL)\]/.exec(msg.status_log_event?.title || "");
                        if (evtSevMatch) {
                            const sev = statusLogSeverityByRig[evtRig] || (statusLogSeverityByRig[evtRig] = {});
                            if (evtSevMatch[1] === "CRITICAL") sev.critical = true;
                            else sev.warn = true;
                        }
                        queueRender();
                        refreshStatusLogRigSelectIfOpen();
                    }
                    if (!document.getElementById("statuslog-modal")?.classList.contains("hidden")) {
                        loadStatusLogList();
                    }
                    return;
                }
                if (msg.rigs) {
                    processRigsSnapshot(msg.rigs);
                    return;
                }
				if (msg.interval_changed) {
                    handleIntervalChangeNotification(msg);
                    return;
                }
                if (msg.offline_threshold_changed) {
                    handleOfflineThresholdChangeNotification(msg);
                    return;
                }
                if (msg.offline_ping_interval_changed) {
                    handleOfflinePingIntervalChangeNotification(msg);
                    return;
                }
                console.warn('WebSocket: Unexpected message format:', Object.keys(msg));
            } catch (e) {
                console.error('WebSocket: Parse error:', e);
            }
        };
        ws.onclose = function(event) {
            console.log(`WebSocket: Disconnected (code: ${event.code})`);
            if (event.code !== 1000 && event.code !== 1001 && event.code !== 1005) {
                wsReconnectTimer = setTimeout(function() {
                    console.log('WebSocket: Attempting to reconnect...');
                    initWebSocket();
                }, 3000);
            }
        };
        ws.onerror = function(error) {
            console.error('WebSocket: Error:', error);
        };
    } catch (error) {
        console.error('WebSocket: Failed to create connection:', error);
        wsReconnectTimer = setTimeout(function() {
            console.log('WebSocket: Retrying after error...');
            initWebSocket();
        }, 3000);
    }
}
function processRigsSnapshot(newRigsData) {
    rigsState = newRigsData;
    lastUpdateTs = Date.now() / 1000;
    renderLastUpdateTs();
    queueRender();
}
function renderLastUpdateTs() {
    const el = document.getElementById("last-update-ts");
    if (!el || !lastUpdateTs) return;
    const d = new Date(lastUpdateTs * 1000);
    el.textContent = `Updated ${d.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", second: "2-digit" })}`;
}
function queueRender() {
    renderQueue.push(Date.now());
    if (!isProcessingQueue) {
        processRenderQueue();
    }
}
function processRenderQueue() {
    isProcessingQueue = true;
    const latestTimestamp = Math.max(...renderQueue);
    const now = Date.now();
    renderQueue = [];
    setTimeout(function() {
        if (Date.now() - latestTimestamp < 150) {
            render();
        }
        isProcessingQueue = false;
        if (renderQueue.length > 0) {
            processRenderQueue();
        }
    }, 100);
}
function handleCommandResponse(response) {
    const r = response;
    if (pendingLogsFetchRig && r.rig === pendingLogsFetchRig) {
        pendingLogsFetchRig = null;
        const out = document.getElementById("logs-output");
        const statusEl = document.getElementById("logs-status");
        if (out) {
            let text = "";
            if (r.stdout) text += stripAnsi(r.stdout).replace(/^\[RAW EXECUTION\]\r?\n/, "");
            if (r.stderr) text += (text ? "\n" : "") + stripAnsi(r.stderr);
            logsRawText = stripBlankLines(text) || "";
            const typeSelect = document.getElementById("logs-type-select");
            const currentType = typeSelect ? typeSelect.value : "";
            const preserveScroll = LOGS_TYPES_PRESERVE_SCROLL.has(currentType);
            applyLogsFilter(preserveScroll);
        }
        if (statusEl) {
            statusEl.textContent = `returncode=${r.returncode} · last refreshed ${new Date().toLocaleTimeString()}`;
        }
        return;
    }
    if (pendingSchedFetchRig && r.rig === pendingSchedFetchRig) {
        pendingSchedFetchRig = null;
        schedHandleFetchResult(r);
        return;
    }
    if (pendingWdConfigFetchRig && r.rig === pendingWdConfigFetchRig) {
        pendingWdConfigFetchRig = null;
        const statusEl = document.getElementById("wdconfig-status");
        if (r.returncode === 0 && r.stdout && r.stdout.trim()) {
            const raw = stripAnsi(r.stdout).replace(/^\[RAW EXECUTION\]\r?\n/, "");
            const rawEl = document.getElementById("wdconfig-raw");
            if (rawEl) rawEl.value = wrapWdConfigCommand(raw);
            populateWdSettingsFromRaw(raw);
            autoResizeWdRaw();
            if (statusEl) statusEl.textContent = `Loaded current config from ${r.rig}`;
        } else {
            if (statusEl) statusEl.textContent = `No existing config found on ${r.rig} (using defaults)`;
        }
        return;
    }
    if (pendingLogWatcherCountsFetchRig && r.rig === pendingLogWatcherCountsFetchRig) {
        pendingLogWatcherCountsFetchRig = null;
        const statusEl = document.getElementById("wdconfig-status");
        if (r.returncode === 0 && r.stdout && r.stdout.trim()) {
            const raw = stripAnsi(r.stdout).replace(/^\[RAW EXECUTION\]\r?\n/, "");
            try {
                applyLogWatcherTermCounts(JSON.parse(raw));
                if (statusEl) statusEl.textContent = `Term counts refreshed from ${r.rig}`;
            } catch (e) {
                console.error("Failed to parse log watcher term counts", e);
                if (statusEl) statusEl.textContent = `Couldn't parse term counts from ${r.rig}`;
            }
        } else {
            if (statusEl) statusEl.textContent = `No term counts yet on ${r.rig} (watchdog may not have run a log-watcher cycle since it last started)`;
        }
        return;
    }
    if (pendingMiningCountsFetchRig && r.rig === pendingMiningCountsFetchRig) {
        pendingMiningCountsFetchRig = null;
        const statusEl = document.getElementById("wdconfig-status");
        if (r.returncode === 0 && r.stdout && r.stdout.trim()) {
            const raw = stripAnsi(r.stdout).replace(/^\[RAW EXECUTION\]\r?\n/, "");
            try {
                applyMiningAlgoCounts(JSON.parse(raw));
                if (statusEl) statusEl.textContent = `Algo counts refreshed from ${r.rig}`;
            } catch (e) {
                console.error("Failed to parse mining algo counts", e);
                if (statusEl) statusEl.textContent = `Couldn't parse algo counts from ${r.rig}`;
            }
        } else {
            if (statusEl) statusEl.textContent = `No algo counts yet on ${r.rig} (watchdog hasn't acted on anything since it last started)`;
        }
        return;
    }
    if (pendingAgentConfFetchRig && r.rig === pendingAgentConfFetchRig) {
        pendingAgentConfFetchRig = null;
        const statusEl = document.getElementById("agentconf-status");
        const confType = selectedConfEditType;
        const confLabel = LOGS_TYPE_LABELS[confType] || confType;
        if (r.returncode === 0 && r.stdout && r.stdout.trim()) {
            const raw = stripAnsi(r.stdout).replace(/^\[RAW EXECUTION\]\r?\n/, "");
            const rawEl = document.getElementById("agentconf-raw");
            const includeRestart = document.getElementById("agentconf-restart-after-apply")?.checked ?? false;
            if (rawEl) rawEl.value = withApplyToLine(wrapConfEditCommand(confType, raw, includeRestart), agentconfApplyToRigs);
            resizeAgentConfRaw();
            if (statusEl) statusEl.textContent = `Loaded current ${confLabel} from ${r.rig}`;
        } else {
            const rawEl = document.getElementById("agentconf-raw");
            if (rawEl) rawEl.value = "";
            resizeAgentConfRaw();
            if (statusEl) statusEl.textContent = `No existing ${confLabel} found on ${r.rig}${CONF_EDIT_TYPES[confType]?.isAgent ? " (click Clear for a blank example)" : ""}`;
        }
        return;
    }
    if (pendingAgentConfApplyRigs.size > 0 && pendingAgentConfApplyRigs.has(r.rig)) {
        pendingAgentConfApplyRigs.delete(r.rig);
        const statusEl = document.getElementById("agentconf-status");
        const ok = r.returncode === 0;
        const detail = stripAnsi(ok ? (r.stdout || "") : (r.stderr || r.stdout || "")).replace(/^\[RAW EXECUTION\]\r?\n/, "").trim();
        const suffix = detail ? ` - ${detail.slice(0, 200)}` : (ok ? "" : ` (exit ${r.returncode})`);
        if (statusEl) {
            statusEl.textContent = pendingAgentConfApplyRigs.size > 0
                ? `${ok ? "Applied" : "Failed"} on ${r.rig}${suffix}, waiting on ${pendingAgentConfApplyRigs.size} more…`
                : `${ok ? "Applied" : "Failed to apply"} ${pendingAgentConfApplyLabel} on ${r.rig}${suffix}`;
        }
    }
    let responseText = `\n[${r.rig}] returncode=${r.returncode}\n`;
    if (r.stdout) responseText += stripAnsi(r.stdout) + "\n";
    if (r.stderr) responseText += stripAnsi(r.stderr) + "\n";
    responseText = stripBlankLines(responseText);
    const batch = findReplyBatch(r);
    if (batch && !batch.rigs.has(r.rig)) return;
    if (batch) {
        batch.rigs.delete(r.rig);
        if (r.returncode === 0) batch.ok++; else batch.failed++;
    }
    const cmdOutput = batch && batch.toCmd ? document.getElementById("cmd-output") : null;
    if (cmdOutput) {
        cmdOutput.textContent += responseText;
        if (batch.note) {
            addCmdReplyToStatusLog(r, responseText, batch.label, () => {
                const line = document.createElement("div");
                line.className = "action-output-row single-line";
                line.textContent = `${r.rig}: ${r.returncode === 0 ? "OK" : `failed (exit ${r.returncode})`}`;
                return line;
            });
        }
    } else {
        addCmdReplyToStatusLog(r, responseText, batch ? batch.label : "", () => {
            const row = document.createElement("div");
            row.className = "action-output-row cmd-response-row";
            row.textContent = responseText;
            return row;
        });
    }
    if (batch && batch.rigs.size === 0) finishReplyBatch(batch);
}
function cleanupWebSocket() {
    console.log('Cleaning up WebSocket...');
    wsInitialized = false;
    if (ws) {
        ws.onopen = null;
        ws.onmessage = null;
        ws.onclose = null;
        ws.onerror = null;
        if (ws.readyState === WebSocket.OPEN || ws.readyState === WebSocket.CONNECTING) {
            ws.close();
        }
        ws = null;
    }
    if (wsReconnectTimer) {
        clearTimeout(wsReconnectTimer);
        wsReconnectTimer = null;
    }
}
const COLUMN_TELEMETRY_GROUPS = {
    1: "cpu_temp",
    2: "cpu_usage",
    3: "load",
    4: "memory",
    5: "uptime",
    6: "gpu",
    7: "gpu",
    8: "gpu",
    9: "gpu",
    10: "gpu",
    11: "gpu",
    12: "gpu",
    13: "gpu",
    14: "gpu",
    15: "miner",
    16: "docker",
};
const ALWAYS_VISIBLE_TELEMETRY_GROUPS = ["cpu_service", "gpu_service", "aux_service", "watchdog_service"];
function getVisibleTelemetryGroups() {
    const allGroups = new Set(Object.values(COLUMN_TELEMETRY_GROUPS));
    const hiddenGroups = new Set();
    Object.entries(COLUMN_TELEMETRY_GROUPS).forEach(([indexStr, group]) => {
        if (!hiddenColumns.has(Number(indexStr))) {
            hiddenGroups.delete(group);
        }
    });
    allGroups.forEach((group) => {
        const columnsForGroup = Object.entries(COLUMN_TELEMETRY_GROUPS)
            .filter(([, g]) => g === group)
            .map(([indexStr]) => Number(indexStr));
        const allHidden = columnsForGroup.every((idx) => hiddenColumns.has(idx));
        if (allHidden) hiddenGroups.add(group);
    });
    const visible = Array.from(allGroups).filter((g) => !hiddenGroups.has(g));
    ALWAYS_VISIBLE_TELEMETRY_GROUPS.forEach((g) => {
        if (!visible.includes(g)) visible.push(g);
    });
    return visible;
}
async function syncTelemetryColumnsToServer() {
    try {
        const visibleGroups = getVisibleTelemetryGroups();
        await fetch(`${API}/api/telemetry-columns`, {
            method: "PUT",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ visible_groups: visibleGroups })
        });
    } catch (e) {
        console.error("Failed to sync visible telemetry columns to server", e);
    }
}
function setupHeaderClickHandlers() {
    const headerGrid = document.querySelector('.rig-header-grid');
    if (!headerGrid) return;
    const nameHeader = headerGrid.children[0];
    if (nameHeader) {
        const nameText = nameHeader.textContent.replace('\u27f3', '').trim();
        nameHeader.innerHTML = `
            <span class="name-header-text">${nameText}</span>
        `;
    }
    Array.from(headerGrid.children).forEach((cell, index) => {
        if (index > 0 && hiddenColumns.has(index)) {
            cell.classList.add('column-hidden');
            cell.style.opacity = '0.5';
        }
    });
}
function resetAllHiddenColumns() {
    if (hiddenColumns.size === 0) return;
    hiddenColumns.clear();
    const headerGrid = document.querySelector('.rig-header-grid');
    const rigRows = document.querySelectorAll('.rig-row .rig-main');
    if (headerGrid) {
        Array.from(headerGrid.children).forEach((cell, index) => {
            cell.classList.remove('column-hidden');
            cell.style.opacity = '1';
        });
    }
    rigRows.forEach(row => {
        Array.from(row.children).forEach(cell => {
            cell.classList.remove('column-hidden');
        });
    });
    localStorage.setItem('hiddenColumns', '[]');
    syncTelemetryColumnsToServer();
    triggerManualRefresh();
    console.log('All columns reset');
}
function toggleColumnVisibility(columnIndex) {
    const headerGrid = document.querySelector('.rig-header-grid');
    if (!headerGrid) return;
    if (hiddenColumns.has(columnIndex)) {
        hiddenColumns.delete(columnIndex);
        showColumn(columnIndex);
    } else {
        hiddenColumns.add(columnIndex);
        hideColumn(columnIndex);
    }
    saveColumnState();
}
function saveColumnState() {
    localStorage.setItem('hiddenColumns', JSON.stringify(Array.from(hiddenColumns)));
    syncTelemetryColumnsToServer();
}
function loadColumnState() {
    const saved = localStorage.getItem('hiddenColumns');
    if (!saved) localStorage.setItem('hiddenColumnsLayout', '2');
    if (!saved) {
        hiddenColumns.add(3);
        localStorage.setItem('hiddenColumns', JSON.stringify([3]));
    }
    if (saved) {
        try {
            let state = JSON.parse(saved);
            if (localStorage.getItem('hiddenColumnsLayout') !== '2') {
                state = state.map(col => (col >= 13 ? col + 1 : col));
                localStorage.setItem('hiddenColumns', JSON.stringify(state));
            }
            localStorage.setItem('hiddenColumnsLayout', '2');
            hiddenColumns.clear();
            state.forEach(col => {
                if (col >= 1 && col <= 17) {
                    hiddenColumns.add(col);
                }
            });
            console.log('Loaded hidden columns:', Array.from(hiddenColumns));
        } catch(e) {
            console.error('Failed to load column state:', e);
            localStorage.removeItem('hiddenColumns');
        }
    }
}
function applyHiddenColumnsToDOM() {
    const headerGrid = document.querySelector('.rig-header-grid');
    const rigRows = document.querySelectorAll('.rig-row .rig-main');
    if (!headerGrid) return;
    Array.from(headerGrid.children).forEach((cell, index) => {
        if (hiddenColumns.has(index)) {
            cell.classList.add('column-hidden');
            cell.style.opacity = '0.5';
        } else {
            cell.classList.remove('column-hidden');
            cell.style.opacity = '1';
        }
    });
    rigRows.forEach(row => {
        Array.from(row.children).forEach((cell, index) => {
            if (hiddenColumns.has(index)) {
                cell.classList.add('column-hidden');
            } else {
                cell.classList.remove('column-hidden');
            }
        });
    });
    console.log('Hidden columns applied:', Array.from(hiddenColumns));
}
function applyHeaderVisibility() {
    const headerGrid = document.querySelector('.rig-header-grid');
    if (!headerGrid) return;
    Array.from(headerGrid.children).forEach((cell, index) => {
        if (hiddenColumns.has(index)) {
            cell.classList.add('column-hidden');
            cell.style.opacity = '0.5';
        } else {
            cell.classList.remove('column-hidden');
            cell.style.opacity = '1';
        }
    });
}
function showColumn(columnIndex) {
    const headerGrid = document.querySelector('.rig-header-grid');
    if (headerGrid && headerGrid.children[columnIndex]) {
        headerGrid.children[columnIndex].classList.remove('column-hidden');
        headerGrid.children[columnIndex].style.opacity = '1';
    }
    document.querySelectorAll('.rig-row .rig-main').forEach(row => {
        if (row.children[columnIndex]) {
            row.children[columnIndex].classList.remove('column-hidden');
        }
    });
    autoSizeRigColumns();
}
function hideColumn(columnIndex) {
    const headerGrid = document.querySelector('.rig-header-grid');
    if (headerGrid && headerGrid.children[columnIndex]) {
        headerGrid.children[columnIndex].classList.add('column-hidden');
        headerGrid.children[columnIndex].style.opacity = '0.5';
    }
    document.querySelectorAll('.rig-row .rig-main').forEach(row => {
        if (row.children[columnIndex]) {
            row.children[columnIndex].classList.add('column-hidden');
        }
    });
    autoSizeRigColumns();
}
const RIG_FILTER_KINDS = ["gpu", "cpu", "algo", "miner"];
const RIG_FILTER_LABELS = { gpu: "GPU", cpu: "CPU", algo: "Algo", miner: "Miner" };
const rigTypeFilters = { gpu: new Set(), cpu: new Set(), algo: new Set(), miner: new Set() };
const rigGpuVendorByModel = {};
const rigCpuThreadsByModel = {};
function rigGpuChipVendor(gpu) {
    const t = `${DataHelper.getGpuName(gpu)} ${gpu.vendor || ""} ${gpu.board_partner || ""}`;
    if (/nvidia|geforce|\b(rtx|gtx|gt)\b|quadro|tesla|\bcmp\b|\b[ptvl]\d{2,4}\b/i.test(t)) return "NVIDIA";
    if (/\bamd\b|radeon|\brx\b|vega|instinct|\bati\b/i.test(t)) return "AMD";
    if (/intel|\barc\b|\biris\b/i.test(t)) return "Intel";
    return "Other";
}
function rigHwTypes(rigName) {
    const d = rigsState[rigName]?.data;
    const out = { gpu: [], cpu: [], algo: [], miner: [] };
    if (!d) return out;
    try {
        let gpus = DataHelper.getGpus(d);
        if (!gpus || gpus.length === 0) gpus = DataHelper.getAllGpus(d) || [];
        gpus.forEach((g) => { const n = DataHelper.getGpuName(g); if (n) rigGpuVendorByModel[n] = rigGpuChipVendor(g); });
        out.gpu = [...new Set(gpus.map((g) => DataHelper.getGpuName(g)).filter(Boolean))];
        const ci = wdCpuInfo(d);
        if (ci && ci.brand) { out.cpu = [ci.brand]; if (ci.threads) rigCpuThreadsByModel[ci.brand] = Number(ci.threads); }
        const algos = DataHelper.getAllAlgorithms(d) || [];
        out.algo = [...new Set(algos.map((a) => DataHelper.getAlgorithmName(a)).filter((n) => n && n !== "--"))];
        out.miner = [...new Set(algos.map((a) => a.minerName).filter(Boolean))];
    } catch (e) {}
    if (!out.gpu.length) out.gpu = ["No GPU"];
    if (!out.cpu.length) out.cpu = ["Unknown CPU"];
    if (!out.algo.length) out.algo = ["No algo"];
    if (!out.miner.length) out.miner = ["No miner"];
    return out;
}
function rigMatchesTypeFilters(rigName) {
    const f = rigTypeFilters;
    if (!RIG_FILTER_KINDS.some((k) => f[k].size)) return true;
    const t = rigHwTypes(rigName);
    return RIG_FILTER_KINDS.every((k) => !f[k].size || t[k].some((n) => !f[k].has(n)));
}
function rigFilterGroups(k, list) {
    const groups = [];
    if (k === "gpu") {
        ["NVIDIA", "AMD"].forEach((v) => groups.push({ id: "v:" + v, label: v, members: list.filter((t) => rigGpuVendorByModel[t] === v) }));
    } else if (k === "cpu") {
        [...new Set(list.map((t) => rigCpuThreadsByModel[t]).filter(Boolean))].sort((a, b) => a - b)
            .forEach((n) => groups.push({ id: "t:" + n, label: n + " threads", members: list.filter((t) => rigCpuThreadsByModel[t] === n) }));
    }
    return groups.filter((g) => g.members.length);
}
function rigFilterGroupItemsHtml(k, list) {
    return rigFilterGroups(k, list).map((g) => {
        const on = g.members.filter((t) => !rigTypeFilters[k].has(t)).length;
        const state = on === g.members.length ? " checked" : (on > 0 ? ' data-partial="1"' : "");
        return `<label class="rig-filter-item rig-filter-group"><input type="checkbox" data-group="${wdEsc(g.id)}"${state}><span>${wdEsc(g.label)}</span></label>`;
    }).join("");
}
function rebuildTypeFilterMenus() {
    const clearBtn = document.getElementById("btn-clear-filters");
    if (clearBtn) clearBtn.disabled = !RIG_FILTER_KINDS.some((k) => rigTypeFilters[k].size);
    RIG_FILTER_KINDS.forEach((k) => {
        const root = document.getElementById("filter-" + k + "-type");
        if (!root) return;
        const menu = root.querySelector(".rig-filter-menu");
        const types = new Set();
        Object.keys(rigsState || {}).filter((n) => n !== "rigs").forEach((n) => rigHwTypes(n)[k].forEach((t) => types.add(t)));
        rigTypeFilters[k].forEach((t) => types.add(t));
        const list = [...types].sort((a, b) => naturalCompare(a, b));
        const sig = list.join("\u0001") + "|" + [...rigTypeFilters[k]].join("\u0001");
        if (menu.dataset.sig === sig) return;
        menu.dataset.sig = sig;
        const allOn = list.length > 0 && list.every((t) => !rigTypeFilters[k].has(t));
        const someOn = list.some((t) => !rigTypeFilters[k].has(t));
        menu.innerHTML = list.length
            ? `<label class="rig-filter-item rig-filter-all"><input type="checkbox" data-all="1"${allOn ? " checked" : ""}${!allOn && someOn ? ' data-partial="1"' : ""}><span>Select all</span></label><button type="button" class="rig-filter-clear" data-clear="1">Clear selection</button>${rigFilterGroupItemsHtml(k, list)}` + list.map((t) => `<label class="rig-filter-item"><input type="checkbox" data-type="${wdEsc(t)}"${rigTypeFilters[k].has(t) ? "" : " checked"}><span>${wdEsc(t)}</span></label>`).join("")
            : `<div class="rig-filter-empty">None reported</div>`;
        menu.querySelectorAll("input[data-partial]").forEach((b) => { b.indeterminate = true; });
        const btn = root.querySelector(".rig-filter-btn");
        const hidden = rigTypeFilters[k].size;
        btn.textContent = `${RIG_FILTER_LABELS[k]}${hidden ? " (" + (list.length - hidden) + "/" + list.length + ")" : ""} \u25be`;
        btn.classList.toggle("active", hidden > 0);
    });
}
function syncFilterBarAlign() {
    const fb = document.getElementById("filter-bar");
    if (fb) fb.style.marginLeft = "";
}
function setupFilterBarAlign() {
    window.addEventListener("resize", syncFilterBarAlign);
    if (window.ResizeObserver) {
        const ro = new ResizeObserver(syncFilterBarAlign);
        document.querySelectorAll("#overview-dialog, #gpus-modal .cmd-dialog, #cpus-modal .cmd-dialog").forEach((el) => ro.observe(el));
    }
}
function initTypeFilters() {
    setupFilterBarAlign();
    RIG_FILTER_KINDS.forEach((k) => {
        const root = document.getElementById("filter-" + k + "-type");
        if (!root) return;
        const menu = root.querySelector(".rig-filter-menu");
        root.querySelector(".rig-filter-btn").addEventListener("click", (e) => {
            e.stopPropagation();
            document.querySelectorAll(".rig-filter-menu").forEach((m) => { if (m !== menu) m.classList.add("hidden"); });
            rebuildTypeFilterMenus();
            menu.classList.toggle("hidden");
        });
        menu.addEventListener("click", (e) => e.stopPropagation());
        menu.addEventListener("click", (e) => {
            if (!e.target.closest("[data-clear]")) return;
            menu.querySelectorAll("input[data-type]").forEach((c) => rigTypeFilters[k].add(c.dataset.type));
            selectedRigs.clear();
            rebuildTypeFilterMenus();
            scheduleRender();
        });
        menu.addEventListener("change", (e) => {
            const grpCb = e.target.closest("input[type=checkbox][data-group]");
            if (grpCb) {
                const g = rigFilterGroups(k, [...menu.querySelectorAll("input[data-type]")].map((c) => c.dataset.type)).find((x) => x.id === grpCb.dataset.group);
                if (g) g.members.forEach((t) => { if (grpCb.checked) rigTypeFilters[k].delete(t); else rigTypeFilters[k].add(t); });
                selectedRigs.clear();
                rebuildTypeFilterMenus();
                scheduleRender();
                return;
            }
            const allCb = e.target.closest("input[type=checkbox][data-all]");
            const cb = e.target.closest("input[type=checkbox][data-type]");
            if (allCb) {
                menu.querySelectorAll("input[data-type]").forEach((c) => {
                    if (allCb.checked) rigTypeFilters[k].delete(c.dataset.type); else rigTypeFilters[k].add(c.dataset.type);
                });
            } else if (cb) {
                if (cb.checked) rigTypeFilters[k].delete(cb.dataset.type); else rigTypeFilters[k].add(cb.dataset.type);
            } else return;
            selectedRigs.clear();
            rebuildTypeFilterMenus();
            scheduleRender();
        });
    });
    document.getElementById("btn-clear-filters")?.addEventListener("click", (e) => {
        e.stopPropagation();
        RIG_FILTER_KINDS.forEach((k) => rigTypeFilters[k].clear());
        selectedRigs.clear();
        rebuildTypeFilterMenus();
        scheduleRender();
    });
    document.addEventListener("click", () => document.querySelectorAll(".rig-filter-menu").forEach((m) => m.classList.add("hidden")));
}
function rigMatchesSearch(rigName) {
    if (!rigMatchesTypeFilters(rigName)) return false;
    if (!rigSearchQuery) return true;
    const terms = rigSearchQuery.split(",").map(t => t.trim()).filter(Boolean);
    if (terms.length === 0) return true;
    const lowerName = rigName.toLowerCase();
    return terms.some(term => lowerName.includes(term));
}
function getVisibleRigNames() {
    return Object.keys(rigsState)
        .filter(name => name !== "rigs")
        .filter(rigMatchesSearch);
}
function savePopoverScroll(container) {
    const saved = {};
    container.querySelectorAll(".docker-popover").forEach((pop) => {
        if (pop.style.display === "none") return;
        const list = [];
        const nodes = [pop, ...pop.querySelectorAll("*")];
        nodes.forEach((n, i) => { if (n.scrollTop || n.scrollLeft) list.push([i, n.scrollTop, n.scrollLeft]); });
        if (list.length) saved[pop.id] = list;
    });
    return saved;
}
function restorePopoverScroll(container, saved) {
    Object.entries(saved).forEach(([id, list]) => {
        const pop = document.getElementById(id);
        if (!pop || !container.contains(pop)) return;
        const nodes = [pop, ...pop.querySelectorAll("*")];
        list.forEach(([i, top, left]) => {
            const n = nodes[i];
            if (n) { n.scrollTop = top; n.scrollLeft = left; }
        });
    });
}
function updateRowBadgesWidth(container) {
    let max = 0;
    container.querySelectorAll(".rig-row-badges").forEach((slot) => {
        let w = 0;
        const kids = Array.from(slot.children);
        kids.forEach((k) => { w += k.getBoundingClientRect().width; });
        if (kids.length > 1) w += (kids.length - 1) * 5;
        max = Math.max(max, w);
    });
    const px = max > 0 ? `${Math.ceil(max)}px` : "0px";
    const root = document.documentElement;
    if (root.style.getPropertyValue("--rig-badges-w") !== px) root.style.setProperty("--rig-badges-w", px);
}
function render() {
    if (resetInProgress) return;
    rebuildTypeFilterMenus();
    syncFilterBarAlign();
    applyActiveTabDefaultWidth(false);
    const container = document.getElementById("rig-container");
    const savedPopoverScroll = savePopoverScroll(container);
    container.innerHTML = "";
    const rigNames = getVisibleRigNames().sort((a, b) => naturalCompare(a, b));
    const shouldLog = rigNames.length > 0;
    rigNames.forEach(rigName => {
        const entry = rigsState[rigName];
        const d = entry.data ?? {};
        const safeId = rigName.replace(/[^a-zA-Z0-9_-]/g, "_");
        const open = popoverState[safeId] === true;
        const activeMiners = DataHelper.getActiveMiners(d);
        const cpuTemp = DataHelper.getCpuTemp(d);
        const cpuTempFormatted = DataHelper.getFormattedTemp(cpuTemp, "cpu");
        const cpuTempStr = cpuTempFormatted.value;
        const cpuTempClass = cpuTempFormatted.class;
        const cpuUtil = DataHelper.getCpuUsage(d);
        const load1 = DataHelper.getLoad(d, "1m");
        const load5 = DataHelper.getLoad(d, "5m");
        const load15 = DataHelper.getLoad(d, "15m");
        const memory = DataHelper.getMemory(d);
        const ramStr = memory.string;
        const systemUptime = DataHelper.getSystemUptime(d);
        const uptimeFormatted = DataHelper.getFormattedSystemUptime(systemUptime);
        const uptimeStr = uptimeFormatted?.value || "--";
        const uptimeClass = uptimeFormatted?.class || "uptime-unknown";
        const gpuAgg = DataHelper.getGpuAggregate(d);
        const gpuTempFormatted = DataHelper.getFormattedTemp(gpuAgg.temp, "gpu");
        const gpuTempStr = gpuTempFormatted.value;
        const gpuTempClass = gpuTempFormatted.class;
        const gpuMemTempFormatted = DataHelper.getFormattedTemp(gpuAgg.memTemp, "gpu_mem");
        const gpuMemTempStr = gpuMemTempFormatted.value;
        const gpuMemTempClass = gpuMemTempFormatted.class;
        const gpuUtil = gpuAgg.util;
        const gpuPower = gpuAgg.power > 0
            ? (gpuAgg.powerLimit > 0 ? `${gpuAgg.power.toFixed(0)} / ${gpuAgg.powerLimit.toFixed(0)} W` : `${gpuAgg.power.toFixed(0)} W`)
            : "--";
        const gpuFan = gpuAgg.fan;
        const fanFormatted = DataHelper.getFormattedFan(gpuFan);
        const fanClass = fanFormatted.class;
        const coreMHz = gpuAgg.coreClock;
        const coreOff = gpuAgg.coreOffset;
        const memMHz = gpuAgg.memClock;
        const vram = gpuAgg.vram;
        const vramGB = vram.string;
        const cpuService = DataHelper.getServiceStatus(d, "cpu_service");
        const cpuServiceFormatted = DataHelper.getFormattedService(cpuService);
        const cpuServiceClass = cpuServiceFormatted.class;
        const gpuService = DataHelper.getServiceStatus(d, "gpu_service");
        const gpuServiceFormatted = DataHelper.getFormattedService(gpuService);
        const gpuServiceClass = gpuServiceFormatted.class;
        const auxService = DataHelper.getServiceStatus(d, "aux_service");
        const watchdogStatus = DataHelper.getServiceStatus(d, "watchdog_service");
        const watchdogActive = watchdogStatus.isActive;
        const dockerList = DataHelper.getDockerContainers(d);
        const WD_MODE_TEXT = {
            monitoring: "checking the miners",
            docker: "checking the docker rows",
            settling: "waiting for a restarted miner to settle",
            paused: "paused - docker container gone, waiting for a miner restart or a container",
            idle: "nothing to check - no miner service active",
            no_match: "docker container running, no docker row matches it - nothing checked",
            disabled: "mining watchdog is disabled in its config"
        };
        const watchdogStandingDown = watchdogActive && (watchdogStatus.wdMode
            ? !["monitoring", "docker"].includes(watchdogStatus.wdMode)
            : dockerList.length === 0 && !cpuService.isActive && !gpuService.isActive && !auxService.isActive);
        const watchdogTip = watchdogStatus.wdMode
            ? `Watchdog: ${WD_MODE_TEXT[watchdogStatus.wdMode] || watchdogStatus.wdMode}${watchdogStatus.wdNote ? " ( " + watchdogStatus.wdNote + " )" : ""} - click to open its log, Ctrl+click to stop and disable it`
            : (watchdogStandingDown ? "Watchdog running, backing off (no miner service and no docker container running) - click to open its log, Ctrl+click to stop and disable it" : "Watchdog running - click to open its log, Ctrl+click to stop and disable it");
        let dockerLeft = `<div class="docker-header">Docker Containers (${dockerList.length})</div>`;
        if (dockerList.length === 0) {
            dockerLeft += "<div style='padding: 10px; color: var(--text-muted); font-style: italic;'>No containers</div>";
        } else {
            dockerList.forEach(container => {
                dockerLeft += `
                    <div class="docker-container">
                        <div class="docker-name-row">${container.name}</div>
                        <div class="docker-details-grid">
                            <div class="docker-detail-item">
                                <div class="docker-detail-label">Image</div>
                                <div class="docker-detail-value image">${container.image}</div>
                            </div>
                            <div class="docker-detail-item">
                                <div class="docker-detail-label">Uptime</div>
                                <div class="docker-detail-value uptime">${fmtUptime(container.uptime_seconds)}</div>
                            </div>
${typeof container.cpu_percent === "number" ? `                            <div class="docker-detail-item">
                                <div class="docker-detail-label">CPU</div>
                                <div class="docker-detail-value">${container.cpu_percent}%</div>
                            </div>
                            <div class="docker-detail-item">
                                <div class="docker-detail-label">Memory</div>
                                <div class="docker-detail-value">${fmtBytesIec(container.mem_bytes)}${typeof container.mem_limit_bytes === "number" ? " / " + fmtBytesIec(container.mem_limit_bytes) : ""}</div>
                            </div>
                            <div class="docker-detail-item">
                                <div class="docker-detail-label" title="Network traffic since the container started: received / sent">Net I/O</div>
                                <div class="docker-detail-value">${fmtBytesIec(container.net_rx_bytes)} / ${fmtBytesIec(container.net_tx_bytes)}</div>
                            </div>
                            <div class="docker-detail-item">
                                <div class="docker-detail-label" title="Disk traffic since the container started, not disk space used: read / write">Block I/O</div>
                                <div class="docker-detail-value">${fmtBytesIec(container.block_read_bytes)} / ${fmtBytesIec(container.block_write_bytes)}</div>
                            </div>
` : ""}                        </div>
                    </div>`;
            });
        }
        if (d.osn_activity !== undefined && d.osn_activity !== null) {
            dockerLeft += `
                    <div class="docker-container">
                        <div class="docker-name-row">OctaSpace node</div>
                        <div class="docker-details-grid">
                            <div class="docker-detail-item">
                                <div class="docker-detail-label">osn_activity</div>
                                <div class="docker-detail-value">${d.osn_activity ? "1 - verification / benchmark running" : "0 - none"}</div>
                            </div>
                        </div>
                    </div>`;
        }
        let minerRight = "";
        const minerSummary = DataHelper.getMinerSummary(d);
        const minersByType = {};
        minerSummary.forEach(miner => {
            const key = `${miner.miner}|${miner.version}|${miner.cudaDriver}`;
            if (!minersByType[key]) {
                minersByType[key] = {
                    name: miner.miner,
                    version: miner.version,
                    cudaDriver: miner.cudaDriver,
                    rigName: miner.rigName,
                    uptime: miner.uptime,
                    algorithms: [],
                    totalHashrate: 0,
                    totalAccepted: 0,
                    totalRejected: 0,
                    totalInvalid: 0,
                    totalStale: 0
                };
            }
            minersByType[key].algorithms.push({
                name: miner.algorithm,
                hashrate: miner.hashrate,
                formattedHashrate: miner.formattedHashrate,
                pool: miner.pool,
                accepted: miner.accepted,
                rejected: miner.rejected,
                invalid: miner.invalid,
                stale: miner.stale,
                miningType: miner.miningType,
                threadCount: miner.threadCount,
                difficulty: miner.difficulty,
                poolStatus: miner.poolStatus,
                poolLatency: miner.poolLatency
            });
            minersByType[key].totalHashrate += miner.hashrate;
            minersByType[key].totalAccepted += miner.accepted;
            minersByType[key].totalRejected += miner.rejected;
            minersByType[key].totalInvalid += miner.invalid;
            minersByType[key].totalStale += miner.stale;
        });
        const isCpuAlgo = (alg) => alg.miningType === "CPU";
        const sortedMinersByType = Object.values(minersByType).sort((a, b) => {
            const aCpu = a.algorithms.some(isCpuAlgo) ? 0 : 1;
            const bCpu = b.algorithms.some(isCpuAlgo) ? 0 : 1;
            return aCpu - bCpu;
        });
        sortedMinersByType.forEach(minerInfo => {
            const minerFsKind = minerInfo.algorithms.length > 0 && minerInfo.algorithms.every(isCpuAlgo) ? "cpu" : "gpu";
            const minerFsId = activeFlightsheetId(d, minerFsKind);
            const minerDisplayName = `${minerInfo.name} ${DataHelper.getFormattedVersion(minerInfo.version)}${minerFsId ? ` ( ${escapeHtml(String(minerFsId))} )` : ""}`;
            const totalShares = minerInfo.totalAccepted + minerInfo.totalRejected + minerInfo.totalInvalid + minerInfo.totalStale;
            const sharesFormatted = DataHelper.getFormattedShares(
                minerInfo.totalAccepted,
                minerInfo.totalRejected,
                minerInfo.totalInvalid,
                minerInfo.totalStale
            );
            let specialSections = "";
            if (minerInfo.name === "BzMiner") {
                const minerData = DataHelper.getMiner(d, "miner_bzminer");
                const totalDevices = DataHelper.getMinerTotalDevices(minerData);
                const bzCudaDriver = DataHelper.getCudaDriverVersion(minerData);
                if (totalDevices > 0) {
                    specialSections += `<div class="miner-stat-item">
                        <div class="stat-label">DEVICES</div>
                        <div class="stat-value">${totalDevices}</div>
                    </div>`;
                }
                if (bzCudaDriver && bzCudaDriver !== "--") {
                    specialSections += `<div class="miner-stat-item">
                        <div class="stat-label">CUDA</div>
                        <div class="stat-value">${DataHelper.getFormattedDriver(bzCudaDriver)}</div>
                    </div>`;
                }
            }
            else if (minerInfo.name === "TeamRedMiner") {
                const minerData = DataHelper.getMiner(d, "miner_teamredminer");
                const algorithms = DataHelper.getMinerAlgorithms(d, "miner_teamredminer");
                let totalHardwareErrors = 0;
                let avgUtility = 0;
                if (algorithms.length > 0) {
                    totalHardwareErrors = algorithms.reduce((sum, algo) =>
                        sum + DataHelper.getHardwareErrors(algo), 0);
                    const utilities = algorithms.map(algo => DataHelper.getUtility(algo)).filter(u => u !== null);
                    avgUtility = utilities.length > 0 ?
                        utilities.reduce((sum, u) => sum + u, 0) / utilities.length : 0;
                }
                if (totalHardwareErrors > 0) {
                    specialSections += `<div class="miner-stat-item">
                        <div class="stat-label">HARDWARE ERRORS</div>
                        <div class="stat-value error">${totalHardwareErrors}</div>
                    </div>`;
                }
                if (avgUtility > 0) {
                    specialSections += `<div class="miner-stat-item">
                        <div class="stat-label">AVG UTILITY</div>
                        <div class="stat-value">${avgUtility.toFixed(2)}</div>
                    </div>`;
                }
            }
            else if (minerInfo.name === "SRBMiner") {
                let cpuHashrateTotal = 0;
                let gpuHashrateTotal = 0;
                let totalThreads = 0;
                let gpuAlgoCount = 0;
                DataHelper.getMinerAlgorithms(d, "miner_srbminer").forEach(srbAlgo => {
                    cpuHashrateTotal += DataHelper.getCpuHashrateHS(srbAlgo);
                    const gAlgoHs = DataHelper.getGpuHashrateHS(srbAlgo);
                    gpuHashrateTotal += gAlgoHs;
                    if (gAlgoHs > 0) gpuAlgoCount++;
                    const threadHashrates = DataHelper.getThreadHashrates(srbAlgo);
                    totalThreads += Object.keys(threadHashrates).length;
                });
                if (cpuHashrateTotal > 0) {
                    specialSections += `<div class="miner-stat-item">
                        <div class="stat-label">CPU HASHRATE</div>
                        <div class="stat-value">${fmtRateHs(cpuHashrateTotal, "")}</div>
                    </div>`;
                }
                if (gpuHashrateTotal > 0 && gpuAlgoCount <= 1) {
                    specialSections += `<div class="miner-stat-item">
                        <div class="stat-label">GPU HASHRATE</div>
                        <div class="stat-value">${fmtRateHs(gpuHashrateTotal, "")}</div>
                    </div>`;
                }
                if (totalThreads > 0) {
                    specialSections += `<div class="miner-stat-item">
                        <div class="stat-label">CPU THREADS</div>
                        <div class="stat-value">${totalThreads} threads</div>
                    </div>`;
                }
            }
            else if (minerInfo.name === "XMRig") {
                let totalThreads = 0;
                minerInfo.algorithms.forEach(algo => {
                    totalThreads += algo.threadCount || 0;
                });
                if (totalThreads > 0) {
                    specialSections += `<div class="miner-stat-item">
                        <div class="stat-label">CPU THREADS</div>
                        <div class="stat-value">${totalThreads} threads</div>
                    </div>`;
                }
            }
            let algorithmDisplay = "";
            minerInfo.algorithms.forEach((algo, index) => {
                const difficultyInfo = algo.difficulty > 0 ?
                    `<span class="difficulty" title="Current Difficulty: ${algo.difficulty.toLocaleString()}">Diff: ${fmtDifficulty(algo.difficulty)}</span>` : "";
                const latencyInfo = algo.poolLatency ?
                    `<span class="latency" title="Pool Latency">${algo.poolLatency}ms</span>` : "";
                algorithmDisplay += `
                    <div class="algorithm-row">
                        <div class="algorithm-name">${algo.name}</div>
                        <div class="algorithm-stats">
                            <span class="hashrate">${algo.formattedHashrate}</span>
                            ${difficultyInfo}
                            ${latencyInfo}
                        </div>
                    </div>`;
            });
            const uniquePools = [...new Set(minerInfo.algorithms.map(a => a.pool).filter(p => p))];
            const poolsDisplay = uniquePools.length > 0 ?
                `<div class="miner-stat-item">
                    <div class="stat-label">POOLS</div>
                    <div class="stat-value pools">${uniquePools.map(p =>
                        `<span class="pool-tag" title="${p}">${p.split('.')[0]}</span>`
                    ).join('')}</div>
                </div>` : "";
            minerRight += `
               <div class="miner-row-horizontal">
                    <div class="miner-name-row">${minerDisplayName}</div>
                    <div class="miner-details-compact">
                         <div class="miner-stat-item">
                              <div class="stat-label">TOTAL HASHRATE</div>
                              <div class="stat-value">${fmtRateHs(minerInfo.totalHashrate, "")}</div>
                         </div>
                         ${specialSections}
                         <div class="miner-stat-item">
                              <div class="stat-label">ALGORITHMS</div>
                              <div class="stat-value algorithms">
                                   <div class="algorithms-list">
                                        ${algorithmDisplay}
                                   </div>
                              </div>
                         </div>
                         <div class="miner-stat-item">
                              <div class="stat-label">SHARES</div>
                              <div class="stat-value shares ${sharesFormatted.class}"
                                   title="Accepted: ${minerInfo.totalAccepted} | Rejected: ${minerInfo.totalRejected} | Invalid: ${minerInfo.totalInvalid} | Stale: ${minerInfo.totalStale} (${sharesFormatted.rejectionRate} rejection)">
                                   ${fmtShareCount(minerInfo.totalAccepted)}/${fmtShareCount(minerInfo.totalRejected)}
                              </div>
                         </div>
                         <div class="miner-stat-item pool">
                              <div class="stat-label">POOL</div>
                              <div class="stat-value" title="${minerInfo.algorithms.map(a => a.pool).filter(p => p).join(', ') || 'No pool connected'}">
                                   ${(() => {
                                        const pools = minerInfo.algorithms.map(a => a.pool).filter(p => p && p !== "unknown");
                                        return pools.length === 0 ? '--' : pools[0];
                                   })()}
                              </div>
                         </div>
                         <div class="miner-stat-item">
                              <div class="stat-label">UPTIME</div>
                              <div class="stat-value">${fmtUptime(minerInfo.uptime)}</div>
                         </div>
                    </div>
               </div>`;
        });
        const rowMinerSummary = [];
        const minerKind = (mi) => (mi.algorithms.length > 0 && mi.algorithms.every(isCpuAlgo) ? "cpu" : "gpu");
        sortedMinersByType.forEach(minerInfo => {
            if (minerInfo.totalHashrate > 0) {
                if (minerInfo.name === "SRBMiner") {
                    let cpuHashrateTotal = 0;
                    let gpuHashrateTotal = 0;
                    const srbAlgorithms = DataHelper.getMinerAlgorithms(d, "miner_srbminer");
                    srbAlgorithms.forEach(algo => {
                        cpuHashrateTotal += DataHelper.getCpuHashrateHS(algo);
                        gpuHashrateTotal += DataHelper.getGpuHashrateHS(algo);
                    });
                    const srbGpuAlgos = srbAlgorithms.filter(algo => DataHelper.getGpuHashrateHS(algo) > 0);
                    const parts = [];
                    if (srbGpuAlgos.length > 1) {
                        rowMinerSummary.push({ miner: "SRBMiner", kind: "gpu", text: srbGpuAlgos.map(algo =>
                            `${fmtRateHs(DataHelper.getGpuHashrateHS(algo), "")} ${DataHelper.getAlgorithmName(algo)}`
                        ).join(" | ") + " SRBMiner" });
                        if (cpuHashrateTotal > 0) {
                            parts.push({ rate: cpuHashrateTotal, tag: "CPU" });
                        }
                    } else {
                        if (cpuHashrateTotal > 0) {
                            parts.push({ rate: cpuHashrateTotal, tag: "CPU" });
                        }
                        if (gpuHashrateTotal > 0) {
                            parts.push({ rate: gpuHashrateTotal, tag: "GPU" });
                        }
                    }
                    if (srbGpuAlgos.length > 1) {
                        parts.forEach(p => rowMinerSummary.push({ miner: "SRBMiner", kind: p.tag.toLowerCase(), text: `${fmtRateHs(p.rate, "")} SRBMiner ${p.tag}` }));
                    } else if (parts.length === 1) {
                        rowMinerSummary.push({ miner: "SRBMiner", kind: parts[0].tag.toLowerCase(), text: `${fmtRateHs(parts[0].rate, "")} SRBMiner` });
                    } else if (parts.length > 1) {
                        parts.forEach(p => rowMinerSummary.push({ miner: "SRBMiner", kind: p.tag.toLowerCase(), text: `${fmtRateHs(p.rate, "")} SRBMiner ${p.tag}` }));
                    } else {
                        rowMinerSummary.push({ miner: "SRBMiner", kind: minerKind(minerInfo), text: `${fmtRateHs(minerInfo.totalHashrate, "")} SRBMiner` });
                    }
                } else if (minerInfo.name === "XMRig") {
                    rowMinerSummary.push({ miner: "XMRig", kind: minerKind(minerInfo), text: `${fmtXmrig(minerInfo.totalHashrate)} XMRig` });
                } else {
                    rowMinerSummary.push({ miner: minerInfo.name, kind: minerKind(minerInfo), text: `${fmtRateHs(minerInfo.totalHashrate, "")} ${minerInfo.name}` });
                }
            }
        });
        const wdBadge = watchdogActive
            ? `<span class="wd-dot${watchdogStandingDown ? " wd-dot-standby" : ""}" title="${escapeHtml(watchdogTip)}">wd</span>`
            : "";
        const rowFsIds = [...new Set(["cpu", "gpu", "aux"].map((svc) => activeFlightsheetId(d, svc)).filter(Boolean))];
        const finalMinerSummary = rowMinerSummary.filter(minerEntryMatchesFilter).map((e) => (typeof e === "object" ? e.text : e)).filter(Boolean).join(" | ");
        if (minerRight !== "") {
            minerRight =
                `<div class="docker-header">Miners</div>` +
                minerRight;
        }
        const hostDetails = rigHostDetails(d);
        const osnInfo = hostDetails.osnInfo;
        const hasHostInfo = hostDetails.hasHostInfo;
        const driverItems = hostDetails.items.map(([label, value]) => `
                            <div class="docker-detail-item">
                                <div class="docker-detail-label">${escapeHtml(label)}</div>
                                <div class="docker-detail-value">${escapeHtml(String(value))}</div>
                            </div>`);
        const driverMiddle = driverItems.length
            ? `<div class="docker-header">Driver${osnInfo ? " / OctaSpace node" : hasHostInfo ? " / system" : ""}</div>
                    <div class="docker-container">
                        <div class="docker-details-grid">${driverItems.join("")}
                        </div>
                    </div>`
            : "";
        const row = document.createElement("div");
        row.className = "rig-row";
        if (selectedRigs.has(rigName)) {
            row.classList.add("selected");
        }
        const mainWrap = document.createElement("div");
        mainWrap.className = "rig-main-wrap";
        const selectCb = document.createElement("input");
        selectCb.type = "checkbox";
        selectCb.className = "rig-select-checkbox";
        selectCb.title = "Select worker";
        selectCb.dataset.rigName = rigName;
        selectCb.checked = selectedRigs.has(rigName);
        mainWrap.appendChild(selectCb);
        const main = document.createElement("div");
        main.className = "rig-main";
        const nameEl = document.createElement("div");
        nameEl.className = "rig-name";
        const gpus = DataHelper.getGpus(d);
        let boardPartner = gpus.length === 1 ? (gpus[0]?.board_partner || "") : "";
        if (boardPartner.includes("NVIDIA") && boardPartner.includes("(")) {
            boardPartner = boardPartner.split("(")[1]?.replace(")", "") || "";
        }
        const rigStatusLogCount = statusLogCounts[rigName] || 0;
        let statusLogBadgeEl = null;
        if (rigStatusLogCount > 0) {
            const statusLogBadge = document.createElement("span");
            statusLogBadge.className = "rig-status-log-badge";
            statusLogBadge.textContent = rigStatusLogCount > 99 ? "99+" : String(rigStatusLogCount);
            statusLogBadge.title = `${rigStatusLogCount} status log ${rigStatusLogCount === 1 ? "entry" : "entries"} - click to view`;
            statusLogBadge.addEventListener("click", (ev) => {
                ev.stopPropagation();
                openStatusLogForRig(rigName);
            });
            updateStatusLogBadgeClass(statusLogBadge, rigName);
            statusLogBadgeEl = statusLogBadge;
        }
        const nameTextEl = document.createElement("span");
        nameTextEl.textContent = rigName + (boardPartner ? " " + boardPartner : "");
        const osnBusy = !!d.osn_activity;
        nameTextEl.classList.toggle("rig-name-osn-busy", osnBusy);
        nameEl.appendChild(nameTextEl);
        nameEl.dataset.rigName = rigName;
        nameEl.title = `Open config for ${rigName}` + (osnBusy ? " - OctaSpace verification / benchmark running" : "");
        main.title = "> Show / Hide details <";
        main.appendChild(nameEl);
        mainWrap.appendChild(main);
        const rowBadges = document.createElement("div");
        rowBadges.className = "rig-row-badges";
        if (wdBadge) {
            rowBadges.insertAdjacentHTML("beforeend", wdBadge);
            rowBadges.querySelector(".wd-dot").addEventListener("click", (ev) => {
                ev.stopPropagation();
                if (ev.ctrlKey || ev.metaKey) {
                    if (!window.confirm(`Stop and disable the watchdog on ${rigName}?`)) return;
                    cmdModalRigOverride = [rigName];
                    setActionOutputLabel("Stopping and disabling watchdog on {n}");
                    sendCommandToSelectedRigs('sudo systemctl disable --now "${WATCHDOG_SERVICE_NAME:-rigcontrol_watchdog.service}"');
                    return;
                }
                openWatchdogLogForRig(rigName);
            });
        }
        if (statusLogBadgeEl) rowBadges.appendChild(statusLogBadgeEl);
        mainWrap.appendChild(rowBadges);
        row.appendChild(mainWrap);
        const cpuColumn = DataHelper.getCpuColumnContent(d);
        const gpuColumn = DataHelper.getGpuColumnContent(d);
        const auxColumn = DataHelper.getAuxColumnContent(d);
        const rigSingleAlgo = singleGpuAlgoOf(d);
        const rigEffStr = (rigSingleAlgo && rigSingleAlgo.hs > 0 && gpuAgg.power > 0)
            ? fmtEfficiency(rigSingleAlgo.hs / gpuAgg.power, rigSingleAlgo.name)
            : "--";
        const dockerNoStats = dockerList.length > 0 && rowMinerSummary.length === 0 && !d.exclude_from_totals;
        const dockerImages = Array.from(new Set(dockerList.map(c => c.image).filter(Boolean)));
        const dockerMore = (n) => (n > 1 ? ` +${n - 1}` : "");
        const dockerFirstUp = dockerList[0] ? fmtUptime(dockerList[0].uptime_seconds) : "--";
        const dockerEffText = (dockerList[0]?.name || "") + (dockerFirstUp !== "--" ? ` (${dockerFirstUp})` : "") + dockerMore(dockerList.length);
        const dockerMinerText = (dockerImages[0] || "") + dockerMore(dockerImages.length);
        const rowMinerTipText = rowFsIds.length ? rowFsIds.join(" | ") : orderImagesByMiners(dockerImages, rowMinerSummary.map((e) => (typeof e === "object" ? e.miner : "")).filter(Boolean)).join(" | ");
        const rowFsTitle = rowMinerTipText ? ` title="${escapeHtml(rowMinerTipText)}"` : "";
        const columnHTMLs = [
            `<div class="metric"><span class="${cpuTempClass}">${cpuTempStr === "--" ? "--" : cpuTempStr + "\u00b0C"}</span></div>`,
            `<div class="metric">${(cpuUtil === "--" || cpuUtil === null || cpuUtil === undefined || cpuUtil === "") ? "--" : cpuUtil + "%"}</div>`,
            `<div class="metric">${load1} / ${load5} / ${load15}</div>`,
            `<div class="metric">${(ramStr === "--" || !ramStr) ? "--" : ramStr + " GB"}</div>`,
            `<div class="metric"><span class="${uptimeClass}">${uptimeStr}</span></div>`,
            `<div class="metric"><span class="${gpuTempClass}">${gpuTempStr === "--" ? "--" : gpuTempStr + "\u00b0C"}</span> / <span class="${gpuMemTempClass}">${gpuMemTempStr === "--" ? "--" : gpuMemTempStr + "\u00b0C"}</span></div>`,
            `<div class="metric column-merged"></div>`,
            `<div class="metric">${(gpuUtil === "--" || gpuUtil === null || gpuUtil === undefined) ? "--" : gpuUtil + "%"}</div>`,
            `<div class="metric"><span class="${powerLoadClass(gpuAgg.power, gpuAgg.powerLimit)}">${gpuPower}</span></div>`,
            `<div class="metric"><span class="${fanClass}">${(gpuFan === "--" || gpuFan === null || gpuFan === undefined) ? "--" : gpuFan + "%"}</span></div>`,
            `<div class="metric">${(vramGB === "--" || !vramGB) ? "--" : vramGB + " GB"}</div>`,
            `<div class="metric">${(coreMHz === "--" || coreMHz === null || coreMHz === undefined || coreMHz === "") ? "--" : coreMHz + " MHz"}</div>`,
            `<div class="metric">${coreOff}</div>`,
            `<div class="metric">${(memMHz === "--" || memMHz === null || memMHz === undefined || memMHz === "") ? "--" : memMHz + " MHz"}</div>`,
            `<div class="metric">${cpuColumn.html}<span class="cpu-gpu-col-sep">|</span>${gpuColumn.html}<span class="cpu-gpu-col-sep">|</span>${auxColumn.html}</div>`,
            `<div class="metric">${dockerList.length}</div>`,
            dockerNoStats
                ? `<div class="metric" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap" title="Docker container${dockerList.length > 1 ? "s" : ""}, no miner stats: ${escapeHtml(dockerList.map(c => { const u = fmtUptime(c.uptime_seconds); return c.name + (u !== "--" ? ` (${u})` : ""); }).join(", "))}">${escapeHtml(dockerEffText)}</div>`
                : `<div class="metric">${rigEffStr}</div>`,
            dockerNoStats
                ? `<div class="metric metric-left" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap" title="Docker image${dockerImages.length > 1 ? "s" : ""}, no miner stats: ${escapeHtml(dockerImages.join(", "))}">${escapeHtml(dockerMinerText)}</div>`
                : `<div class="metric metric-left"${rowFsTitle}>${finalMinerSummary}</div>`
        ];
        main.insertAdjacentHTML("beforeend", columnHTMLs.join(''));
        for (let colIndex = 1; colIndex <= 17; colIndex++) {
            const cell = main.children[colIndex];
            if (cell && hiddenColumns.has(colIndex)) {
                cell.classList.add('column-hidden');
            }
        }
        let gpuPaneHtml = "";
        if (gpus.length === 0) {
            gpuPaneHtml = `<div class="docker-header">GPUs (${gpus.length})</div>`;
            gpuPaneHtml += "<div style='padding: 10px; color: var(--text-muted); font-style: italic;'>No GPU data</div>";
        } else if (gpus.length > 1) {
            gpuPaneHtml = `<div class="docker-header">GPUs (${gpus.length})</div>`;
            const gpuHashrateMap = DataHelper.getGpuHashrateMap(d);
            const gpuAlgoHashrateMap = DataHelper.getGpuAlgoHashrateMap(d);
            const gpuAcceptedMap = DataHelper.getGpuAcceptedSharesMap(d);
            const gpuRejectedMap = DataHelper.getGpuRejectedSharesMap(d);
            gpuPaneHtml += `<table class="gpu-table"><thead><tr>
                <th>#</th><th>Name</th><th>Vendor</th><th>Hashrate</th><th>Temp</th><th>Mem°</th><th>Util</th><th>Power</th><th>Fan</th><th>VRAM</th><th>Core</th><th>Coff</th><th>Mem</th><th>Shares</th>
            </tr></thead><tbody>`;
            gpus.forEach((gpu, idx) => {
                const gpuIndex = gpu.index ?? idx;
                const gpuTempFmt = DataHelper.getFormattedTemp(DataHelper.getGpuTemp(gpu), "gpu");
                const gpuMemTempFmt = DataHelper.getFormattedTemp(DataHelper.getGpuMemTemp(gpu), "gpu_mem");
                const gpuFanFmt = DataHelper.getFormattedFan(DataHelper.getGpuFan(gpu));
                const gpuVram = DataHelper.getGpuVram(gpu);
                const gpuHr = gpuHashrateMap[gpuIndex];
                let gpuHrStr = (typeof gpuHr === "number" && gpuHr > 0)
                    ? fmtRateHs(gpuHr, "").trim()
                    : "--";
                const gpuAlgoHr = Object.entries(gpuAlgoHashrateMap[gpuIndex] || {});
                if (gpuAlgoHr.length > 1) gpuHrStr = gpuAlgoHr.map(([an, hs]) => `${fmtRateHs(hs, "").trim()} ${an}`).join(" | ");
                const gpuAccepted = gpuAcceptedMap[gpuIndex];
                const gpuRejected = gpuRejectedMap[gpuIndex];
                const gpuSharesStr = fmtShares(gpuAccepted, gpuRejected);
                const gpuSharesClass = (typeof gpuAccepted === "number" || typeof gpuRejected === "number")
                    ? DataHelper.getFormattedShares(gpuAccepted || 0, gpuRejected || 0).class
                    : "status-unknown";
                gpuPaneHtml += `
                    <tr>
                        <td>${gpuIndex}</td>
                        <td class="gpu-name-cell">${DataHelper.getGpuName(gpu)}</td>
                        <td class="gpu-vendor-cell">${DataHelper.getGpuVendor(gpu)}</td>
                        <td class="gpu-hashrate-cell">${gpuHrStr}</td>
                        <td class="${gpuTempFmt.class}">${gpuTempFmt.value}</td>
                        <td class="${gpuMemTempFmt.class}">${gpuMemTempFmt.value}</td>
                        <td>${DataHelper.getGpuUtil(gpu)}</td>
                        <td class="${powerLoadClass(DataHelper.getGpuPowerNumber(gpu), gpu.power_limit)}">${DataHelper.getGpuPower(gpu)}</td>
                        <td class="${gpuFanFmt.class}">${gpuFanFmt.value}</td>
                        <td>${gpuVram.string || "--"}</td>
                        <td>${DataHelper.getGpuCoreClock(gpu)}</td>
                        <td>${DataHelper.formatCoreOffset(DataHelper.getGpuCoreOffset(gpu))}</td>
                        <td>${DataHelper.getGpuMemClock(gpu)}</td>
                        <td class="${gpuSharesClass}">${gpuSharesStr}</td>
                    </tr>`;
            });
            gpuPaneHtml += `</tbody></table>`;
            if (Object.keys(gpuAcceptedMap).length === 0 && Object.keys(gpuRejectedMap).length === 0) {
                let totalAccepted = 0, totalRejected = 0, haveTotal = false;
                DataHelper.getAllAlgorithms(d).forEach(algo => {
                    totalAccepted += DataHelper.getAcceptedShares(algo);
                    totalRejected += DataHelper.getRejectedShares(algo);
                    haveTotal = true;
                });
                if (haveTotal && (totalAccepted > 0 || totalRejected > 0)) {
                    const totalStr = fmtShares(totalAccepted, totalRejected);
                    const totalClass = DataHelper.getFormattedShares(totalAccepted, totalRejected).class;
                    gpuPaneHtml += `<div class="gpu-shares-aggregate-note">Shares (aggregate, not reported per-GPU by this miner): <span class="${totalClass}">${totalStr}</span></div>`;
                }
            }
        }
        const gpuPaneSection = gpuPaneHtml
            ? `<div class="pop-gpus">${gpuPaneHtml}</div>`
            : "";
        const pop = document.createElement("div");
        pop.id = `docker-${safeId}`;
        pop.className = "docker-popover";
        pop.style.display = open ? "flex" : "none";
        pop.addEventListener("click", ev => ev.stopPropagation());
        pop.innerHTML = `
            <div class="pop-content">
                <div class="pop-docker">
                    ${dockerLeft}
                </div>
                ${driverMiddle ? `<div class="pop-driver">${driverMiddle}</div>` : ""}
                <div class="pop-miners">
                    ${minerRight ? `<div class="pop-miners-inner">${minerRight}</div>` : ""}
                </div>
            </div>
            ${gpuPaneSection}
        `;
        row.appendChild(pop);
        container.appendChild(row);
    });
    restorePopoverScroll(container, savedPopoverScroll);
    updateSelectButton();
    updateActionStats();
    applyHeaderVisibility();
    updateRowBadgesWidth(container);
    autoSizeRigColumns();
    syncWorkerListWidthVar();
    updateWorkerDetailTabs();
    if (!document.getElementById("gpus-modal")?.classList.contains("hidden")) renderGpusTab();
    if (!document.getElementById("cpus-modal")?.classList.contains("hidden")) renderCpusTab();
    const ts = new Date().toISOString().replace('T', ' ').substring(0, 19);
    if (shouldLog) {
        console.log('✅ Render complete ' + ts + ' - ' + rigNames.length + ' rigs');
    } else {
        console.log('🔄 No rigs to render ' + ts);
    }
    syncOpenModulesToSelection();
}
const RIG_AUTOSIZE_COL_START = 0;
const RIG_AUTOSIZE_COL_END = 18;
const RIG_AUTOSIZE_PADDING_PX = 2;
function setRigColsTemplate(value) {
    document.documentElement.style.setProperty("--rig-cols", value);
}
function autoSizeRigColumns() {
    const headerGrid = document.querySelector('.rig-header-grid');
    if (!headerGrid) return;
    if (headerGrid.offsetParent === null) return;
    const rows = Array.from(document.querySelectorAll('.rig-main'));
    const visible = [];
    for (let i = RIG_AUTOSIZE_COL_START; i <= RIG_AUTOSIZE_COL_END; i++) {
        if (headerGrid.children[i] && !hiddenColumns.has(i) && i !== 7) visible.push(i);
    }
    if (visible.length === 0) return;
    setRigColsTemplate(`repeat(${visible.length}, max-content)`);
    const measure = (cell) => {
        const prev = cell.style.cssText;
        cell.style.width = "max-content";
        cell.style.justifySelf = "start";
        cell.style.overflow = "visible";
        const w = cell.getBoundingClientRect().width;
        cell.style.cssText = prev;
        return w;
    };
    const widths = visible.map((i) => {
        let w = measure(headerGrid.children[i]);
        rows.forEach((row) => {
            const cell = row.children[i];
            if (cell && !cell.classList.contains('column-hidden')) w = Math.max(w, measure(cell));
        });
        return Math.ceil(w) + RIG_AUTOSIZE_PADDING_PX;
    });
    const lastIdx = visible[visible.length - 1];
    const tracks = visible.map((i, k) => {
        const w = widths[k];
        return i === lastIdx ? `minmax(${w}px, 1fr)` : `${w}px`;
    });
    setRigColsTemplate(tracks.join(" "));
}
if (document.fonts && document.fonts.ready) document.fonts.ready.then(() => { try { autoSizeRigColumns(); } catch (e) {} });
function setCollapseButtonState(btn, collapsed) {
    if (!btn) return;
    btn.textContent = collapsed ? "Expand" : "Collapse";
    btn.title = collapsed
        ? "Expand this panel back to full size"
        : "Collapse this panel down to just this footer row so you can see the live page";
}
function expandAllOpenModules() {
    const pairs = [
        ["fs-modal", null],
        ["scheduler-modal", null],
        ["oc-modal", null],
        ["stats-modal", null],
        ["wdconfig-modal", null],
        ["statuslog-modal", null],
        ["color-scheme-modal", "btn-color-scheme-collapse"],
    ];
    let anyOpen = false;
    pairs.forEach(([modalId, btnId]) => {
        const modal = document.getElementById(modalId);
        if (!modal || modal.classList.contains("hidden")) return;
        anyOpen = true;
        const btn = document.getElementById(btnId);
        if (modal.classList.contains("row-collapsed")) {
            modal.classList.remove("row-collapsed");
            btn?.classList.remove("active");
            setCollapseButtonState(btn, false);
        }
    });
    return anyOpen;
}
let workerDetailRig = null;
const WD_SERVICES = ["gpu", "cpu", "aux"];
const wdState = {};
const wdOcState = { selectedId: "", algo: "", query: "", applyAlgo: "", userPicked: false, targets: new Set() };
wdState.oc = wdOcState;
function wdResetState() {
    if (typeof wdOcReset === "function") wdOcReset();
    WD_SERVICES.forEach((svc) => { wdState[svc] = { selectedId: "", algo: "", miner: "", query: "", userPicked: false, targets: new Set(), opts: null, optsFor: null }; });
}
wdResetState();
function workerDetailPanelEl() {
    return document.querySelector('.view-tab-panel[data-tab-panel="workers"]');
}
function wdSplitRawByService(raw) {
    const out = {};
    const text = (raw || "").replace(/^# APPLY_TO=.*\n?/gm, "");
    const re = /^[ \t]*(?:sudo\s+)?tee\s+(?:-a\s+)?\/etc\/rigcontrol\/rig-(gpu|cpu|aux)\.json\b/gm;
    const marks = [];
    let m;
    while ((m = re.exec(text)) !== null) marks.push({ svc: m[1], idx: m.index });
    if (marks.length === 0) {
        const parsed = parseRigGpuItemsFromRaw(text);
        if (parsed && parsed.items && parsed.items[0]) {
            out[classifyFsItemService(parsed.items[0], text)] = text.trim();
        }
        return out;
    }
    marks.forEach((mk, i) => {
        const endIdx = i + 1 < marks.length ? marks[i + 1].idx : text.length;
        out[mk.svc] = text.slice(mk.idx, endIdx).trim();
    });
    return out;
}
function wdFlightsheetBlock(fs, svc) {
    if (!fs) return "";
    return wdSplitRawByService(fs.Value || "")[svc] || "";
}
function wdFlightsheetMeta(fs, svc) {
    const block = wdFlightsheetBlock(fs, svc);
    if (!block) return { algo: "", miner: "", pool: "", block: "" };
    return {
        algo: extractFsRawValue(block, "ALGO"),
        miner: extractFsRawValue(block, "MINER") || extractFsRawValue(block, "CUSTOM_MINER"),
        pool: extractFsPoolListDisplay(block),
        block,
    };
}
function dockerIsCpuContainer(c) {
    return /xmrig|rabid-miner-cpu/i.test(`${c.image || ""} ${c.name || ""}`);
}
function orderImagesByMiners(images, minerNames) {
    const toks = (str) => String(str || "").toLowerCase().split(/[^a-z0-9]+/).filter((t) => t.length >= 3);
    const left = images.slice();
    const out = [];
    minerNames.forEach((m) => {
        const mt = toks(m);
        for (let i = 0; i < left.length;) {
            const img = left[i].toLowerCase();
            if (mt.some((t) => img.includes(t))) out.push(left.splice(i, 1)[0]); else i++;
        }
    });
    return out.concat(left);
}
function activeFlightsheetId(d, svc) {
    const sv = d ? d[`${svc}_service`] : null;
    return d && d.flightsheets && sv && sv.state === "active" ? (d.flightsheets[svc] || "") : "";
}
function wdActiveFlightsheet(svc) {
    const d = workerDetailRig ? rigsState[workerDetailRig]?.data : null;
    const activeId = d && d.flightsheets ? d.flightsheets[svc] : null;
    if (!activeId) return { reported: activeId !== undefined && activeId !== null, id: "", fs: null };
    const fs = flightsheets.find((f) => fsExtractFlightsheetId(f.Value) === activeId)
        || flightsheets.find((f) => f.FlightsheetId === activeId) || null;
    return { reported: true, id: activeId, fs };
}
function wdEsc(v) { return escapeHtml(v === undefined || v === null ? "" : String(v)); }
function wdFieldHtml(label, value, wide, tip) {
    if (value === undefined || value === null || value === "") return "";
    return `<div class="wd-field${wide ? " wd-field-wide" : ""}"${tip ? ` title="${wdEsc(tip)}"` : ""}><div class="wd-field-label">${wdEsc(label)}</div><div class="wd-field-value">${wdEsc(value)}</div></div>`;
}
function wdFlag(v) {
    return v === true || v === "true" || v === 1 || v === "1";
}
function wdRenderInfoHtml(fs, svc) {
    if (!fs) return `<div class="worker-detail-placeholder">No flightsheet selected</div>`;
    const block = wdEffectiveBlock(fs, svc);
    if (!block) return `<div class="worker-detail-placeholder">"${wdEsc(fs.Name)}" has no ${svc.toUpperCase()} settings</div>`;
    const parsed = parseRigGpuItemsFromRaw(block);
    const items = parsed && Array.isArray(parsed.items) ? parsed.items : [];
    const fsId = fsExtractFlightsheetId(block);
    let html = `<div class="wd-fs-name">${wdEsc(fs.Name)}</div>`;
    if (fsId) html += `<div class="wd-fs-id">${wdEsc(fsId)}</div>`;
    if (items.length === 0) {
        html += `<pre class="wd-fs-raw">${wdEsc(block)}</pre>`;
        return html;
    }
    items.forEach((item, idx) => {
        const v = fsFieldsFromRigGpuJsonItem(item);
        const mc = item.miner_config || {};
        const pools = Array.isArray(item.pool_urls) && item.pool_urls.length
            ? item.pool_urls.filter(Boolean).map((u) => bareFsPoolUrl(u)).join("\n")
            : v.POOL;
        const flags = [];
        if (wdFlag(item.restart)) flags.push("Restart");
        if (wdFlag(item.enable)) flags.push("Enable");
        if (wdFlag(item.disable)) flags.push("Disable");
        if (wdFlag(item.apply_oc)) flags.push("Apply OC");
        if (wdFlag(item.reset_oc)) flags.push("Reset OC");
        if (item.pool_ssl === true) flags.push("Pool SSL");
        if (wdFlag(mc.tls)) flags.push("TLS");
        const apply = parsed.apply_to_workers && parsed.apply_to_workers.length ? parsed.apply_to_workers.join(", ") : "";
        html += `<div class="wd-item">`
            + (items.length > 1 ? `<div class="wd-item-title">Item ${idx + 1}</div>` : "")
            + `<div class="wd-grid">`
            + wdFieldHtml("Coin", v.COIN)
            + wdFieldHtml("Algo", v.ALGO)
            + wdFieldHtml("Miner", v.MINER)
            + wdFieldHtml("Version", v.VERSION)
            + wdFieldHtml("Template", v.TEMPLATE)
            + wdFieldHtml("Container", v.TARGET_CONTAINER)
            + wdFieldHtml("Image", v.TARGET_IMAGE)
            + wdFieldHtml("Miner-control", ["ENGINE", "MINER_START_STOP", "OC_ALGO", "RESET_OC_ON_IDLE", "RESET_POWER_LIMIT", "START_SCRIPT", "STOP_SCRIPT"].filter((n) => v["MC_" + n]).map((n) => n + "=" + v["MC_" + n]).join(", "))
            + wdFieldHtml("Ignore container", v.IGNORE_CONTAINER)
            + wdFieldHtml("Ignore image", v.IGNORE_IMAGE)
            + wdFieldHtml("Options", flags.join(", "))
            + wdFieldHtml("Apply to", apply)
            + wdFieldHtml("Pool", pools, true)
            + wdFieldHtml("Wallet", v.WALLET, true)
            + wdFieldHtml("Password", v.PASS)
            + wdFieldHtml("Args", v.ARGS, true)
            + `</div></div>`;
    });
    return html;
}
function wdBuildPanels() {
    WD_SERVICES.forEach((svc) => {
        const panel = document.querySelector(`#worker-detail .worker-detail-panel[data-worker-tab="${svc}"]`);
        if (!panel) return;
        panel.innerHTML = `
            <div class="wd-info" data-wd="info"></div>
            <div class="wd-active" data-wd="active"></div>
            <div class="wd-toolbars"><div class="wd-toolbar">
                <select class="cmd-select" data-wd="algo" title="Filter the list to a single ALGO"><option value="">All algos</option></select>
                <select class="cmd-select" data-wd="miner" title="Filter the list to a single MINER"><option value="">All miners</option></select>
                <input type="text" class="fs-search" data-wd="search" placeholder="Search..." autocomplete="off" />
                <select class="cmd-select wd-fs-select" data-wd="select" title="Flightsheet"></select>
                <div class="field-group fs-apply-to-group wd-apply-to-group">
                    <button type="button" class="fs-apply-to-toggle" id="btn-wd-apply-${svc}" data-wd="apply" title="Choose which worker(s) to send to. Defaults to this worker."></button>
                    <div class="fs-apply-to-list hidden" id="wd-apply-list-${svc}">
                        <div class="fs-apply-to-item fs-apply-to-special" data-wd-apply="this" title="Only this worker">-This worker-</div>
                        <div class="fs-apply-to-item fs-apply-to-special" data-wd-apply="all" title="Select every worker">-Select All-</div>
                        <div class="fs-apply-to-sep"></div>
                        <div class="fs-apply-to-workers" data-wd-apply="workers"></div>
                    </div>
                </div>
                <label class="checkbox-label send-confirm-label" title="Checked: copies the command to Send Cmd for review before sending. Unchecked: sends immediately."><input type="checkbox" id="wd-confirm-${svc}" /><span class="checkbox-text">Confirm</span></label>
                <button type="button" class="cmd-btn send-it" id="btn-wd-send-${svc}" data-wd="send" title="Send this flightsheet to this worker - opens Send Cmd for review when Confirm is checked, sends immediately otherwise.">Send it !</button>
                <button type="button" class="cmd-btn" id="btn-wd-save-${svc}" data-wd="save" title="Save the shown settings back into the selected flightsheet">Save</button>
            </div>
            <div class="wd-toolbar wd-toolbar-opts"><label class="checkbox-label send-confirm-label" title="Restart this service after applying"><input type="checkbox" data-wd-opt="restart" /><span class="checkbox-text">Restart</span></label><label class="checkbox-label send-confirm-label" title="Enable the service at boot"><input type="checkbox" data-wd-opt="enable" /><span class="checkbox-text">Enable</span></label><label class="checkbox-label send-confirm-label" title="Disable the service at boot"><input type="checkbox" data-wd-opt="disable" /><span class="checkbox-text">Disable</span></label><label class="checkbox-label send-confirm-label" title="Apply overclock settings"><input type="checkbox" data-wd-opt="apply_oc" /><span class="checkbox-text">Apply OC</span></label><label class="checkbox-label send-confirm-label" title="Reset overclock settings first"><input type="checkbox" data-wd-opt="reset_oc" /><span class="checkbox-text">Reset OC</span></label></div></div>`;
        const q = (k) => panel.querySelector(`[data-wd="${k}"]`);
        q("algo").addEventListener("change", (e) => { wdState[svc].algo = e.target.value; wdRefreshSelect(svc); });
        q("miner").addEventListener("change", (e) => { wdState[svc].miner = e.target.value; wdRefreshSelect(svc); });
        q("search").addEventListener("input", (e) => { wdState[svc].query = e.target.value; wdRefreshSelect(svc); });
        q("select").addEventListener("change", (e) => {
            wdState[svc].selectedId = e.target.value;
            wdState[svc].userPicked = true;
            wdRefreshInfo(svc);
        });
        q("send").addEventListener("click", () => wdSend(svc));
        q("save").addEventListener("click", () => wdSave(svc));
        panel.querySelectorAll("[data-wd-opt]").forEach((cb) => {
            cb.addEventListener("change", () => {
                const st = wdState[svc];
                if (!st.opts) return;
                st.opts[cb.dataset.wdOpt] = cb.checked;
                if (cb.checked && cb.dataset.wdOpt === "enable") st.opts.disable = false;
                if (cb.checked && cb.dataset.wdOpt === "disable") st.opts.enable = false;
                wdSyncOptCheckboxes(svc);
                wdRefreshInfo(svc);
            });
        });
        const applyBtn = q("apply");
        const applyList = document.getElementById(`wd-apply-list-${svc}`);
        applyBtn.addEventListener("click", (e) => {
            e.stopPropagation();
            if (applyList.classList.contains("hidden")) {
                wdPopulateApplyList(svc);
                applyList.classList.remove("hidden");
                positionApplyToDropdown(applyBtn.id, applyList.id);
            } else {
                applyList.classList.add("hidden");
            }
        });
        applyList.addEventListener("click", (e) => {
            e.stopPropagation();
            const kind = e.target.closest("[data-wd-apply]")?.dataset.wdApply;
            if (kind === "this") { wdState[svc].targets = new Set([workerDetailRig]); }
            else if (kind === "all") { wdState[svc].targets = new Set(Object.keys(rigsState || {}).filter((n) => n !== "rigs")); }
            else return;
            wdPopulateApplyList(svc);
            wdUpdateApplyLabel(svc);
        });
        document.addEventListener("click", () => applyList.classList.add("hidden"));
        initSendConfirmCheckbox(`wd-confirm-${svc}`, "wdworker");
    });
}
function wdTargets(svc) {
    const t = wdState[svc].targets;
    return t.size > 0 ? Array.from(t) : (workerDetailRig ? [workerDetailRig] : []);
}
function wdUpdateApplyLabel(svc) {
    const btn = document.getElementById(`btn-wd-apply-${svc}`);
    if (!btn) return;
    const t = wdTargets(svc);
    btn.textContent = t.length === 1 ? t[0] : `${t.length} workers`;
}
function wdPopulateApplyList(svc) {
    const container = document.querySelector(`#wd-apply-list-${svc} [data-wd-apply="workers"]`);
    if (!container) return;
    container.innerHTML = "";
    Object.keys(rigsState || {}).filter((n) => n !== "rigs").sort().forEach((name) => {
        const row = document.createElement("label");
        row.className = "fs-apply-to-worker-row";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = wdState[svc].targets.has(name);
        cb.addEventListener("change", () => {
            if (cb.checked) wdState[svc].targets.add(name); else wdState[svc].targets.delete(name);
            wdUpdateApplyLabel(svc);
        });
        const span = document.createElement("span");
        span.textContent = name;
        row.appendChild(cb);
        row.appendChild(span);
        container.appendChild(row);
    });
}
const WD_SVC_TAIL_RE = (svc, verb) => new RegExp(`\\n?sudo systemctl ${verb} ${svcRefPattern(svc)}[ \\t]*(?=\\n|$)`, "g");
function wdBlockBodyMatch(block) {
    return block.match(/(<<'EOF'\n)([\s\S]*?)(\n[ \t]*EOF[ \t]*(?=\n|$))/);
}
function wdOptsFromBlock(block, svc) {
    const o = { restart: false, enable: false, disable: false, apply_oc: false, reset_oc: false };
    if (!block) return o;
    const parsed = parseRigGpuItemsFromRaw(block);
    const it = parsed && parsed.items && parsed.items[0];
    if (it) {
        o.restart = wdFlag(it.restart); o.enable = wdFlag(it.enable); o.disable = wdFlag(it.disable);
        o.apply_oc = wdFlag(it.apply_oc); o.reset_oc = wdFlag(it.reset_oc);
    }
    if (new RegExp(`sudo systemctl restart ${svcRefPattern(svc)}\\s*$`, "m").test(block)) o.restart = true;
    if (new RegExp(`sudo systemctl enable ${svcRefPattern(svc)}\\s*$`, "m").test(block)) o.enable = true;
    if (new RegExp(`sudo systemctl disable ${svcRefPattern(svc)}\\s*$`, "m").test(block)) o.disable = true;
    return o;
}
function wdEffectiveBlock(fs, svc) {
    const block = wdFlightsheetBlock(fs, svc);
    const o = wdState[svc].opts;
    if (!block || !o || wdState[svc].optsFor !== (fs && fs.FlightsheetId)) return block;
    const m = wdBlockBodyMatch(block);
    if (!m) return block;
    let body;
    try { body = JSON.parse(m[2]); } catch (e) { return block; }
    if (!body || !Array.isArray(body.items)) return block;
    body.items.forEach((it) => {
        if (!it || typeof it !== "object") return;
        ["restart", "enable", "disable", "apply_oc", "reset_oc"].forEach((k) => {
            if (o[k]) it[k] = "true"; else delete it[k];
        });
    });
    let out = block.replace(m[0], () => m[1] + JSON.stringify(body, null, 2) + m[3]);
    ["restart", "enable", "disable"].forEach((v) => { out = out.replace(WD_SVC_TAIL_RE(svc, v), ""); });
    out = out.replace(/\s+$/, "");
    if (o.restart) out += `\nsudo systemctl restart ${svcRef(svc)}`;
    if (o.enable) out += `\nsudo systemctl enable ${svcRef(svc)}`;
    if (o.disable) out += `\nsudo systemctl disable ${svcRef(svc)}`;
    return out;
}
function wdSyncOptCheckboxes(svc) {
    const panel = document.querySelector(`#worker-detail .worker-detail-panel[data-worker-tab="${svc}"]`);
    if (!panel) return;
    const o = wdState[svc].opts || {};
    panel.querySelectorAll("[data-wd-opt]").forEach((cb) => { cb.checked = !!o[cb.dataset.wdOpt]; });
}
function wdRefreshSelect(svc) {
    const panel = document.querySelector(`#worker-detail .worker-detail-panel[data-worker-tab="${svc}"]`);
    if (!panel) return;
    const st = wdState[svc];
    const sorted = [...flightsheets].sort((a, b) => naturalCompare(a.Name, b.Name));
    const metas = sorted.map((fs) => ({ fs, meta: wdFlightsheetMeta(fs, svc) })).filter((x) => x.meta.block);
    const algoSel = panel.querySelector('[data-wd="algo"]');
    const minerSel = panel.querySelector('[data-wd="miner"]');
    const algos = [...new Set(metas.map((x) => x.meta.algo).filter(Boolean))].sort((a, b) => a.localeCompare(b));
    const miners = [...new Set(metas.map((x) => x.meta.miner).filter(Boolean))].sort((a, b) => a.localeCompare(b));
    if (!algos.includes(st.algo) && st.algo !== FS_ALGO_FILTER_NONE) st.algo = "";
    if (!miners.includes(st.miner)) st.miner = "";
    algoSel.innerHTML = `<option value="">All algos</option><option value="${FS_ALGO_FILTER_NONE}">(no algo)</option>`
        + algos.map((a) => `<option value="${wdEsc(a)}">${wdEsc(a)}</option>`).join("");
    algoSel.value = st.algo;
    minerSel.innerHTML = `<option value="">All miners</option>` + miners.map((m) => `<option value="${wdEsc(m)}">${wdEsc(m)}</option>`).join("");
    minerSel.value = st.miner;
    const query = st.query.trim().toLowerCase();
    const shown = metas.filter(({ fs, meta }) => {
        if (fs.FlightsheetId === st.selectedId) return true;
        const okQ = !query || fs.Name.toLowerCase().includes(query) || (meta.pool || "").toLowerCase().includes(query);
        const okA = !st.algo || (st.algo === FS_ALGO_FILTER_NONE ? meta.algo === "" : meta.algo === st.algo);
        const okM = !st.miner || meta.miner === st.miner;
        return okQ && okA && okM;
    });
    const sel = panel.querySelector('[data-wd="select"]');
    const active = wdActiveFlightsheet(svc);
    sel.innerHTML = `<option value="">- select flightsheet -</option>` + shown.map(({ fs }) =>
        `<option value="${wdEsc(fs.FlightsheetId)}">${active.fs && active.fs.FlightsheetId === fs.FlightsheetId ? "● " : ""}${wdEsc(fs.Name)}</option>`).join("");
    sel.value = st.selectedId;
    if (sel.value !== st.selectedId) st.selectedId = sel.value;
}
function wdRefreshInfo(svc) {
    const panel = document.querySelector(`#worker-detail .worker-detail-panel[data-worker-tab="${svc}"]`);
    if (!panel) return;
    const fs = flightsheets.find((f) => f.FlightsheetId === wdState[svc].selectedId) || null;
    const st = wdState[svc];
    if (st.optsFor !== st.selectedId) {
        st.opts = wdOptsFromBlock(wdFlightsheetBlock(fs, svc), svc);
        st.optsFor = st.selectedId;
        wdSyncOptCheckboxes(svc);
    }
    panel.querySelector('[data-wd="info"]').innerHTML = wdRenderInfoHtml(fs, svc);
    const sendBtn = panel.querySelector('[data-wd="send"]');
    if (sendBtn) sendBtn.dataset.noBlock = (fs && wdFlightsheetBlock(fs, svc)) ? "" : "1";
    wdRefreshActive(svc);
}
function wdRefreshActive(svc) {
    const panel = document.querySelector(`#worker-detail .worker-detail-panel[data-worker-tab="${svc}"]`);
    if (!panel) return;
    const el = panel.querySelector('[data-wd="active"]');
    const active = wdActiveFlightsheet(svc);
    const selId = wdState[svc].selectedId;
    let cls = "wd-active-none";
    let text;
    let svcCls = "";
    const sd = workerDetailRig ? rigsState[workerDetailRig]?.data : null;
    const sv = sd ? DataHelper.getServiceStatus(sd, `${svc}_service`) : null;
    if (!active.reported || !active.id) {
        text = active.reported ? "No applied flightsheet" : "Applied flightsheet unknown (agent not reporting it yet)";
    } else if (active.fs) {
        const same = active.fs.FlightsheetId === selId;
        cls = same ? "wd-active-yes" : "wd-active-other";
        text = same ? `● This is the applied flightsheet` : `Applied flightsheet: ${active.fs.Name} (previewing a different one)`;
    } else {
        cls = "wd-active-other";
        text = `Applied flightsheet: ${active.id} (not found in saved flightsheets)`;
    }
    if (sv && sv.state !== "unknown" && active.reported && active.id) svcCls = sv.isActive ? " wd-svc-on" : " wd-svc-off";
    el.className = `wd-active ${cls}${svcCls}`;
    el.textContent = text;
    const en = sd && sd[`${svc}_service`] && sd[`${svc}_service`].enabled;
    el.title = sv && sv.state !== "unknown" ? `${svc.toUpperCase()} service: ${sv.state}${en ? ", " + en : ""}` : "";
}
function wdRefreshAll(rebuildSelection) {
    WD_SERVICES.forEach((svc) => {
        const st = wdState[svc];
        if (rebuildSelection && !st.userPicked) {
            const a = wdActiveFlightsheet(svc);
            if (a.fs) st.selectedId = a.fs.FlightsheetId;
        }
        wdRefreshSelect(svc);
        wdRefreshInfo(svc);
    });
}
function wdReplaceServiceBlock(raw, svc, newBlock) {
    const re = /^[ \t]*(?:sudo\s+)?tee\s+(?:-a\s+)?\/etc\/rigcontrol\/rig-(gpu|cpu|aux)\.json\b/gm;
    const marks = [];
    let m;
    while ((m = re.exec(raw)) !== null) marks.push({ svc: m[1], idx: m.index });
    if (marks.length === 0) return newBlock;
    const i = marks.findIndex((mk) => mk.svc === svc);
    if (i < 0) return null;
    const endIdx = i + 1 < marks.length ? marks[i + 1].idx : raw.length;
    const tail = i + 1 < marks.length ? "\n" : "";
    return raw.slice(0, marks[i].idx) + newBlock + tail + raw.slice(endIdx);
}
async function wdSave(svc) {
    if (viewOnlyMode) return;
    const fs = flightsheets.find((f) => f.FlightsheetId === wdState[svc].selectedId);
    if (!fs) { alert("Select a flightsheet first"); return; }
    const block = wdEffectiveBlock(fs, svc);
    if (!block) { alert(`"${fs.Name}" has no ${svc.toUpperCase()} settings`); return; }
    if (!confirm(`Save to current flightsheet?\n\n"${fs.Name}" - ${svc.toUpperCase()} settings will be overwritten.`)) return;
    const newRaw = wdReplaceServiceBlock(fs.Value || "", svc, block);
    if (newRaw === null) { alert("Could not locate the service block to replace"); return; }
    try {
        await saveFlightsheet(fs.FlightsheetId, [{ key: "RAW_COMMAND", gpu: 0, value: newRaw }]);
        await loadFlightsheets();
        wdRefreshSelect(svc);
        wdRefreshInfo(svc);
    } catch (err) {
        alert(`Error saving flightsheet: ${err.message}`);
    }
}
function wdSend(svc) {
    if (!workerDetailRig) return;
    if (viewOnlyMode) return;
    const fs = flightsheets.find((f) => f.FlightsheetId === wdState[svc].selectedId);
    if (!fs) { alert("Select a flightsheet first"); return; }
    const block = wdEffectiveBlock(fs, svc);
    if (!block) { alert(`"${fs.Name}" has no ${svc.toUpperCase()} settings`); return; }
    cmdModalRigOverride = wdTargets(svc);
    const sendLabel = `Sending flightsheet ${fs.Name} (${svc.toUpperCase()}) to {n}`;
    if (document.getElementById(`wd-confirm-${svc}`)?.checked) {
        document.getElementById("cmd-input").value = block;
        openCmdModal();
        pendingSendLabel = sendLabel;
    } else {
        pendingSendLabel = sendLabel;
        sendDirect(block);
    }
}
function wdFmtSecs(sec) {
    return DataHelper.getFormattedSystemUptime(sec).value;
}
function wdSection(title, fieldsHtml, gridClass, prefixHtml, itemClass) {
    if (!fieldsHtml) return "";
    return `<div class="wd-item${itemClass ? " " + itemClass : ""}">${prefixHtml || ""}${title ? `<div class="wd-item-title">${wdEsc(title)}</div>` : ""}<div class="wd-grid${gridClass ? " " + gridClass : ""}">${fieldsHtml}</div></div>`;
}
function wdPoolNoPort(p) {
    return String(p || "").trim().replace(/^[a-z+]+:\/\//i, "").replace(/\/.*$/, "").replace(/:\d+$/, "");
}
function wdCpuInfo(d) {
    const xm = d.miner_xmrig && typeof d.miner_xmrig === "object" ? d.miner_xmrig : (d.miner_rabid_miner_cpu && typeof d.miner_rabid_miner_cpu === "object" ? d.miner_rabid_miner_cpu : null);
    const agentCpu = d.cpu_info && typeof d.cpu_info === "object" ? d.cpu_info : null;
    const xmCpu = xm && xm.cpu ? xm.cpu : null;
    const cpuInfo = (agentCpu || xmCpu) ? {
        brand: (agentCpu && agentCpu.model) || (xmCpu && xmCpu.brand) || "",
        cores: (agentCpu && agentCpu.cores) || (xmCpu && xmCpu.cores) || 0,
        threads: (agentCpu && agentCpu.threads) || (xmCpu && xmCpu.threads) || 0,
        features: agentCpu && Array.isArray(agentCpu.features) && agentCpu.features.length
            ? agentCpu.features
            : (xmCpu ? [xmCpu.aes ? "AES" : "", xmCpu.avx2 ? "AVX2" : ""].filter(Boolean) : []),
    } : null;
    return cpuInfo;
}
function powerLoadClass(draw, limit) {
    if (!(typeof draw === "number" && draw > 0 && typeof limit === "number" && limit > 0)) return "";
    const pct = (draw / limit) * 100;
    const [pw, po, ph] = getRangeThresholds("power");
    if (pct >= ph) return "status-hot";
    if (pct > po - 1) return "status-orange";
    if (pct > pw - 1) return "status-warm";
    return "status-good";
}
function wdTabHeaderHtml(title, cols, gridClass) {
    const eligible = getSelectAllEligibleRigNames();
    const all = eligible.length > 0 && eligible.every((n) => selectedRigs.has(n));
    if (Array.isArray(cols) && cols.length) {
        return `<div class="wd-tab-header wd-tab-header-cols"><input type="checkbox" class="rig-select-checkbox wd-tab-select-all" title="Select / unselect all visible workers"${all ? " checked" : ""}><div class="wd-grid wd-grid-line ${gridClass || ""} wd-grid-header">${cols.map((c) => { const sh = TAB_COL_SHOWN[c]; return `<div class="wd-field"${sh ? ` title="${wdEsc(sh.tip)}"` : ""}><div class="wd-field-label">${wdEsc(sh ? sh.label : c)}</div></div>`; }).join("")}</div></div>`;
    }
    return `<div class="wd-tab-header"><input type="checkbox" class="rig-select-checkbox wd-tab-select-all" title="Select / unselect all visible workers"${all ? " checked" : ""}><span class="wd-tab-header-title">${wdEsc(title || "")}</span></div>`;
}
function wdTabHeaderSync(el) {
    const cb = el && el.querySelector(".wd-tab-select-all");
    if (!cb) return;
    const eligible = getSelectAllEligibleRigNames();
    const all = eligible.length > 0 && eligible.every((n) => selectedRigs.has(n));
    cb.checked = all;
    cb.indeterminate = !all && eligible.some((n) => selectedRigs.has(n));
}
function autoSizeTabGrid(el) {
    if (!el || el.offsetParent === null) return;
    const grids = Array.from(el.querySelectorAll(".wd-grid.wd-grid-line"));
    if (!grids.length) return;
    const n = grids[0].children.length;
    el.style.setProperty("--tab-cols", `repeat(${n}, max-content)`);
    const widths = new Array(n).fill(0);
    grids.forEach((g) => {
        Array.from(g.children).forEach((cell, i) => {
            if (i >= n) return;
            const prev = cell.style.cssText;
            cell.style.width = "max-content";
            cell.style.justifySelf = "start";
            const lab = cell.querySelector(".wd-field-label");
            const prevLab = lab ? lab.style.display : "";
            if (lab) lab.style.display = "";
            widths[i] = Math.max(widths[i], cell.getBoundingClientRect().width);
            cell.style.cssText = prev;
        });
    });
    const tracks = widths.map((w, i) => i === n - 1 ? `minmax(${Math.ceil(w) + 2}px, 1fr)` : `${Math.ceil(w) + 2}px`);
    el.style.setProperty("--tab-cols", tracks.join(" "));
}
const TAB_COL_SHOWN = {
    "Accepted / Rejected": { label: "Shares", tip: "Accepted / Rejected" },
    "GPU service": { label: "Service", tip: "GPU service" },
    "CPU service": { label: "Service", tip: "CPU service" },
};
const TAB_COLS_GPU = ["Power / limit", "Core / Mem", "Usage / Fan", "Core clock / Offset", "Mem clock", "GPU service", "Algo", "Pool", "Accepted / Rejected", "Efficiency", "Miner"];
const TAB_COLS_CPU = ["Cores / Threads", "Usage / Temp", "Load 1m / 5m / 15m", "Memory", "Uptime", "CPU service", "Algo", "Pool", "Accepted / Rejected", "Miner"];
function loadTabColSet(key) {
    try { return new Set(JSON.parse(localStorage.getItem(key) || "[]")); } catch (e) { return new Set(); }
}
const hiddenGpuCols = loadTabColSet("hiddenGpuCols");
const hiddenCpuCols = loadTabColSet("hiddenCpuCols");
function colPickerTab() {
    return document.querySelector(".view-tab.active")?.dataset.tabPanel || "workers";
}
function renderColPickerMenu() {
    const menu = document.querySelector("#filter-columns .rig-filter-menu");
    if (!menu) return;
    const tab = colPickerTab();
    let items = [];
    if (tab === "gpus") {
        items = TAB_COLS_GPU.map((l) => ({ id: l, label: (TAB_COL_SHOWN[l] || {}).label || l, on: !hiddenGpuCols.has(l) }));
    } else if (tab === "cpus") {
        items = TAB_COLS_CPU.map((l) => ({ id: l, label: (TAB_COL_SHOWN[l] || {}).label || l, on: !hiddenCpuCols.has(l) }));
    } else {
        const headerGrid = document.querySelector(".rig-header-grid");
        if (headerGrid) {
            Array.from(headerGrid.children).forEach((cell, i) => {
                if (i === 0 || i === 7 || i === headerGrid.children.length - 1) return;
                items.push({ id: String(i), label: cell.textContent.replace("\u27f3", "").trim(), on: !hiddenColumns.has(i) });
            });
        }
    }
    menu.innerHTML = `<button type="button" class="rig-filter-clear" data-showall="1">Show all</button>` + items.map((it) => `<label class="rig-filter-item"><input type="checkbox" data-col="${wdEsc(it.id)}"${it.on ? " checked" : ""}><span>${wdEsc(it.label)}</span></label>`).join("");
}
function syncMinerViewVisibility() {
    const root = document.getElementById("filter-miner-display");
    if (!root) return;
    const onOverview = colPickerTab() === "workers";
    root.style.display = onOverview ? "" : "none";
    if (!onOverview) root.querySelector(".rig-filter-menu")?.classList.add("hidden");
}
function minerFilterNames() {
    const names = new Set();
    Object.keys(rigsState || {}).filter((n) => n !== "rigs").forEach((rig) => {
        const d = rigsState[rig]?.data;
        if (!d) return;
        DataHelper.getMinerSummary(d).forEach((m) => { if (m.miner && m.hashrate > 0) names.add(m.miner); });
    });
    return [...names].sort((a, b) => a.localeCompare(b));
}
function initMinerDisplayFilter() {
    const root = document.getElementById("filter-miner-display");
    if (!root || root.dataset.wired) return;
    root.dataset.wired = "1";
    const menu = root.querySelector(".rig-filter-menu");
    const btn = root.querySelector(".rig-filter-btn");
    const syncBtn = () => btn.classList.toggle("active", minerDisplaySel.size > 0);
    const build = () => {
        const opts = [["cpu", "CPU"], ["gpu", "GPU"]].concat(minerFilterNames().map((n) => ["m:" + n, n]));
        menu.innerHTML = `<label class="rig-filter-item rig-filter-all"><input type="checkbox" data-all="1"${minerDisplaySel.size === 0 ? " checked" : ""}><span>All</span></label>`
            + opts.map(([v, l]) => `<label class="rig-filter-item"><input type="checkbox" data-sel="${wdEsc(v)}"${minerDisplaySel.has(v) ? " checked" : ""}><span>${wdEsc(l)}</span></label>`).join("");
    };
    btn.addEventListener("click", (e) => {
        e.stopPropagation();
        document.querySelectorAll(".rig-filter-menu").forEach((m) => { if (m !== menu) m.classList.add("hidden"); });
        build();
        menu.classList.toggle("hidden");
    });
    menu.addEventListener("click", (e) => {
        e.stopPropagation();
        const cb = e.target.closest("input[type=checkbox]");
        if (!cb) return;
        if (cb.dataset.all) minerDisplaySel.clear();
        else if (cb.checked) minerDisplaySel.add(cb.dataset.sel);
        else minerDisplaySel.delete(cb.dataset.sel);
        localStorage.setItem("minerDisplaySel", JSON.stringify(Array.from(minerDisplaySel)));
        build();
        syncBtn();
        scheduleRender();
    });
    syncBtn();
    syncMinerViewVisibility();
}
function initColumnPicker() {
    const root = document.getElementById("filter-columns");
    if (!root || root.dataset.wired) return;
    root.dataset.wired = "1";
    const menu = root.querySelector(".rig-filter-menu");
    root.querySelector(".rig-filter-btn").addEventListener("click", (e) => {
        e.stopPropagation();
        document.querySelectorAll(".rig-filter-menu").forEach((m) => { if (m !== menu) m.classList.add("hidden"); });
        renderColPickerMenu();
        menu.classList.toggle("hidden");
    });
    menu.addEventListener("click", (e) => {
        e.stopPropagation();
        const tab = colPickerTab();
        const refresh = () => { if (tab === "gpus") renderGpusTab(); else if (tab === "cpus") renderCpusTab(); };
        if (e.target.closest("[data-showall]")) {
            if (tab === "gpus") { hiddenGpuCols.clear(); localStorage.setItem("hiddenGpuCols", "[]"); refresh(); }
            else if (tab === "cpus") { hiddenCpuCols.clear(); localStorage.setItem("hiddenCpuCols", "[]"); refresh(); }
            else resetAllHiddenColumns();
            renderColPickerMenu();
            return;
        }
        const cb = e.target.closest("input[type=checkbox][data-col]");
        if (!cb) return;
        const id = cb.dataset.col;
        if (tab === "gpus" || tab === "cpus") {
            const set = tab === "gpus" ? hiddenGpuCols : hiddenCpuCols;
            if (cb.checked) set.delete(id); else set.add(id);
            localStorage.setItem(tab === "gpus" ? "hiddenGpuCols" : "hiddenCpuCols", JSON.stringify(Array.from(set)));
            refresh();
        } else {
            const idx = Number(id);
            if (hiddenColumns.has(idx) === cb.checked) toggleColumnVisibility(idx);
        }
    });
}
function renderCpusTab() {
    const el = document.getElementById("cpus-tab-info");
    if (!el) return;
    const num = (v) => (v === null || v === undefined || v === "--" || !Number.isFinite(Number(v)));
    const names = Object.keys(rigsState || {}).filter((n) => n !== "rigs").filter(rigMatchesSearch).sort((a, b) => naturalCompare(a, b));
    let html = "";
    let workerIdx = 0;
    names.forEach((rigName) => {
        const d = rigsState[rigName]?.data;
        if (!d) return;
        const cpuInfo = wdCpuInfo(d);
        const algos = DataHelper.getAllAlgorithms(d).filter((a) => DataHelper.isCpuMinerKey(a.minerKey) || DataHelper.getMiningType(a) === "CPU");
        const hasCpuData = !num(d.cpu_usage) || !num(d.cpu_temp) || cpuInfo || algos.length > 0 || d.cpu_service;
        if (!hasCpuData) return;
        const usage = num(d.cpu_usage) ? "--" : `${Number(d.cpu_usage).toFixed(1)}%`;
        const temp = num(d.cpu_temp) ? "--" : `${Math.round(Number(d.cpu_temp))}\u00b0C`;
        const load = d.load ? ["1m", "5m", "15m"].map((k) => (num(d.load[k]) ? "--" : Number(d.load[k]).toFixed(2))).join(" / ") : "--";
        const mem = d.memory && d.memory.total_mb ? `${(d.memory.used_mb / 1024).toFixed(1)} / ${(d.memory.total_mb / 1024).toFixed(1)} GB (${num(d.memory.percent) ? "--" : Number(d.memory.percent).toFixed(0)}%)` : "--";
        const svc = d.cpu_service;
        const svcStr = svc ? (svc.state === "active" && svc.uptime_seconds ? wdFmtSecs(svc.uptime_seconds) : (svc.state || "unknown")) : "--";
        const minerNames = [...new Set(algos.map((a) => a.minerName).filter(Boolean))].join(", ");
        const fsIds = [activeFlightsheetId(d, "cpu")].filter(Boolean);
        const minerTip = fsIds.length ? fsIds.join(" | ") : orderImagesByMiners(Array.from(new Set(DataHelper.getDockerContainers(d).filter(dockerIsCpuContainer).map((c) => c.image).filter(Boolean))), algos.map((a) => a.minerName).filter(Boolean)).join(" | ");
        const algoNames = [...new Set(algos.map((a) => DataHelper.getAlgorithmName(a)).filter((n) => n && n !== "--"))].join(", ");
        const pools = [...new Set(algos.map((a) => wdPoolNoPort(a.pool)).filter((p) => p && p !== "unknown"))].join(", ");
        let acc = 0, rej = 0, haveShares = false, hr = 0;
        algos.forEach((a) => {
            const ac = DataHelper.getAcceptedShares(a);
            const rj = DataHelper.getRejectedShares(a);
            if (typeof ac === "number" || typeof rj === "number") { haveShares = true; acc += ac || 0; rej += rj || 0; }
            hr += DataHelper.getCpuHashrateHS(a) || (DataHelper.isCpuMinerKey(a.minerKey) ? (DataHelper.getHashrateHS(a) || 0) : 0);
        });
        const hrStr = hr > 0 ? fmtRateHs(hr, "").trim() : "--";
        const wdRawField = (label, inner) => `<div class="wd-field"><div class="wd-field-label">${wdEsc(label)}</div><div class="wd-field-value">${inner}</div></div>`;
        html += `<div class="wd-gpus-worker ${workerIdx++ % 2 === 0 ? "wd-w-a" : "wd-w-b"}${selectedRigs.has(rigName) ? " selected" : ""}" data-rig-name="${wdEsc(rigName)}" title="Open config for ${wdEsc(rigName)}"><input type="checkbox" class="rig-select-checkbox wd-tab-select" data-rig-name="${wdEsc(rigName)}" title="Select worker"${selectedRigs.has(rigName) ? " checked" : ""}>`;
        const cpuLineCols = [
            ["Cores / Threads", wdFieldHtml("Cores / Threads", cpuInfo && (cpuInfo.cores || cpuInfo.threads) ? `${cpuInfo.cores || "--"} / ${cpuInfo.threads || "--"}` : "--")],
            ["Usage / Temp", wdRawField("Usage / Temp", `${wdEsc(usage)} / <span class="${num(d.cpu_temp) ? "" : DataHelper.getFormattedTemp(Number(d.cpu_temp), "cpu").class}">${wdEsc(temp)}</span>`)],
            ["Load 1m / 5m / 15m", wdFieldHtml("Load 1m / 5m / 15m", load)],
            ["Memory", wdFieldHtml("Memory", mem)],
            ["Uptime", wdRawField("Uptime", `<span class="${DataHelper.getFormattedSystemUptime(d.system_uptime_seconds).class}">${wdEsc(d.system_uptime_seconds ? wdFmtSecs(d.system_uptime_seconds) : "--")}</span>`)],
            ["CPU service", wdRawField("Service", `<span class="${svc ? DataHelper.getFormattedService(DataHelper.getServiceStatus(d, "cpu_service"), "cpu").class : ""}">${wdEsc(svcStr)}</span>`)],
            ["Algo", wdFieldHtml("Algo", algoNames || "--")],
            ["Pool", wdFieldHtml("Pool", pools || "--")],
            ["Accepted / Rejected", wdRawField("Shares", `<span class="${haveShares ? DataHelper.getFormattedShares(acc, rej).class : ""}">${haveShares ? `${acc} / ${rej}` : "--"}</span>`)],
            ["Miner", wdFieldHtml("Miner", (hr <= 0 && !minerNames) ? "--" : `${hr > 0 ? (/xmrig/i.test(minerNames) ? fmtXmrig(hr) : fmtRateHs(hr, "").trim()) : ""} ${minerNames}`.trim(), false, minerTip)],
        ];
        html += wdSection("", wdFieldHtml(rigName, cpuInfo && cpuInfo.brand ? cpuInfo.brand : "--") + cpuLineCols.filter(([l]) => !hiddenCpuCols.has(l)).map(([, h]) => h).join(""), "wd-grid-line wd-grid-nolabel");
        html += `</div>`;
    });
    el.innerHTML = html ? wdTabHeaderHtml("CPU's", ["Name", ...TAB_COLS_CPU.filter((l) => !hiddenCpuCols.has(l))]) + html : `<div class="worker-detail-placeholder">No CPU data reported</div>`;
    wdTabHeaderSync(el);
    autoSizeTabGrid(el);
}
var gpuClocksStore = new Map();
let gpuClocksSeq = 0;
function formatSupportedClocks(sc) {
    if (!sc) return "";
    const lines = [];
    if (Array.isArray(sc.memory)) {
        sc.memory.forEach((m) => {
            const g = Array.isArray(m.graphics) ? m.graphics : [];
            lines.push(`Memory ${m.mhz} MHz - graphics clocks (${g.length}):`);
            lines.push(`  ${g.join(", ")}`);
            lines.push("");
        });
    }
    if (sc.max_graphics_mhz || sc.max_memory_mhz) {
        lines.push("Max clocks only (the full supported clock list is not read on 50-series cards):");
        if (sc.max_graphics_mhz) lines.push(`  Max graphics clock: ${sc.max_graphics_mhz} MHz`);
        if (sc.max_memory_mhz) lines.push(`  Max memory clock: ${sc.max_memory_mhz} MHz`);
    }
    ["sclk", "mclk"].forEach((k) => {
        if (Array.isArray(sc[k]) && sc[k].length) lines.push(`${k} states (MHz): ${sc[k].join(", ")}`);
    });
    return lines.join("\n").trim();
}
function openGpuClocksModal(title, text) {
    const t = document.getElementById("gpu-clocks-title");
    const ta = document.getElementById("gpu-clocks-text");
    if (t) t.textContent = title;
    if (ta) { ta.value = text; ta.scrollTop = 0; }
    document.getElementById("gpu-clocks-modal")?.classList.remove("hidden");
}
function closeGpuClocksModal() {
    document.getElementById("gpu-clocks-modal")?.classList.add("hidden");
}
function initGpuClocksModal() {
    document.addEventListener("click", (ev) => {
        const link = ev.target.closest(".gpu-clocks-link");
        if (!link) return;
        ev.stopPropagation();
        ev.preventDefault();
        const e = gpuClocksStore.get(link.dataset.clocksKey);
        if (e) openGpuClocksModal(e.title, e.text);
    }, true);
    document.getElementById("btn-gpu-clocks-close")?.addEventListener("click", closeGpuClocksModal);
    document.getElementById("btn-gpu-clocks-close-x")?.addEventListener("click", closeGpuClocksModal);
    document.getElementById("btn-gpu-clocks-copy")?.addEventListener("click", () => {
        const ta = document.getElementById("gpu-clocks-text");
        if (!ta) return;
        ta.select();
        try { navigator.clipboard.writeText(ta.value); } catch (e) { document.execCommand("copy"); }
    });
}
const selectedGpus = new Map();
function gpuIsSelected(rig, idx, totalGpus) {
    if (!selectedRigs.has(rig)) return false;
    const set = selectedGpus.get(rig);
    return !set || set.has(idx);
}
function toggleGpuSelection(rig, idx) {
    const d = rigsState[rig] && rigsState[rig].data;
    let gpus = d ? DataHelper.getGpus(d) : [];
    if (d && gpus.length === 0) gpus = DataHelper.getAllGpus(d);
    const all = gpus.map((g, i) => g.index ?? i);
    if (!all.includes(idx)) return;
    let set = selectedGpus.get(rig);
    if (!selectedRigs.has(rig)) set = new Set();
    else if (!set) set = new Set(all);
    if (set.has(idx)) set.delete(idx); else set.add(idx);
    if (set.size === 0) {
        selectedRigs.delete(rig);
        selectedGpus.delete(rig);
    } else {
        selectedRigs.add(rig);
        if (all.every((i) => set.has(i))) selectedGpus.delete(rig); else selectedGpus.set(rig, set);
    }
    scheduleRender();
}
function pruneSelectedGpus() {
    for (const rig of Array.from(selectedGpus.keys())) {
        if (!selectedRigs.has(rig)) selectedGpus.delete(rig);
    }
}
function buildGpuSectionsHtml(d, withDetails, rigLabel) {
    const watts = (v) => (typeof v === "number" ? `${v.toFixed(0)}W` : "--");
    const num = (v) => (v === null || v === undefined || v === "--" || !Number.isFinite(Number(v)));
    const tempStr = (v) => (num(v) ? "--" : `${Math.round(Number(v))}\u00b0C`);
    const pctStr = (v) => (num(v) ? "--" : `${Math.round(Number(v))}%`);
    const mhzStr = (v) => (num(v) ? "--" : `${Math.round(Number(v))} MHz`);
    let gpus = DataHelper.getGpus(d);
    if (gpus.length === 0) gpus = DataHelper.getAllGpus(d);
    if (gpus.length === 0) return "";
    const hrMap = DataHelper.getGpuHashrateMap(d);
    const algoHrMap = DataHelper.getGpuAlgoHashrateMap(d);
    const accMap = DataHelper.getGpuAcceptedSharesMap(d);
    const rejMap = DataHelper.getGpuRejectedSharesMap(d);
    const hostInfo = rigHostDetails(d).hostInfo;
    const miners = DataHelper.getActiveMiners(d);
    const singleGpu = gpus.length === 1;
    const gpuAlgos = singleGpu ? DataHelper.getAllAlgorithms(d).filter((a) => {
        if (DataHelper.isCpuMinerKey(a.minerKey) || a.mining_type === "CPU") return false;
        if (a.minerKey.startsWith("miner_custom_log_") && a.minerKey !== "miner_custom_log_gpu") return false;
        return true;
    }) : [];
    const dockerList = DataHelper.getDockerContainers(d);
    const dockerNoStats = dockerList.length > 0 && miners.length === 0 && !d.exclude_from_totals;
    const dockerMore = (n) => (n > 1 ? ` +${n - 1}` : "");
    const dockerImages = Array.from(new Set(dockerList.map((c) => c.image).filter(Boolean)));
    const dockerFirstUp = dockerList[0] ? fmtUptime(dockerList[0].uptime_seconds) : "--";
    const dockerEffText = (dockerList[0]?.name || "") + (dockerFirstUp !== "--" ? ` (${dockerFirstUp})` : "") + dockerMore(dockerList.length);
    const dockerMinerText = (dockerImages[0] || "") + dockerMore(dockerImages.length);
    const dockerTip = dockerList.map((c) => { const u = fmtUptime(c.uptime_seconds); return c.name + (u !== "--" ? ` (${u})` : ""); }).join(", ");
    let html = "";
    gpus.forEach((gpu, i) => {
        const gi = gpu.index ?? i;
        let miner = miners.find((m) => Array.isArray(m.data.gpus)
            && m.data.gpus.some((g, k) => (g.index ?? g.id ?? g.gpu_id ?? k) === gi));
        if (!miner && gpuAlgos.length > 0) miner = miners.find((m) => m.key === gpuAlgos[0].minerKey) || null;
        let algos = miner && Array.isArray(miner.data.algorithms) ? miner.data.algorithms : [];
        if (singleGpu && gpuAlgos.length > 0) algos = algos.filter((a) => gpuAlgos.includes(a) || gpuAlgos.some((g) => g.algorithm === a.algorithm && g.minerKey === (miner && miner.key)));
        if (algos.length === 0 && gpuAlgos.length > 0) algos = gpuAlgos;
        const algoNames = [...new Set(algos.map((a) => DataHelper.getAlgorithmName(a)).filter((n) => n && n !== "--"))].join(", ");
        const pools = [...new Set(algos.map((a) => wdPoolNoPort(a.pool)).filter((p) => p && p !== "unknown"))].join(", ");
        let hr = hrMap[gi];
        if (!(typeof hr === "number" && hr > 0) && singleGpu && gpuAlgos.length > 0) {
            hr = gpuAlgos.reduce((s, a) => s + (DataHelper.getGpuHashrateHS(a) || DataHelper.getHashrateHS(a) || 0), 0);
        }
        let hrStr = (typeof hr === "number" && hr > 0) ? fmtRateHs(hr, "").trim() : "--";
        const algoHr = Object.entries(algoHrMap[gi] || {});
        if (algoHr.length > 1) hrStr = algoHr.map(([an, hs]) => `${fmtRateHs(hs, "").trim()} ${an}`).join(" | ");
        let acc = accMap[gi];
        let rej = rejMap[gi];
        if (acc === undefined && rej === undefined && singleGpu && gpuAlgos.length > 0) {
            const gs = DataHelper.getGpuShares(d);
            acc = gs.accepted;
            rej = gs.rejected;
        }
        const sharesStr = (typeof acc === "number" || typeof rej === "number") ? `${acc || 0} / ${rej || 0}` : "--";
        const drawW = DataHelper.getGpuPowerNumber(gpu);
        const drawStr = (typeof drawW === "number" && drawW > 0) ? `${Math.round(drawW)}` : "--";
        const limStr = (typeof gpu.power_limit === "number" && gpu.power_limit > 0) ? `${Math.round(gpu.power_limit)}` : "--";
        const pmin = gpu.power_limit_min;
        const pdef = gpu.power_limit_default;
        const pmax = gpu.power_limit_max;
        const pwr = (pmin != null || pdef != null || pmax != null) ? `${watts(pmin)} - ${watts(pmax)} (default ${watts(pdef)})` : "--";
        const nameWithBrand = (() => {
            const n = DataHelper.getGpuName(gpu);
            const bp = withDetails ? "" : String(gpu.board_partner || "").trim();
            return (bp && !String(n).toLowerCase().includes(bp.toLowerCase())) ? `${n} ${bp}` : n;
        })();
        let fName = wdFieldHtml(rigLabel || "Name", nameWithBrand);
        const clocksText = withDetails ? formatSupportedClocks(gpu.supported_clocks) : "";
        if (clocksText) {
            if (gpuClocksStore.size > 3000) gpuClocksStore.clear();
            const ck = `c${++gpuClocksSeq}`;
            const gName = DataHelper.getGpuName(gpu);
            gpuClocksStore.set(ck, { title: `Supported clocks - ${rigLabel ? rigLabel + " - " : ""}GPU ${gi} ${gName}`, text: clocksText });
            fName = `<div class="wd-field"><div class="wd-field-label">${wdEsc(rigLabel || "Name")}</div><div class="wd-field-value"><a href="#" class="gpu-clocks-link" data-clocks-key="${ck}" title="Show supported clocks">${wdEsc(nameWithBrand)}</a></div></div>`;
        }
        const drvText = gpu.driver_version || hostInfo.gpu_driver || "";
        const fDriver = wdFieldHtml("Driver / CUDA", drvText || hostInfo.cuda ? `${drvText || "--"} / ${hostInfo.cuda || "--"}` : "--");
        const fRange = wdFieldHtml("Power limit range", pwr);
        const powerCls = powerLoadClass(drawW, gpu.power_limit);
        const fPower = wdFieldHtml("Power / limit", (drawStr === "--" && limStr === "--") ? "--" : `${drawStr} / ${limStr} W`);
        const fPowerH = (drawStr === "--" && limStr === "--") ? fPower : `<div class="wd-field"><div class="wd-field-label">Power / limit</div><div class="wd-field-value"><span class="${powerCls}">${wdEsc(`${drawStr} / ${limStr} W`)}</span></div></div>`;
        const fTemp = wdFieldHtml("Core / Mem", `${tempStr(DataHelper.getGpuTemp(gpu))} / ${tempStr(DataHelper.getGpuMemTemp(gpu))}`);
        const fUsage = wdFieldHtml("Usage / Fan", `${pctStr(DataHelper.getGpuUtil(gpu))} / ${pctStr(DataHelper.getGpuFan(gpu))}`);
        const fCore = wdFieldHtml("Core clock / Offset", `${mhzStr(DataHelper.getGpuCoreClock(gpu))} / ${DataHelper.formatCoreOffset(DataHelper.getGpuCoreOffset(gpu))}`);
        const fMem = wdFieldHtml("Mem clock", mhzStr(DataHelper.getGpuMemClock(gpu)));
        const fMiner = wdFieldHtml("Miner", miner ? miner.name : "--");
        const fPool = wdFieldHtml("Pool", pools || "--");
        const sharesCls = (typeof acc === "number" || typeof rej === "number") ? DataHelper.getFormattedShares(acc || 0, rej || 0).class : "";
        const fShares = `<div class="wd-field" title="Accepted / Rejected"><div class="wd-field-label">Shares</div><div class="wd-field-value"><span class="${sharesCls}">${wdEsc(sharesStr)}</span></div></div>`;
        const gSvc = d.gpu_service;
        const gSvcStr = gSvc ? (gSvc.state === "active" && gSvc.uptime_seconds ? wdFmtSecs(gSvc.uptime_seconds) : (gSvc.state || "unknown")) : "--";
        const fGpuSvc = `<div class="wd-field" title="GPU service"><div class="wd-field-label">Service</div><div class="wd-field-value"><span class="${gSvc ? DataHelper.getFormattedService(DataHelper.getServiceStatus(d, "gpu_service"), "gpu").class : ""}">${wdEsc(gSvcStr)}</span></div></div>`;
        const fAlgo = wdFieldHtml("Algo", algoNames || "--");
        const fHashrate = wdFieldHtml("Hashrate", hrStr);
        const effAlgo = singleGpuAlgoOf(d);
        const effStr = (effAlgo && typeof hr === "number" && hr > 0 && drawW > 0) ? fmtEfficiency(hr / drawW, effAlgo.name) : "--";
        const fEff = (dockerNoStats && !withDetails)
            ? `<div class="wd-field" title="Docker container${dockerList.length > 1 ? "s" : ""}, no miner stats: ${wdEsc(dockerTip)}"><div class="wd-field-label">Efficiency</div><div class="wd-field-value">${wdEsc(dockerEffText)}</div></div>`
            : wdFieldHtml("Efficiency", effStr);
        const title = gpus.length > 1 ? `GPU ${gi}` : "";
        const wdSpan = (txt, cls) => `<span class="${cls}">${wdEsc(txt)}</span>`;
        const wdRawField = (label, inner) => `<div class="wd-field"><div class="wd-field-label">${wdEsc(label)}</div><div class="wd-field-value">${inner}</div></div>`;
        const tC = DataHelper.getGpuTemp(gpu), tM = DataHelper.getGpuMemTemp(gpu), fnv = DataHelper.getGpuFan(gpu);
        const tcCls = num(tC) ? "" : DataHelper.getFormattedTemp(Number(tC), "gpu").class;
        const tmCls = num(tM) ? "" : DataHelper.getFormattedTemp(Number(tM), "gpu_mem").class;
        const fnCls = num(fnv) ? "" : DataHelper.getFormattedFan(Number(fnv)).class;
        const fTempH = wdRawField("Core / Mem", `${wdSpan(tempStr(tC), tcCls)} / ${wdSpan(tempStr(tM), tmCls)}`);
        const fUsageH = wdRawField("Usage / Fan", `${wdEsc(pctStr(DataHelper.getGpuUtil(gpu)))} / ${wdSpan(pctStr(fnv), fnCls)}`);
        if (withDetails) {
            const fArch = wdFieldHtml("Architecture", gpu.architecture || "Unknown");
            const fVbios = wdFieldHtml("VBIOS", gpu.vbios_version || "--");
            html += `<div class="wd-item">${title ? `<div class="wd-item-title">${wdEsc(title)}</div>` : ""}`
                + `<div class="wd-grid wd-grid-5">${fName}${fDriver}${fArch}${fVbios}${fRange}</div>`
                + `<div class="wd-grid wd-grid-5 wd-grid-row">${fPowerH}${fTempH}${fUsageH}${fCore}${fMem}</div>`
                + `<div class="wd-grid wd-grid-5 wd-grid-row">${fMiner}${fPool}${fShares}${fAlgo}${fHashrate}</div></div>`;
        } else {
            const fAlgoHr = wdFieldHtml("Algo / Hashrate", `${algoNames || "--"} / ${hrStr}`);
            const minerName = miner ? miner.name : "";
            const fsIds = [activeFlightsheetId(d, "gpu")].filter(Boolean);
            const tabImages = Array.from(new Set(dockerList.filter((c) => !dockerIsCpuContainer(c)).map((c) => c.image).filter(Boolean)));
            const minerTip = fsIds.length ? fsIds.join(" | ") : orderImagesByMiners(tabImages, miners.map((m) => m.name).filter(Boolean)).join(" | ");
            const fMinerHr = dockerNoStats
                ? `<div class="wd-field" title="${wdEsc(minerTip || `Docker image${dockerImages.length > 1 ? "s" : ""}, no miner stats: ${dockerImages.join(", ")}`)}"><div class="wd-field-label">Miner</div><div class="wd-field-value">${wdEsc(dockerMinerText)}</div></div>`
                : wdFieldHtml("Miner", (hrStr === "--" && !minerName) ? "--" : `${hrStr === "--" ? "" : hrStr} ${minerName}`.trim(), false, minerTip);
            const gpuLineCols = [["Power / limit", fPowerH], ["Core / Mem", fTempH], ["Usage / Fan", fUsageH], ["Core clock / Offset", fCore], ["Mem clock", fMem], ["GPU service", fGpuSvc], ["Algo", fAlgo], ["Pool", fPool], ["Accepted / Rejected", fShares], ["Efficiency", fEff], ["Miner", fMinerHr]];
            const gpuCb = (rigLabel && !singleGpu) ? `<input type="checkbox" class="rig-select-checkbox wd-gpu-select" data-rig-name="${wdEsc(rigLabel)}" data-gpu-index="${gi}" title="Select GPU ${gi}"${gpuIsSelected(rigLabel, gi) ? " checked" : ""}>` : "";
            html += wdSection("", fName + gpuLineCols.filter(([l]) => !hiddenGpuCols.has(l)).map(([, h]) => h).join(""), "wd-grid-line wd-grid-line-gpu wd-grid-nolabel", gpuCb, gpuCb ? "wd-gpu-item" : "");
        }
    });
    return html;
}
function renderGpusTab() {
    const el = document.getElementById("gpus-tab-info");
    if (!el) return;
    pruneSelectedGpus();
    const names = Object.keys(rigsState || {}).filter((n) => n !== "rigs").filter(rigMatchesSearch).sort((a, b) => naturalCompare(a, b));
    let html = "";
    let workerIdx = 0;
    names.forEach((rigName) => {
        const d = rigsState[rigName]?.data;
        if (!d) return;
        const sections = buildGpuSectionsHtml(d, false, rigName);
        if (!sections) return;
        html += `<div class="wd-gpus-worker ${workerIdx++ % 2 === 0 ? "wd-w-a" : "wd-w-b"}${selectedRigs.has(rigName) ? " selected" : ""}" data-rig-name="${wdEsc(rigName)}" title="Open config for ${wdEsc(rigName)}"><input type="checkbox" class="rig-select-checkbox wd-tab-select" data-rig-name="${wdEsc(rigName)}" title="Select worker"${selectedRigs.has(rigName) ? " checked" : ""}>${sections}</div>`;
    });
    el.innerHTML = html ? wdTabHeaderHtml("GPU's", ["Name", ...TAB_COLS_GPU.filter((l) => !hiddenGpuCols.has(l))], "wd-grid-line-gpu") + html : `<div class="worker-detail-placeholder">No GPUs reported</div>`;
    updateGpuResetButton();
    wdTabHeaderSync(el);
    autoSizeTabGrid(el);
}
function wdRenderGpus() {
    const el = document.getElementById("wd-gpus-info");
    if (!el) return;
    const d = workerDetailRig ? rigsState[workerDetailRig]?.data : null;
    el.innerHTML = (d && buildGpuSectionsHtml(d, true)) || `<div class="worker-detail-placeholder">No GPUs reported</div>`;
}
function fmtHms(sec) {
    const s = Math.max(0, Math.floor(Number(sec) || 0));
    const p = (n) => String(n).padStart(2, "0");
    return `${p(Math.floor(s / 3600))}:${p(Math.floor((s % 3600) / 60))}:${p(s % 60)}`;
}
function rigHostDetails(d) {
    const osnInfo = d.osn_info && typeof d.osn_info === "object" ? d.osn_info : null;
    const hostInfo = Object.assign({}, d.host_info && typeof d.host_info === "object" ? d.host_info : {}, ...(osnInfo ? [Object.fromEntries(Object.entries(osnInfo).filter(([, v]) => v !== undefined && v !== null && v !== ""))] : []));
    const hasHostInfo = Object.keys(hostInfo).length > 0;
    const items = [];
    const add = (label, value) => {
        if (value === undefined || value === null || value === "" || value === "--") return;
        items.push([label, value]);
    };
    const nvidiaDriver = DataHelper.getNvidiaDriverVersion(d);
    if (nvidiaDriver && nvidiaDriver !== "--") {
        add("NVIDIA driver", DataHelper.getFormattedDriver(nvidiaDriver));
    } else if (hostInfo.gpu_driver) {
        add("GPU driver", DataHelper.getFormattedDriver(hostInfo.gpu_driver));
    }
    if (hasHostInfo) {
        add("CUDA", hostInfo.cuda);
        add("GPU vendor", hostInfo.gpu_vendor);
        if (osnInfo) add("OctaSpace node", osnInfo.version);
        add("OS", hostInfo.os);
        add("Arch", hostInfo.arch);
        add("Virtualization", hostInfo.virt);
    }
    return { items, osnInfo, hasHostInfo, hostInfo };
}
function wdRenderSystem() {
    const el = document.getElementById("wd-system-info");
    if (!el) return;
    const d = workerDetailRig ? rigsState[workerDetailRig]?.data : null;
    if (!d) { el.innerHTML = `<div class="worker-detail-placeholder">No data from this worker</div>`; return; }
    const num = (v, unit, dp) => (v === null || v === undefined || v === "--" || isNaN(Number(v))) ? "" : `${Number(v).toFixed(dp === undefined ? 1 : dp)}${unit || ""}`;
    const mem = d.memory && d.memory.total_mb ? `${(d.memory.used_mb / 1024).toFixed(1)} / ${(d.memory.total_mb / 1024).toFixed(1)} GB (${num(d.memory.percent, "%")})` : "";
    const net = d.network || {};
    const ci = wdCpuInfo(d);
    const wdSysCpu = {
        brand: ci && ci.brand ? ci.brand : "--",
        coresThreads: ci && (ci.cores || ci.threads) ? `${ci.cores || "--"} / ${ci.threads || "--"}` : "--",
        features: ci && ci.features && ci.features.length ? ci.features.join(", ") : "--",
    };
    let html = "";
    html += wdSection("System",
        wdFieldHtml("Worker", workerDetailRig)
        + wdFieldHtml("CPU", wdSysCpu.brand)
        + wdFieldHtml("Cores / Threads", wdSysCpu.coresThreads)
        + wdFieldHtml("CPU features", wdSysCpu.features)
        + wdFieldHtml("LAN IP", d.lan_ip)
        + wdFieldHtml("Uptime", d.system_uptime_seconds ? wdFmtSecs(d.system_uptime_seconds) : "")
        + wdFieldHtml("CPU usage", num(d.cpu_usage, "%"))
        + wdFieldHtml("CPU temp", num(d.cpu_temp, "°C", 0))
        + wdFieldHtml("Load 1m / 5m / 15m", d.load ? ["1m", "5m", "15m"].map((k) => num(d.load[k], "", 2) || "--").join(" / ") : "")
        + wdFieldHtml("Memory", mem)
        + wdFieldHtml("GPUs", d.gpu_count !== undefined && d.gpu_count !== null ? String(d.gpu_count) : "")
        + wdFieldHtml("Excluded from totals", d.exclude_from_totals ? "Yes" : "")
        + wdFieldHtml("Last report", d.timestamp ? new Date(d.timestamp * 1000).toLocaleString() : ""));
    const hostDetails = rigHostDetails(d);
    html += wdSection(hostDetails.osnInfo ? "Driver / OctaSpace node" : "Driver / system",
        hostDetails.items.map(([label, value]) => wdFieldHtml(label, value)).join(""));
    html += wdSection("Network",
        wdFieldHtml("Download", num(net.rx_mbps, " Mbps", 2))
        + wdFieldHtml("Upload", num(net.tx_mbps, " Mbps", 2))
        + wdFieldHtml("Total received", net.rx_bytes ? `${(net.rx_bytes / 1073741824).toFixed(2)} GB` : "")
        + wdFieldHtml("Total sent", net.tx_bytes ? `${(net.tx_bytes / 1073741824).toFixed(2)} GB` : ""));
    const svcFields = [["gpu_service", "GPU service"], ["cpu_service", "CPU service"], ["aux_service", "AUX service"], ["watchdog_service", "Watchdog"]]
        .map(([k, label]) => {
            const sv = d[k];
            if (!sv) return "";
            return wdFieldHtml(label, `${sv.state || "unknown"}${sv.state === "active" && sv.uptime_seconds ? " - " + wdFmtSecs(sv.uptime_seconds) : ""}`);
        }).join("");
    html += wdSection("Services", svcFields);
    const containers = DataHelper.getDockerContainers(d);
    html += wdSection("Docker", containers.length
        ? containers.map((c) => wdFieldHtml(c.name || "container",
            [c.image || "", c.state && c.state !== "running" ? c.state : "", c.uptime_seconds || c.uptime_seconds === 0 ? `up ${wdFmtSecs(c.uptime_seconds)}` : ""].filter(Boolean).join(" - "), true)).join("")
        : wdFieldHtml("Containers", "None running", true));
    const fsr = d.flightsheets ? ["gpu", "cpu", "aux"].map((svc) => d.flightsheets[svc] ? wdFieldHtml(`${svc.toUpperCase()} flightsheet`, d.flightsheets[svc], true) : "").join("") : "";
    html += wdSection("Applied flightsheets", fsr);
    el.innerHTML = html;
}
function wdOcReset() {
    Object.assign(wdOcState, { selectedId: "", algo: "", query: "", applyAlgo: "", userPicked: false, targets: new Set(), optsFor: null });
}
function wdOcPanel() {
    return document.querySelector('#worker-detail .worker-detail-panel[data-worker-tab="oc"]');
}
function wdOcActive() {
    const d = workerDetailRig ? rigsState[workerDetailRig]?.data : null;
    const activeId = d ? d.overclocking : undefined;
    if (!activeId) return { reported: activeId !== undefined && activeId !== null, id: "", oc: null };
    const oc = overclocks.find((o) => ocExtractOverclockingId(o.Value) === activeId)
        || overclocks.find((o) => o.OverclockId === activeId) || null;
    return { reported: true, id: activeId, oc };
}
function wdOcBuildPanel() {
    const panel = wdOcPanel();
    if (!panel) return;
    panel.innerHTML = `
        <div class="wd-info wd-oc-scroll" data-wd="info"></div>
        <div class="wd-active" data-wd="active"></div>
        <div class="wd-oc-cmd-row">
            <div class="field-group wd-oc-cmd-field">
                <label for="wd-oc-cmd" title="py-nvtool command line for the selected profile's apply algo (first row when -save only-)">Manual - py-nvtool Command (selected algo)</label>
                <div class="fs-field-input-with-btn">
                    <textarea id="wd-oc-cmd" rows="5" spellcheck="false" class="fs-field-input wd-oc-cmd-input" autocomplete="off" title="Power limit: blank = left unchanged, 0 = reset to the default power limit. One setting per line, like the Overclock apply script. Drag the bottom corner to resize. Editable - edits here do not change the profile, and are overwritten if you switch profile or apply algo."></textarea>
                </div>
            </div>
            <div class="field-group wd-oc-cmd-send-group">
                <label class="wd-oc-cmd-send-spacer">&nbsp;</label>
                <div class="wd-oc-cmd-btns">
                    <button type="button" class="fs-copy-json-btn" id="btn-wd-oc-copy-cmd" title="Copy the py-nvtool command line to clipboard">&#128203;</button>
                    <button type="button" class="cmd-btn send-it" id="btn-wd-oc-send-cmd" title="Send this py-nvtool command to the chosen worker(s) - copies to Send Cmd for review when Confirm is checked, sends immediately otherwise">Send it !</button>
                </div>
            </div>
        </div>
        <div class="wd-toolbars">
            <div class="wd-toolbar">
                <select class="cmd-select" data-wd="algo" title="Filter the list to a single algo"><option value="">All algos</option></select>
                <input type="text" class="fs-search" data-wd="search" placeholder="Search..." autocomplete="off" />
                <select class="cmd-select wd-fs-select" data-wd="select" title="Overclock profile"></select>
                <select class="cmd-select" data-wd="applyalgo" title="Algo to apply after the profile is written. -save only- writes the profile without applying it."><option value="">-save only-</option></select>
                <div class="field-group fs-apply-to-group wd-apply-to-group">
                    <button type="button" class="fs-apply-to-toggle" id="btn-wd-apply-oc" data-wd="apply" title="Choose which worker(s) to send to. Defaults to this worker."></button>
                    <div class="fs-apply-to-list hidden" id="wd-apply-list-oc">
                        <div class="fs-apply-to-item fs-apply-to-special" data-wd-apply="this" title="Only this worker">-This worker-</div>
                        <div class="fs-apply-to-item fs-apply-to-special" data-wd-apply="all" title="Select every worker">-Select All-</div>
                        <div class="fs-apply-to-sep"></div>
                        <div class="fs-apply-to-workers" data-wd-apply="workers"></div>
                    </div>
                </div>
                <label class="checkbox-label send-confirm-label" title="Checked: copies the command to Send Cmd for review before sending. Unchecked: sends immediately."><input type="checkbox" id="wd-confirm-oc" /><span class="checkbox-text">Confirm</span></label>
                <button type="button" class="cmd-btn send-it" id="btn-wd-send-oc" data-wd="send" title="Send this overclock profile to the chosen worker(s)">Send it !</button>
            </div>
        </div>`;
    const q = (k) => panel.querySelector(`[data-wd="${k}"]`);
    q("algo").addEventListener("change", (e) => { wdOcState.algo = e.target.value; wdOcRefreshSelect(); });
    q("search").addEventListener("input", (e) => { wdOcState.query = e.target.value; wdOcRefreshSelect(); });
    q("select").addEventListener("change", (e) => {
        wdOcState.selectedId = e.target.value;
        wdOcState.userPicked = true;
        wdOcRefreshInfo();
    });
    q("applyalgo").addEventListener("change", (e) => { wdOcState.applyAlgo = e.target.value; wdOcRefreshInfo(true); });
    q("send").addEventListener("click", wdOcSend);
    document.getElementById("btn-wd-oc-copy-cmd").addEventListener("click", () => wdCopyText(document.getElementById("wd-oc-cmd").value, document.getElementById("btn-wd-oc-copy-cmd")));
    document.getElementById("btn-wd-oc-send-cmd").addEventListener("click", wdOcSendCmd);
    const applyBtn = q("apply");
    const applyList = document.getElementById("wd-apply-list-oc");
    applyBtn.addEventListener("click", (e) => {
        e.stopPropagation();
        if (applyList.classList.contains("hidden")) {
            wdPopulateApplyList("oc");
            applyList.classList.remove("hidden");
            positionApplyToDropdown(applyBtn.id, applyList.id);
        } else {
            applyList.classList.add("hidden");
        }
    });
    applyList.addEventListener("click", (e) => {
        e.stopPropagation();
        const kind = e.target.closest("[data-wd-apply]")?.dataset.wdApply;
        if (kind === "this") wdOcState.targets = new Set([workerDetailRig]);
        else if (kind === "all") wdOcState.targets = new Set(Object.keys(rigsState || {}).filter((n) => n !== "rigs"));
        else return;
        wdPopulateApplyList("oc");
        wdUpdateApplyLabel("oc");
    });
    document.addEventListener("click", () => applyList.classList.add("hidden"));
    initSendConfirmCheckbox("wd-confirm-oc", "wdoc");
}
function wdOcRefreshSelect() {
    const panel = wdOcPanel();
    if (!panel) return;
    const st = wdOcState;
    const sorted = [...overclocks].sort((a, b) => naturalCompare(a.Name, b.Name));
    const metas = sorted.map((oc) => ({ oc, algos: parseOcScriptRows(oc.Value || "").flatMap((r) => r.algoNames) }));
    const algos = [...new Set(metas.flatMap((m) => m.algos).filter(Boolean))].sort((a, b) => a.localeCompare(b));
    if (!algos.includes(st.algo)) st.algo = "";
    const algoSel = panel.querySelector('[data-wd="algo"]');
    algoSel.innerHTML = `<option value="">All algos</option>` + algos.map((a) => `<option value="${wdEsc(a)}">${wdEsc(a)}</option>`).join("");
    algoSel.value = st.algo;
    const query = st.query.trim().toLowerCase();
    const shown = metas.filter(({ oc, algos: al }) => {
        if (oc.OverclockId === st.selectedId) return true;
        const okQ = !query || oc.Name.toLowerCase().includes(query) || al.some((a) => a.toLowerCase().includes(query));
        const okA = !st.algo || al.includes(st.algo);
        return okQ && okA;
    });
    const active = wdOcActive();
    const sel = panel.querySelector('[data-wd="select"]');
    sel.innerHTML = `<option value="">- select overclock -</option>` + shown.map(({ oc }) =>
        `<option value="${wdEsc(oc.OverclockId)}">${active.oc && active.oc.OverclockId === oc.OverclockId ? "● " : ""}${wdEsc(oc.Name)}</option>`).join("");
    sel.value = st.selectedId;
    if (sel.value !== st.selectedId) st.selectedId = sel.value;
}
function wdOcRenderInfoHtml(oc) {
    if (!oc) return `<div class="worker-detail-placeholder">No overclock selected</div>`;
    const rows = parseOcScriptRows(oc.Value || "");
    const id = ocExtractOverclockingId(oc.Value || "");
    let html = `<div class="wd-fs-name">${wdEsc(oc.Name)}</div>`;
    if (id) html += `<div class="wd-fs-id">${wdEsc(id)}</div>`;
    if (rows.length === 0) return html + `<pre class="wd-fs-raw">${wdEsc(oc.Value || "")}</pre>`;
    const apply = wdOcState.applyAlgo.toLowerCase();
    html += `<table class="wd-oc-table"><thead><tr><th>Algo</th><th>Lock Mem</th><th>Mem Offset</th><th>Lock Core</th><th>Core Offset</th><th>Power Limit</th><th>Fan</th></tr></thead><tbody>`;
    rows.forEach((r) => {
        const on = apply && r.algoNames.some((n) => n.toLowerCase() === apply);
        html += `<tr${on ? ' class="wd-oc-row-apply"' : ""}><td>${wdEsc(r.algo)}</td><td>${r.lockMem}</td><td>${r.memOffset}</td><td>${r.lockCore}</td><td>${r.coreOffset}</td><td>${r.powerLimit === "" ? "-" : r.powerLimit}</td><td>${wdEsc(r.fan || "-")}</td></tr>`;
    });
    html += `</tbody></table>`;
    return html;
}
function wdOcRefreshInfo(keepApplyAlgo) {
    const panel = wdOcPanel();
    if (!panel) return;
    const st = wdOcState;
    const oc = overclocks.find((o) => o.OverclockId === st.selectedId) || null;
    if (st.optsFor !== st.selectedId) {
        st.optsFor = st.selectedId;
        const rows = oc ? parseOcScriptRows(oc.Value || "") : [];
        const names = [...new Set(rows.flatMap((r) => r.algoNames))];
        const invoke = oc ? getOcApplyInvokeAlgoFromScript(oc.Value || "") : "";
        st.applyAlgo = names.includes(invoke) ? invoke : "";
        const as = panel.querySelector('[data-wd="applyalgo"]');
        as.innerHTML = `<option value="">-save only-</option>` + names.map((n) => `<option value="${wdEsc(n)}">${wdEsc(n)}</option>`).join("");
        as.value = st.applyAlgo;
    }
    panel.querySelector('[data-wd="info"]').innerHTML = wdOcRenderInfoHtml(oc);
    wdOcUpdateCmd();
    wdOcRefreshActive();
}
function wdOcRefreshActive() {
    const panel = wdOcPanel();
    if (!panel) return;
    const el = panel.querySelector('[data-wd="active"]');
    const active = wdOcActive();
    let cls = "wd-active-none";
    let text;
    if (!active.reported || !active.id) {
        text = active.reported ? "No active overclock profile" : "Active overclock unknown (agent not reporting it yet)";
    } else if (active.oc) {
        const same = active.oc.OverclockId === wdOcState.selectedId;
        cls = same ? "wd-active-yes" : "wd-active-other";
        text = same ? "● This is the active overclock profile" : `Active overclock profile: ${active.oc.Name} (previewing a different one)`;
    } else {
        cls = "wd-active-other";
        text = `Active overclock: ${active.id} (not found in saved overclocks)`;
    }
    el.className = `wd-active ${cls}`;
    el.textContent = text;
    el.title = "The GPU flightsheet decides whether this overclock profile is used or not";
}
function wdOcRefreshAll(rebuildSelection) {
    const st = wdOcState;
    if (rebuildSelection && !st.userPicked) {
        const a = wdOcActive();
        if (a.oc) st.selectedId = a.oc.OverclockId;
    }
    wdOcRefreshSelect();
    wdOcRefreshInfo();
}
async function wdCopyText(text, btn) {
    let copied = false;
    if (window.isSecureContext && navigator.clipboard?.writeText) {
        try { await navigator.clipboard.writeText(text); copied = true; } catch (e) { console.error("clipboard write failed, falling back", e); }
    }
    if (!copied) {
        try {
            const ta = document.createElement("textarea");
            ta.value = text;
            ta.style.position = "fixed";
            ta.style.top = "0";
            ta.style.left = "0";
            ta.style.opacity = "0";
            document.body.appendChild(ta);
            ta.focus();
            ta.select();
            copied = document.execCommand("copy");
            document.body.removeChild(ta);
        } catch (e) { console.error("Fallback clipboard copy failed", e); }
    }
    if (btn) {
        const original = btn.innerHTML;
        const originalTitle = btn.title;
        btn.classList.add(copied ? "copied" : "copy-failed");
        btn.innerHTML = copied ? "&#10003;" : "&#10007;";
        btn.title = copied ? "Copied!" : "Copy failed - your browser blocked clipboard access. Select the command manually instead.";
        setTimeout(() => {
            btn.classList.remove("copied", "copy-failed");
            btn.innerHTML = original;
            btn.title = originalTitle;
        }, 1500);
    }
}
function buildNvtoolLines(mem, memOffset, core, coreOffset, powerLimit) {
    const lines = [`py-nvtool --setmem ${mem}`, `py-nvtool --setmemoffset ${memOffset}`, `py-nvtool --setcore ${core}`, `py-nvtool --setcoreoffset ${coreOffset}`];
    if (String(powerLimit ?? "") !== "") lines.push(`py-nvtool --setpl ${powerLimit}`);
    return lines.join("\n");
}
function wdOcUpdateCmd() {
    const out = document.getElementById("wd-oc-cmd");
    if (!out) return;
    const oc = overclocks.find((o) => o.OverclockId === wdOcState.selectedId);
    const rows = oc ? parseOcScriptRows(oc.Value || "") : [];
    const apply = (wdOcState.applyAlgo || "").toLowerCase();
    const row = rows.find((r) => apply && r.algoNames.some((n) => n.toLowerCase() === apply)) || rows[0];
    out.value = row ? buildNvtoolLines(row.lockMem, row.memOffset, row.lockCore, row.coreOffset, row.powerLimit) : "";
}
function wdOcSendCmd() {
    if (!workerDetailRig || viewOnlyMode) return;
    const raw = (document.getElementById("wd-oc-cmd")?.value || "").trim();
    if (!raw) { alert("No command to send"); return; }
    cmdModalRigOverride = wdTargets("oc");
    if (document.getElementById("wd-confirm-oc")?.checked) {
        document.getElementById("cmd-input").value = raw;
        openCmdModal();
        pendingSendLabel = "Sending overclock manual command to {n}";
    } else {
        pendingSendLabel = "Sending overclock manual command to {n}";
        sendDirect(raw);
    }
}
function wdOcSend() {
    if (!workerDetailRig || viewOnlyMode) return;
    const oc = overclocks.find((o) => o.OverclockId === wdOcState.selectedId);
    if (!oc) { alert("Select an overclock first"); return; }
    let text = stripApplyToLine(oc.Value || "").trim();
    if (!text) { alert("Overclock is empty"); return; }
    text = setOcApplyInvokeLine(text, wdOcState.applyAlgo).trim();
    cmdModalRigOverride = wdTargets("oc");
    const sendLabel = `Sending overclock ${oc.Name} to {n}`;
    if (document.getElementById("wd-confirm-oc")?.checked) {
        document.getElementById("cmd-input").value = text;
        openCmdModal();
        pendingSendLabel = sendLabel;
    } else {
        pendingSendLabel = sendLabel;
        sendDirect(text);
    }
}
function wdConfigsTargetRig(rig) {
    agentconfApplyToRigs = new Set(rig ? [rig] : []);
    updateAgentconfApplyToToggleLabel();
    updateAgentconfApplyToWorkersOptionCheckedState();
    const rawEl = document.getElementById("agentconf-raw");
    if (rawEl) { rawEl.value = ""; resizeAgentConfRaw(); }
    const st = document.getElementById("agentconf-status");
    if (st) st.textContent = "";
    pendingAgentConfFetchRig = null;
}
function switchWorkerDetailTab(tab) {
    document.querySelectorAll("#worker-detail-tabs .worker-detail-tab").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.workerTab === tab);
    });
    document.querySelectorAll("#worker-detail .worker-detail-panel").forEach((panel) => {
        panel.classList.toggle("hidden", panel.dataset.workerTab !== tab);
    });
    if (tab === "configs" && workerDetailRig) {
        updateConfEditTypeUi();
        const rawEl = document.getElementById("agentconf-raw");
        if (rawEl && !rawEl.value.trim()) autoLoadConfForSelectedRig();
        else resizeAgentConfRaw();
    }
    applyViewOnlyMode();
}
function wdRenderBarInfo() {
    const el = document.getElementById("worker-detail-info");
    if (!el) return;
    const d = workerDetailRig ? rigsState[workerDetailRig]?.data : null;
    const ci = d ? wdCpuInfo(d) : null;
    const parts = [];
    if (ci && ci.brand) parts.push(ci.brand);
    if (d && d.gpu_count !== undefined && d.gpu_count !== null) parts.push(`GPUs (${d.gpu_count})`);
    if (d && d.lan_ip) parts.push(d.lan_ip);
    el.textContent = parts.length ? "- " + parts.join("  |  ") : "";
}
function updateWorkerDetailTabs() {
    if (!workerDetailRig) return;
    wdRenderBarInfo();
    wdRenderSystem();
    wdRenderGpus();
    if (!wdOcState.userPicked && !wdOcState.selectedId) {
        const oa = wdOcActive();
        if (oa.oc) { wdOcState.selectedId = oa.oc.OverclockId; wdOcRefreshSelect(); wdOcRefreshInfo(); }
    } else {
        wdOcRefreshActive();
    }
    const d = rigsState[workerDetailRig]?.data;
    WD_SERVICES.forEach((svc) => {
        const btn = document.querySelector(`#worker-detail-tabs .worker-detail-tab[data-worker-tab="${svc}"]`);
        if (!btn) return;
        const running = !!(d && DataHelper.getServiceStatus(d, `${svc}_service`).isActive);
        btn.classList.toggle("service-on", running);
    });
    WD_SERVICES.forEach((svc) => {
        const st = wdState[svc];
        if (!st.userPicked && !st.selectedId) {
            const a = wdActiveFlightsheet(svc);
            if (a.fs) {
                st.selectedId = a.fs.FlightsheetId;
                wdRefreshSelect(svc);
                wdRefreshInfo(svc);
                return;
            }
        }
        wdRefreshActive(svc);
    });
    applyViewOnlyMode();
}
const WD_RETURN_LABELS = { workers: "Overview", gpus: "GPU's", cpus: "CPU's" };
let wdReturnTab = "workers";
function wdSetReturnTab(tab) {
    wdReturnTab = WD_RETURN_LABELS[tab] ? tab : "workers";
}
function openWorkerDetail(rigName, fromTab) {
    const detail = document.getElementById("worker-detail");
    if (!detail) return;
    wdSetReturnTab(fromTab || "workers");
    workerDetailRig = rigName;
    wdResetState();
    [...WD_SERVICES, "oc"].forEach((svc) => { wdState[svc].targets = new Set([rigName]); wdUpdateApplyLabel(svc); });
    const title = document.getElementById("worker-detail-title");
    if (title) title.textContent = rigName;
    wdConfigsTargetRig(rigName);
    switchWorkerDetailTab("gpu");
    wdRefreshAll(true);
    wdOcRefreshAll(true);
    updateWorkerDetailTabs();
    workerDetailPanelEl()?.classList.add("worker-detail-open");
    document.getElementById("worker-detail-bar")?.classList.remove("hidden");
    detail.classList.remove("hidden");
    applyDefaultTabWidth("worker-detail");
    window.scrollTo(0, 0);
    if (!flightsheets.length && typeof loadFlightsheets === "function") {
        Promise.resolve(loadFlightsheets()).then(() => { if (workerDetailRig === rigName) wdRefreshAll(true); }).catch(() => {});
    }
    if (!overclocks.length && typeof loadOverclocks === "function") {
        Promise.resolve(loadOverclocks()).then(() => { if (workerDetailRig === rigName) wdOcRefreshAll(true); }).catch(() => {});
    }
}
function closeWorkerDetail(target) {
    const returnTab = typeof target === "string" ? target : wdReturnTab;
    workerDetailRig = null;
    document.getElementById("worker-detail")?.classList.add("hidden");
    document.getElementById("worker-detail-bar")?.classList.add("hidden");
    workerDetailPanelEl()?.classList.remove("worker-detail-open");
    document.querySelectorAll("#worker-detail-tabs .worker-detail-tab").forEach((btn) => btn.classList.remove("service-on"));
    autoSizeRigColumns();
    wdSetReturnTab("workers");
    if (returnTab !== "workers") switchViewTab(returnTab);
}
function syncWorkerDetailBarWidth() {
    const bar = document.getElementById("worker-detail-bar");
    const dlg = document.querySelector("#worker-detail .cmd-dialog");
    if (!bar || !dlg) return;
    const w = dlg.getBoundingClientRect().width;
    if (w > 0) bar.style.width = `${w}px`;
}
function initWorkerDetail() {
    const wdDialog = document.querySelector("#worker-detail .cmd-dialog");
    if (wdDialog && typeof ResizeObserver !== "undefined") new ResizeObserver(syncWorkerDetailBarWidth).observe(wdDialog);
    window.addEventListener("resize", syncWorkerDetailBarWidth);
    document.querySelectorAll("#worker-detail-bar .worker-detail-back").forEach((btn) => {
        btn.addEventListener("click", () => closeWorkerDetail(btn.dataset.backTab));
    });
    document.querySelectorAll("#worker-detail-tabs .worker-detail-tab").forEach((btn) => {
        btn.addEventListener("click", () => switchWorkerDetailTab(btn.dataset.workerTab));
    });
    wdBuildPanels();
    wdOcBuildPanel();
    applyViewOnlyMode();
    document.getElementById("gpus-tab-info")?.addEventListener("click", (ev) => {
        if (ev.target.closest(".wd-tab-select-all")) {
            ev.stopPropagation();
            selectedGpus.clear();
            toggleSelectAllRows();
            return;
        }
        const gpuCb = ev.target.closest(".wd-gpu-select");
        if (gpuCb) {
            ev.stopPropagation();
            const nm = gpuCb.dataset.rigName;
            const gi = Number(gpuCb.dataset.gpuIndex);
            if (nm && Number.isFinite(gi)) toggleGpuSelection(nm, gi);
            return;
        }
        const wdCb = ev.target.closest(".wd-tab-select");
        if (wdCb) {
            ev.stopPropagation();
            const nm = wdCb.dataset.rigName;
            if (nm) {
                selectedGpus.delete(nm);
                if (selectedRigs.has(nm)) selectedRigs.delete(nm); else selectedRigs.add(nm);
                scheduleRender();
            }
            return;
        }
        const sec = ev.target.closest(".wd-gpus-worker");
        if (!sec || !sec.dataset.rigName) return;
        if (window.getSelection && String(window.getSelection())) return;
        switchViewTab("workers");
        openWorkerDetail(sec.dataset.rigName, "gpus");
    });
    document.getElementById("cpus-tab-info")?.addEventListener("click", (ev) => {
        if (ev.target.closest(".wd-tab-select-all")) {
            ev.stopPropagation();
            toggleSelectAllRows();
            return;
        }
        const wdCb = ev.target.closest(".wd-tab-select");
        if (wdCb) {
            ev.stopPropagation();
            const nm = wdCb.dataset.rigName;
            if (nm) {
                if (selectedRigs.has(nm)) selectedRigs.delete(nm); else selectedRigs.add(nm);
                scheduleRender();
            }
            return;
        }
        const sec = ev.target.closest(".wd-gpus-worker");
        if (!sec || !sec.dataset.rigName) return;
        if (window.getSelection && String(window.getSelection())) return;
        switchViewTab("workers");
        openWorkerDetail(sec.dataset.rigName, "cpus");
        switchWorkerDetailTab("cpu");
    });
}
function setupRigEventDelegation() {
    const container = document.getElementById("rig-container");
    if (!container) return;
    const newContainer = container.cloneNode(false);
    if (container.parentNode) {
        container.parentNode.replaceChild(newContainer, container);
    }
    newContainer.addEventListener("click", (ev) => {
        const settingsEl = ev.target.closest(".rig-settings-btn");
        if (settingsEl) {
            ev.stopPropagation();
            const rigForSettings = settingsEl.dataset.rigName;
            if (!rigForSettings) return;
            switchViewTab("workers");
            openWorkerDetail(rigForSettings, "workers");
            switchWorkerDetailTab("configs");
            return;
        }
        const cbEl = ev.target.closest(".rig-select-checkbox");
        if (cbEl) {
            ev.stopPropagation();
            const rigNameForCb = cbEl.dataset.rigName;
            if (!rigNameForCb) return;
            if (selectedRigs.has(rigNameForCb)) {
                selectedRigs.delete(rigNameForCb);
            } else {
                selectedRigs.add(rigNameForCb);
            }
            render();
            return;
        }
        const nameEl = ev.target.closest(".rig-name");
        if (nameEl) {
            const rigName = nameEl.dataset.rigName;
            if (!rigName) return;
            ev.stopPropagation();
            ev.preventDefault();
            openWorkerDetail(rigName);
            return;
        }
        const mainEl = ev.target.closest(".rig-main");
        if (mainEl) {
            const isNameClick = ev.target.closest(".rig-name");
            if (isNameClick) return;
            const nameElInside = mainEl.querySelector(".rig-name");
            const rigName = nameElInside?.dataset.rigName;
            if (!rigName) return;
            const safeId = rigName.replace(/[^a-zA-Z0-9_-]/g, "_");
            popoverState[safeId] = !popoverState[safeId];
            render();
        }
    });
}
const INFO_PANELS_STORAGE_KEY = "rigcontrol_info_panels_hidden";
const INFO_PANEL_OPTIONS = [
    ["workers", "Workers"],
    ["gpu", "GPU"],
    ["docker", "Docker"],
    ["cpu-services", "CPU Services"],
    ["gpu-services", "GPU Services"],
    ["aux-services", "AUX Services"],
    ["gpu-watts", "GPU Watts"],
    ["algos", "Mining algos"],
    ["efficiency", "Efficiency"],
];
function loadHiddenInfoPanels() {
    try {
        const arr = JSON.parse(localStorage.getItem(INFO_PANELS_STORAGE_KEY) || "[]");
        return new Set(Array.isArray(arr) ? arr.filter((k) => typeof k === "string") : []);
    } catch (e) { return new Set(); }
}
function saveHiddenInfoPanels(set) {
    try { localStorage.setItem(INFO_PANELS_STORAGE_KEY, JSON.stringify(Array.from(set))); } catch (e) {}
}
function applyThemeDataInfoPanels(data) {
    if (!data || !Array.isArray(data.infoPanelsHidden)) return;
    saveHiddenInfoPanels(new Set(data.infoPanelsHidden.filter((k) => typeof k === "string")));
    renderInfoPanelsList();
    updateActionStats();
}
function renderInfoPanelsList() {
    const list = document.getElementById("info-panels-list");
    if (!list) return;
    const hidden = loadHiddenInfoPanels();
    list.innerHTML = "";
    INFO_PANEL_OPTIONS.forEach(([key, label]) => {
        const row = document.createElement("label");
        row.className = "info-panels-item";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = !hidden.has(key);
        cb.addEventListener("change", () => {
            const h = loadHiddenInfoPanels();
            if (cb.checked) h.delete(key); else h.add(key);
            saveHiddenInfoPanels(h);
            updateActionStats();
        });
        row.appendChild(cb);
        row.appendChild(document.createTextNode(" " + label));
        list.appendChild(row);
    });
}
function initInfoPanelsControl() {
    const btn = document.getElementById("btn-info-panels-toggle");
    const list = document.getElementById("info-panels-list");
    if (!btn || !list) return;
    renderInfoPanelsList();
    const sizeToWidest = () => {
        list.style.minWidth = "";
        btn.style.minWidth = "";
        const wasHidden = list.classList.contains("hidden");
        list.style.visibility = "hidden";
        list.classList.remove("hidden");
        const w = Math.ceil(Math.max(list.getBoundingClientRect().width, btn.getBoundingClientRect().width));
        list.classList.toggle("hidden", wasHidden);
        list.style.visibility = "";
        if (w > 0) {
            btn.style.minWidth = w + "px";
            list.style.minWidth = w + "px";
        }
    };
    sizeToWidest();
    const close = () => list.classList.add("hidden");
    btn.addEventListener("click", (ev) => {
        ev.stopPropagation();
        if (!list.classList.contains("hidden")) { close(); return; }
        renderInfoPanelsList();
        const r = btn.getBoundingClientRect();
        list.style.left = Math.round(r.left) + "px";
        list.style.top = Math.round(r.bottom + 2) + "px";
        list.classList.remove("hidden");
    });
    document.addEventListener("click", (ev) => {
        if (!list.contains(ev.target) && ev.target !== btn) close();
    });
}
function updateActionStats() {
    const statsBar = document.getElementById("action-stats-bar");
    if (!statsBar) return;
    let totalWatts = 0;
    let totalGpuCount = 0;
    let activeDockerCount = 0;
    const runningDockerEntries = new Map();
    let miningCpuRigs = 0;
    let miningGpuRigs = 0;
    let activeCpuServiceRigs = 0;
    let activeGpuServiceRigs = 0;
    let activeAuxServiceRigs = 0;
    const auxActiveEntries = [];
    const algoTotals = {};
    const algoIsCpu = {};
    const algoShares = {};
    const effTotals = {};
    const rigNames = (selectedRigs.size > 0
        ? Array.from(selectedRigs)
        : Object.keys(rigsState).filter(n => n !== "rigs")
    ).filter(name => !rigsState[name]?.data?.exclude_from_totals);
    rigNames.forEach(name => {
        const d = rigsState[name]?.data;
        if (!d) return;
        totalGpuCount += DataHelper.getGpuCount(d);
        const dockerContainers = DataHelper.getDockerContainers(d);
        if (dockerContainers.length > 0) activeDockerCount++;
        dockerContainers.forEach(c => {
            if (c && c.name && c.image) {
                const key = `${c.name}: ${c.image}`;
                runningDockerEntries.set(key, (runningDockerEntries.get(key) || 0) + 1);
            }
        });
        totalWatts += DataHelper.getTotalGpuPower(d);
        const algorithms = DataHelper.getAllAlgorithms(d);
        let rigHasActiveCpuMiner = false;
        let rigHasActiveGpuMiner = false;
        algorithms.forEach(algo => {
            const algoName = DataHelper.getAlgorithmName(algo);
            const hashrate = DataHelper.getTotalHashrateHS(algo);
            if (hashrate > 0) {
                if (!algoTotals[algoName]) {
                    algoTotals[algoName] = 0;
                }
                algoTotals[algoName] += hashrate;
                if (!algoShares[algoName]) {
                    algoShares[algoName] = { accepted: 0, rejected: 0 };
                }
                algoShares[algoName].accepted += DataHelper.getAcceptedShares(algo) || 0;
                algoShares[algoName].rejected += DataHelper.getRejectedShares(algo) || 0;
                const mtype = DataHelper.getMiningType(algo);
                if (mtype === "CPU") {
                    algoIsCpu[algoName] = true;
                    rigHasActiveCpuMiner = true;
                } else if (mtype === "GPU") {
                    rigHasActiveGpuMiner = true;
                }
            }
        });
        const effAlgo = singleGpuAlgoOf(d);
        const effWatts = DataHelper.getTotalGpuPower(d);
        if (effAlgo && effAlgo.hs > 0 && effWatts > 0) {
            if (!effTotals[effAlgo.name]) effTotals[effAlgo.name] = { hs: 0, watts: 0, rigs: 0 };
            effTotals[effAlgo.name].hs += effAlgo.hs;
            effTotals[effAlgo.name].watts += effWatts;
            effTotals[effAlgo.name].rigs++;
        }
        if (rigHasActiveCpuMiner) miningCpuRigs++;
        if (rigHasActiveGpuMiner) miningGpuRigs++;
        if (DataHelper.getServiceStatus(d, "cpu_service").isActive) activeCpuServiceRigs++;
        if (DataHelper.getServiceStatus(d, "gpu_service").isActive) activeGpuServiceRigs++;
        const auxService = DataHelper.getServiceStatus(d, "aux_service");
        if (auxService.isActive) {
            activeAuxServiceRigs++;
            auxActiveEntries.push(`${name} (${auxService.name || "unknown service"})`);
        }
    });
    const sortedAlgos = Object.keys(algoTotals).sort((a, b) => {
        const aCpu = algoIsCpu[a] ? 0 : 1;
        const bCpu = algoIsCpu[b] ? 0 : 1;
        if (aCpu !== bCpu) return aCpu - bCpu;
        return algoTotals[b] - algoTotals[a];
    });
    const panels = [];
    const hiddenInfoPanels = loadHiddenInfoPanels();
    const pushPanel = (key, html) => { if (!hiddenInfoPanels.has(key)) panels.push(html); };
    pushPanel("workers", `
        <div class="stat-panel" id="stat-workers-panel">
            <div class="stat-panel-value" id="stat-workers">${rigNames.length}</div>
            <div class="stat-panel-label">Workers</div>
        </div>
    `);
    pushPanel("gpu", `
        <div class="stat-panel" id="stat-gpu-count-panel">
            <div class="stat-panel-value" id="stat-gpu-count">${totalGpuCount}</div>
            <div class="stat-panel-label">GPU</div>
        </div>
    `);
    const dockerTooltip = runningDockerEntries.size > 0
        ? `Running containers:\n${Array.from(runningDockerEntries.entries())
            .sort((a, b) => a[0].localeCompare(b[0]))
            .map(([entry, count]) => `${entry} (${count})`)
            .join("\n")}`
        : "No containers running";
    pushPanel("docker", `
        <div class="stat-panel" id="stat-docker-count-panel" title="${escapeHtml(dockerTooltip)}">
            <div class="stat-panel-value" id="stat-docker-count">${activeDockerCount}</div>
            <div class="stat-panel-label">Docker</div>
        </div>
    `);
    pushPanel("cpu-services", `
        <div class="stat-panel" id="stat-cpu-services-panel" title="Mining / Active Service">
            <div class="stat-panel-value" id="stat-cpu-services">${miningCpuRigs} / ${activeCpuServiceRigs}</div>
            <div class="stat-panel-label">CPU Services</div>
        </div>
    `);
    pushPanel("gpu-services", `
        <div class="stat-panel" id="stat-gpu-services-panel" title="Mining / Active Service">
            <div class="stat-panel-value" id="stat-gpu-services">${miningGpuRigs} / ${activeGpuServiceRigs}</div>
            <div class="stat-panel-label">GPU Services</div>
        </div>
    `);
    const auxTooltip = auxActiveEntries.length > 0
        ? `Active AUX Service:\n${auxActiveEntries.sort().join("\n")}`
        : "No AUX service active";
    pushPanel("aux-services", `
        <div class="stat-panel" id="stat-aux-services-panel" title="${escapeHtml(auxTooltip)}">
            <div class="stat-panel-value" id="stat-aux-services">${activeAuxServiceRigs}</div>
            <div class="stat-panel-label">AUX Services</div>
        </div>
    `);
    pushPanel("gpu-watts", `
        <div class="stat-panel" id="stat-gpu-watts-panel">
            <div class="stat-panel-value" id="stat-gpu-watts">${totalWatts > 0 ? totalWatts.toFixed(1) : "--"}</div>
            <div class="stat-panel-label">GPU Watts</div>
        </div>
    `);
    if (!hiddenInfoPanels.has("algos")) sortedAlgos.forEach(algoName => {
        const totalHashrate = algoTotals[algoName];
        if (totalHashrate <= 0) return;
        const shares = algoShares[algoName] || { accepted: 0, rejected: 0 };
        panels.push(`
            <div class="stat-panel" title="Accepted/Rejected: ${shares.accepted}/${shares.rejected}">
                <div class="stat-panel-value">${fmtRateHs(totalHashrate, "")}</div>
                <div class="stat-panel-label">${escapeHtml(algoName)}</div>
            </div>
        `);
    });
    if (!hiddenInfoPanels.has("efficiency")) Object.keys(effTotals).sort((a, b) => effTotals[b].hs - effTotals[a].hs).forEach(algoName => {
        const e = effTotals[algoName];
        panels.push(`
            <div class="stat-panel" title="Hashrate per GPU watt of the ${e.rigs} selected worker(s) mining only ${escapeHtml(algoName)} on the GPUs, workers with more than one GPU algo are not counted">
                <div class="stat-panel-value">${fmtEfficiency(e.hs / e.watts, "")}</div>
                <div class="stat-panel-label">${escapeHtml(algoName)}</div>
            </div>
        `);
    });
    statsBar.innerHTML = panels.join("");
}
function getSelectAllEligibleRigNames() {
    return getVisibleRigNames().filter(name => !rigsState[name]?.data?.exclude_from_totals);
}
function updateSelectButton() {
    updateGpuResetButton();
    const btn = document.getElementById("btn-toggle-select");
    const eligible = getSelectAllEligibleRigNames();
    const allSelected = eligible.length > 0 && eligible.every(name => selectedRigs.has(name));
    if (btn) {
        btn.textContent = allSelected ? "☑" : "☐";
    }
    const headerCb = document.getElementById("rig-select-all-checkbox");
    if (headerCb) {
        headerCb.checked = allSelected;
        headerCb.indeterminate = !allSelected && eligible.some(name => selectedRigs.has(name));
    }
}
function updateActionButtonTooltips() {
    const target = wdEnabled ? "the watchdog" : currentActionMode === "all" ? "ALL (CPU, GPU and AUX)" : currentActionMode.toUpperCase();
    const tips = {
        "btn-action-start": `Start ${target} on the selected workers`,
        "btn-action-stop": `Stop ${target} on the selected workers`,
        "btn-action-restart": `Restart ${target} on the selected workers`,
        "btn-action-enable": `Enable ${target} so it starts on boot`,
        "btn-action-disable": `Disable ${target} so it doesn't start on boot`,
    };
    Object.entries(tips).forEach(([id, tip]) => {
        const el = document.getElementById(id);
        if (el) el.title = tip;
    });
}
function setActionMode(mode) {
    if (!["all", "cpu", "gpu", "aux"].includes(mode)) return;
    currentActionMode = mode;
    localStorage.setItem("actionMode", mode);
    document.querySelectorAll(".action-tab").forEach(btn => {
        btn.classList.toggle("active", btn.dataset.mode === mode);
    });
    document.getElementById("btn-wd-enable")?.classList.toggle("active", wdEnabled);
    updateActionButtonTooltips();
}
function toggleWdEnabled() {
    wdEnabled = !wdEnabled;
    document.getElementById("btn-wd-enable")?.classList.toggle("active", wdEnabled);
    updateActionButtonTooltips();
}
let actionOutputNewTimer = null;
const ACTION_OUTPUT_NEW_MS = 10000;
const ACTION_OUTPUT_INDICATOR_OFF_KEY = "rigcontrol_action_output_indicator_off";
function isActionOutputIndicatorOff() {
    try { return localStorage.getItem(ACTION_OUTPUT_INDICATOR_OFF_KEY) === "1"; } catch (e) { return false; }
}
function setActionOutputIndicatorOff(off) {
    try {
        if (off) localStorage.setItem(ACTION_OUTPUT_INDICATOR_OFF_KEY, "1");
        else localStorage.removeItem(ACTION_OUTPUT_INDICATOR_OFF_KEY);
    } catch (e) {}
    const box = document.getElementById("action-output-indicator-off");
    if (box) box.checked = !!off;
    if (off) document.getElementById("action-output")?.classList.remove("has-new");
}
function applyThemeDataActionOutputIndicator(data) {
    if (!data || typeof data.actionOutputIndicatorOff !== "boolean") return;
    setActionOutputIndicatorOff(data.actionOutputIndicatorOff);
}
function initActionOutputIndicatorControl() {
    const box = document.getElementById("action-output-indicator-off");
    if (!box) return;
    box.checked = isActionOutputIndicatorOff();
    box.addEventListener("change", () => setActionOutputIndicatorOff(box.checked));
}
function flagActionOutputNew(el, fail) {
    if (isActionOutputIndicatorOff()) return;
    el.classList.add("has-new");
    el.classList.toggle("has-new-fail", !!fail);
    clearTimeout(actionOutputNewTimer);
    actionOutputNewTimer = setTimeout(() => el.classList.remove("has-new", "has-new-fail"), ACTION_OUTPUT_NEW_MS);
}
function prependActionOutputRow(rowEl, fail) {
    const el = document.getElementById("action-output");
    if (!el || !rowEl) return;
    flagActionOutputNew(el, fail);
    const stamp = document.createElement("span");
    stamp.className = "action-output-timestamp";
    stamp.textContent = new Date().toLocaleTimeString();
    rowEl.insertBefore(stamp, rowEl.firstChild);
    el.insertBefore(rowEl, el.firstChild);
    const rows = el.querySelectorAll(".action-output-row");
    if (rows.length > MAX_ACTION_OUTPUT_ROWS) {
        for (let i = MAX_ACTION_OUTPUT_ROWS; i < rows.length; i++) {
            rows[i].remove();
        }
    }
}
function setActionOutput(text, fail) {
    const row = document.createElement("div");
    row.className = "action-output-row single-line";
    row.textContent = text;
    prependActionOutputRow(row, fail);
}
function clearActionOutput() {
    const el = document.getElementById("action-output");
    if (el) el.innerHTML = "";
    if (el) el.classList.remove("has-new", "has-new-fail");
}
// a worker's reply is kept in the Status Log ( history per worker ), the action output gets a link to that entry; when it can't be saved the reply is shown as before
async function addCmdReplyToStatusLog(r, fullText, command, fallback) {
    const ok = r.returncode === 0;
    const firstLine = stripAnsi(ok ? (r.stdout || r.stderr || "") : (r.stderr || r.stdout || "")).split(/\r?\n/).map((l) => l.trim()).find((l) => l && !/^\[RAW EXECUTION\]$/.test(l)) || "";
    const summary = (ok ? "OK" : `failed (exit ${r.returncode})`) + (firstLine ? ` - ${firstLine.slice(0, 100)}` : "");
    const holder = document.createElement("div");
    holder.className = "action-output-row single-line status-log-link-row";
    holder.textContent = `${r.rig}: ${summary}`;
    prependActionOutputRow(holder, !ok);
    const swap = (rowEl) => {
        const stamp = holder.querySelector(".action-output-timestamp");
        if (stamp) rowEl.insertBefore(stamp, rowEl.firstChild);
        holder.replaceWith(rowEl);
    };
    try {
        const res = await fetch(`${API}/api/status-log`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
                rig: r.rig,
                severity: ok ? "" : "WARN",
                title: `cmd ${summary}`,
                details: `Command: ${command ? String(command).slice(0, 2000) : "(not known)"}\nReturncode: ${r.returncode}\n${fullText}`
            })
        });
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const j = await res.json();
        if (!j || !j.id) throw new Error("no id");
        swap(buildStatusLogLinkRow({ id: j.id, rig: r.rig, title: `${r.rig}: ${summary}` }));
    } catch (e) {
        console.error("Could not save the reply to the Status Log", e);
        swap(fallback());
    }
}
function buildStatusLogLinkRow(evt) {
    const row = document.createElement("div");
    row.className = "action-output-row single-line status-log-link-row";
    const link = document.createElement("a");
    link.href = "#";
    link.className = "status-log-link";
    link.textContent = evt.title || `${evt.rig || "unknown"}: watchdog status changed`;
    link.title = "Open Status Log";
    link.addEventListener("mousedown", (e) => e.preventDefault());
    link.addEventListener("click", (e) => {
        e.preventDefault();
        e.stopPropagation();
        try {
            openStatusLogModal(evt.id);
        } catch (err) {
            console.error("Could not open the Status Log entry", evt.id, err);
            alert(`Could not open the Status Log: ${err && err.message ? err.message : err}`);
        }
    });
    row.appendChild(link);
    return row;
}
function showStatusLogLink(evt, fail) {
    if (!evt) return;
    prependActionOutputRow(buildStatusLogLinkRow(evt), fail);
}
function setCmdOutput(text) {
    const cmd = document.getElementById("cmd-output");
    if (!cmd) return;
    cmd.textContent = text;
}
function getActionsForMode() {
    switch (currentActionMode) {
        case "cpu":
            return ["cpu"];
        case "gpu":
            return ["gpu"];
        case "aux":
            return ["aux"];
        case "all":
            return ["cpu", "gpu"];
        default:
            return [];
    }
}
function toggleSelectAll() {
    const rigNames = getSelectAllEligibleRigNames();
    if (rigNames.length === 0) return;
    const eligible = rigNames.filter(name => {
        const d = rigsState[name]?.data ?? {};
        const cpuActive = d.cpu_service?.state === "active";
        const gpuActive = d.gpu_service?.state === "active";
        const auxActive = d.aux_service?.state === "active";
        if (currentActionMode === "all") return true;
        if (currentActionMode === "cpu") {
            return cpuActive;
        }
        if (currentActionMode === "gpu") {
            return gpuActive;
        }
        if (currentActionMode === "aux") {
            return auxActive;
        }
    });
    if (eligible.length === 0) return;
    const allSelected = eligible.every(name => selectedRigs.has(name));
    if (allSelected) {
        eligible.forEach(name => selectedRigs.delete(name));
    } else {
        eligible.forEach(name => selectedRigs.add(name));
    }
    scheduleRender();
}
function toggleSelectAllRows() {
    const eligible = getSelectAllEligibleRigNames();
    if (eligible.length === 0) return;
    const allSelected = eligible.every(name => selectedRigs.has(name));
    if (allSelected) {
        eligible.forEach(name => selectedRigs.delete(name));
    } else {
        eligible.forEach(name => selectedRigs.add(name));
    }
    scheduleRender();
}
function getSendConfirmPref(key) {
    const v = localStorage.getItem(`sendConfirm_${key}`);
    return v === null ? false : v === "1";
}
function setSendConfirmPref(key, checked) {
    localStorage.setItem(`sendConfirm_${key}`, checked ? "1" : "0");
}
function initSendConfirmCheckbox(id, key) {
    const cb = document.getElementById(id);
    if (!cb) return;
    cb.checked = getSendConfirmPref(key);
    cb.addEventListener("change", () => setSendConfirmPref(key, cb.checked));
}
function confirmAction(actionLabel) {
    const count = selectedRigs.size;
    if (count === 0) {
        alert("No workers selected");
        return false;
    }
    return window.confirm(
        `${actionLabel} on ${count} selected worker${count !== 1 ? "s" : ""}?`
    );
}
function setResetButtonDisabled(disabled) {
    const btn = document.getElementById("btn-reset");
    if (!btn) return;
    btn.classList.toggle("disabled", disabled);
    btn.style.pointerEvents = disabled ? "none" : "auto";
}
function toggleDocker(id) {
    popoverState[id] = !popoverState[id];
    scheduleRender();
}
function stopClick(ev) { ev.stopPropagation(); }
let cmdModalRigOverride = null;
let cmdApplyToRigs = new Set();
function isCmdApplyToDropdownOpen() {
    const list = document.getElementById("cmd-apply-to-list");
    return !!list && !list.classList.contains("hidden");
}
function openCmdApplyToDropdown() {
    populateCmdApplyToWorkerList();
    document.getElementById("cmd-apply-to-list")?.classList.remove("hidden");
    positionApplyToDropdown("btn-cmd-apply-to-toggle", "cmd-apply-to-list");
}
function closeCmdApplyToDropdown() {
    document.getElementById("cmd-apply-to-list")?.classList.add("hidden");
}
function toggleCmdApplyToDropdown() {
    if (isCmdApplyToDropdownOpen()) closeCmdApplyToDropdown();
    else openCmdApplyToDropdown();
}
function updateCmdApplyToToggleLabel() {
    const btn = document.getElementById("btn-cmd-apply-to-toggle");
    if (!btn) return;
    if (cmdApplyToRigs.size === 0) btn.textContent = "Workers";
    else if (cmdApplyToRigs.size === 1) btn.textContent = Array.from(cmdApplyToRigs)[0];
    else btn.textContent = `${cmdApplyToRigs.size} workers`;
}
function updateCmdApplyToWorkersOptionCheckedState() {
    const opt = document.getElementById("cmd-apply-to-workers-option");
    if (opt) opt.classList.toggle("fs-apply-to-active", cmdApplyToRigs.size === 0);
}
function populateCmdApplyToWorkerList() {
    const container = document.getElementById("cmd-apply-to-workers");
    if (!container) return;
    container.innerHTML = "";
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs").sort();
    rigNames.forEach((name) => {
        const row = document.createElement("label");
        row.className = "fs-apply-to-worker-row";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = cmdApplyToRigs.has(name);
        cb.addEventListener("change", () => {
            if (cb.checked) cmdApplyToRigs.add(name);
            else cmdApplyToRigs.delete(name);
            updateCmdApplyToToggleLabel();
            updateCmdApplyToWorkersOptionCheckedState();
            updateCmdTargetCount();
            syncCmdRawAfterApplyToChange();
        });
        const span = document.createElement("span");
        span.textContent = name;
        row.appendChild(cb);
        row.appendChild(span);
        container.appendChild(row);
    });
    updateCmdApplyToWorkersOptionCheckedState();
}
function setCmdApplyToRigs(names) {
    const rigNames = new Set(Object.keys(rigsState || {}).filter(n => n !== "rigs"));
    cmdApplyToRigs = new Set((Array.isArray(names) ? names : []).filter(name => rigNames.has(name)));
    updateCmdApplyToToggleLabel();
    updateCmdTargetCount();
}
function getCmdApplyToFromScript(scriptText) {
    const m = (scriptText || "").match(/^# APPLY_TO=(.*)$/m);
    if (!m) return [];
    return m[1].split(",").map(s => s.trim()).filter(Boolean);
}
function syncCmdRawAfterApplyToChange() {
    ["cmd-input", "cmd-history-textarea"].forEach((id) => {
        const rawEl = document.getElementById(id);
        if (!rawEl) return;
        if (id === "cmd-history-textarea" && !rawEl.value) return;
        let text = rawEl.value.replace(/^# APPLY_TO=.*\n?/m, "");
        if (cmdApplyToRigs.size > 0) {
            text = `# APPLY_TO=${Array.from(cmdApplyToRigs).join(",")}\n${text}`;
        }
        rawEl.value = text;
    });
}
function clearCmdApplyToSelection() {
    cmdApplyToRigs.clear();
    updateCmdApplyToToggleLabel();
    populateCmdApplyToWorkerList();
    updateCmdTargetCount();
    syncCmdRawAfterApplyToChange();
}
function selectAllCmdApplyTo() {
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs");
    cmdApplyToRigs = new Set(rigNames);
    updateCmdApplyToToggleLabel();
    populateCmdApplyToWorkerList();
    updateCmdTargetCount();
    syncCmdRawAfterApplyToChange();
}
function updateCmdTargetCount() {
    const count = cmdApplyToRigs.size > 0 ? cmdApplyToRigs.size : selectedRigs.size;
    const countEl = document.getElementById("cmd-target-count");
    if (countEl) countEl.textContent = count;
}
function openCmdModal() {
    applyCmdModalDefaultWidth();
    if (cmdModalRigOverride && cmdModalRigOverride.length) {
        cmdApplyToRigs = new Set(cmdModalRigOverride);
        cmdModalRigOverride = null;
        syncCmdRawAfterApplyToChange();
    } else {
        cmdApplyToRigs = new Set();
        syncCmdRawAfterApplyToChange();
    }
    updateCmdApplyToToggleLabel();
    updateCmdTargetCount();
    const input = document.getElementById("cmd-input");
    document.getElementById("cmd-modal")?.classList.remove("hidden");
    initCmdMainTabs();
    switchCmdMainTab("send");
    loadSavedCommands();
    input.focus();
}
function closeCmdModal() {
    document.getElementById("cmd-modal").classList.add("hidden");
    cmdActiveTab = "send";
    closeCmdApplyToDropdown();
    cmdModalRigOverride = null;
    cmdApplyToRigs = new Set();
    pendingSendLabel = null;
}
function initCmdMainTabs() {
    const tabBar = document.getElementById("cmd-main-tabs");
    if (!tabBar || tabBar.dataset.wired) return;
    tabBar.dataset.wired = "1";
    tabBar.querySelectorAll(".cmd-main-tab-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
            switchCmdMainTab(btn.dataset.tabPanel);
        });
    });
}
function switchCmdMainTab(tabName) {
    cmdActiveTab = tabName;
    document.getElementById("cmd-modal")?.classList.toggle("cmd-tab-output", tabName === "output");
    document.querySelectorAll("#cmd-main-tabs .cmd-main-tab-btn").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.tabPanel === tabName);
    });
    document.querySelectorAll("#cmd-modal .cmd-main-tab-panel").forEach((panel) => {
        panel.classList.toggle("hidden", panel.dataset.tabPanel !== tabName);
    });
    const status = document.getElementById("saved-cmd-status");
    if (status) status.textContent = "";
    if (tabName === "history") {
        initCmdHistoryHSizer();
        initCmdHistoryVSizer();
        restoreCmdHistorySizers();
        loadCmdHistory();
    }
}
function isLogsModuleVisible() {
    const modal = document.getElementById("logs-modal");
    return !!modal && !modal.classList.contains("hidden");
}
function getLogsTargetRig() {
    const sel = document.getElementById("logs-rig-select");
    return sel && sel.value ? sel.value : null;
}
function populateLogsRigSelect() {
    const sel = document.getElementById("logs-rig-select");
    if (!sel) return;
    const prevValue = sel.value;
    const rigNames = Object.keys(rigsState || {})
        .filter(name => name !== "rigs")
        .sort();
    sel.innerHTML = "";
    rigNames.forEach((name) => {
        const opt = document.createElement("option");
        opt.value = name;
        opt.textContent = name;
        sel.appendChild(opt);
    });
    if (selectedRigs && selectedRigs.size === 1) {
        const [only] = selectedRigs;
        if (rigNames.includes(only)) {
            sel.value = only;
            return;
        }
    }
    if (rigNames.includes(prevValue)) {
        sel.value = prevValue;
    }
}
function openWatchdogLogForRig(rig) {
    populateLogsRigSelect();
    const rigSel = document.getElementById("logs-rig-select");
    const typeSel = document.getElementById("logs-type-select");
    if (!rigSel || !Array.from(rigSel.options).some((o) => o.value === rig)) return;
    rigSel.value = rig;
    if (typeSel && Array.from(typeSel.options).some((o) => o.value === "watchdog.svclog")) typeSel.value = "watchdog.svclog";
    updateLogsLinesFieldVisibility();
    lastSyncedLogsRig = rig;
    document.getElementById("logs-modal")?.classList.remove("hidden");
    requestAnimationFrame(syncLogsFilterWidth);
    fetchLogs();
    if (document.getElementById("logs-auto-refresh-checkbox")?.checked) startLogsAutoRefresh();
}
function openLogsModal() {
    populateLogsRigSelect();
    const rig = getLogsTargetRig();
    if (!rig) {
        alert("No workers available to view logs for");
        return;
    }
    lastSyncedLogsRig = rig;
    document.getElementById("logs-modal")?.classList.remove("hidden");
    requestAnimationFrame(syncLogsFilterWidth);
    fetchLogs();
    if (document.getElementById("logs-auto-refresh-checkbox")?.checked) {
        startLogsAutoRefresh();
    }
}
function closeLogsModal() {
    document.getElementById("logs-modal")?.classList.add("hidden");
    stopLogsAutoRefresh();
    pendingLogsFetchRig = null;
}
function applyLogsFilter(preserveScroll) {
    const out = document.getElementById("logs-output");
    if (!out) return;
    const term = document.getElementById("logs-filter-input")?.value.trim() || "";
    let text = logsRawText;
    if (term) {
        const needle = term.toLowerCase();
        text = logsRawText
            .split("\n")
            .filter(line => line.toLowerCase().includes(needle))
            .join("\n");
    }
    const prevScrollTop = out.scrollTop;
    out.value = text || (term ? "(no matching lines)" : "(empty)");
    out.scrollTop = preserveScroll ? prevScrollTop : out.scrollHeight;
}
function syncLogsFilterWidth() {
    const input = document.getElementById("logs-filter-input");
    const toolbar = document.querySelector("#logs-modal .logs-toolbar");
    const upArrow = document.getElementById("btn-logs-interval-up");
    if (!input || !toolbar || !upArrow) return;
    const toolbarRect = toolbar.getBoundingClientRect();
    const upArrowRect = upArrow.getBoundingClientRect();
    if (!toolbarRect.width || !upArrowRect.width) return;
    const width = Math.round(upArrowRect.right - toolbarRect.left);
    if (width > 0) input.style.width = `${width}px`;
}
function fetchLogs() {
    const rig = getLogsTargetRig();
    const statusEl = document.getElementById("logs-status");
    if (!rig) {
        if (statusEl) statusEl.textContent = "Select a worker";
        return;
    }
    const type = document.getElementById("logs-type-select")?.value || "gpu.log";
    let lines = parseInt(document.getElementById("logs-lines-input")?.value, 10);
    if (!Number.isFinite(lines) || lines < 10) lines = 100;
    lines = Math.min(Math.max(lines, 10), 5000);
    const linesInput = document.getElementById("logs-lines-input");
    if (linesInput) linesInput.value = lines;
    pendingLogsFetchRig = rig;
    if (statusEl) statusEl.textContent = `Loading ${LOGS_TYPE_LABELS[type] || type}...`;
    const builder = LOGS_COMMAND_BUILDERS[type] || LOGS_COMMAND_BUILDERS["gpu.log"];
    fetch(`${API}/command`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ rigs: [rig], command: builder(lines) })
    }).catch(err => {
        console.error("Log fetch failed", err);
        if (statusEl) statusEl.textContent = "";
        alert("Failed to send request");
        pendingLogsFetchRig = null;
    });
}
function startLogsAutoRefresh() {
    stopLogsAutoRefresh();
    let secs = parseInt(document.getElementById("logs-interval-input")?.value, 10);
    if (!Number.isFinite(secs) || secs < 2) secs = 5;
    logsAutoRefreshTimer = setInterval(() => {
        if (!isLogsModuleVisible()) {
            stopLogsAutoRefresh();
            return;
        }
        fetchLogs();
    }, secs * 1000);
}
function stopLogsAutoRefresh() {
    if (logsAutoRefreshTimer) {
        clearInterval(logsAutoRefreshTimer);
        logsAutoRefreshTimer = null;
    }
}
function handleLogsAutoRefreshToggle() {
    const cb = document.getElementById("logs-auto-refresh-checkbox");
    if (cb?.checked) {
        startLogsAutoRefresh();
    } else {
        stopLogsAutoRefresh();
    }
}
function adjustLogsInterval(delta) {
    const input = document.getElementById("logs-interval-input");
    if (!input) return;
    const cur = parseInt(input.value, 10) || 5;
    const next = Math.max(2, Math.min(300, cur + delta));
    input.value = next;
    localStorage.setItem("rigcontrol_logs_interval", String(next));
    if (document.getElementById("logs-auto-refresh-checkbox")?.checked) {
        startLogsAutoRefresh();
    }
}
function updateLogsLinesFieldVisibility() {
    const type = document.getElementById("logs-type-select")?.value;
    const linesInput = document.getElementById("logs-lines-input");
    const linesField = linesInput?.closest(".logs-lines-field");
    const disable = LOGS_TYPES_WITHOUT_LINES.has(type);
    if (linesInput) linesInput.disabled = disable;
    if (linesField) linesField.classList.toggle("logs-lines-field-disabled", disable);
}
function restoreLogsPrefs() {
    const typeSel = document.getElementById("logs-type-select");
    const linesInput = document.getElementById("logs-lines-input");
    const intervalInput = document.getElementById("logs-interval-input");
    const autoCb = document.getElementById("logs-auto-refresh-checkbox");
    const savedType = localStorage.getItem("rigcontrol_logs_type");
    if (savedType && typeSel && Array.from(typeSel.options).some(o => o.value === savedType)) {
        typeSel.value = savedType;
    }
    const savedLines = localStorage.getItem("rigcontrol_logs_lines");
    if (savedLines && linesInput) linesInput.value = savedLines;
    const savedInterval = localStorage.getItem("rigcontrol_logs_interval");
    if (savedInterval && intervalInput) intervalInput.value = savedInterval;
    if (localStorage.getItem("rigcontrol_logs_auto") === "1" && autoCb) {
        autoCb.checked = true;
    }
    const filterInput = document.getElementById("logs-filter-input");
    const savedFilter = localStorage.getItem("rigcontrol_logs_filter");
    if (savedFilter && filterInput) filterInput.value = savedFilter;
    updateLogsLinesFieldVisibility();
}
function getSavedCommandName() {
    const el = document.getElementById("saved-cmd-name");
    if (!el) return "";
    return el.value
        .trim()
        .toLowerCase()
        .replace(/\s+/g, "-")
        .replace(/[^a-z0-9\-]/g, "");
}
async function loadSavedCommands() {
    try {
        const res = await fetch(`${API}/api/saved-commands`);
        if (!res.ok) {
            console.error("Failed to load saved commands");
            return;
        }
        savedCommands = await res.json();
        renderSavedCommandsList();
    } catch (e) {
        console.error("Error loading saved commands:", e);
    }
}
function renderSavedCommandsList() {
    const list = document.getElementById("saved-cmd-list");
    if (!list) return;
    list.innerHTML = "";
    selectedSavedCommandIds.clear();
    const sorted = [...savedCommands].sort((a, b) =>
        naturalCompare(a.CommandId, b.CommandId)
    );
    for (const c of sorted) {
        const row = document.createElement("div");
        row.className = "fs-item";
        row.dataset.id = c.CommandId;
        row.dataset.value = c.Value || "";
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.className = "statuslog-item-checkbox";
        checkbox.addEventListener("click", (ev) => ev.stopPropagation());
        checkbox.addEventListener("change", () => {
            if (checkbox.checked) selectedSavedCommandIds.add(c.CommandId);
            else selectedSavedCommandIds.delete(c.CommandId);
            updateSavedCmdSelectAllState();
        });
        const applyToWorkers = getCmdApplyToFromScript(c.Value || "");
        const applyToDisplay = applyToWorkers.length > 0 ? applyToWorkers.join(", ") : "Workers";
        const grid = document.createElement("div");
        grid.className = "fs-item-grid";
        const nameCol = document.createElement("span");
        nameCol.className = "fs-item-col fs-item-col-name";
        nameCol.textContent = c.CommandId;
        const applyToCol = document.createElement("span");
        applyToCol.className = "fs-item-col fs-item-col-applyto";
        applyToCol.title = applyToDisplay;
        applyToCol.textContent = applyToDisplay;
        grid.appendChild(nameCol);
        grid.appendChild(applyToCol);
        row.appendChild(checkbox);
        row.appendChild(grid);
        row.addEventListener("click", () => {
            document
                .querySelectorAll("#saved-cmd-list .fs-item.selected")
                .forEach(e => e.classList.remove("selected"));
            row.classList.add("selected");
            selectedSavedCommandId = c.CommandId;
            document.getElementById("saved-cmd-name").value = c.CommandId;
            document.getElementById("cmd-input").value = c.Value || "";
            setCmdApplyToRigs(getCmdApplyToFromScript(c.Value || ""));
            const status = document.getElementById("saved-cmd-status");
            if (status) status.textContent = `Loaded "${c.CommandId}"`;
        });
        list.appendChild(row);
    }
    filterSavedCommandsList();
    updateSavedCmdSelectAllState();
}
function updateSavedCmdSelectAllState() {
    const selectAll = document.getElementById("saved-cmd-select-all");
    if (!selectAll) return;
    const rows = document.querySelectorAll("#saved-cmd-list .fs-item");
    const total = rows.length;
    const checkedCount = selectedSavedCommandIds.size;
    selectAll.checked = total > 0 && checkedCount === total;
    selectAll.indeterminate = checkedCount > 0 && checkedCount < total;
}
function toggleAllSavedCommands(checked) {
    const rows = document.querySelectorAll("#saved-cmd-list .fs-item");
    rows.forEach(row => {
        const id = row.dataset.id;
        const checkbox = row.querySelector('input[type="checkbox"]');
        if (checkbox) checkbox.checked = checked;
        if (checked) selectedSavedCommandIds.add(id);
        else selectedSavedCommandIds.delete(id);
    });
    updateSavedCmdSelectAllState();
}
function filterSavedCommandsList() {
    const query = (document.getElementById("saved-cmd-search")?.value || "").trim().toLowerCase();
    document.querySelectorAll("#saved-cmd-list .fs-item").forEach(item => {
        const match = !query || item.textContent.toLowerCase().includes(query);
        item.style.display = match ? "" : "none";
    });
}
function collectSavedCommandEntries() {
    const raw = getActiveCmdText();
    if (!raw) {
        alert("Cannot save an empty command! Enter a command above first.");
        throw new Error("Empty saved command");
    }
    return [
        { key: "RAW_COMMAND", gpu: 0, value: withCurrentCmdApplyTo(raw) }
    ];
}
async function saveSavedCommand(commandId, entries) {
    if (!commandId) {
        throw new Error("Command name is required");
    }
    if (!Array.isArray(entries) || entries.length === 0) {
        throw new Error("Saved command has no entries to save");
    }
    const res = await fetch(
        `${API}/api/saved-commands/${encodeURIComponent(commandId)}`,
        {
            method: "PUT",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ entries })
        }
    );
    if (!res.ok) {
        const errorData = await res.json().catch(() => ({}));
        const errorMsg = errorData.detail || errorData.message || "Failed to save command";
        throw new Error(errorMsg);
    }
    return await res.json();
}
async function saveSavedCommandFromDialog() {
    const commandId = getSavedCommandName();
    try {
        const entries = collectSavedCommandEntries();
        await saveSavedCommand(commandId, entries);
        loadSavedCommands();
        const status = document.getElementById("saved-cmd-status");
        if (status) status.textContent = `Saved "${commandId}"`;
    } catch (err) {
        alert(`Error saving command: ${err.message}`);
    }
}
async function deleteSavedCommandSelected() {
    if (selectedSavedCommandIds.size > 0) {
        const ids = [...selectedSavedCommandIds];
        if (!confirm(`Delete ${ids.length} saved command${ids.length !== 1 ? "s" : ""}?\n\n${ids.join(", ")}`)) {
            return;
        }
        const failed = [];
        for (const id of ids) {
            try {
                const res = await fetch(`${API}/api/saved-commands/${encodeURIComponent(id)}`, { method: "DELETE" });
                if (!res.ok) failed.push(id);
            } catch (err) {
                failed.push(id);
            }
        }
        selectedSavedCommandIds.clear();
        if (selectedSavedCommandId && ids.includes(selectedSavedCommandId)) {
            selectedSavedCommandId = null;
        }
        loadSavedCommands();
        const status = document.getElementById("saved-cmd-status");
        if (status) status.textContent = `Deleted ${ids.length - failed.length} saved command${ids.length !== 1 ? "s" : ""}`;
        if (failed.length > 0) {
            alert(`Deleted ${ids.length - failed.length} of ${ids.length}. Failed: ${failed.join(", ")}`);
        }
        return;
    }
    if (!selectedSavedCommandId) {
        alert("No saved command selected");
        return;
    }
    if (!confirm(`Delete saved command "${selectedSavedCommandId}"?`)) {
        return;
    }
    try {
        const res = await fetch(
            `${API}/api/saved-commands/${encodeURIComponent(selectedSavedCommandId)}`,
            { method: "DELETE" }
        );
        if (!res.ok) throw new Error("Delete failed");
        loadSavedCommands();
        const status = document.getElementById("saved-cmd-status");
        if (status) status.textContent = "Saved command deleted";
    } catch (err) {
        alert(`Error deleting command: ${err.message}`);
    } finally {
        selectedSavedCommandId = null;
    }
}
async function loadCmdHistory() {
    try {
        const res = await fetch(`${API}/api/cmd-history`);
        if (!res.ok) {
            console.error("Failed to load command history");
            return;
        }
        cmdHistoryEntries = await res.json();
        renderCmdHistoryList();
    } catch (e) {
        console.error("Error loading command history:", e);
    }
}
function renderCmdHistoryList() {
    const list = document.getElementById("cmd-history-list");
    if (!list) return;
    list.innerHTML = "";
    selectedCmdHistoryIds.clear();
    for (const item of cmdHistoryEntries) {
        const row = document.createElement("div");
        row.className = "fs-item";
        row.dataset.id = item.id;
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.className = "statuslog-item-checkbox";
        checkbox.addEventListener("click", (ev) => ev.stopPropagation());
        checkbox.addEventListener("change", () => {
            if (checkbox.checked) selectedCmdHistoryIds.add(String(item.id));
            else selectedCmdHistoryIds.delete(String(item.id));
            updateCmdHistorySelectAllState();
        });
        const textWrap = document.createElement("div");
        textWrap.className = "statuslog-item-text";
        const titleEl = document.createElement("div");
        titleEl.className = "statuslog-item-title";
        const applyToWorkers = getCmdApplyToFromScript(item.command || "");
        const displayCommand = (item.command || "").replace(/^# APPLY_TO=.*\n?/m, "");
        const firstLine = displayCommand.split("\n")[0];
        titleEl.textContent = firstLine.length > 80 ? `${firstLine.slice(0, 80)}...` : firstLine;
        const timeEl = document.createElement("div");
        timeEl.className = "statuslog-item-time";
        timeEl.textContent = item.created_at ? statsTimestampToLocalLabel(item.created_at) : "";
        textWrap.appendChild(titleEl);
        textWrap.appendChild(timeEl);
        const grid = document.createElement("div");
        grid.className = "fs-item-grid";
        const nameCol = document.createElement("div");
        nameCol.className = "fs-item-col fs-item-col-name";
        nameCol.appendChild(textWrap);
        const applyToDisplay = applyToWorkers.length > 0 ? applyToWorkers.join(", ") : "Workers";
        const applyToCol = document.createElement("span");
        applyToCol.className = "fs-item-col fs-item-col-applyto";
        applyToCol.title = applyToDisplay;
        applyToCol.textContent = applyToDisplay;
        grid.appendChild(nameCol);
        grid.appendChild(applyToCol);
        row.appendChild(checkbox);
        row.appendChild(grid);
        row.addEventListener("click", () => selectCmdHistoryEntry(item.id));
        list.appendChild(row);
    }
    filterCmdHistoryList();
    updateCmdHistorySelectAllState();
}
function updateCmdHistorySelectAllState() {
    const selectAll = document.getElementById("cmd-history-select-all");
    if (!selectAll) return;
    const rows = document.querySelectorAll("#cmd-history-list .fs-item");
    const total = rows.length;
    const checkedCount = selectedCmdHistoryIds.size;
    selectAll.checked = total > 0 && checkedCount === total;
    selectAll.indeterminate = checkedCount > 0 && checkedCount < total;
}
function toggleAllCmdHistoryEntries(checked) {
    const rows = document.querySelectorAll("#cmd-history-list .fs-item");
    rows.forEach(row => {
        const id = row.dataset.id;
        const checkbox = row.querySelector('input[type="checkbox"]');
        if (checkbox) checkbox.checked = checked;
        if (checked) selectedCmdHistoryIds.add(String(id));
        else selectedCmdHistoryIds.delete(String(id));
    });
    updateCmdHistorySelectAllState();
}
function filterCmdHistoryList() {
    const query = (document.getElementById("saved-cmd-search")?.value || "").trim().toLowerCase();
    document.querySelectorAll("#cmd-history-list .fs-item").forEach(item => {
        const match = !query || item.textContent.toLowerCase().includes(query);
        item.style.display = match ? "" : "none";
    });
}
function selectCmdHistoryEntry(id) {
    document
        .querySelectorAll("#cmd-history-list .fs-item.selected")
        .forEach(e => e.classList.remove("selected"));
    const row = document.querySelector(`#cmd-history-list .fs-item[data-id="${id}"]`);
    if (row) {
        row.classList.add("selected");
        row.scrollIntoView({ block: "nearest" });
    }
    selectedCmdHistoryEntryId = String(id);
    const entry = cmdHistoryEntries.find(e => String(e.id) === String(id));
    const textarea = document.getElementById("cmd-history-textarea");
    if (textarea) textarea.value = entry ? (entry.command || "") : "";
    const nameInput = document.getElementById("saved-cmd-name");
    if (nameInput) nameInput.value = "";
    setCmdApplyToRigs(entry ? getCmdApplyToFromScript(entry.command || "") : []);
    const status = document.getElementById("saved-cmd-status");
    if (status) status.textContent = entry ? `Loaded history entry from ${statsTimestampToLocalLabel(entry.created_at)}` : "";
}
async function deleteCmdHistoryEntriesByIds(ids) {
    if (!ids || ids.length === 0) {
        alert("No history entries selected");
        return;
    }
    if (!confirm(`Delete ${ids.length} history ${ids.length === 1 ? "entry" : "entries"}? This cannot be undone.`)) {
        return;
    }
    const status = document.getElementById("saved-cmd-status");
    if (status) status.textContent = "Deleting...";
    try {
        const res = await fetch(`${API}/api/cmd-history?ids=${ids.join(",")}`, { method: "DELETE" });
        if (!res.ok) {
            if (status) status.textContent = "";
            alert("Failed to delete history entries");
            return;
        }
        selectedCmdHistoryEntryId = null;
        const textarea = document.getElementById("cmd-history-textarea");
        if (textarea) textarea.value = "";
        await loadCmdHistory();
        if (status) status.textContent = "Deleted";
    } catch (e) {
        console.error("Error deleting command history entries:", e);
        if (status) status.textContent = "";
        alert("Failed to delete history entries");
    }
}
async function deleteSelectedCmdHistoryEntries() {
    const ids = [...selectedCmdHistoryIds];
    await deleteCmdHistoryEntriesByIds(ids);
}
async function clearAllCmdHistoryWithConfirm() {
    const total = cmdHistoryEntries.length;
    if (total === 0) {
        const status = document.getElementById("saved-cmd-status");
        if (status) status.textContent = "History is already empty";
        return;
    }
    if (!confirm(`Delete all ${total} command history ${total === 1 ? "entry" : "entries"}? This cannot be undone.`)) {
        return;
    }
    const status = document.getElementById("saved-cmd-status");
    if (status) status.textContent = "Clearing...";
    try {
        const res = await fetch(`${API}/api/cmd-history?clear_all=true`, { method: "DELETE" });
        if (!res.ok) {
            if (status) status.textContent = "";
            alert("Failed to clear command history");
            return;
        }
        selectedCmdHistoryEntryId = null;
        const textarea = document.getElementById("cmd-history-textarea");
        if (textarea) textarea.value = "";
        await loadCmdHistory();
        if (status) status.textContent = "History cleared";
    } catch (e) {
        console.error("Error clearing command history:", e);
        if (status) status.textContent = "";
        alert("Failed to clear command history");
    }
}
function initRefreshTimer() {
    setupRefreshTimerEventListeners();
    updateRefreshTimerUI();
    console.log(`Refresh timer initialized with interval: ${currentInterval}s`);
}
function setupRefreshTimerEventListeners() {
    document.getElementById("btn-color-scheme")?.addEventListener("click", openColorSchemeModal);
    document.getElementById("btn-close-color-scheme")?.addEventListener("click", closeColorSchemeModal);
    document.getElementById("btn-color-scheme-close-x")?.addEventListener("click", closeColorSchemeModal);
    document.getElementById("btn-refresh-now")?.addEventListener("click", triggerManualRefresh);
    document.getElementById("btn-refresh-save")?.addEventListener("click", applyServerSettings);
    document.getElementById("btn-clear-pending-cmds")?.addEventListener("click", clearPendingCmds);
    document.getElementById("btn-apply-stats-settings")?.addEventListener("click", applyStatsSettingsToSelectedRigs);
    document.getElementById("btn-stats-apply-to-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleStatsApplyToDropdown();
    });
    document.getElementById("stats-apply-to-workers-option")?.addEventListener("click", () => {
        statsApplyToRigs.clear();
        updateStatsApplyToToggleLabel();
        closeStatsApplyToDropdown();
        updateStatsSettingsTargetCount();
    });
    document.getElementById("stats-apply-to-select-all-btn")?.addEventListener("click", () => {
        selectAllStatsApplyTo();
    });
    document.getElementById("stats-apply-to-clear-btn")?.addEventListener("click", () => {
        clearStatsApplyToSelection();
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("stats-apply-to-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeStatsApplyToDropdown();
        }
    });
    document.getElementById("refresh-interval")?.addEventListener("input", validateRefreshInterval);
    document.getElementById("offline-ping-interval")?.addEventListener("input", validateOfflineInterval);
    document.getElementById("offline-threshold")?.addEventListener("input", validateOfflineThreshold);
    document.getElementById("email-enabled")?.addEventListener("change", toggleEmailNotifications);
    document.getElementById("sms-primary-enabled")?.addEventListener("change", togglePrimarySMS);
    document.getElementById("sms-secondary-enabled")?.addEventListener("change", toggleSecondarySMS);
    document.getElementById("docker-email-enabled")?.addEventListener("change", () => {
        console.log(`Docker state change email ${document.getElementById("docker-email-enabled").checked ? "enabled" : "disabled"}`);
    });
    document.getElementById("docker-sms-primary-enabled")?.addEventListener("change", () => {
        console.log(`Docker state change primary SMS ${document.getElementById("docker-sms-primary-enabled").checked ? "enabled" : "disabled"}`);
    });
    document.getElementById("docker-sms-secondary-enabled")?.addEventListener("change", () => {
        console.log(`Docker state change secondary SMS ${document.getElementById("docker-sms-secondary-enabled").checked ? "enabled" : "disabled"}`);
    });
    document.getElementById("sms-primary-number")?.addEventListener("input", validatePhoneNumber);
    document.getElementById("sms-secondary-number")?.addEventListener("input", validatePhoneNumber);
    document.getElementById("btn-offline-ping-now")?.addEventListener("click", triggerOfflinePing);
    document.getElementById("btn-test-notification")?.addEventListener("click", sendTestNotification);
    document.getElementById("refresh-interval")?.addEventListener("keydown", (e) => {
        if (e.key === "Enter") {
            applyServerSettings();
        }
    });
}
function loadSettingsFromServer() {
    fetch(`${API}/api/notification-settings`)
        .then(response => {
            if (!response.ok) {
                throw new Error('Failed to load settings');
            }
            return response.json();
        })
        .then(settings => {
            console.log("Settings loaded from server:", settings);
            updateUIFromServerSettings(settings);
            console.log("Notification settings loaded from server successfully");
        })
        .catch(error => {
            console.error("Failed to load settings from server:", error);
            console.log("Will use default UI state");
        });
}
function validateRefreshInterval() {
    const input = document.getElementById("refresh-interval");
    if (!input) return;
    const seconds = parseInt(input.value, 10);
    if (isNaN(seconds)) {
        input.style.borderColor = "var(--text-error)";
    } else if (seconds < 1 || seconds > 3600) {
        input.style.borderColor = "var(--text-warn)";
    } else {
        input.style.borderColor = "#333";
    }
}
function validateOfflineInterval() {
    const input = document.getElementById("offline-ping-interval");
    if (!input) return;
    const seconds = parseInt(input.value, 10);
    if (isNaN(seconds)) {
        input.style.borderColor = "var(--text-error)";
    } else if (seconds < 10 || seconds > 86400) {
        input.style.borderColor = "var(--text-warn)";
    } else {
        input.style.borderColor = "#333";
    }
}
function validateOfflineThreshold() {
    const input = document.getElementById("offline-threshold");
    if (!input) return;
    const seconds = parseInt(input.value, 10);
    if (isNaN(seconds)) {
        input.style.borderColor = "var(--text-error)";
    } else if (seconds < 30 || seconds > 86400) {
        input.style.borderColor = "var(--text-warn)";
    } else {
        input.style.borderColor = "#333";
    }
}
function validatePhoneNumber(event) {
    const input = event.target;
    const phoneNumber = input.value.trim();
    const phoneRegex = /^\+?[1-9]\d{1,14}$/;
    if (phoneNumber === "") {
        input.style.borderColor = "#333";
    } else if (!phoneRegex.test(phoneNumber)) {
        input.style.borderColor = "var(--text-error)";
    } else {
        input.style.borderColor = "var(--text-ok)";
    }
}
function initColorSchemeCollapseToggle() {
    const btn = document.getElementById("btn-color-scheme-collapse");
    const modal = document.getElementById("color-scheme-modal");
    if (!btn || !modal || btn.dataset.wired) return;
    btn.dataset.wired = "1";
    btn.addEventListener("click", () => {
        const collapsed = modal.classList.toggle("row-collapsed");
        btn.classList.toggle("active", collapsed);
        setCollapseButtonState(btn, collapsed);
    });
}
function initViewTabs() {
    const tabBar = document.getElementById("view-tabs");
    if (!tabBar || tabBar.dataset.wired) return;
    tabBar.dataset.wired = "1";
    tabBar.querySelectorAll(".view-tab").forEach((tab) => {
        tab.addEventListener("click", () => {
            if (tab.dataset.tabPanel === "stats") {
                openStatsModal();
            } else if (tab.dataset.tabPanel === "settings") {
                openRefreshModal();
            } else if (tab.dataset.tabPanel === "statuslog") {
                openStatusLogModal();
            } else if (tab.dataset.tabPanel === "wallets") {
                openWalletsModal();
            } else if (tab.dataset.tabPanel === "flightsheets") {
                openFlightsheetsModal();
            } else if (tab.dataset.tabPanel === "scheduler") {
                openSchedulerModal();
            } else if (tab.dataset.tabPanel === "overclocking") {
                openOverclocksModal();
            } else if (tab.dataset.tabPanel === "watchdog") {
                alert("warning still in development !\n\ntesting octaspace container miners (idle jobs) email notify only\n\nwd pauses when container no longer exists / rental starts");
                openWdConfigModal();
            } else {
                switchViewTab(tab.dataset.tabPanel);
            }
        });
    });
}
function switchViewTab(tabName) {
    if (viewOnlyMode && viewOnlyTabDisabled(tabName)) tabName = "workers";
    if (workerDetailRig && tabName !== "workers") closeWorkerDetail("workers");
    const wdPrevTab = document.querySelector(".view-tab.active")?.dataset.tabPanel;
    if ((tabName === "gpus" || tabName === "cpus") && wdPrevTab !== tabName && selectedRigs.size > 0) {
        selectedRigs.clear();
        scheduleRender();
    }
    if (wdPrevTab && wdPrevTab !== tabName && RIG_FILTER_KINDS.some((k) => rigTypeFilters[k].size)) {
        RIG_FILTER_KINDS.forEach((k) => rigTypeFilters[k].clear());
        rebuildTypeFilterMenus();
        scheduleRender();
    }
    document.querySelectorAll(".view-tab").forEach((tab) => {
        tab.classList.toggle("active", tab.dataset.tabPanel === tabName);
    });
    document.querySelectorAll(".view-tab-panel").forEach((panel) => {
        panel.classList.toggle("hidden", panel.dataset.tabPanel !== tabName);
    });
    syncMinerViewVisibility();
    updateGpuResetButton();
    const wdBar = document.getElementById("action-bar");
    if (wdBar && ["workers", "gpus", "cpus"].includes(tabName)) {
        const wdPanel = document.querySelector(`.view-tab-panel[data-tab-panel="${tabName}"]`);
        if (wdPanel && wdBar.parentElement !== wdPanel) {
            wdPanel.insertBefore(wdBar, wdPanel.firstChild);
            const fb = document.getElementById("filter-bar");
            if (fb) wdBar.after(fb);
        }
        syncFilterBarAlign();
    }
    if (tabName === "workers") {
        autoSizeRigColumns();
    }
    if (tabName === "gpus") renderGpusTab();
    if (tabName === "cpus") renderCpusTab();
    applyActiveTabDefaultWidth(true);
}
let lastDefaultWidthAt = 0;
function applyActiveTabDefaultWidth(force) {
    const now = Date.now();
    if (!force && now - lastDefaultWidthAt < 2000) return;
    lastDefaultWidthAt = now;
    const run = () => {
        const panel = document.querySelector(".view-tab-panel:not(.hidden)");
        if (panel && panel.id) applyDefaultTabWidth(panel.id);
    };
    if (force) run(); else requestAnimationFrame(() => requestAnimationFrame(run));
}
function initWdconfigMainTabs() {
    const tabBar = document.getElementById("wdconfig-main-tabs");
    if (!tabBar || tabBar.dataset.wired) return;
    tabBar.dataset.wired = "1";
    tabBar.querySelectorAll(".wdconfig-main-tab-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
            switchWdconfigMainTab(btn.dataset.tabPanel);
        });
    });
}
function switchWdconfigMainTab(tabName) {
    document.querySelectorAll("#wdconfig-main-tabs .wdconfig-main-tab-btn").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.tabPanel === tabName);
    });
    document.querySelectorAll("#wdconfig-modal .wdconfig-main-tab-panel").forEach((panel) => {
        panel.classList.toggle("hidden", panel.dataset.tabPanel !== tabName);
    });
}
function initSettingsMainTabs() {
    const tabBar = document.getElementById("settings-main-tabs");
    if (!tabBar || tabBar.dataset.wired) return;
    tabBar.dataset.wired = "1";
    tabBar.querySelectorAll(".settings-main-tab-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
            switchSettingsMainTab(btn.dataset.tabPanel);
        });
    });
    document.querySelectorAll("#settings-server-subtabs .settings-main-tab-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
            switchSettingsMainTab(btn.dataset.tabPanel);
        });
    });
}
const DOCS_RAW_BASE = "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/";
const DOCS_GH_BASE = "https://github.com/greenfirn/RigControl-public/blob/main/";
var docsCache = {};
var docsState = { path: "", anchor: "", history: [], loaded: false };
function docsEsc(t) {
    return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}
function docsSlug(t) {
    return String(t).toLowerCase().replace(/[^\p{L}\p{N}_\- ]/gu, "").replace(/ /g, "-");
}
function docsResolve(href, baseDir) {
    const raw = String(href || "").replace(/&amp;/g, "&").trim();
    const own = raw.match(/^https:\/\/github\.com\/greenfirn\/RigControl-public(?:\/(?:blob|tree)\/main(?:\/([^#]*))?)?(#.*)?$/i);
    if (own) {
        let rp = (own[1] || "").replace(/\/$/, "");
        const an = (own[2] || "").slice(1);
        if (!rp) rp = "README.md";
        else if (!/\.[a-z0-9]+$/i.test(rp)) rp += "/README.md";
        return { type: "repo", path: rp, anchor: an };
    }
    if (/^(https?:|mailto:)/i.test(raw)) return { type: "ext", url: raw };
    if (/^[a-z][a-z0-9+.-]*:/i.test(raw)) return { type: "bad" };
    if (raw.startsWith("#")) return { type: "anchor", anchor: raw.slice(1) };
    const hashAt = raw.indexOf("#");
    const pathPart = hashAt >= 0 ? raw.slice(0, hashAt) : raw;
    const anchor = hashAt >= 0 ? raw.slice(hashAt + 1) : "";
    const parts = (pathPart.startsWith("/") ? pathPart.slice(1) : (baseDir ? baseDir + "/" : "") + pathPart).split("/");
    const out = [];
    for (const part of parts) {
        if (part === "" || part === ".") continue;
        if (part === "..") out.pop(); else out.push(part);
    }
    return { type: "repo", path: out.join("/"), anchor };
}
function docsInline(text, baseDir) {
    const codes = [];
    let t = String(text).replace(/(`+)([\s\S]*?[^`])\1(?!`)/g, (m, q, c) => {
        codes.push("<code>" + docsEsc(c.trim()) + "</code>");
        return "\u0000" + (codes.length - 1) + "\u0000";
    });
    t = docsEsc(t);
    t = t.replace(/!\[([^\]]*)\]\(([^)\s]+)(?:\s+&quot;[^)]*&quot;)?\)/g, (m, alt, src) => {
        const r = docsResolve(src, baseDir);
        const url = r.type === "repo" ? DOCS_RAW_BASE + r.path : "";
        return url ? `<img src="${docsEsc(url)}" alt="${alt}" class="docs-md-img">` : alt;
    });
    t = t.replace(/\[([^\]]+)\]\(([^)\s]+)(?:\s+&quot;[^)]*&quot;)?\)/g, (m, label, href) => {
        const r = docsResolve(href, baseDir);
        if (r.type === "ext") return `<a href="${docsEsc(r.url)}" target="_blank" rel="noopener noreferrer">${label}</a>`;
        if (r.type === "anchor") return `<a href="#" data-docs-path="" data-docs-anchor="${docsEsc(r.anchor)}">${label}</a>`;
        if (r.type === "repo") {
            if (/\.md$/i.test(r.path)) return `<a href="#" data-docs-path="${docsEsc(r.path)}" data-docs-anchor="${docsEsc(r.anchor)}">${label}</a>`;
            return `<a href="${docsEsc(DOCS_GH_BASE + r.path + (r.anchor ? "#" + r.anchor : ""))}" target="_blank" rel="noopener noreferrer">${label}</a>`;
        }
        return label;
    });
    t = t.replace(/(^|[\s(])(https?:\/\/[^\s<)]+)/g, (m, pre, url) => {
        const r = docsResolve(url, "");
        if (r.type === "ext") return `${pre}<a href="${url}" target="_blank" rel="noopener noreferrer">${url}</a>`;
        if (r.type !== "repo") return m;
        if (/\.md$/i.test(r.path)) return `${pre}<a href="#" data-docs-path="${docsEsc(r.path)}" data-docs-anchor="${docsEsc(r.anchor)}">${url}</a>`;
        return `${pre}<a href="${docsEsc(DOCS_GH_BASE + r.path)}" target="_blank" rel="noopener noreferrer">${url}</a>`;
    });
    t = t.replace(/\*\*([^*\s][^*]*?)\*\*/g, "<strong>$1</strong>");
    t = t.replace(/(^|[\s(])\*([^*\s][^*]*?)\*(?=[\s).,:;!?]|$)/g, "$1<em>$2</em>");
    t = t.replace(/ {2,}$/, "<br>");
    return t.replace(/\u0000(\d+)\u0000/g, (m, i) => codes[Number(i)]);
}
function docsPlain(text) {
    return String(text).replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/[`*]/g, "").trim();
}
function docsBlocks(lines, baseDir, slugs) {
    const out = [];
    let i = 0;
    const isBlank = (l) => /^\s*$/.test(l);
    const listRe = /^(\s*)([*+-]|\d+[.)])\s+(.*)$/;
    const fenceRe = /^\s*(`{3,}|~{3,})\s*(\S*)\s*$/;
    const isTableSep = (l) => /^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$/.test(l) && l.includes("-");
    const cells = (l) => l.trim().replace(/^\|/, "").replace(/\|$/, "").split(/(?<!\\)\|/).map((c) => c.trim().replace(/\\\|/g, "|"));
    while (i < lines.length) {
        const line = lines[i];
        if (isBlank(line)) { i++; continue; }
        let m = line.match(fenceRe);
        if (m) {
            const fence = m[1];
            const body = [];
            i++;
            while (i < lines.length && !(lines[i].trim().startsWith(fence[0].repeat(fence.length)) && /^\s*[`~]+\s*$/.test(lines[i]))) { body.push(lines[i]); i++; }
            i++;
            const code = body.join("\n");
            out.push(`<div class="docs-code-wrap"><pre class="docs-code"><code>${docsEsc(code)}</code></pre><button type="button" class="fs-copy-json-btn docs-copy-btn" title="Copy to the clipboard">&#128203;</button></div>`);
            continue;
        }
        m = line.match(/^(#{1,6})\s+(.*?)\s*#*\s*$/);
        if (m) {
            const level = m[1].length;
            let slug = docsSlug(docsPlain(m[2]));
            if (slugs[slug] !== undefined) { slugs[slug]++; slug = slug + "-" + slugs[slug]; } else { slugs[slug] = 0; }
            out.push(`<h${level} id="docs-h-${docsEsc(slug)}">${docsInline(m[2], baseDir)}</h${level}>`);
            i++;
            continue;
        }
        if (/^\s{0,3}([-*_])(\s*\1){2,}\s*$/.test(line)) { out.push("<hr>"); i++; continue; }
        if (line.includes("|") && i + 1 < lines.length && isTableSep(lines[i + 1])) {
            const head = cells(line);
            i += 2;
            const rows = [];
            while (i < lines.length && !isBlank(lines[i]) && lines[i].includes("|")) { rows.push(cells(lines[i])); i++; }
            out.push("<table class=\"docs-table\"><thead><tr>" + head.map((c) => `<th>${docsInline(c, baseDir)}</th>`).join("") + "</tr></thead><tbody>"
                + rows.map((r) => "<tr>" + r.map((c) => `<td>${docsInline(c, baseDir)}</td>`).join("") + "</tr>").join("") + "</tbody></table>");
            continue;
        }
        if (/^\s*>/.test(line)) {
            const body = [];
            while (i < lines.length && /^\s*>/.test(lines[i])) { body.push(lines[i].replace(/^\s*>\s?/, "")); i++; }
            out.push("<blockquote>" + docsBlocks(body, baseDir, slugs) + "</blockquote>");
            continue;
        }
        m = line.match(listRe);
        if (m) {
            const baseIndent = m[1].length;
            const ordered = /\d/.test(m[2]);
            const items = [];
            while (i < lines.length) {
                const lm = lines[i].match(listRe);
                if (!lm || lm[1].length !== baseIndent || /\d/.test(lm[2]) !== ordered) break;
                const contentIndent = lm[1].length + lm[2].length + 1;
                const body = [lm[3]];
                i++;
                while (i < lines.length) {
                    const l = lines[i];
                    if (isBlank(l)) {
                        let j = i;
                        while (j < lines.length && isBlank(lines[j])) j++;
                        if (j < lines.length && lines[j].match(/^\s*/)[0].length > baseIndent) { for (; i < j; i++) body.push(""); continue; }
                        break;
                    }
                    const ind = l.match(/^\s*/)[0].length;
                    if (ind > baseIndent) { body.push(l.slice(Math.min(ind, contentIndent))); i++; continue; }
                    if (ind <= baseIndent && (listRe.test(l) || fenceRe.test(l) || /^#{1,6}\s/.test(l) || /^\s*>/.test(l))) break;
                    if (!isBlank(body[body.length - 1])) { body.push(l.trim()); i++; continue; }
                    break;
                }
                items.push("<li>" + docsBlocks(body, baseDir, slugs) + "</li>");
                while (i < lines.length && isBlank(lines[i]) && i + 1 < lines.length && lines[i + 1].match(listRe) && lines[i + 1].match(listRe)[1].length === baseIndent) i++;
            }
            const tag = ordered ? "ol" : "ul";
            const start = ordered && parseInt(m[2], 10) !== 1 ? ` start="${parseInt(m[2], 10)}"` : "";
            out.push(`<${tag}${start}>${items.join("")}</${tag}>`);
            continue;
        }
        const para = [];
        while (i < lines.length && !isBlank(lines[i]) && !fenceRe.test(lines[i]) && !/^#{1,6}\s/.test(lines[i]) && !/^\s*>/.test(lines[i]) && !(lines[i].match(listRe) && para.length)
            && !(lines[i].includes("|") && i + 1 < lines.length && isTableSep(lines[i + 1]) && para.length)) {
            para.push(lines[i]);
            i++;
        }
        if (!para.length) { para.push(lines[i]); i++; }
        out.push("<p>" + docsInline(para.join("\n").replace(/ {2,}\n/g, "  \n").split("\n").map((x, k, a) => k < a.length - 1 && / {2,}$/.test(x) ? x.replace(/ {2,}$/, "\u0001") : x).join(" ").replace(/\u0001/g, "<br>"), baseDir) + "</p>");
    }
    return out.join("");
}
function docsRenderMarkdown(md, path) {
    const baseDir = path.includes("/") ? path.slice(0, path.lastIndexOf("/")) : "";
    let src = String(md).replace(/\r\n?/g, "\n").replace(/<!--[\s\S]*?-->/g, "");
    src = src.replace(/<img\b[^>]*\bsrc="([^"]+)"[^>]*>/gi, "![]($1)").replace(/<br\s*\/?>/gi, " ");
    src = src.split("\n").filter((l) => !/^\s*<\/?(p|div|details|summary|center|a|picture|source|h[1-6])\b[^>]*>\s*$/i.test(l));
    return docsBlocks(src, baseDir, {});
}
function docsSetStatus(text) {
    const el = document.getElementById("docs-viewer-status");
    if (el) el.textContent = text;
}
function docsScrollToAnchor(anchor) {
    const viewer = document.getElementById("docs-viewer");
    if (!viewer) return;
    if (!anchor) { viewer.scrollTop = 0; return; }
    const target = viewer.querySelector(`[id="docs-h-${CSS.escape(anchor).replace(/\\/g, "")}"]`) || Array.from(viewer.querySelectorAll("[id^='docs-h-']")).find((e) => e.id === "docs-h-" + anchor.toLowerCase());
    if (target) viewer.scrollTop = target.offsetTop - viewer.offsetTop;
}
async function docsOpen(path, anchor, opts) {
    const viewer = document.getElementById("docs-viewer");
    if (!viewer) return;
    path = path || docsState.path;
    anchor = anchor || "";
    const o = opts || {};
    if (!/^[A-Za-z0-9_.\-\/ ]+\.md$/.test(path) || path.split("/").includes("..")) {
        docsSetStatus("Only .md pages of the RigControl repo can be opened here");
        return;
    }
    if (!o.noHistory && docsState.path && (docsState.path !== path || docsState.anchor !== anchor)) {
        docsState.history.push({ path: docsState.path, anchor: docsState.anchor });
        if (docsState.history.length > 30) docsState.history.shift();
    }
    const samePage = docsState.path === path && !o.force && viewer.dataset.path === path;
    docsState.path = path;
    docsState.anchor = anchor;
    docsSyncControls();
    if (samePage) { docsScrollToAnchor(anchor); return; }
    docsSetStatus("Loading from GitHub...");
    try {
        if (o.force || docsCache[path] === undefined) {
            const res = await fetch(DOCS_RAW_BASE + path + (o.force ? "?t=" + Date.now() : ""), { cache: "no-cache" });
            if (!res.ok) throw new Error("HTTP " + res.status);
            docsCache[path] = await res.text();
        }
        if (docsState.path !== path) return;
        viewer.innerHTML = docsRenderMarkdown(docsCache[path], path);
        viewer.dataset.path = path;
        docsSetStatus("Loaded live from GitHub: " + path);
        docsScrollToAnchor(anchor);
    } catch (err) {
        viewer.dataset.path = "";
        viewer.innerHTML = `<p>Could not load this page from GitHub ( ${docsEsc(err.message)} ). Check that this browser has internet access, or <a href="${docsEsc(DOCS_GH_BASE + path)}" target="_blank" rel="noopener noreferrer">open it on GitHub</a>.</p>`;
        docsSetStatus("Load failed");
    }
}
function docsSyncControls() {
    const sel = document.getElementById("docs-select");
    const key = docsState.path + (docsState.anchor ? "#" + docsState.anchor : "");
    if (sel) {
        let opt = Array.from(sel.options).find((x) => x.value === key) || Array.from(sel.options).find((x) => x.value === docsState.path);
        if (!opt) {
            opt = document.createElement("option");
            opt.value = docsState.path;
            opt.textContent = docsState.path;
            sel.appendChild(opt);
        }
        sel.value = opt.value;
    }
    const gh = document.getElementById("docs-open-github");
    if (gh) gh.href = DOCS_GH_BASE + docsState.path + (docsState.anchor ? "#" + docsState.anchor : "");
    const back = document.getElementById("btn-docs-back");
    if (back) back.disabled = docsState.history.length === 0;
}
function docsSplitKey(v) {
    const at = String(v).indexOf("#");
    return at >= 0 ? { path: v.slice(0, at), anchor: v.slice(at + 1) } : { path: v, anchor: "" };
}
function docsEnsureLoaded() {
    if (docsState.loaded) return;
    docsState.loaded = true;
    const sel = document.getElementById("docs-select");
    if (!sel) return;
    const k = docsSplitKey(sel.value || (sel.options[0] && sel.options[0].value) || "README.md");
    docsOpen(k.path, k.anchor, { noHistory: true });
}
function initDocsViewer() {
    const sel = document.getElementById("docs-select");
    if (!sel) return;
    sel.addEventListener("change", () => {
        const k = docsSplitKey(sel.value);
        docsOpen(k.path, k.anchor, {});
    });
    document.getElementById("btn-docs-reload")?.addEventListener("click", () => docsOpen(docsState.path, docsState.anchor, { noHistory: true, force: true }));
    document.getElementById("btn-docs-back")?.addEventListener("click", () => {
        const prev = docsState.history.pop();
        if (prev) docsOpen(prev.path, prev.anchor, { noHistory: true, force: true === false });
    });
    document.getElementById("docs-viewer")?.addEventListener("click", (e) => {
        const copyBtn = e.target.closest(".docs-copy-btn");
        if (copyBtn) {
            wdCopyText(copyBtn.parentElement.querySelector("pre")?.textContent || "", copyBtn);
            return;
        }
        const link = e.target.closest("a[data-docs-anchor]");
        if (!link) return;
        e.preventDefault();
        docsOpen(link.dataset.docsPath || docsState.path, link.dataset.docsAnchor || "", {});
    });
}

function switchSettingsMainTab(tabName) {
    const serverGroup = tabName === "server" || tabName === "backups";
    document.querySelectorAll("#settings-main-tabs .settings-main-tab-btn").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.tabPanel === (serverGroup ? "server" : tabName));
    });
    const subBar = document.getElementById("settings-server-subtabs");
    if (subBar) {
        subBar.classList.toggle("hidden", !serverGroup);
        subBar.querySelectorAll(".settings-main-tab-btn").forEach((btn) => {
            btn.classList.toggle("active", btn.dataset.tabPanel === tabName);
        });
    }
    document.querySelectorAll("#refresh-modal .settings-main-tab-panel").forEach((panel) => {
        panel.classList.toggle("hidden", panel.dataset.tabPanel !== tabName);
    });
    ["general-settings-status", "agentconf-status", "templates-config-status", "backups-status"].forEach((id) => {
        const el = document.getElementById(id);
        if (el) el.textContent = "";
    });
    if (tabName === "server") {
        loadPendingCmds();
    }
    if (tabName === "docs") {
        docsEnsureLoaded();
    }
    if (tabName === "agentconf") {
        lastSyncedAgentConfRig = selectedRigs.size === 1 ? Array.from(selectedRigs)[0] : null;
        updateConfEditTypeUi();
    }
    if (tabName === "templates") {
        const rawEl = document.getElementById("templates-config-raw");
        if (rawEl && !rawEl.dataset.loaded) {
            rawEl.dataset.loaded = "1";
            loadTemplatesConfigTab();
        }
    }
    if (tabName === "backups") {
        const previewEl = document.getElementById("backups-preview-textarea");
        if (previewEl) previewEl.value = "";
        initBackupsVSizer();
        initBackupsHSizer();
        initBackupsTopHSizer();
        restoreBackupsSizers();
        loadBackupFiles();
    }
}
function initColorSchemeTabs() {
    const tabBar = document.getElementById("color-scheme-tabs");
    if (!tabBar || tabBar.dataset.wired) return;
    tabBar.dataset.wired = "1";
    tabBar.querySelectorAll(".color-scheme-tab-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
            switchColorSchemeTab(btn.dataset.tabPanel);
        });
    });
}
function rangeBandClass(cls) {
    return cls === "good" ? "status-good" : cls === "warm" ? "status-warm" : cls === "orange" ? "status-orange" : cls === "hot" ? "status-hot" : cls;
}
function buildRangesTab() {
    const box = document.getElementById("color-ranges-container");
    if (!box) return;
    invalidateRangeCache();
    box.innerHTML = RANGE_DEFS.map((def) => {
        const t = getRangeThresholds(def.id);
        const last = def.bands.length - 1;
        const bands = def.bands.map((b, k) => {
            const start = k === 0 ? def.min : t[k - 1];
            const stop = k === last ? "" : t[k] - 1;
            const startEl = k === 0
                ? `<input type="number" class="range-input" value="${start}" disabled>`
                : `<input type="number" class="range-input" step="1" value="${start}" data-range="${def.id}" data-edge="start" data-band="${k}">`;
            const stopEl = k === last
                ? `<span class="range-inf">and up</span>`
                : `<input type="number" class="range-input" step="1" value="${stop}" data-range="${def.id}" data-edge="stop" data-band="${k}">`;
            return `<span class="range-band"><span class="range-dot ${rangeBandClass(b)}">●</span>${startEl}<span class="range-dash">–</span>${stopEl}</span>`;
        }).join("");
        return `<div class="range-row" data-range-row="${def.id}"><div class="range-title"><span>${escapeHtml(def.label)} <span class="range-unit">(${escapeHtml(def.unit)})</span></span><button type="button" class="cmd-btn secondary range-reset" data-range-reset="${def.id}">Reset</button></div><div class="range-bands">${bands}</div></div>`;
    }).join("");
}
function setRangeThreshold(id, idx, value) {
    const def = RANGE_DEFS.find((d) => d.id === id);
    if (!def) return;
    const t = getRangeThresholds(id);
    const lo = idx === 0 ? def.min + 1 : t[idx - 1] + 1;
    const hi = idx === t.length - 1 ? 1000000 : t[idx + 1] - 1;
    const num = Math.round(Number(value));
    if (!Number.isFinite(num)) return;
    const v = Math.max(lo, Math.min(hi, num));
    const overrides = loadColorSchemeOverrides();
    if (v === def.thresholds[idx]) delete overrides[rangeKey(id, idx)];
    else overrides[rangeKey(id, idx)] = v;
    saveColorSchemeOverrides(overrides);
    invalidateRangeCache();
}
function resetRanges(id) {
    RANGE_DEFS.filter((d) => !id || d.id === id).forEach((d) => {
        const o = loadColorSchemeOverrides();
        d.thresholds.forEach((_, i) => delete o[rangeKey(d.id, i)]);
        saveColorSchemeOverrides(o);
    });
    if (!id) ["good", "warm", "orange", "hot", "long", "legacy"].forEach((k) => clearColorSchemeOverride("rngc-" + k));
    invalidateRangeCache();
    buildRangesTab();
    scheduleRender();
}
function initRangesTab() {
    const box = document.getElementById("color-ranges-container");
    if (!box || box.dataset.wired) return;
    box.dataset.wired = "1";
    box.addEventListener("change", (e) => {
        const inp = e.target.closest("input[data-range]");
        if (!inp) return;
        const k = Number(inp.dataset.band);
        const idx = inp.dataset.edge === "start" ? k - 1 : k;
        const val = inp.dataset.edge === "stop" ? Number(inp.value) + 1 : Number(inp.value);
        setRangeThreshold(inp.dataset.range, idx, val);
        buildRangesTab();
        scheduleRender();
    });
    box.addEventListener("click", (e) => {
        const b = e.target.closest("[data-range-reset]");
        if (b) resetRanges(b.dataset.rangeReset);
    });
    document.getElementById("btn-ranges-reset-all")?.addEventListener("click", () => resetRanges(null));
}
function switchColorSchemeTab(tabName) {
    document.querySelectorAll(".color-scheme-tab-btn").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.tabPanel === tabName);
    });
    document.querySelectorAll(".color-scheme-tab-panel").forEach((panel) => {
        panel.classList.toggle("hidden", panel.dataset.tabPanel !== tabName);
    });
    if (tabName === "ranges") { initRangesTab(); buildRangesTab(); }
}
function openColorSchemeModal() {
    const modal = document.getElementById("color-scheme-modal");
    modal.classList.remove("hidden");
    modal.classList.add("row-collapsed");
    const collapseBtn = document.getElementById("btn-color-scheme-collapse");
    collapseBtn?.classList.add("active");
    setCollapseButtonState(collapseBtn, true);
    switchColorSchemeTab("style");
}
function closeColorSchemeModal() {
    const modal = document.getElementById("color-scheme-modal");
    modal.classList.add("hidden");
    modal.classList.remove("row-collapsed");
    const collapseBtn = document.getElementById("btn-color-scheme-collapse");
    collapseBtn?.classList.remove("active");
    setCollapseButtonState(collapseBtn, false);
}
function openRefreshModal() {
    const input = document.getElementById("refresh-interval");
    const offlinePingInput = document.getElementById("offline-ping-interval");
    const offlineThresholdInput = document.getElementById("offline-threshold");
    if (input) {
        originalIntervalValue = currentInterval;
        input.value = currentInterval;
        input.style.borderColor = "#333";
        input.focus();
        input.select();
    }
    if (offlinePingInput) {
        const savedOfflinePing = localStorage.getItem("offlinePingInterval") || "10";
        offlinePingInput.value = parseInt(savedOfflinePing, 10);
        offlinePingInput.style.borderColor = "#333";
    }
    if (offlineThresholdInput) {
        const savedOfflineThreshold = localStorage.getItem("offlineThreshold") || "300";
        offlineThresholdInput.value = parseInt(savedOfflineThreshold, 10);
        offlineThresholdInput.style.borderColor = "#333";
    }
    loadSettingsFromServer();
    updateStatsSettingsTargetCount();
    const confRawEl = document.getElementById("agentconf-raw");
    if (confRawEl) {
        confRawEl.value = "";
        resizeAgentConfRaw();
    }
    const confStatusEl = document.getElementById("agentconf-status");
    if (confStatusEl) confStatusEl.textContent = "";
    switchViewTab("settings");
    switchSettingsMainTab("docs");
}
// Fixed-position placement for floating dropdown lists (flips up when there is no room below)
function positionFloatingList(list, anchor, opts) {
    if (!list || !anchor) return;
    const o = Object.assign({ minWidth: 0, matchWidth: false }, opts || {});
    const margin = 4, gap = 6;
    const r = anchor.getBoundingClientRect();
    list.style.maxHeight = "";
    list.style.position = "fixed";
    const natural = list.scrollHeight || 280;
    const spaceBelow = window.innerHeight - r.bottom - gap - margin;
    const spaceAbove = r.top - gap - margin;
    const up = spaceBelow < natural && spaceAbove > spaceBelow;
    const avail = Math.max(80, up ? spaceAbove : spaceBelow);
    const width = Math.max(o.minWidth, r.width);
    list.classList.toggle("open-upward", up);
    list.style.maxHeight = avail + "px";
    let cbLeft = 0, cbTop = 0, cbBottom = window.innerHeight;
    for (let el = list.parentElement; el && el !== document.documentElement; el = el.parentElement) {
        const cs = getComputedStyle(el);
        if ((cs.transform && cs.transform !== "none") || (cs.filter && cs.filter !== "none") || (cs.perspective && cs.perspective !== "none")) {
            const br = el.getBoundingClientRect();
            cbLeft = br.left; cbTop = br.top; cbBottom = br.bottom;
            break;
        }
    }
    list.style.left = (Math.max(margin, Math.min(r.left, window.innerWidth - width - margin)) - cbLeft) + "px";
    list.style.right = "auto";
    if (o.matchWidth) list.style.width = r.width + "px";
    else list.style.minWidth = width + "px";
    if (up) {
        list.style.top = "auto";
        list.style.bottom = (cbBottom - r.top + gap) + "px";
    } else {
        list.style.bottom = "auto";
        list.style.top = (r.bottom + gap - cbTop) + "px";
    }
}
function positionApplyToDropdown(toggleId, listId) {
    positionFloatingList(document.getElementById(listId), document.getElementById(toggleId), { minWidth: 220 });
}
const FLOATING_SUGGESTION_SELECTOR =
    ".fs-wallet-suggestions, .fs-miner-suggestions, .fs-algo-suggestions, .fs-pass-suggestions, " +
    ".fs-pool-suggestions, .wdconfig-algo-suggestions";
function positionSuggestionBox(box) {
    if (!box || box.classList.contains("hidden")) return;
    const anchor = box.parentElement?.querySelector("input, textarea") || box.parentElement;
    positionFloatingList(box, anchor, { minWidth: 80, matchWidth: true });
}
function initFloatingSuggestionPlacement() {
    const observer = new MutationObserver((mutations) => {
        const seen = new Set();
        for (const m of mutations) {
            const box = m.type === "attributes" ? m.target
                : (m.target.matches?.(FLOATING_SUGGESTION_SELECTOR) ? m.target : null);
            if (box && box.matches?.(FLOATING_SUGGESTION_SELECTOR) && !seen.has(box)) {
                seen.add(box);
                positionSuggestionBox(box);
            }
        }
    });
    observer.observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ["class"] });
    const replaceAll = () => document.querySelectorAll(FLOATING_SUGGESTION_SELECTOR).forEach(positionSuggestionBox);
    window.addEventListener("resize", replaceAll);
    document.addEventListener("scroll", (e) => {
        document.querySelectorAll(FLOATING_SUGGESTION_SELECTOR).forEach(box => {
            if (box === e.target || box.contains(e.target)) return;
            positionSuggestionBox(box);
        });
    }, true);
}
let statsApplyToRigs = new Set();
function isStatsApplyToDropdownOpen() {
    const list = document.getElementById("stats-apply-to-list");
    return !!list && !list.classList.contains("hidden");
}
function openStatsApplyToDropdown() {
    populateStatsApplyToWorkerList();
    document.getElementById("stats-apply-to-list")?.classList.remove("hidden");
    positionApplyToDropdown("btn-stats-apply-to-toggle", "stats-apply-to-list");
}
function closeStatsApplyToDropdown() {
    document.getElementById("stats-apply-to-list")?.classList.add("hidden");
}
function toggleStatsApplyToDropdown() {
    if (isStatsApplyToDropdownOpen()) closeStatsApplyToDropdown();
    else openStatsApplyToDropdown();
}
function updateStatsApplyToToggleLabel() {
    const btn = document.getElementById("btn-stats-apply-to-toggle");
    if (!btn) return;
    if (statsApplyToRigs.size === 0) btn.textContent = "Workers";
    else if (statsApplyToRigs.size === 1) btn.textContent = Array.from(statsApplyToRigs)[0];
    else btn.textContent = `${statsApplyToRigs.size} workers`;
}
function updateStatsApplyToWorkersOptionCheckedState() {
    const opt = document.getElementById("stats-apply-to-workers-option");
    if (opt) opt.classList.toggle("fs-apply-to-active", statsApplyToRigs.size === 0);
}
function populateStatsApplyToWorkerList() {
    const container = document.getElementById("stats-apply-to-workers");
    if (!container) return;
    container.innerHTML = "";
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs").sort();
    rigNames.forEach((name) => {
        const row = document.createElement("label");
        row.className = "fs-apply-to-worker-row";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = statsApplyToRigs.has(name);
        cb.addEventListener("change", () => {
            if (cb.checked) statsApplyToRigs.add(name);
            else statsApplyToRigs.delete(name);
            updateStatsApplyToToggleLabel();
            updateStatsApplyToWorkersOptionCheckedState();
            updateStatsSettingsTargetCount();
        });
        const span = document.createElement("span");
        span.textContent = name;
        row.appendChild(cb);
        row.appendChild(span);
        container.appendChild(row);
    });
    updateStatsApplyToWorkersOptionCheckedState();
}
function clearStatsApplyToSelection() {
    statsApplyToRigs.clear();
    updateStatsApplyToToggleLabel();
    populateStatsApplyToWorkerList();
    updateStatsSettingsTargetCount();
}
function selectAllStatsApplyTo() {
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs");
    statsApplyToRigs = new Set(rigNames);
    updateStatsApplyToToggleLabel();
    populateStatsApplyToWorkerList();
    updateStatsSettingsTargetCount();
}
function updateStatsSettingsTargetCount() {
    const count = statsApplyToRigs.size > 0 ? statsApplyToRigs.size : selectedRigs.size;
    const countEl = document.getElementById("stats-settings-target-count");
    const labelEl = document.getElementById("stats-settings-target-label");
    if (countEl) countEl.textContent = count;
    if (labelEl) labelEl.textContent = count === 1 ? "worker" : "workers";
}
async function applyStatsSettingsToSelectedRigs() {
    const rigs = statsApplyToRigs.size > 0 ? Array.from(statsApplyToRigs) : Array.from(selectedRigs);
    updateStatsSettingsTargetCount();
    if (rigs.length === 0) {
        alert("No workers selected");
        return;
    }
    const enabledEl = document.getElementById("stats-settings-enabled");
    const intervalInput = document.getElementById("stats-settings-interval");
    const intervalSeconds = intervalInput ? parseInt(intervalInput.value, 10) : NaN;
    const maxDaysInput = document.getElementById("stats-settings-max-days");
    const maxDays = maxDaysInput ? parseInt(maxDaysInput.value, 10) : NaN;
    const body = { rigs };
    if (enabledEl) body.enabled = enabledEl.checked;
    if (!isNaN(intervalSeconds) && intervalSeconds >= 5) {
        body.interval_seconds = intervalSeconds;
    }
    if (!isNaN(maxDays) && maxDays >= 1) {
        body.max_history_days = maxDays;
    }
    try {
        const res = await fetch(`${API}/api/stats/control`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify(body)
        });
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const data = await res.json().catch(() => ({}));
        const sent = data.settings || body;
        const lines = ["# Stats settings"];
        if (sent.enabled !== undefined) lines.push(`# Stats collection: ${sent.enabled ? "on" : "off"}`);
        if (sent.interval_seconds !== undefined) lines.push(`# Interval: ${sent.interval_seconds}s`);
        if (sent.max_history_days !== undefined) lines.push(`# Max history: ${sent.max_history_days} day${sent.max_history_days === 1 ? "" : "s"}`);
        lines.push(`# Sent to: ${(data.rigs || rigs).join(", ")}`);
        lines.push("# Stats settings");
        addActionOutputBlock("\n" + lines.join("\n"));
        setActionOutput(`Done: Stats settings - sent to ${rigs.length} worker${rigs.length === 1 ? "" : "s"}. Workers do not send a reply`);
        const statusEl = document.getElementById("general-settings-status");
        if (statusEl) statusEl.textContent = `Applied to ${rigs.length} worker${rigs.length === 1 ? "" : "s"}`;
    } catch (err) {
        console.error("Failed to apply stats settings", err);
        addActionOutputBlock(`\n# Stats settings\n# Sent to: ${rigs.join(", ")} - failed (${err.message})\n# Stats settings`);
        setActionOutput(`Done: Stats settings - failed (${err.message})`);
        alert(`Failed to apply stats settings: ${err.message}\n\nModal will remain open.`);
    }
}
async function loadPendingCmds() {
    const select = document.getElementById("pending-cmds-select");
    const statusEl = document.getElementById("pending-cmds-status");
    if (!select) return;
    const keep = select.value;
    try {
        const res = await fetch(`${API}/api/pending-cmds`);
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const data = await res.json();
        const items = data.pending || [];
        select.innerHTML = "";
        const all = document.createElement("option");
        all.value = "";
        all.textContent = `All workers (${items.length} waiting)`;
        select.appendChild(all);
        items.forEach((item) => {
            const opt = document.createElement("option");
            opt.value = item.rig;
            opt.textContent = `${item.rig} - ${item.command} (${item.age_s}s ago)`;
            select.appendChild(opt);
        });
        if (keep && items.some((item) => item.rig === keep)) select.value = keep;
        if (statusEl) statusEl.textContent = items.length ? `${items.length} worker${items.length === 1 ? "" : "s"} with a waiting command` : "No waiting commands";
    } catch (err) {
        console.error("Failed to load waiting commands", err);
        if (statusEl) statusEl.textContent = "Could not load the waiting commands";
    }
}
async function clearPendingCmds() {
    const select = document.getElementById("pending-cmds-select");
    const statusEl = document.getElementById("pending-cmds-status");
    const rig = select ? select.value : "";
    try {
        const res = await fetch(`${API}/api/clear-pending-cmds`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ rig: rig || "all" })
        });
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const data = await res.json();
        await loadPendingCmds();
        if (statusEl) statusEl.textContent = `Cleared ${data.cleared} waiting command${data.cleared === 1 ? "" : "s"}`;
    } catch (err) {
        console.error("Failed to clear waiting commands", err);
        alert("Failed to clear waiting commands: " + err.message);
    }
}
function saveAdvancedServerSettings(validateOnly) {
    const wsPushInput = document.getElementById("ws-push-min-interval");
    const missedRefreshInput = document.getElementById("missed-refresh-threshold");
    const statusEl = document.getElementById("advanced-settings-status");
    const wsPushMinInterval = parseFloat(wsPushInput?.value);
    const missedRefreshThreshold = parseInt(missedRefreshInput?.value, 10);
    const cmdAckInput = document.getElementById("cmd-ack-timeout");
    const cmdRetryInput = document.getElementById("cmd-retry-max-age");
    const cmdAckTimeout = parseFloat(cmdAckInput?.value);
    const cmdRetryMaxAge = parseFloat(cmdRetryInput?.value);
    if (isNaN(wsPushMinInterval) || wsPushMinInterval < 0.1 || wsPushMinInterval > 10) {
        alert("WS Push Min Interval must be between 0.1 and 10 seconds.");
        wsPushInput?.focus();
        return false;
    }
    if (isNaN(missedRefreshThreshold) || missedRefreshThreshold < 1 || missedRefreshThreshold > 10) {
        alert("Missed Refresh Threshold must be between 1 and 10.");
        missedRefreshInput?.focus();
        return false;
    }
    if (isNaN(cmdAckTimeout) || cmdAckTimeout < 2 || cmdAckTimeout > 120) {
        alert("Command Ack Timeout must be between 2 and 120 seconds.");
        cmdAckInput?.focus();
        return false;
    }
    if (isNaN(cmdRetryMaxAge) || (cmdRetryMaxAge !== 0 && (cmdRetryMaxAge < 30 || cmdRetryMaxAge > 3600))) {
        alert("Command Retry Max Age must be 0 (no limit) or between 30 and 3600 seconds.");
        cmdRetryInput?.focus();
        return false;
    }
    if (validateOnly === true) return true;
    if (statusEl) statusEl.textContent = "Saving...";
    const request = fetch(`${API}/api/set-advanced-server-settings`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            ws_push_min_interval: wsPushMinInterval,
            missed_refresh_threshold: missedRefreshThreshold,
            cmd_ack_timeout: cmdAckTimeout,
            cmd_retry_max_age: cmdRetryMaxAge
        })
    })
        .then(response => {
            if (!response.ok) {
                throw new Error(`HTTP ${response.status}`);
            }
            return response.json();
        });
    trackServerSetting("WS push min interval", `${wsPushMinInterval}s`, request);
    trackServerSetting("Missed refresh threshold", String(missedRefreshThreshold), request);
    trackServerSetting("Command ack timeout", `${cmdAckTimeout}s`, request);
    trackServerSetting("Command retry max age", cmdRetryMaxAge === 0 ? "no limit" : `${cmdRetryMaxAge}s`, request);
    return request
        .then(data => {
            console.log("Advanced server settings saved:", data.message);
            if (statusEl) statusEl.textContent = "Saved.";
        })
        .catch(error => {
            console.error("Failed to save advanced server settings:", error);
            if (statusEl) statusEl.textContent = "";
            alert("Failed to save advanced server settings: " + error.message);
        });
}
function addActionOutputBlock(text) {
    const row = document.createElement("div");
    row.className = "action-output-row cmd-response-row";
    row.textContent = text;
    prependActionOutputRow(row);
}
let serverSettingsReport = null;
const SERVER_SETTINGS_ORDER = ["Refresh interval", "Offline ping interval", "Offline threshold", "Notifications", "SMS numbers", "SMS test", "WS push min interval", "Missed refresh threshold", "Command ack timeout", "Command retry max age"];
function trackServerSetting(label, detail, promise) {
    const report = serverSettingsReport;
    if (!report) return promise;
    report.pending.push(promise.then(
        data => { report.rows.push({ label, detail, ok: true, data }); },
        err => { report.rows.push({ label, detail, ok: false, reason: (err && err.message ? err.message : String(err)).replace(`${label}: `, "") }); }
    ));
    return promise;
}
function describeNotificationSettings(s) {
    const on = v => (v ? "on" : "off");
    return `email ${on(s.email_enabled)}, SMS ${on(s.sms_primary_enabled)}/${on(s.sms_secondary_enabled)}, Docker email ${on(s.docker_email_enabled)}, Docker SMS ${on(s.docker_sms_primary_enabled)}/${on(s.docker_sms_secondary_enabled)}`;
}
function serverSettingsReportText(report) {
    const rows = [];
    report.rows.forEach(r => {
        if (r.label === "Notifications" && r.ok && r.data && r.data.settings) r.detail = describeNotificationSettings(r.data.settings);
        rows.push(r);
        if (r.label === "Notifications" && r.ok && r.data && r.data.settings) {
            const n = r.data.settings;
            rows.push({ label: "SMS numbers", detail: `primary ${n.sms_primary_number || "not set"}, secondary ${n.sms_secondary_number || "not set"}`, ok: true });
        }
        const test = r.label === "Notifications" && r.ok && r.data ? r.data.sms_test : null;
        if (test && Array.isArray(test.failed)) {
            test.failed.forEach(l => rows.push({ label: "SMS test", detail: `${l} SMS, turned off again`, ok: false, reason: (test.errors && test.errors[l]) || "unknown error" }));
        }
    });
    rows.sort((a, b) => SERVER_SETTINGS_ORDER.indexOf(a.label) - SERVER_SETTINGS_ORDER.indexOf(b.label));
    const lines = rows.map(r => `# ${r.label}${r.detail ? `: ${r.detail}` : ""} - ${r.ok ? "OK" : `failed (${r.reason})`}`);
    const failed = rows.filter(r => !r.ok).length;
    return { block: "\n" + ["# Server settings", ...lines, "# Server settings"].join("\n"), failed, total: rows.length };
}
async function applyServerSettings() {
    if (!saveRefreshSettings(true) || !saveAdvancedServerSettings(true)) return;
    const report = { rows: [], pending: [] };
    serverSettingsReport = report;
    try {
        const saves = [saveRefreshSettings(), saveAdvancedServerSettings()];
        await Promise.all(report.pending);
        await Promise.all(saves);
    } finally {
        serverSettingsReport = null;
    }
    const { block, failed, total } = serverSettingsReportText(report);
    addActionOutputBlock(block);
    setActionOutput(`Done: Server settings - ${failed ? `${failed} of ${total} failed` : "OK"}`);
}
function saveRefreshSettings(validateOnly) {
    console.log("saveRefreshSettings called - sending all updates to server");
    const input = document.getElementById("refresh-interval");
    const offlinePingInput = document.getElementById("offline-ping-interval");
    const offlineThresholdInput = document.getElementById("offline-threshold");
    if (!input || !offlinePingInput || !offlineThresholdInput) {
        console.error("Missing input elements");
        return false;
    }
    const seconds = parseInt(input.value, 10);
    const offlineSeconds = parseInt(offlinePingInput.value, 10);
    const thresholdSeconds = parseInt(offlineThresholdInput.value, 10);
    console.log(`Values to save: interval=${seconds}s, offlinePing=${offlineSeconds}s, threshold=${thresholdSeconds}s`);
    if (isNaN(seconds) || seconds < 1 || seconds > 3600) {
        input.style.borderColor = "var(--text-error)";
        input.focus();
        console.error("Invalid interval:", seconds);
        return false;
    } else {
        input.style.borderColor = "#333";
    }
    if (isNaN(offlineSeconds) || offlineSeconds < 10 || offlineSeconds > 86400) {
        offlinePingInput.style.borderColor = "var(--text-error)";
        offlinePingInput.focus();
        console.error("Invalid offline ping interval:", offlineSeconds);
        return false;
    } else {
        offlinePingInput.style.borderColor = "#333";
    }
    if (isNaN(thresholdSeconds) || thresholdSeconds < 30 || thresholdSeconds > 86400) {
        offlineThresholdInput.style.borderColor = "var(--text-error)";
        offlineThresholdInput.focus();
        console.error("Invalid offline threshold:", thresholdSeconds);
        return false;
    } else {
        offlineThresholdInput.style.borderColor = "#333";
    }
    const smsPrimaryEnabled = document.getElementById("sms-primary-enabled")?.checked || false;
    const smsSecondaryEnabled = document.getElementById("sms-secondary-enabled")?.checked || false;
    const smsPrimaryNumber = document.getElementById("sms-primary-number")?.value?.trim() || "";
    const smsSecondaryNumber = document.getElementById("sms-secondary-number")?.value?.trim() || "";
    const dockerSmsPrimaryEnabled = document.getElementById("docker-sms-primary-enabled")?.checked || false;
    const dockerSmsSecondaryEnabled = document.getElementById("docker-sms-secondary-enabled")?.checked || false;
    const needsPrimaryNumber = smsPrimaryEnabled || dockerSmsPrimaryEnabled;
    const needsSecondaryNumber = smsSecondaryEnabled || dockerSmsSecondaryEnabled;
    const phoneRegex = /^\+?[1-9]\d{1,14}$/;
    if (needsPrimaryNumber) {
        if (!smsPrimaryNumber) {
            alert("Primary SMS is enabled (directly or via Docker State Change) but no phone number is entered. Please enter a phone number or disable it.");
            document.getElementById("sms-primary-number").focus();
            return false;
        }
        if (!phoneRegex.test(smsPrimaryNumber)) {
            alert("Primary SMS phone number is invalid. Please enter a valid phone number (e.g., +1234567890).");
            document.getElementById("sms-primary-number").focus();
            document.getElementById("sms-primary-number").style.borderColor = "var(--text-error)";
            return false;
        } else {
            document.getElementById("sms-primary-number").style.borderColor = "#333";
        }
    }
    if (needsSecondaryNumber) {
        if (!smsSecondaryNumber) {
            alert("Secondary SMS is enabled (directly or via Docker State Change) but no phone number is entered. Please enter a phone number or disable it.");
            document.getElementById("sms-secondary-number").focus();
            return false;
        }
        if (!phoneRegex.test(smsSecondaryNumber)) {
            alert("Secondary SMS phone number is invalid. Please enter a valid phone number (e.g., +1234567890).");
            document.getElementById("sms-secondary-number").focus();
            document.getElementById("sms-secondary-number").style.borderColor = "var(--text-error)";
            return false;
        } else {
            document.getElementById("sms-secondary-number").style.borderColor = "#333";
        }
    }
    if (validateOnly === true) return true;
    localStorage.setItem("offlinePingInterval", offlineSeconds.toString());
    localStorage.setItem("offlineThreshold", thresholdSeconds.toString());
    console.log(`Offline ping interval saved to localStorage: ${offlineSeconds}s`);
    console.log(`Offline threshold saved to localStorage: ${thresholdSeconds}s`);
    const promises = [];
    promises.push(
        saveNotificationSettingsToServer()
            .then(data => {
                console.log("Notification settings saved successfully");
                return data;
            })
            .catch(error => {
                console.error("Failed to save notification settings:", error);
                throw new Error(`Notification settings: ${error.message}`);
            })
    );
    promises.push(
        fetch(`${API}/api/set-offline-ping-interval`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ interval_seconds: offlineSeconds })
        })
        .then(response => {
            if (!response.ok) {
                throw new Error(`HTTP ${response.status}`);
            }
            return response.json();
        })
        .then(data => {
            console.log(`Offline ping interval set to ${offlineSeconds}s:`, data.message);
            return data;
        })
        .catch(error => {
            console.error("Failed to set offline ping interval:", error);
            throw new Error(`Offline ping interval: ${error.message}`);
        })
    );
    promises.push(
        fetch(`${API}/api/set-offline-threshold`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ threshold_seconds: thresholdSeconds })
        })
        .then(response => {
            if (!response.ok) {
                throw new Error(`HTTP ${response.status}`);
            }
            return response.json();
        })
        .then(data => {
            console.log(`Offline threshold set to ${thresholdSeconds}s:`, data.message);
            return data;
        })
        .catch(error => {
            console.error("Failed to set offline threshold:", error);
            throw new Error(`Offline threshold: ${error.message}`);
        })
    );
    if (seconds !== currentInterval) {
        promises.push(
            updateServerInterval(seconds)
                .then(data => {
                    console.log(`Main interval set to ${seconds}s:`, data.message);
                    return data;
                })
                .catch(error => {
                    console.error("Failed to set main interval:", error);
                    throw new Error(`Main interval: ${error.message}`);
                })
        );
    } else {
        console.log("Main interval unchanged - skipping update");
        if (serverSettingsReport) serverSettingsReport.rows.push({ label: "Refresh interval", detail: `${seconds}s ( unchanged )`, ok: true });
    }
    const refreshLabels = [["Notifications", ""], ["Offline ping interval", `${offlineSeconds}s`], ["Offline threshold", `${thresholdSeconds}s`]];
    if (seconds !== currentInterval) refreshLabels.push(["Refresh interval", `${seconds}s`]);
    promises.forEach((p, i) => trackServerSetting(refreshLabels[i][0], refreshLabels[i][1], p));
    return Promise.all(promises)
        .then(results => {
            console.log("All server updates completed successfully");
            updateRefreshTimerUI();
            const statusEl = document.getElementById("general-settings-status");
            if (statusEl) statusEl.textContent = "Saved";
        })
        .catch(error => {
            console.error("One or more server updates failed:", error);
            alert(`Failed to save some settings: ${error.message}\n\nModal will remain open.`);
        });
}
async function saveNotificationSettingsToServer() {
    console.log("Saving notification settings to server...");
    const emailEnabled = document.getElementById("email-enabled")?.checked || false;
    const smsPrimaryEnabled = document.getElementById("sms-primary-enabled")?.checked || false;
    const smsSecondaryEnabled = document.getElementById("sms-secondary-enabled")?.checked || false;
    const smsPrimaryNumber = document.getElementById("sms-primary-number")?.value?.trim() || "";
    const smsSecondaryNumber = document.getElementById("sms-secondary-number")?.value?.trim() || "";
    const dockerEmailEnabled = document.getElementById("docker-email-enabled")?.checked || false;
    const dockerSmsPrimaryEnabled = document.getElementById("docker-sms-primary-enabled")?.checked || false;
    const dockerSmsSecondaryEnabled = document.getElementById("docker-sms-secondary-enabled")?.checked || false;
    const notificationSettings = {
        email_enabled: emailEnabled,
        sms_primary_enabled: smsPrimaryEnabled,
        sms_secondary_enabled: smsSecondaryEnabled,
        sms_primary_number: smsPrimaryNumber,
        sms_secondary_number: smsSecondaryNumber,
        docker_email_enabled: dockerEmailEnabled,
        docker_sms_primary_enabled: dockerSmsPrimaryEnabled,
        docker_sms_secondary_enabled: dockerSmsSecondaryEnabled
    };
    console.log("Sending to server (snake_case):", notificationSettings);
    try {
        const response = await fetch(`${API}/api/notification-settings`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify(notificationSettings)
        });
        if (!response.ok) {
            const errorText = await response.text();
            console.error("Server response error:", errorText);
            throw new Error(`Server responded with ${response.status}: ${errorText}`);
        }
        const data = await response.json();
        console.log("Server response:", data);
        if (data.settings) {
            updateUIFromServerSettings(data.settings);
        }
        if (data.sms_test && Array.isArray(data.sms_test.failed) && data.sms_test.failed.length) {
            const reasons = data.sms_test.failed.map(l => `${l}: ${(data.sms_test.errors && data.sms_test.errors[l]) || "unknown error"}`).join("\n");
            alert(`The test text failed (${data.sms_test.failed.join(", ")} SMS), so that SMS was turned off again.\n\nReason:\n${reasons}\n\nCheck the Twilio account and the phone number, then turn it on again.`);
        }
        return data;
    } catch (error) {
        console.error("Error saving notification settings to server:", error);
        throw error;
    }
}
function updateUIFromServerSettings(serverSettings) {
    console.log("Updating UI from server settings:", serverSettings);
    const emailCheckbox = document.getElementById("email-enabled");
    const primarySmsCheckbox = document.getElementById("sms-primary-enabled");
    const secondarySmsCheckbox = document.getElementById("sms-secondary-enabled");
    const primaryInput = document.getElementById("sms-primary-number");
    const secondaryInput = document.getElementById("sms-secondary-number");
    if (emailCheckbox && serverSettings.email_enabled !== undefined) {
        emailCheckbox.checked = serverSettings.email_enabled;
    }
    if (primarySmsCheckbox && serverSettings.sms_primary_enabled !== undefined) {
        primarySmsCheckbox.checked = serverSettings.sms_primary_enabled;
    }
    if (secondarySmsCheckbox && serverSettings.sms_secondary_enabled !== undefined) {
        secondarySmsCheckbox.checked = serverSettings.sms_secondary_enabled;
    }
    if (viewOnlyMode) { /* numbers hidden in view-only mode */ }
    else if (primaryInput && serverSettings.sms_primary_number !== undefined) {
        primaryInput.value = serverSettings.sms_primary_number || "";
    }
    if (!viewOnlyMode && secondaryInput && serverSettings.sms_secondary_number !== undefined) {
        secondaryInput.value = serverSettings.sms_secondary_number || "";
    }
    const dockerEmailCheckbox = document.getElementById("docker-email-enabled");
    const dockerPrimarySmsCheckbox = document.getElementById("docker-sms-primary-enabled");
    const dockerSecondarySmsCheckbox = document.getElementById("docker-sms-secondary-enabled");
    if (dockerEmailCheckbox && serverSettings.docker_email_enabled !== undefined) {
        dockerEmailCheckbox.checked = serverSettings.docker_email_enabled;
    }
    if (dockerPrimarySmsCheckbox && serverSettings.docker_sms_primary_enabled !== undefined) {
        dockerPrimarySmsCheckbox.checked = serverSettings.docker_sms_primary_enabled;
    }
    if (dockerSecondarySmsCheckbox && serverSettings.docker_sms_secondary_enabled !== undefined) {
        dockerSecondarySmsCheckbox.checked = serverSettings.docker_sms_secondary_enabled;
    }
    console.log("UI updated from server settings");
}
function toggleEmailNotifications() {
    const emailCheckbox = document.getElementById("email-enabled");
    const enabled = emailCheckbox.checked;
    console.log(`Email notifications ${enabled ? 'enabled' : 'disabled'}`);
}
function togglePrimarySMS() {
    const smsCheckbox = document.getElementById("sms-primary-enabled");
    const phoneInput = document.getElementById("sms-primary-number");
    const enabled = smsCheckbox.checked;
    console.log(`Primary SMS ${enabled ? 'enabled' : 'disabled'}`);
    if (phoneInput && enabled) {
        setTimeout(() => {
            phoneInput.focus();
            phoneInput.select();
        }, 100);
    }
}
function toggleSecondarySMS() {
    const smsCheckbox = document.getElementById("sms-secondary-enabled");
    const phoneInput = document.getElementById("sms-secondary-number");
    const enabled = smsCheckbox.checked;
    console.log(`Secondary SMS ${enabled ? 'enabled' : 'disabled'}`);
    if (phoneInput && enabled) {
        setTimeout(() => {
            phoneInput.focus();
            phoneInput.select();
        }, 100);
    }
}
function triggerOfflinePing() {
    console.log("Manually triggering offline ping...");
    fetch(`${API}/api/trigger-offline-ping`, {
        method: "POST"
    }).then(response => {
        if (response.ok) {
            console.log("Offline ping triggered successfully");
            alert("Offline ping triggered successfully");
        } else {
            console.error("Failed to trigger offline ping");
            alert("Failed to trigger offline ping");
        }
    }).catch(error => {
        console.error("Error triggering offline ping:", error);
        alert("Error triggering offline ping");
    });
}
function sendTestNotification() {
    console.log("Sending test notification...");
    fetch(`${API}/api/test-notification`, {
        method: "POST"
    }).then(response => {
        if (response.ok) {
            console.log("Test notification sent successfully");
            alert("Test notification sent successfully");
        } else {
            console.error("Failed to send test notification");
            alert("Failed to send test notification");
        }
    }).catch(error => {
        console.error("Error sending test notification:", error);
        alert("Error sending test notification");
    });
}
function triggerManualRefresh() {
    const statusEl = document.getElementById("general-settings-status");
    fetch(`${API}/refresh`, {
        method: "POST"
    }).then(response => {
        if (response.ok) {
            console.log("Manual refresh requested from server");
            if (statusEl) statusEl.textContent = "Refresh requested";
        } else {
            alert("Failed to request refresh");
        }
    }).catch(error => {
        console.error("Failed to request refresh:", error);
        alert("Failed to request refresh");
    });
}
async function setServerRefreshInterval(seconds) {
    try {
        const response = await fetch(`${API}/api/set-interval`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ interval_seconds: seconds })
        });
        if (!response.ok) {
            const error = await response.json();
            throw new Error(error.detail || "Failed to set interval");
        }
        const data = await response.json();
        console.log(`Server interval set to ${seconds}s:`, data.message);
        currentInterval = seconds;
        localStorage.setItem("refreshInterval", seconds.toString());
        updateRefreshTimerUI();
        return data;
    } catch (error) {
        console.error("Failed to set server interval:", error);
        throw error;
    }
}
function updateServerInterval(seconds) {
    const oldInterval = currentInterval;
    console.log(`Updating interval from ${oldInterval}s to ${seconds}s`);
    return setServerRefreshInterval(seconds).then(result => {
        console.log(`Server interval updated to ${seconds}s`);
        currentInterval = seconds;
        localStorage.setItem("refreshInterval", seconds.toString());
        updateRefreshTimerUI();
        return result;
    }).catch(err => {
        console.warn("Could not update server interval:", err.message);
        currentInterval = oldInterval;
        if (document.getElementById("refresh-interval")) {
            document.getElementById("refresh-interval").value = oldInterval;
        }
        throw err;
    });
}
function updateRefreshTimerUI() {
    const btn = document.getElementById("btn-refresh-timer");
    if (!btn) return;
    const offlinePing = localStorage.getItem("offlinePingInterval") || "10";
    const offlineThreshold = localStorage.getItem("offlineThreshold") || "300";
    btn.title = "Settings: notification - stats";
    btn.style.opacity = "1";
}
function handleIntervalChangeNotification(msg) {
    if (msg.interval_changed) {
        const modal = document.getElementById("refresh-modal");
        const userIsEditing = modal && !modal.classList.contains("hidden");
        console.log(`Server interval changed from ${msg.old_interval}s to ${msg.new_interval}s`);
        currentInterval = msg.new_interval;
        const refreshIntervalInput = document.getElementById("refresh-interval");
        if (!userIsEditing && refreshIntervalInput) {
            refreshIntervalInput.value = msg.new_interval;
        }
        localStorage.setItem("refreshInterval", currentInterval.toString());
        updateRefreshTimerUI();
    }
}
function handleOfflineThresholdChangeNotification(msg) {
    if (msg.offline_threshold_changed) {
        const modal = document.getElementById("refresh-modal");
        const userIsEditing = modal && !modal.classList.contains("hidden");
        console.log(`Server offline threshold changed from ${msg.old_threshold}s to ${msg.new_threshold}s`);
        localStorage.setItem("offlineThreshold", msg.new_threshold.toString());
        const offlineThresholdInput = document.getElementById("offline-threshold");
        if (!userIsEditing && offlineThresholdInput) {
            offlineThresholdInput.value = msg.new_threshold;
        }
    }
}
function handleOfflinePingIntervalChangeNotification(msg) {
    if (msg.offline_ping_interval_changed) {
        const modal = document.getElementById("refresh-modal");
        const userIsEditing = modal && !modal.classList.contains("hidden");
        console.log(`Server offline ping interval changed from ${msg.old_interval}s to ${msg.new_interval}s`);
        localStorage.setItem("offlinePingInterval", msg.new_interval.toString());
        const offlinePingInput = document.getElementById("offline-ping-interval");
        if (!userIsEditing && offlinePingInput) {
            offlinePingInput.value = msg.new_interval;
        }
    }
}
let pendingSendLabel = null;
function setActionOutputLabel(text) {
    pendingSendLabel = text;
    setTimeout(() => { if (pendingSendLabel === text) pendingSendLabel = null; }, 2000);
}
async function sendCommandToSelectedRigs(command, opts) {
    let targets;
    if (cmdModalRigOverride && cmdModalRigOverride.length) {
        targets = cmdModalRigOverride;
        cmdModalRigOverride = null;
    } else {
        targets = cmdApplyToRigs.size > 0 ? Array.from(cmdApplyToRigs) : Array.from(selectedRigs);
    }
    if (targets.length === 0) {
        alert("No workers selected");
        return null;
    }
    if (opts && opts.toCmd) {
        const cmdOut = document.getElementById("cmd-output");
        if (cmdOut) cmdOut.textContent = "";
    }
    let sendText = "";
    if (!(opts && opts.silent)) {
        const workersText = targets.length === 1 ? targets[0] : `${targets.length} workers`;
        sendText = (pendingSendLabel || "Sending command to {n}").replace("{n}", workersText);
        if (!(opts && opts.quiet)) setActionOutput(sendText);
        pendingSendLabel = null;
    }
    const batch = (opts && opts.silent) ? null : startReplyBatch(targets, !!(opts && opts.toCmd), sendText, opts && opts.note);
    if (batch && opts && opts.quiet) batch.quiet = true;
    const request = fetch(`${API}/command`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            rigs: targets,
            command
        })
    });
    if (batch) {
        request.then((res) => (res && typeof res.clone === "function" ? res.clone().json() : null))
            .then((body) => { if (body && body.id) batch.id = body.id; })
            .catch(() => {});
    }
    return request;
}
// every reply is printed as it arrives ( Send Cmd sends in the Send Cmd output, the rest in the action output ); once all workers have replied one summary line follows
const REPLY_BATCH_LIMIT = 20;
let replyBatches = [];
function startReplyBatch(targets, toCmd, label, note) {
    const batch = { id: null, targets: new Set(targets), rigs: new Set(targets), total: targets.length, ok: 0, failed: 0, toCmd, label, note };
    replyBatches.push(batch);
    if (replyBatches.length > REPLY_BATCH_LIMIT) replyBatches.shift();
    return batch;
}
function findReplyBatch(r) {
    if (r.id) {
        const byId = replyBatches.find((b) => b.id === r.id && b.targets.has(r.rig));
        if (byId) return byId;
    }
    for (let i = replyBatches.length - 1; i >= 0; i--) {
        const b = replyBatches[i];
        if (!b.id && b.rigs.has(r.rig)) return b;
    }
    return null;
}
function finishReplyBatch(batch) {
    if (batch.quiet) return;
    const result = batch.total === 1
        ? (batch.ok ? "OK" : "failed")
        : `${batch.ok} OK, ${batch.failed} failed`;
    const summary = `Done: ${batch.label} - ${result}${batch.note ? `. ${batch.note}.` : ""}`;
    setActionOutput(summary);
}
function getActiveCmdText() {
    if (cmdActiveTab === "history") {
        return (document.getElementById("cmd-history-textarea")?.value || "").trim();
    }
    return (document.getElementById("cmd-input")?.value || "").trim();
}
async function recordCmdHistoryEntry(command) {
    try {
        await fetch(`${API}/api/cmd-history`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ command })
        });
        if (cmdActiveTab === "history") {
            loadCmdHistory();
        }
    } catch (e) {
        console.error("Error recording command history:", e);
    }
}
function withCurrentCmdApplyTo(text) {
    const stripped = (text || "").replace(/^# APPLY_TO=.*\n?/m, "");
    const rigs = (cmdModalRigOverride && cmdModalRigOverride.length)
        ? cmdModalRigOverride
        : Array.from(cmdApplyToRigs);
    return rigs.length > 0
        ? `# APPLY_TO=${rigs.join(",")}\n${stripped}`
        : stripped;
}
function sendDirect(text, opts) {
    return sendCommandToSelectedRigs(withCurrentCmdApplyTo(text), opts).catch(err => {
        console.error("Command send failed", err);
        alert("Failed to send command");
        return null;
    });
}
function submitCmd() {
    const raw = getActiveCmdText();
    if (!raw) return Promise.resolve(null);
    const cmd = withCurrentCmdApplyTo(raw);
    switchCmdMainTab("output");
    return sendCommandToSelectedRigs(cmd, { toCmd: true }).then((result) => {
        if (result !== null) {
            recordCmdHistoryEntry(cmd);
        }
        return result;
    }).catch(err => {
        console.error("Command send failed", err);
        alert("Failed to send command");
        return null;
    });
}
function deleteActiveCmdSelection() {
    if (cmdActiveTab === "history") {
        deleteSelectedCmdHistoryEntries();
    } else {
        deleteSavedCommandSelected();
    }
}
function handleCmdClearAll() {
    if (cmdActiveTab === "history") {
        clearAllCmdHistoryWithConfirm();
        return;
    }
    document.getElementById('cmd-input').value = '';
    document.getElementById('cmd-output').textContent = '';
    document.getElementById('saved-cmd-name').value = '';
    document
        .querySelectorAll('#saved-cmd-list .fs-item.selected')
        .forEach(e => e.classList.remove('selected'));
    selectedSavedCommandId = null;
    const status = document.getElementById('saved-cmd-status');
    if (status) status.textContent = 'Cleared';
}
function clearOutputAndSend() {
    const output = document.getElementById("cmd-output");
    if (output) output.textContent = "";
    submitCmd();
}
async function loadQuickActionsConfig() {
    try {
        const res = await fetch(`${API}/api/quick-actions`);
        if (!res.ok) throw new Error("Failed to load quick actions");
        const data = await res.json();
        quickActionsConfig = {
            a: typeof data.a === "string" ? data.a : "",
            b: typeof data.b === "string" ? data.b : "",
            c: typeof data.c === "string" ? data.c : ""
        };
    } catch (e) {
        console.error("Failed to load quick actions config from server", e);
        quickActionsConfig = { ...DEFAULT_QUICK_ACTIONS };
    }
    return quickActionsConfig;
}
async function saveQuickActionsConfig() {
    try {
        const res = await fetch(`${API}/api/quick-actions`, {
            method: "PUT",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify(quickActionsConfig)
        });
        if (!res.ok) throw new Error("Failed to save quick actions");
    } catch (e) {
        console.error("Failed to save quick actions config to server", e);
        alert(`Failed to save quick actions to server: ${e.message}`);
    }
}
function handleQuickActionClick(key, event) {
    if (event && event.ctrlKey) {
        openQuickActionsModal();
        return;
    }
    runQuickAction(key);
}
function runQuickAction(key) {
    const command = (quickActionsConfig[key] || "").trim();
    if (!command) {
        alert(`Quick action ${key.toUpperCase()} isn't set up yet. Ctrl+click the button to configure it.`);
        return;
    }
    pendingSendLabel = `Quick action ${key.toUpperCase()}`;
    sendDirect(command, { quiet: true });
}
async function openQuickActionsModal() {
    await loadQuickActionsConfig();
    updateQuickActionTooltips();
    document.getElementById("qa-command-a").value = quickActionsConfig.a || "";
    document.getElementById("qa-command-b").value = quickActionsConfig.b || "";
    document.getElementById("qa-command-c").value = quickActionsConfig.c || "";
    const qaModal = document.getElementById("quick-actions-modal");
    const qaTabsW = mainTabsWidth();
    const qaDialog = qaModal && qaModal.querySelector(".cmd-dialog");
    if (qaDialog) { if (qaTabsW) qaDialog.style.setProperty("--qa-default-w", `${qaTabsW + 20}px`); else qaDialog.style.removeProperty("--qa-default-w"); }
    qaModal?.classList.remove("hidden");
}
function closeQuickActionsModal() {
    document.getElementById("quick-actions-modal")?.classList.add("hidden");
}
async function applyQuickActionsModal() {
    quickActionsConfig = {
        a: document.getElementById("qa-command-a").value.trim(),
        b: document.getElementById("qa-command-b").value.trim(),
        c: document.getElementById("qa-command-c").value.trim()
    };
    await saveQuickActionsConfig();
    updateQuickActionTooltips();
    closeQuickActionsModal();
}
function updateQuickActionTooltips() {
    ["a", "b", "c"].forEach(key => {
        const btn = document.getElementById(`btn-quick-${key}`);
        if (!btn) return;
        const command = (quickActionsConfig[key] || "").trim();
        btn.title = command
            ? `${command} (Ctrl+click to edit)`
            : `Quick action ${key.toUpperCase()} isn't set up - Ctrl+click to configure`;
    });
}
function actionStart() {
    if (wdEnabled) {
        const label = "Start watchdog";
        if (!confirmAction(label)) return;
        watchdogStart();
        return;
    }
    const label =
        currentActionMode === "cpu" ? "Start CPU miners" :
            currentActionMode === "gpu" ? "Start GPU miners" :
                currentActionMode === "aux" ? "Start AUX service" :
                    "Start ALL miners";
    if (!confirmAction(label)) return;
    if (currentActionMode === "cpu") {
        cpuStart();
    } else if (currentActionMode === "gpu") {
        gpuStart();
    } else if (currentActionMode === "aux") {
        auxStart();
    } else if (currentActionMode === "all") {
        cpuStart();
        gpuStart();
    }
}
function actionStop() {
    if (wdEnabled) {
        const label = "Stop watchdog";
        if (!confirmAction(label)) return;
        watchdogStop();
        return;
    }
    const label =
        currentActionMode === "cpu" ? "Stop CPU miners" :
            currentActionMode === "gpu" ? "Stop GPU miners" :
                currentActionMode === "aux" ? "Stop AUX service" :
                    "Stop ALL miners";
    if (!confirmAction(label)) return;
    if (currentActionMode === "cpu") {
        cpuStop();
    } else if (currentActionMode === "gpu") {
        gpuStop();
    } else if (currentActionMode === "aux") {
        auxStop();
    } else if (currentActionMode === "all") {
        cpuStop();
        gpuStop();
    }
}
function sendToolbarCommandWithHistory(command) {
    cmdModalRigOverride = null;
    return sendDirect(command);
}
function actionEnable() {
    if (selectedRigs.size === 0) {
        alert("No workers selected");
        return;
    }
    let label, command;
    if (wdEnabled) {
        label = "Enabling watchdog (starts on boot)";
        command = 'sudo systemctl enable "${WATCHDOG_SERVICE_NAME:-rigcontrol_watchdog.service}"';
    } else if (currentActionMode === "cpu") {
        label = "Enabling CPU miners (start on boot)";
        command = 'sudo systemctl enable "${CPU_SERVICE_NAME:-miner-control_cpu.service}"';
    } else if (currentActionMode === "gpu") {
        label = "Enabling GPU miners (start on boot)";
        command = 'sudo systemctl enable "${GPU_SERVICE_NAME:-miner-control_gpu.service}"';
    } else if (currentActionMode === "aux") {
        label = "Enabling AUX service (starts on boot)";
        command = 'sudo systemctl enable "${AUX_SERVICE_NAME:-miner-control_aux.service}"';
    } else {
        label = "Enabling ALL miners (start on boot)";
        command = 'sudo systemctl enable "${CPU_SERVICE_NAME:-miner-control_cpu.service}" "${GPU_SERVICE_NAME:-miner-control_gpu.service}" "${AUX_SERVICE_NAME:-miner-control_aux.service}"';
    }
    setActionOutputLabel(label + " on {n}");
    cmdModalRigOverride = null;
    sendCommandToSelectedRigs(command);
}
function actionDisable() {
    if (selectedRigs.size === 0) {
        alert("No workers selected");
        return;
    }
    let label, command;
    if (wdEnabled) {
        label = "Disabling watchdog (won't start on boot)";
        command = 'sudo systemctl disable "${WATCHDOG_SERVICE_NAME:-rigcontrol_watchdog.service}"';
    } else if (currentActionMode === "cpu") {
        label = "Disabling CPU miners (won't start on boot)";
        command = 'sudo systemctl disable "${CPU_SERVICE_NAME:-miner-control_cpu.service}"';
    } else if (currentActionMode === "gpu") {
        label = "Disabling GPU miners (won't start on boot)";
        command = 'sudo systemctl disable "${GPU_SERVICE_NAME:-miner-control_gpu.service}"';
    } else if (currentActionMode === "aux") {
        label = "Disabling AUX service (won't start on boot)";
        command = 'sudo systemctl disable "${AUX_SERVICE_NAME:-miner-control_aux.service}"';
    } else {
        label = "Disabling ALL miners (won't start on boot)";
        command = 'sudo systemctl disable "${CPU_SERVICE_NAME:-miner-control_cpu.service}" "${GPU_SERVICE_NAME:-miner-control_gpu.service}" "${AUX_SERVICE_NAME:-miner-control_aux.service}"';
    }
    setActionOutputLabel(label + " on {n}");
    cmdModalRigOverride = null;
    sendCommandToSelectedRigs(command);
}
function confirmPowerAction(verb, detail) {
    const names = Array.from(selectedRigs);
    if (names.length === 0) {
        alert("No workers selected");
        return false;
    }
    const shown = names.length > 12 ? `${names.slice(0, 12).join(", ")}, +${names.length - 12} more` : names.join(", ");
    return window.confirm(`${verb} ${names.length} selected worker${names.length !== 1 ? "s" : ""}?\n\n${shown}\n\n${detail}`);
}
const UPDATE_SERVER_WORKER_KEY = "rigcontrol_update_server_worker";
const UPDATE_SERVER_FLAGS = ["--all", "--themes", "--caddy", "--mos"];
function getUpdateCommand(key) {
    const u = TEMPLATES_CONFIG.updates;
    return (u && typeof u[key] === "string") ? u[key].trim() : "";
}
function runCompareCommand(command, rigs) {
    if (!command) {
        alert("No compare command in templates.json (updates.agent_compare / updates.server_compare)");
        return;
    }
    cmdModalRigOverride = (rigs && rigs.length) ? rigs : null;
    pendingSendLabel = "Sending compare command to {n}";
    sendDirect(command);
}
function actionUpdateAgent(e) {
    if (e && e.ctrlKey) {
        if (selectedRigs.size === 0) {
            alert("No workers selected");
            return;
        }
        runCompareCommand(getUpdateCommand("agent_compare"), null);
        return;
    }
    if (selectedRigs.size === 0) {
        alert("No workers selected");
        return;
    }
    openUpdateAgentModal();
}
function openUpdateAgentModal() {
    const n = selectedRigs.size;
    const text = document.getElementById("update-agent-text");
    if (text) text.textContent = `Update the agent on ${n} selected worker${n === 1 ? "" : "s"}?`;
    document.getElementById("update-agent-modal")?.classList.remove("hidden");
}
function closeUpdateAgentModal() {
    document.getElementById("update-agent-modal")?.classList.add("hidden");
}
function runUpdateAgent(pi) {
    const key = pi ? "agent_update_pi" : "agent_update";
    const command = getUpdateCommand(key);
    if (!command) {
        alert(`No agent update command in templates.json (updates.${key})`);
        return;
    }
    if (selectedRigs.size === 0) {
        alert("No workers selected");
        return;
    }
    closeUpdateAgentModal();
    setActionOutputLabel(pi ? "Updating the Pi limited agent on {n}" : "Updating the agent on {n}");
    sendDirect(command);
}
function handleUpdateServerClick(e) {
    if (e && e.ctrlKey) {
        let saved = "";
        try { saved = localStorage.getItem(UPDATE_SERVER_WORKER_KEY) || ""; } catch (err) {}
        if (saved && Object.prototype.hasOwnProperty.call(rigsState || {}, saved)) {
            runCompareCommand(getUpdateCommand("server_compare"), [saved]);
            return;
        }
    }
    openUpdateServerModal();
}
function compareServerFromModal() {
    const rig = document.getElementById("update-server-select")?.value || "";
    if (!rig) {
        alert("Select the worker that is the dashboard server");
        return;
    }
    try { localStorage.setItem(UPDATE_SERVER_WORKER_KEY, rig); } catch (e) {}
    closeUpdateServerModal();
    runCompareCommand(getUpdateCommand("server_compare"), [rig]);
}
function openUpdateServerModal() {
    const select = document.getElementById("update-server-select");
    if (!select) return;
    let saved = "";
    try { saved = localStorage.getItem(UPDATE_SERVER_WORKER_KEY) || ""; } catch (e) {}
    const names = Object.keys(rigsState || {}).filter(name => name !== "rigs").sort();
    select.innerHTML = "";
    const placeholder = document.createElement("option");
    placeholder.value = "";
    placeholder.textContent = names.length ? "Select the server worker…" : "No workers yet";
    select.appendChild(placeholder);
    names.forEach((name) => {
        const opt = document.createElement("option");
        opt.value = name;
        opt.textContent = name;
        select.appendChild(opt);
    });
    select.value = names.includes(saved) ? saved : "";
    clearUpdateServerOptions();
    try { localStorage.removeItem("rigcontrol_update_server_options"); } catch (e) {}
    document.getElementById("update-server-modal")?.classList.remove("hidden");
}
function clearUpdateServerOptions() {
    document.querySelectorAll("#update-server-modal .update-server-opt").forEach((cb) => { cb.checked = false; });
}
function closeUpdateServerModal() {
    document.getElementById("update-server-modal")?.classList.add("hidden");
    clearUpdateServerOptions();
}
function runUpdateServer() {
    const rig = document.getElementById("update-server-select")?.value || "";
    if (!rig) {
        alert("Select the worker that is the dashboard server");
        return;
    }
    try { localStorage.setItem(UPDATE_SERVER_WORKER_KEY, rig); } catch (e) {}
    const flags = Array.from(document.querySelectorAll("#update-server-modal .update-server-opt:checked"))
        .map(cb => cb.value).filter(v => UPDATE_SERVER_FLAGS.includes(v));
    let command = getUpdateCommand("server_update");
    if (!command) {
        alert("No server update command in templates.json (updates.server_update)");
        return;
    }
    if (flags.length) {
        const tailAt = command.indexOf("; rc=$?");
        command = tailAt >= 0 ? command.slice(0, tailAt) + " " + flags.join(" ") + command.slice(tailAt) : command + " " + flags.join(" ");
    }
    const recreate = flags.filter(f => f === "--caddy" || f === "--mos");
    const extra = recreate.length ? `\n\n${recreate.join(" and ")} recreate${recreate.length === 1 ? "s" : ""} the ${recreate.map(f => f === "--caddy" ? "caddy" : "mosquitto").join(" and ")} container${recreate.length === 1 ? "" : "s"}.` : "";
    if (!confirm(`Update the dashboard server on "${rig}"${flags.length ? " with " + flags.join(" ") : ""}?\n\nThe dashboard restarts briefly.${extra}\n\nSome updates will not apply until you clear your browser's cache.`)) return;
    closeUpdateServerModal();
    setActionOutputLabel(`Updating the server on ${rig}`);
    cmdModalRigOverride = [rig];
    openCmdModal();
    const input = document.getElementById("cmd-input");
    if (input) input.value = `# updating server, please wait for reply details\n# safe to close this window\n${command}`;
    submitCmd();
}
function buildGpuResetCommand(restart, gpuIndexes) {
    const idx = Array.isArray(gpuIndexes) && gpuIndexes.length ? gpuIndexes.filter((n) => Number.isInteger(n) && n >= 0) : [];
    const lines = [
        '# GPU reset: stop the GPU miner, fan and persistence services, nvidia-smi -r' + (idx.length ? ' ( GPU ' + idx.join(", ") + ' )' : ' ( all GPUs )') + ', start nvidia-persistenced again' + (restart ? ', start the miner and fan services again' : ', leave the miner and fan services stopped'),
        'GPU_SVC="${GPU_SERVICE_NAME:-miner-control_gpu.service}"',
        'GPU_WAS=0; FAN_WAS=0; PERS_WAS=0',
        'if systemctl is-active --quiet "$GPU_SVC"; then GPU_WAS=1; fi',
        'if systemctl is-active --quiet fan-curve.service; then FAN_WAS=1; fi',
        'if systemctl is-active --quiet nvidia-persistenced.service; then PERS_WAS=1; fi',
        'if [ "$GPU_WAS" = 1 ]; then sudo systemctl stop "$GPU_SVC"; fi',
        'if [ "$FAN_WAS" = 1 ]; then sudo systemctl stop fan-curve.service; fi',
        'if [ "$PERS_WAS" = 1 ]; then sudo systemctl stop nvidia-persistenced.service; fi',
        'sleep 3',
    ];
    if (idx.length) {
        lines.push('RC=0', `for GPU_I in ${idx.join(" ")}; do sudo nvidia-smi -r -i "$GPU_I" || RC=$?; done`);
    } else {
        lines.push('sudo nvidia-smi -r; RC=$?');
    }
    lines.push(
        'echo "nvidia-smi -r exit code: $RC"',
        'if [ "$PERS_WAS" = 1 ]; then sudo systemctl start nvidia-persistenced.service; fi'
    );
    if (restart) {
        lines.push(
            'if [ "$FAN_WAS" = 1 ]; then sudo systemctl start fan-curve.service; fi',
            'if [ "$GPU_WAS" = 1 ]; then sudo systemctl start "$GPU_SVC"; fi',
            'echo "started again: gpu miner=$GPU_WAS fan=$FAN_WAS persistence=$PERS_WAS ( 1 = it was running before )"'
        );
    } else {
        lines.push('echo "left stopped: gpu miner=$GPU_WAS fan=$FAN_WAS ( 1 = it was running before, start it from the dashboard ), nvidia-persistenced started again: $PERS_WAS"');
    }
    lines.push(
        'if [ "$RC" != 0 ]; then echo "the reset failed: another process still holds a GPU ( docker container, desktop ), or this GPU / driver does not support it, a reboot is needed"; fi',
        '( exit "$RC" )'
    );
    return lines.join("\n");
}
function gpuResetTargets() {
    pruneSelectedGpus();
    return Array.from(selectedRigs).map((rig) => {
        const set = selectedGpus.get(rig);
        return { rig, gpus: set ? Array.from(set).sort((a, b) => a - b) : null };
    });
}
function actionGpuReset() {
    const targets = gpuResetTargets();
    if (targets.length === 0) {
        alert("No workers selected");
        return;
    }
    const label = (t) => t.gpus ? `${t.rig} ( GPU ${t.gpus.join(", ")} )` : t.rig;
    const shown = targets.length > 12 ? `${targets.slice(0, 12).map(label).join(", ")}, +${targets.length - 12} more` : targets.map(label).join(", ");
    const text = document.getElementById("gpu-reset-text");
    if (text) text.textContent = `Reset the GPUs on ${targets.length} selected worker${targets.length === 1 ? "" : "s"}? ${shown}`;
    document.getElementById("gpu-reset-modal")?.classList.remove("hidden");
}
function closeGpuResetModal() {
    document.getElementById("gpu-reset-modal")?.classList.add("hidden");
}
function runGpuReset(restart) {
    const targets = gpuResetTargets();
    if (targets.length === 0) {
        alert("No workers selected");
        return;
    }
    closeGpuResetModal();
    setActionOutputLabel(restart ? "Resetting GPUs and restarting the services on {n}" : "Resetting GPUs on {n}");
    const whole = targets.filter((t) => !t.gpus).map((t) => t.rig);
    if (whole.length) {
        cmdModalRigOverride = whole;
        sendCommandToSelectedRigs(buildGpuResetCommand(restart));
    }
    targets.filter((t) => t.gpus).forEach((t) => {
        cmdModalRigOverride = [t.rig];
        sendCommandToSelectedRigs(buildGpuResetCommand(restart, t.gpus));
    });
}
function updateGpuResetButton() {
    const btn = document.getElementById("btn-action-gpureset");
    if (!btn) return;
    const tab = colPickerTab();
    const show = (tab === "gpus" || tab === "workers") && selectedRigs.size > 0;
    btn.style.display = show ? "" : "none";
}
function actionReboot() {
    if (!confirmPowerAction("Reboot", "Mining stops and the workers go offline until they boot back up.")) return;
    setActionOutputLabel("Rebooting {n}");
    sendCommandToSelectedRigs("reboot now");
}
function actionShutdown() {
    if (!confirmPowerAction("Shut down", "The workers power off and must be turned back on manually.")) return;
    setActionOutputLabel("Shutting down {n}");
    sendCommandToSelectedRigs("shutdown now");
}
function actionRestart() {
    if (wdEnabled) {
        const label = "Restart watchdog";
        if (!confirmAction(label)) return;
        watchdogRestart();
        return;
    }
    const label =
        currentActionMode === "cpu" ? "Restart CPU miners" :
            currentActionMode === "gpu" ? "Restart GPU miners" :
                currentActionMode === "aux" ? "Restart AUX service" :
                    "Restart ALL miners";
    if (!confirmAction(label)) return;
    if (currentActionMode === "cpu") {
        cpuRestart();
    } else if (currentActionMode === "gpu") {
        gpuRestart();
    } else if (currentActionMode === "aux") {
        auxRestart();
    } else if (currentActionMode === "all") {
        cpuRestart();
        gpuRestart();
    }
}
async function gpuStart() {
    setActionOutputLabel("Starting GPU miners on {n}");
    await sendCommandToSelectedRigs("gpu.start");
}
async function gpuStop() {
    setActionOutputLabel("Stopping GPU miners on {n}");
	await sendCommandToSelectedRigs("gpu.stop");
}
async function gpuRestart() {
    setActionOutputLabel("Restarting GPU miners on {n}");
    await sendCommandToSelectedRigs("gpu.restart");
}
async function cpuStart() {
    setActionOutputLabel("Starting CPU miners on {n}");
    await sendCommandToSelectedRigs("cpu.start");
}
async function cpuStop() {
    setActionOutputLabel("Stopping CPU miners on {n}");
    await sendCommandToSelectedRigs("cpu.stop");
}
async function cpuRestart() {
    setActionOutputLabel("Restarting CPU miners on {n}");
    await sendCommandToSelectedRigs("cpu.restart");
}
async function auxStart() {
    setActionOutputLabel("Starting AUX service on {n}");
    await sendCommandToSelectedRigs("aux.start");
}
async function auxStop() {
    setActionOutputLabel("Stopping AUX service on {n}");
    await sendCommandToSelectedRigs("aux.stop");
}
async function auxRestart() {
    setActionOutputLabel("Restarting AUX service on {n}");
    await sendCommandToSelectedRigs("aux.restart");
}
async function watchdogStart() {
    setActionOutputLabel("Starting watchdog on {n}");
    await sendCommandToSelectedRigs("watchdog.start");
}
async function watchdogStop() {
    setActionOutputLabel("Stopping watchdog on {n}");
    await sendCommandToSelectedRigs("watchdog.stop");
}
async function watchdogRestart() {
    setActionOutputLabel("Restarting watchdog on {n}");
    await sendCommandToSelectedRigs("watchdog.restart");
}
function runRawShell(commandText) {
    if (!commandText || !commandText.trim()) return;
    sendCommandToSelectedRigs(commandText);
}
async function hardReset(ev) {
    ev.preventDefault();
    ev.stopPropagation();
    resetInProgress = true;
    setResetButtonDisabled(true);
    if (!window.confirm("Clear all known workers and reload fresh data?")) {
        resetInProgress = false;
        setResetButtonDisabled(false);
        return;
    }
    try {
        const r = await fetch(`${API}/reset`, { method: "POST" });
        if (r.ok) rigsState = {};
    } finally {
        resetInProgress = false;
        setResetButtonDisabled(false);
        render();
    }
}
function getFlightsheetName() {
    const el = document.getElementById("fs-name");
    if (!el) return "";
    return el.value
        .trim()
        .toLowerCase()
        .replace(/\s+/g, "-")
        .replace(/[^a-z0-9\-]/g, "");
}
let fsCurrentFlightsheetId = "";
function fsExtractFlightsheetId(rawText) {
    if (!rawText) return "";
    const m = String(rawText).match(/"flightsheetID"\s*:\s*"([^"]*)"/);
    return m ? m[1] : "";
}
function fsWithFlightsheetId(body) {
    return fsCurrentFlightsheetId ? { flightsheetID: fsCurrentFlightsheetId, ...body } : body;
}
function fsGenerateFlightsheetId(name, takenIds) {
    const base = (name || "").trim() || "flightsheet";
    let id = "";
    for (let i = 0; i < 50; i++) {
        id = `${base}-${Math.floor(100000 + Math.random() * 900000)}`;
        if (!takenIds.has(id)) break;
    }
    return id;
}
function fsEnsureFlightsheetIdForSave(name, asNew) {
    const overwriteId = asNew ? null : selectedFlightsheetId;
    const otherIds = new Set();
    for (const f of flightsheets) {
        otherIds.add(f.FlightsheetId);
        if (f.FlightsheetId === overwriteId) continue;
        const id = fsExtractFlightsheetId(f.Value);
        if (id) otherIds.add(id);
    }
    if (overwriteId) otherIds.delete(overwriteId);
    const keep = !asNew && fsCurrentFlightsheetId && !otherIds.has(fsCurrentFlightsheetId);
    if (!keep) fsCurrentFlightsheetId = idsNewId(name, otherIds);
    return fsCurrentFlightsheetId;
}
function collectFlightsheetEntries() {
    const cmd = fsFinalizeRawForAction().trim();
    if (!cmd) {
        alert("Cannot save empty flightsheet! Please enter a command in the flightsheet editor.");
        throw new Error("Empty command");
    }
    console.log("Saving flightsheet with command length:", cmd.length);
    return [
        { key: "RAW_COMMAND", gpu: 0, value: cmd }
    ];
}
let fsApplyToRigs = new Set();
function isFsApplyToDropdownOpen() {
    const list = document.getElementById("fs-apply-to-list");
    return !!list && !list.classList.contains("hidden");
}
function openFsApplyToDropdown() {
    populateFsApplyToWorkerList();
    document.getElementById("fs-apply-to-list")?.classList.remove("hidden");
    positionApplyToDropdown("btn-fs-apply-to-toggle", "fs-apply-to-list");
}
function closeFsApplyToDropdown() {
    document.getElementById("fs-apply-to-list")?.classList.add("hidden");
}
function toggleFsApplyToDropdown() {
    if (isFsApplyToDropdownOpen()) {
        closeFsApplyToDropdown();
    } else {
        openFsApplyToDropdown();
    }
}
function updateFsApplyToToggleLabel() {
    const btn = document.getElementById("btn-fs-apply-to-toggle");
    if (!btn) return;
    if (fsApplyToRigs.size === 0) {
        btn.textContent = "Workers";
    } else if (fsApplyToRigs.size === 1) {
        btn.textContent = Array.from(fsApplyToRigs)[0];
    } else {
        btn.textContent = `${fsApplyToRigs.size} workers`;
    }
}
function updateFsApplyToWorkersOptionCheckedState() {
    const opt = document.getElementById("fs-apply-to-workers-option");
    if (opt) opt.classList.toggle("fs-apply-to-active", fsApplyToRigs.size === 0);
}
function populateFsApplyToWorkerList() {
    const container = document.getElementById("fs-apply-to-workers");
    if (!container) return;
    container.innerHTML = "";
    const rigNames = Object.keys(rigsState || {})
        .filter(name => name !== "rigs")
        .sort();
    rigNames.forEach((name) => {
        const row = document.createElement("label");
        row.className = "fs-apply-to-worker-row";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = fsApplyToRigs.has(name);
        cb.addEventListener("change", () => {
            if (cb.checked) {
                fsApplyToRigs.add(name);
            } else {
                fsApplyToRigs.delete(name);
            }
            updateFsApplyToToggleLabel();
            updateFsApplyToWorkersOptionCheckedState();
            syncFsRawAfterApplyToChange();
        });
        const span = document.createElement("span");
        span.textContent = name;
        row.appendChild(cb);
        row.appendChild(span);
        container.appendChild(row);
    });
    updateFsApplyToWorkersOptionCheckedState();
}
function setFsApplyToRigs(names) {
    const rigNames = new Set(Object.keys(rigsState || {}).filter(name => name !== "rigs"));
    fsApplyToRigs = new Set((Array.isArray(names) ? names : []).filter(name => rigNames.has(name)));
    updateFsApplyToToggleLabel();
    if (isFsApplyToDropdownOpen()) populateFsApplyToWorkerList();
}
function clearFsApplyToSelection() {
    fsApplyToRigs.clear();
    updateFsApplyToToggleLabel();
    populateFsApplyToWorkerList();
    syncFsRawAfterApplyToChange();
}
function selectAllFsApplyTo() {
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs");
    fsApplyToRigs = new Set(rigNames);
    updateFsApplyToToggleLabel();
    populateFsApplyToWorkerList();
    syncFsRawAfterApplyToChange();
}
function syncFsRawAfterApplyToChange() {
    const rawEl = document.getElementById("fs-raw");
    if (!rawEl || rawEl.value.trim() === "") return;
    if (fsDualModeActive) {
        rawEl.value = buildFsActivePreview();
        autoResizeFsRaw();
        return;
    }
    const jsonItem = parseRigGpuJsonFromRaw(rawEl.value);
    if (!jsonItem) return;
    const values = collectFsFieldValues();
    const newBody = buildRigGpuJsonBody(values);
    if (/<<'EOF'\n[\s\S]*?\n[ \t]*EOF[ \t]*(?=\n|$)/.test(rawEl.value)) {
        rawEl.value = rawEl.value.replace(
            /(<<'EOF'\n)[\s\S]*?(\n[ \t]*EOF[ \t]*)(?=\n|$)/,
            (_full, pre, post) => `${pre}${newBody}${post}`
        );
    } else {
        rawEl.value = newBody;
    }
    rawEl.value = withApplyToLine(rawEl.value, fsApplyToRigs);
    autoResizeFsRaw();
}
function idsSplitNames(rows, idField) {
    const names = {};
    const out = [];
    (Array.isArray(rows) ? rows : []).forEach((r) => {
        if (r && r.Key === "NAME") names[r[idField]] = r.Value || "";
        else out.push(r);
    });
    out.forEach((r) => { r.Name = names[r[idField]] || r[idField]; });
    return out;
}
function idsNewId(name, taken) {
    const base = String(name || "").trim().replace(/[^A-Za-z0-9._-]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 40) || "item";
    let id = "";
    for (let i = 0; i < 100; i++) {
        id = `${base}-${Math.floor(100000 + Math.random() * 900000)}`;
        if (!taken.has(id)) break;
    }
    return id;
}
async function loadFlightsheets() {
    const res = await fetch(`${API}/api/flightsheets`);
    if (!res.ok) {
        alert("Failed to load flightsheets");
        return;
    }
    flightsheets = idsSplitNames(await res.json(), "FlightsheetId");
    flightsheets.forEach((fs) => {
        if (fs && typeof fs.Value === "string") fs.Value = renameOldServiceNames(fs.Value);
    });
    renderFlightsheets();
}
function renameOldServiceNames(text) {
    return text.replace(/(systemctl[ \t]+\w+[ \t]+)(?:miner-control|docker_events)_(cpu|gpu|aux)(?:\.service)?(?=[ \t]*(?:\n|$))/g, (m, pre, svc) => pre + svcRef(svc));
}
function extractFsRawValue(rawText, key) {
    if (!rawText) return "";
    const jsonItem = parseRigGpuJsonFromRaw(rawText);
    if (jsonItem) {
        const values = fsFieldsFromRigGpuJsonItem(jsonItem);
        return values[key] || "";
    }
    const match = rawText.match(new RegExp(`^${key}\\s+(?:0\\s+)?"([^"]*)"`, "m"));
    return match ? match[1] : "";
}
function extractFsPoolListDisplay(rawText) {
    if (!rawText) return "";
    const jsonItem = parseRigGpuJsonFromRaw(rawText);
    if (jsonItem) {
        const isCustom = jsonItem.miner === "custom";
        const sslOn = !isCustom && jsonItem.pool_ssl === true;
        if (Array.isArray(jsonItem.pool_urls) && jsonItem.pool_urls.length > 0) {
            return jsonItem.pool_urls
                .filter((u) => (u || "") !== "")
                .map((u) => {
                    const hasScheme = /^stratum\+(ssl|tcp):\/\//i.test(u || "");
                    return styledFsPoolUrlIfScheme(bareFsPoolUrl(u || ""), sslOn, hasScheme);
                })
                .join(" ");
        }
        const values = fsFieldsFromRigGpuJsonItem(jsonItem);
        return values.POOL || "";
    }
    return extractFsRawValue(rawText, "POOL");
}
function stripApplyToLine(text) {
    return (text || "").replace(/^# APPLY_TO=.*\n?/m, "");
}
function getApplyToFromText(text) {
    const m = (text || "").match(/^# APPLY_TO=(.*)$/m);
    return m ? m[1].split(",").map(s => s.trim()).filter(Boolean) : [];
}
function withApplyToLine(text, rigSet) {
    const stripped = stripApplyToLine(text);
    return rigSet && rigSet.size > 0
        ? `# APPLY_TO=${Array.from(rigSet).join(",")}\n${stripped}`
        : stripped;
}
function extractFsApplyToFromRaw(rawText) {
    if (!rawText) return [];
    const parsed = parseRigGpuItemsFromRaw(rawText);
    return (parsed && Array.isArray(parsed.apply_to_workers)) ? parsed.apply_to_workers : [];
}
const FS_RESTART_SERVICE_LABELS = { gpu: "GPU", cpu: "CPU", aux: "AUX" };
function extractFsRestartDisplay(rawText) {
    if (!rawText) return "";
    const parsed = parseRigGpuItemsFromRaw(rawText);
    if (!parsed || !Array.isArray(parsed.items) || parsed.items.length === 0) return "";
    const restarting = new Set();
    for (const item of parsed.items) {
        if (!item || typeof item !== "object") continue;
        const isOn = item.restart === true || item.restart === "true" || item.restart === 1 || item.restart === "1";
        if (!isOn) continue;
        const svc = classifyFsItemService(item, rawText);
        restarting.add(FS_RESTART_SERVICE_LABELS[svc] || "GPU");
    }
    return ["GPU", "CPU", "AUX"].filter((label) => restarting.has(label)).join(" ");
}
function renderFlightsheets() {
    const list = document.getElementById("fs-list");
    list.innerHTML = "";
    const sortedFlightsheets = [...flightsheets].sort((a, b) => {
        return naturalCompare(a.Name, b.Name);
    });
    for (const fs of sortedFlightsheets) {
        const row = document.createElement("div");
        row.className = "fs-item";
        const raw = fs.Value || "";
        const coin = extractFsRawValue(raw, "ALGO");
        const pool = extractFsPoolListDisplay(raw);
        const minerRaw = extractFsRawValue(raw, "MINER");
        const miner = (!minerRaw || minerRaw === "custom") ? (extractFsRawValue(raw, "CUSTOM_MINER") || minerRaw) : minerRaw;
        const applyToWorkers = extractFsApplyToFromRaw(raw);
        const applyToDisplay = applyToWorkers.length > 0 ? applyToWorkers.join(", ") : "Workers";
        const restart = extractFsRestartDisplay(raw);
        row.innerHTML = `
            <input type="checkbox" class="rig-select-checkbox fs-select-checkbox" title="Select flightsheet">
            <div class="fs-item-grid">
                <span class="fs-item-col fs-item-col-name">${escapeHtml(fs.Name)}</span>
                <span class="fs-item-col fs-item-col-applyto" title="${escapeHtml(applyToDisplay)}">${escapeHtml(applyToDisplay)}</span>
                <span class="fs-item-col fs-item-col-restart" title="${escapeHtml(restart)}">${escapeHtml(restart)}</span>
                <span class="fs-item-col fs-item-col-coin">${escapeHtml(coin)}</span>
                <span class="fs-item-col fs-item-col-miner">${escapeHtml(miner)}</span>
                <span class="fs-item-col fs-item-col-pool">${escapeHtml(pool)}</span>
            </div>
        `;
        row.dataset.id = fs.FlightsheetId;
        row.dataset.name = fs.Name;
        row.dataset.value = raw;
        row.dataset.algo = coin;
        row.dataset.miner = miner;
        row.dataset.pool = pool;
        row.dataset.restart = restart;
        if (fs.FlightsheetId === selectedFlightsheetId) {
            row.classList.add("selected");
        }
        const checkbox = row.querySelector(".fs-select-checkbox");
        checkbox.checked = selectedFlightsheetIds.has(fs.FlightsheetId);
        checkbox.addEventListener("click", (ev) => {
            ev.stopPropagation();
            if (checkbox.checked) {
                selectedFlightsheetIds.add(fs.FlightsheetId);
            } else {
                selectedFlightsheetIds.delete(fs.FlightsheetId);
            }
            syncFsSelectAllCheckbox();
        });
        row.addEventListener("click", () => {
            document
                .querySelectorAll("#fs-list .fs-item.selected")
                .forEach(e => e.classList.remove("selected"));
            row.classList.add("selected");
            selectedFlightsheetId = fs.FlightsheetId;
            document.getElementById("fs-name").value = fs.Name;
            fsCurrentFlightsheetId = fsExtractFlightsheetId(fs.Value || "");
            document.getElementById("fs-raw").value = fs.Value || "";
            populateFsFieldsFromRaw(fs.Value || "");
            const apiRefreshed = fsRefreshRawForMissingApi(fs.Value || "");
            autoResizeFsRaw();
            const status = document.getElementById("fs-status");
            if (status) status.textContent = apiRefreshed ? `Loaded "${fs.Name}" - miner api flags / host / port added from the template, not saved yet` : `Loaded "${fs.Name}"`;
        });
        list.appendChild(row);
    }
    populateFsAlgoFilter();
    populateFsMinerFilter();
    filterFlightsheetList();
    syncFsSelectAllCheckbox();
    autoSizeFsListColumns();
}
const FS_LIST_AUTOSIZE_PADDING_PX = 14;
let __fsListMeasureCanvas = null;
function measureFsListTextWidth(text, font) {
    if (!__fsListMeasureCanvas) {
        __fsListMeasureCanvas = document.createElement("canvas");
    }
    const ctx = __fsListMeasureCanvas.getContext && __fsListMeasureCanvas.getContext("2d");
    if (!ctx) return (text || "").length * 7;
    ctx.font = font;
    return ctx.measureText(text || "").width;
}
function fsListColumnFont(el) {
    const cs = getComputedStyle(el);
    return `${cs.fontStyle} ${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
}
function fsListHeaderTextWidth(el, font) {
    if (!el || !font) return 0;
    const cs = getComputedStyle(el);
    let text = el.textContent || "";
    if (cs.textTransform === "uppercase") text = text.toUpperCase();
    else if (cs.textTransform === "lowercase") text = text.toLowerCase();
    else if (cs.textTransform === "capitalize") text = text.replace(/\b\w/g, (c) => c.toUpperCase());
    let width = measureFsListTextWidth(text, font);
    const ls = parseFloat(cs.letterSpacing);
    if (!isNaN(ls) && ls !== 0 && text.length > 0) {
        width += ls * text.length;
    }
    return width;
}
const FS_LIST_NAME_MIN_PX = 140;
const FS_LIST_APPLYTO_MAX_PX = 170;
function autoSizeFsListColumns() {
    const header = document.querySelector("#fs-modal .fs-list-header .fs-item-grid");
    if (!header) return;
    const rowGrids = document.querySelectorAll("#fs-list .fs-item .fs-item-grid");
    const headerNameEl = header.children[0];
    const headerApplyToEl = header.children[1];
    const headerRestartEl = header.children[2];
    const headerAlgoEl = header.children[3];
    const headerMinerEl = header.children[4];
    const headerFont = headerMinerEl ? fsListColumnFont(headerMinerEl) : null;
    const sampleRowMinerEl = rowGrids.length > 0 ? rowGrids[0].children[4] : null;
    const rowFont = sampleRowMinerEl ? fsListColumnFont(sampleRowMinerEl) : headerFont;
    let nameWidth = 0;
    let applyToWidth = 0;
    let minerWidth = 0;
    let algoWidth = 0;
    let restartWidth = 0;
    if (headerNameEl && headerFont) {
        nameWidth = Math.max(nameWidth, fsListHeaderTextWidth(headerNameEl, headerFont));
    }
    if (headerApplyToEl && headerFont) {
        applyToWidth = Math.max(applyToWidth, fsListHeaderTextWidth(headerApplyToEl, headerFont));
    }
    if (headerRestartEl && headerFont) {
        restartWidth = Math.max(restartWidth, fsListHeaderTextWidth(headerRestartEl, headerFont));
    }
    if (headerAlgoEl && headerFont) {
        algoWidth = Math.max(algoWidth, fsListHeaderTextWidth(headerAlgoEl, headerFont));
    }
    if (headerMinerEl && headerFont) {
        minerWidth = Math.max(minerWidth, fsListHeaderTextWidth(headerMinerEl, headerFont));
    }
    if (rowFont) {
        rowGrids.forEach((grid) => {
            if (grid.children[0]) nameWidth = Math.max(nameWidth, measureFsListTextWidth(grid.children[0].textContent, rowFont));
            if (grid.children[1]) applyToWidth = Math.max(applyToWidth, measureFsListTextWidth(grid.children[1].textContent, rowFont));
            if (grid.children[2]) restartWidth = Math.max(restartWidth, measureFsListTextWidth(grid.children[2].textContent, rowFont));
            if (grid.children[3]) algoWidth = Math.max(algoWidth, measureFsListTextWidth(grid.children[3].textContent, rowFont));
            if (grid.children[4]) minerWidth = Math.max(minerWidth, measureFsListTextWidth(grid.children[4].textContent, rowFont));
        });
    }
    const namePx = Math.max(FS_LIST_NAME_MIN_PX, Math.ceil(nameWidth) + FS_LIST_AUTOSIZE_PADDING_PX);
    const applyToPx = Math.min(FS_LIST_APPLYTO_MAX_PX, Math.ceil(applyToWidth) + FS_LIST_AUTOSIZE_PADDING_PX);
    const algoPx = Math.ceil(algoWidth) + FS_LIST_AUTOSIZE_PADDING_PX;
    const minerPx = Math.ceil(minerWidth) + FS_LIST_AUTOSIZE_PADDING_PX;
    const restartPx = Math.ceil(restartWidth) + FS_LIST_AUTOSIZE_PADDING_PX;
    const template = `${namePx}px ${applyToPx}px ${restartPx}px ${algoPx}px ${minerPx}px 1fr`;
    header.style.gridTemplateColumns = template;
    rowGrids.forEach((grid) => {
        grid.style.gridTemplateColumns = template;
    });
}
const FS_ALGO_FILTER_NONE = "__none__";
function populateFsAlgoFilter() {
    const select = document.getElementById("fs-algo-filter");
    if (!select) return;
    const previousValue = select.value;
    const algos = [...new Set(
        Array.from(document.querySelectorAll("#fs-list .fs-item"))
            .map((item) => item.dataset.algo || "")
            .filter((a) => a !== "")
    )].sort((a, b) => a.localeCompare(b));
    select.innerHTML = "";
    const allOption = document.createElement("option");
    allOption.value = "";
    allOption.textContent = "All algos";
    select.appendChild(allOption);
    const noneOption = document.createElement("option");
    noneOption.value = FS_ALGO_FILTER_NONE;
    noneOption.textContent = "(no algo)";
    select.appendChild(noneOption);
    for (const algo of algos) {
        const option = document.createElement("option");
        option.value = algo;
        option.textContent = algo;
        select.appendChild(option);
    }
    const validValues = new Set(["", FS_ALGO_FILTER_NONE, ...algos]);
    select.value = validValues.has(previousValue) ? previousValue : "";
}
function populateFsMinerFilter() {
    const select = document.getElementById("fs-miner-filter");
    if (!select) return;
    const previousValue = select.value;
    const miners = [...new Set(
        Array.from(document.querySelectorAll("#fs-list .fs-item"))
            .map((item) => item.dataset.miner || "")
            .filter((m) => m !== "")
    )].sort((a, b) => a.localeCompare(b));
    select.innerHTML = "";
    const allOption = document.createElement("option");
    allOption.value = "";
    allOption.textContent = "All miners";
    select.appendChild(allOption);
    for (const miner of miners) {
        const option = document.createElement("option");
        option.value = miner;
        option.textContent = miner;
        select.appendChild(option);
    }
    select.value = miners.includes(previousValue) ? previousValue : "";
}
function filterFlightsheetList() {
    const query = (document.getElementById("fs-search")?.value || "").trim().toLowerCase();
    const algoFilter = document.getElementById("fs-algo-filter")?.value || "";
    const minerFilter = document.getElementById("fs-miner-filter")?.value || "";
    document.querySelectorAll("#fs-list .fs-item").forEach(item => {
        const name = (item.dataset.name || item.dataset.id || "").toLowerCase();
        const pool = (item.dataset.pool || "").toLowerCase();
        const matchesQuery = !query || name.includes(query) || pool.includes(query);
        const matchesAlgo = !algoFilter
            || (algoFilter === FS_ALGO_FILTER_NONE ? (item.dataset.algo || "") === "" : item.dataset.algo === algoFilter);
        const matchesMiner = !minerFilter || item.dataset.miner === minerFilter;
        item.style.display = (matchesQuery && matchesAlgo && matchesMiner) ? "" : "none";
    });
    syncFsSelectAllCheckbox();
}
function syncFsSelectAllCheckbox() {
    const headerCb = document.getElementById("fs-select-all-checkbox");
    if (!headerCb) return;
    const visible = Array.from(document.querySelectorAll("#fs-list .fs-item"))
        .filter(item => item.style.display !== "none");
    const anySelected = visible.some(item => selectedFlightsheetIds.has(item.dataset.id));
    const allSelected = visible.length > 0 && visible.every(item => selectedFlightsheetIds.has(item.dataset.id));
    headerCb.checked = allSelected;
    headerCb.indeterminate = !allSelected && anySelected;
}
function toggleSelectAllFlightsheets() {
    const visible = Array.from(document.querySelectorAll("#fs-list .fs-item"))
        .filter(item => item.style.display !== "none");
    if (visible.length === 0) return;
    const allSelected = visible.every(item => selectedFlightsheetIds.has(item.dataset.id));
    visible.forEach(item => {
        if (allSelected) {
            selectedFlightsheetIds.delete(item.dataset.id);
        } else {
            selectedFlightsheetIds.add(item.dataset.id);
        }
        const cb = item.querySelector(".fs-select-checkbox");
        if (cb) cb.checked = !allSelected;
    });
    syncFsSelectAllCheckbox();
}
async function saveFlightsheet(flightsheetId, entries) {
    if (!flightsheetId) {
        throw new Error("Flightsheet name is required");
    }
    if (!Array.isArray(entries) || entries.length === 0) {
        throw new Error("Flightsheet has no entries to save");
    }
    const res = await fetch(
        `${API}/api/flightsheets/${encodeURIComponent(flightsheetId)}`,
        {
            method: "PUT",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ entries })
        }
    );
    if (!res.ok) {
        const errorData = await res.json().catch(() => ({}));
        const errorMsg = errorData.detail || errorData.message || "Failed to save flightsheet";
        throw new Error(errorMsg);
    }
    return await res.json();
}
let fsSlotChecked = { gpu: false, cpu: false, aux: false };
function fsResetSlotChecks() {
    fsSlotChecked = { gpu: false, cpu: false, aux: false };
}
function fsSyncSlotChecksUI() {
    const active = getCurrentFsServiceType();
    document.querySelectorAll("#fs-slot-writes .fs-slot-write").forEach((cb) => {
        cb.checked = !!fsSlotChecked[cb.dataset.service];
    });
    document.querySelectorAll("#fs-service-tabs .fs-service-tab, #raw-content-service-tabs .fs-service-tab, #fs-miner-config-tabs .fs-miner-config-tab").forEach((btn) => {
        btn.disabled = !fsSlotChecked[btn.dataset.service];
    });
    const locked = !fsSlotChecked[active];
    const panel = document.getElementById("fs-fields-panel");
    if (panel) {
        panel.classList.toggle("fs-slot-locked", locked);
        panel.inert = locked;
    }
    const hint = document.getElementById("fs-slot-writes-hint");
    if (hint) hint.textContent = "choose which type(s) of miners this fs applies, un-checked slots will not replace current fs ( each slot is its own config and service )";
}
function fsConfirmNoMiner() {
    const active = getCurrentFsServiceType();
    const checked = ["gpu", "cpu", "aux"].filter((svc) => fsSlotChecked[svc]);
    if (!checked.length) {
        alert("Tick the slot(s) this flightsheet applies to ( GPU / CPU / AUX ) above the settings first.");
        return false;
    }
    for (const svc of checked) {
        const values = svc === active ? collectFsFieldValues() : ((fsDualModeSlots[svc] && fsDualModeSlots[svc].values) || {});
        if (fsSlotHasRealContent(values)) continue;
        if (!confirm(`${svc.toUpperCase()}: no miner is selected and MINER_START_STOP is not set to false.\n\nThe worker's miner-control will stop with "MINER not set" for this slot.\n\nWrite the ${svc.toUpperCase()} slot anyway? ( OK = write it, Cancel = cancel )`)) return false;
    }
    return true;
}
async function saveFlightsheetFromDialog(asNew) {
    const name = getFlightsheetName();
    if (!name) {
        alert("Flightsheet name is required");
        return;
    }
    if (!fsConfirmNoMiner()) return;
    try {
        const selectedFs = (asNew !== true && selectedFlightsheetId) ? flightsheets.find((f) => f.FlightsheetId === selectedFlightsheetId) : null;
        const existing = selectedFs && (selectedFs.Name || "").trim() === name.trim() ? selectedFs : null;
        const innerId = fsEnsureFlightsheetIdForSave(name, asNew === true || !existing);
        const dbId = existing ? existing.FlightsheetId : innerId;
        const entries = collectFlightsheetEntries();
        entries.push({ key: "NAME", gpu: 0, value: name });
        await saveFlightsheet(dbId, entries);
        selectedFlightsheetId = dbId;
        await loadFlightsheets();
        const status = document.getElementById("fs-status");
        if (status) status.textContent = (selectedFs && !existing) ? `Saved "${name}" as a new flightsheet ( the name changed, "${selectedFs.Name}" is unchanged )` : `Saved "${name}"`;
    } catch (err) {
        alert(`Error saving flightsheet: ${err.message}`);
    }
}
let fsExtraPoolUrls = [];
let fsPoolUrlsExplicitlySet = false;
let fsPrimaryPoolUrl = "";
let fsBzminerOcJsonUserConfig = "";
let fsSrbminerOriginalUserConfig = "";
let fsXmrigHugepages = "";
let fsMinerConfigFork = "";
let fsXmrigOcJsonUserConfig = "";
let fsXmrigCpuConfigJson = "";
let fsMinerConfigOriginal = null;
let fsPoolUrlToken = "%URL%";
let fsPoolUrlNeedsToken = true;
let fsRigGpuItemOriginal = null;
let fsMinerRawOriginal = "";
let fsDualModeActive = false;
let fsDualModeSlots = { gpu: null, cpu: null, aux: null };
let fsCurrentServiceType = "gpu";
function bareFsPoolUrl(url) {
    return (url || "").trim()
        .replace(/^stratum\+ssl:\/\//, "")
        .replace(/^stratum\+tcp:\/\//, "");
}
function styledFsPoolUrlIfScheme(bareUrl, sslOn, hasScheme) {
    if (!bareUrl) return "";
    if (!hasScheme) return bareUrl;
    return (sslOn ? "stratum+ssl://" : "stratum+tcp://") + bareUrl;
}
function forcedSchemeFromPoolToken(token) {
    const t = (token || "").trim();
    if (/^stratum\+ssl:\/\/.*%URL%/i.test(t)) return true;
    if (/^stratum\+tcp:\/\/.*%URL%/i.test(t)) return false;
    return null;
}
function applyForcedPoolScheme(full, sslOn) {
    const bare = bareFsPoolUrl(full);
    return bare ? (sslOn ? "stratum+ssl://" : "stratum+tcp://") + bare : full;
}
const FS_POOL_ADDRESS_RE = /(?:stratum\+ssl:\/\/|stratum\+tcp:\/\/|ssl:\/\/|tcp:\/\/)?((?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}|(?:\d{1,3}\.){3}\d{1,3}):(\d{2,5})\b/g;
function extractPoolLinesFromText(text) {
    if (!text) return [];
    const seen = new Set();
    const found = [];
    let m;
    FS_POOL_ADDRESS_RE.lastIndex = 0;
    while ((m = FS_POOL_ADDRESS_RE.exec(text)) !== null) {
        const addr = `${m[1]}:${m[2]}`;
        if (!seen.has(addr)) {
            seen.add(addr);
            found.push(m[0]);
        }
    }
    return found;
}
function extractPoolAddressesFromText(text) {
    if (!text) return [];
    const seen = new Set();
    const found = [];
    let m;
    FS_POOL_ADDRESS_RE.lastIndex = 0;
    while ((m = FS_POOL_ADDRESS_RE.exec(text)) !== null) {
        const addr = `${m[1]}:${m[2]}`;
        if (!seen.has(addr)) {
            seen.add(addr);
            found.push(addr);
        }
    }
    return found;
}
function updateManagePoolsBtnLabel() {
    const btn = document.getElementById("btn-manage-pools");
    if (!btn) return;
    const count = fsExtraPoolUrls.length;
    btn.title = count > 0
        ? `Add/edit backup pools for failover (${count} backup pool${count === 1 ? "" : "s"} configured)`
        : "Add/edit backup pools for failover";
}
function buildFsPoolCmdPreview(minerName, urls) {
    const list = (urls.length > 0 ? urls : [""]).map((u) => (u || "").trim());
    const W = "%WALLET%";
    const P = "%PASS%";
    const miner = (minerName || "").trim().toLowerCase();
    switch (miner) {
        case "xmrig":
            return list.map((h) => `-o ${h} -u ${W} -p ${P}`).join(" ");
        case "wildrig-multi":
        case "wildrig-ng":
        case "wildrig":
            return list.map((h) => `--url ${h} --user ${W} --pass ${P}`).join(" ");
        case "trex":
        case "t-rex":
            return list.map((u) => `-o ${u} -u ${W} -p ${P}`).join(" ");
        case "teamredminer":
            return list.map((u) => `-o ${u} -u ${W} -p ${P}`).join(" ");
        case "lolminer":
            return list.map((u) => `--pool ${u} --user ${W} --pass ${P}`).join(" ");
        case "gminer":
            return list.map((h) => `--server ${h} --user ${W}`).join(" ");
        case "rigel":
            return list.map((u) => `-o ${u} -u ${W}`).join(" ");
        case "srbminer":
        case "srbminer-multi":
        case "srbminer-cpu":
        case "srbminer-gpu":
        case "srbminer-multi-cpu":
            return list.join(",");
        case "bzminer":
            return list.join(" ");
        case "onezerominer":
            return list.join(",");
        default:
            return list.join("  ");
    }
}
function refreshFsPoolFieldDisplay() {
    const poolEl = document.getElementById("fs-field-pool");
    if (!poolEl) return;
    if (fsExtraPoolUrls.length === 0) {
        poolEl.classList.remove("fs-pool-multi-preview");
        if (fsPrimaryPoolUrl) poolEl.value = fsPrimaryPoolUrl;
        return;
    }
    const miner = document.getElementById("fs-field-miner")?.value || "";
    poolEl.value = buildFsPoolCmdPreview(miner, [fsPrimaryPoolUrl, ...fsExtraPoolUrls]);
    poolEl.classList.add("fs-pool-multi-preview");
}
function snapshotFsLiveStash() {
    return {
        fsExtraPoolUrls: fsExtraPoolUrls.slice(),
        fsPrimaryPoolUrl,
        fsPoolUrlsExplicitlySet,
        fsBzminerOcJsonUserConfig,
        fsSrbminerOriginalUserConfig,
        fsXmrigHugepages,
        fsMinerConfigFork,
        fsXmrigOcJsonUserConfig,
        fsXmrigCpuConfigJson,
        fsMinerConfigOriginal: fsMinerConfigOriginal ? JSON.parse(JSON.stringify(fsMinerConfigOriginal)) : null,
        fsPoolUrlToken,
        fsPoolUrlNeedsToken,
        fsRigGpuItemOriginal: fsRigGpuItemOriginal ? JSON.parse(JSON.stringify(fsRigGpuItemOriginal)) : null,
        fsMinerRawOriginal,
    };
}
function restoreFsLiveStash(stash) {
    fsExtraPoolUrls = (stash.fsExtraPoolUrls || []).slice();
    fsPrimaryPoolUrl = stash.fsPrimaryPoolUrl || "";
    fsPoolUrlsExplicitlySet = !!stash.fsPoolUrlsExplicitlySet;
    fsBzminerOcJsonUserConfig = stash.fsBzminerOcJsonUserConfig || "";
    fsSrbminerOriginalUserConfig = stash.fsSrbminerOriginalUserConfig || "";
    fsXmrigHugepages = stash.fsXmrigHugepages || "";
    fsMinerConfigFork = stash.fsMinerConfigFork || "";
    fsXmrigOcJsonUserConfig = stash.fsXmrigOcJsonUserConfig || "";
    fsXmrigCpuConfigJson = stash.fsXmrigCpuConfigJson || "";
    fsMinerConfigOriginal = stash.fsMinerConfigOriginal ? JSON.parse(JSON.stringify(stash.fsMinerConfigOriginal)) : null;
    fsPoolUrlToken = stash.fsPoolUrlToken || "";
    fsPoolUrlNeedsToken = !!stash.fsPoolUrlNeedsToken;
    fsRigGpuItemOriginal = stash.fsRigGpuItemOriginal ? JSON.parse(JSON.stringify(stash.fsRigGpuItemOriginal)) : null;
    fsMinerRawOriginal = stash.fsMinerRawOriginal || "";
}
function collectFsFieldValuesWithExtras() {
    return {
        ...collectFsFieldValues(),
        SSL: document.getElementById("fs-field-ssl")?.checked ? "true" : "false",
    };
}
function applyFsFieldValuesToForm(values) {
    for (const [key, info] of Object.entries(FS_RAW_KEY_MAP)) {
        const el = document.getElementById(info.id);
        if (!el) continue;
        const v = values[key];
        if (v === undefined) continue;
        if (info.type === "checkbox") {
            el.checked = v === "true";
        } else {
            el.value = v;
        }
    }
    const sslEl = document.getElementById("fs-field-ssl");
    if (sslEl) sslEl.checked = values.SSL === "true";
    const tlsEl = document.getElementById("fs-field-tls");
    if (tlsEl) tlsEl.checked = values.TLS === "true";
    const argsOnlyEl = document.getElementById("fs-field-args-only");
    if (argsOnlyEl) argsOnlyEl.checked = values.ARGS_ONLY === "true";
    if ("SERVICE_TYPE" in values) setFsCurrentServiceType(values.SERVICE_TYPE);
    fsUpdateRestartCheckboxDisabled();
}
function isSrbminerFamily(minerName) {
    return (minerName || "").toLowerCase().startsWith("srbminer");
}
function classifyFsItemService(item, rawTextHint) {
    const mc = (item && item.miner_config) || {};
    const cpuFieldTruthy = mc.cpu === 1 || mc.cpu === true || mc.cpu === "1" || mc.cpu === "true";
    const cpuFieldFalsy = mc.cpu === 0 || mc.cpu === false || mc.cpu === "0" || mc.cpu === "false";
    const hasDisableGpuFlag = /(^|\s)--disable-gpu(\s|$)/.test(mc.user_config || "");
    if (cpuFieldTruthy) return "cpu";
    if (cpuFieldFalsy) return "gpu";
    if (hasDisableGpuFlag) return "cpu";
    if (rawTextHint && /rig-cpu\.json/.test(rawTextHint)) return "cpu";
    if (rawTextHint && /rig-aux\.json/.test(rawTextHint)) return "aux";
    return "gpu";
}
function clearFsFields() {
    fsResetSlotChecks();
    fsExtraPoolUrls = [];
    fsPrimaryPoolUrl = "";
    fsPoolUrlsExplicitlySet = false;
    fsBzminerOcJsonUserConfig = "";
    fsSrbminerOriginalUserConfig = "";
    fsXmrigHugepages = "";
    fsMinerConfigFork = "";
    fsXmrigOcJsonUserConfig = "";
    fsXmrigCpuConfigJson = "";
    fsMinerConfigOriginal = null;
    fsPoolUrlToken = "%URL%";
    fsPoolUrlNeedsToken = true;
    fsRigGpuItemOriginal = null;
    fsMinerRawOriginal = "";
    fsDualModeActive = false;
    fsDualModeSlots = { gpu: null, cpu: null, aux: null };
    fsCurrentServiceType = "gpu";
    fsSyncServiceTabsUI();
    refreshFsPoolFieldDisplay();
    updateManagePoolsBtnLabel();
    for (const id of Object.keys(FS_FIELD_DEFAULTS)) {
        const el = document.getElementById(id);
        if (!el) continue;
        el.value = id === "fs-field-service-type" ? "gpu" : "";
    }
    for (const id of Object.keys(FS_CHECKBOX_FIELD_DEFAULTS)) {
        const el = document.getElementById(id);
        if (el) el.checked = false;
    }
    const poolTokenEl = document.getElementById("fs-mc-pool-token");
    if (poolTokenEl) poolTokenEl.value = "%URL%";
    fsUpdateRestartCheckboxDisabled();
}
let managePoolsDialogMode = "flightsheet";
const FS_POOLS_DIALOG_SIZE_KEY_FLIGHTSHEET = "rigcontrol_fs_pools_dialog_size_flightsheet";
const FS_POOLS_DIALOG_SIZE_KEY_WALLET = "rigcontrol_fs_pools_dialog_size_wallet";
function fsPoolsDialogSizeStorageKey(mode) {
    return mode === "wallet" ? FS_POOLS_DIALOG_SIZE_KEY_WALLET : FS_POOLS_DIALOG_SIZE_KEY_FLIGHTSHEET;
}
function restoreFsPoolsDialogSize(mode) {
    const dialog = document.querySelector("#fs-pools-modal .fs-pools-dialog");
    if (!dialog) return;
    try {
        const raw = localStorage.getItem(fsPoolsDialogSizeStorageKey(mode));
        if (raw) {
            const size = JSON.parse(raw);
            dialog.style.width = size.width || "";
            dialog.style.height = size.height || "";
        } else {
            dialog.style.width = "";
            dialog.style.height = "";
            {
                const tabId = mode === "wallet" ? "#wallet-modal" : "#fs-modal";
                const tabW = document.querySelector(`${tabId} .cmd-dialog`)?.offsetWidth || 0;
                if (tabW > 0) dialog.style.width = `${Math.round(tabW * 0.7)}px`;
            }
        }
    } catch (err) {
        console.error("Failed to restore saved Manage Pools dialog size, ignoring it", err);
    }
}
function setupFsPoolsDialogSizeSaving() {
    const dialog = document.querySelector("#fs-pools-modal .fs-pools-dialog");
    const modal = document.getElementById("fs-pools-modal");
    if (!dialog || !modal || typeof ResizeObserver === "undefined") return;
    let saveTimer = null;
    const observer = new ResizeObserver(() => {
        if (modal.classList.contains("hidden")) return;
        clearTimeout(saveTimer);
        saveTimer = setTimeout(() => {
            const key = fsPoolsDialogSizeStorageKey(managePoolsDialogMode);
            localStorage.setItem(key, JSON.stringify({
                width: dialog.style.width || `${dialog.offsetWidth}px`,
                height: dialog.style.height || `${dialog.offsetHeight}px`,
            }));
        }, 300);
    });
    observer.observe(dialog);
}
const FS_MC_DIALOG_SIZE_KEY = "rigcontrol_fs_mc_dialog_size";
function restoreFsMcDialogSize() {
    const dialog = document.querySelector("#fs-miner-config-modal .fs-miner-config-dialog");
    if (!dialog) return;
    try {
        const raw = localStorage.getItem(FS_MC_DIALOG_SIZE_KEY);
        if (raw) {
            const size = JSON.parse(raw);
            dialog.style.width = size.width || "";
        } else {
            dialog.style.width = "";
            const tabW = document.querySelector("#fs-modal .cmd-dialog")?.offsetWidth || 0;
            if (tabW > 0) dialog.style.width = `${Math.round(tabW * 0.7)}px`;
        }
    } catch (err) {
        console.error("Failed to restore saved Miner Config dialog size, ignoring it", err);
    }
}
function setupFsMcDialogSizeSaving() {
    const dialog = document.querySelector("#fs-miner-config-modal .fs-miner-config-dialog");
    const modal = document.getElementById("fs-miner-config-modal");
    if (!dialog || !modal || typeof ResizeObserver === "undefined") return;
    let saveTimer = null;
    const observer = new ResizeObserver(() => {
        if (modal.classList.contains("hidden")) return;
        clearTimeout(saveTimer);
        saveTimer = setTimeout(() => {
            localStorage.setItem(FS_MC_DIALOG_SIZE_KEY, JSON.stringify({
                width: dialog.style.width || `${dialog.offsetWidth}px`,
            }));
        }, 300);
    });
    observer.observe(dialog);
}
function setManagePoolsExplainer(mode) {
    const el = document.getElementById("fs-pools-explainer");
    if (!el) return;
    el.textContent = mode === "wallet"
        ? "Each line is a list of pools, in order - first is primary, second is secondary, third is tertiary, and so on. Paste a pools list to extract pools automatically."
        : "One pool per line - first line is primary, second is secondary, third is tertiary, and so on in that order. All pools share this flightsheet's single SSL setting - not every miner supports backup pools the same way (or at all), see the rig-side docs for your miner. Paste a pools list to extract pools automatically.";
}
function openManagePoolsDialog() {
    managePoolsDialogMode = "flightsheet";
    setManagePoolsExplainer("flightsheet");
    const poolEl = document.getElementById("fs-field-pool");
    const primarySource = fsExtraPoolUrls.length > 0 ? fsPrimaryPoolUrl : (poolEl?.value || "");
    const lines = [primarySource, ...fsExtraPoolUrls]
        .map((v) => (v || "").trim())
        .filter((v) => v !== "");
    const textarea = document.getElementById("fs-pools-textarea");
    if (textarea) textarea.value = lines.join("\n");
    document.querySelector("#fs-pools-modal .fs-pools-dialog")?.classList.remove("fs-pools-dialog-wide");
    restoreFsPoolsDialogSize("flightsheet");
    document.getElementById("fs-pools-modal")?.classList.remove("hidden");
}
function openWalletManagePoolsDialog() {
    managePoolsDialogMode = "wallet";
    setManagePoolsExplainer("wallet");
    const pools = getWalletPoolsFromSelect();
    const textarea = document.getElementById("fs-pools-textarea");
    if (textarea) textarea.value = pools.join("\n");
    document.querySelector("#fs-pools-modal .fs-pools-dialog")?.classList.add("fs-pools-dialog-wide");
    restoreFsPoolsDialogSize("wallet");
    document.getElementById("fs-pools-modal")?.classList.remove("hidden");
}
function closeManagePoolsDialog() {
    document.getElementById("fs-pools-modal")?.classList.add("hidden");
}
function fsSyncSslTlsIndicators() {
    const sslEl = document.getElementById("fs-field-ssl");
    const tlsEl = document.getElementById("fs-field-tls");
    const pool = document.getElementById("fs-field-pool")?.value || "";
    if (sslEl) {
        if (/^\s*stratum\+ssl:\/\//i.test(pool)) sslEl.checked = true;
        else if (/^\s*stratum\+tcp:\/\//i.test(pool)) sslEl.checked = false;
    }
    if (tlsEl) {
        const args = document.getElementById("fs-field-args")?.value || "";
        tlsEl.checked = /(^|\s)--tls(\s+(true|1))?(\s|$)/i.test(args) && !/(^|\s)--tls\s+(false|0)(\s|$)/i.test(args);
    }
}
function initFsSslTlsIndicators() {
    ["fs-field-ssl", "fs-field-tls"].forEach((id) => {
        const el = document.getElementById(id);
        if (!el) return;
        el.tabIndex = -1;
        const label = el.closest("label");
        if (label) label.classList.add("fs-indicator");
        ["click", "mousedown", "keydown"].forEach((ev) => el.addEventListener(ev, (e) => { e.preventDefault(); e.stopPropagation(); }, true));
        if (label) label.addEventListener("click", (e) => { e.preventDefault(); e.stopPropagation(); }, true);
    });
    ["fs-field-pool", "fs-field-args"].forEach((id) => document.getElementById(id)?.addEventListener("input", fsSyncSslTlsIndicators));
}
function detectExplicitSslFromText(text) {
    if (!text) return null;
    const firstLine = (text.split("\n").find((l) => l.trim() !== "") || "");
    if (/stratum\+ssl:\/\//i.test(firstLine)) return true;
    if (/stratum\+tcp:\/\//i.test(firstLine)) return false;
    if (/stratum\+ssl:\/\//i.test(text)) return true;
    if (/stratum\+tcp:\/\//i.test(text)) return false;
    return null;
}
function saveManagePoolsDialog() {
    const textarea = document.getElementById("fs-pools-textarea");
    const rawText = textarea?.value || "";
    if (managePoolsDialogMode === "wallet") {
        setWalletPoolsSelect(extractPoolAddressesFromText(rawText));
        closeManagePoolsDialog();
        return;
    }
    const lines = rawText.split("\n").map((l) => l.trim()).filter((l) => l !== "");
    const sslEl = document.getElementById("fs-field-ssl");
    const explicitSsl = detectExplicitSslFromText(rawText);
    if (sslEl && explicitSsl !== null) sslEl.checked = explicitSsl;
    fsPrimaryPoolUrl = lines[0] || "";
    fsExtraPoolUrls = lines.slice(1);
    fsPoolUrlsExplicitlySet = true;
    updateManagePoolsBtnLabel();
    refreshFsPoolFieldDisplay();
    const poolEl = document.getElementById("fs-field-pool");
    if (poolEl) updateRawFromFieldChange(poolEl);
    closeManagePoolsDialog();
}
function fsCustomUrlTargetIds() {
    if (selectedFlightsheetIds.size > 0) return [...selectedFlightsheetIds];
    return selectedFlightsheetId ? [selectedFlightsheetId] : [];
}
// Matches a flightsheet's tee ... rig-gpu/cpu/aux.json heredoc block
const FS_SERVICE_BLOCK_RE = () => /(tee\s+\S*rig-(gpu|cpu|aux)\.json[^\n]*<<'EOF'\n)([\s\S]*?)(\n[ \t]*EOF[ \t]*)(?=\n|$)/g;
function mapFsServiceBlocks(rawText, service, transform) {
    return (rawText || "").replace(FS_SERVICE_BLOCK_RE(), (whole, pre, svc, jsonBody, post) => {
        if (svc !== service) return whole;
        return pre + transform(jsonBody) + post;
    });
}
function collectFromFsServiceBlocks(rawText, service, extractFn) {
    const out = [];
    let m;
    const re = FS_SERVICE_BLOCK_RE();
    while ((m = re.exec(rawText || "")) !== null) {
        const [, , svc, jsonBody] = m;
        if (svc === service) out.push(...extractFn(jsonBody));
    }
    return out;
}
function customMinerUrlsInRaw(rawText, service) {
    return collectFromFsServiceBlocks(rawText, service, (body) => {
        const urls = [];
        const re = /"install_url"\s*:\s*"([^"]*)"/g;
        let m;
        while ((m = re.exec(body)) !== null) urls.push(m[1]);
        return urls;
    });
}
function replaceCustomMinerUrlsInRaw(rawText, service, newUrl) {
    return mapFsServiceBlocks(rawText, service, (body) =>
        body.replace(/("install_url"\s*:\s*")[^"]*(")/g, (_m, pre, post) => `${pre}${newUrl}${post}`)
    );
}
function customMinerNamesInRaw(rawText, service) {
    return collectFromFsServiceBlocks(rawText, service, (body) => {
        const names = [];
        const re = /"miner_alt"\s*:\s*"([^"]*)"/g;
        let m;
        while ((m = re.exec(body)) !== null) if (m[1]) names.push(m[1]);
        return names;
    });
}
function replaceCustomMinerNamesInRaw(rawText, service, newName) {
    return mapFsServiceBlocks(rawText, service, (body) => {
        if (!/"miner"\s*:\s*"custom"/.test(body)) return body;
        let out = body.replace(/("miner_alt"\s*:\s*")[^"]*(")/g, (_m, p1, p2) => `${p1}${newName}${p2}`);
        out = out.replace(/("miner"\s*:\s*")([^"]*)(")/g, (m2, p1, val, p2) => (val === "custom" ? m2 : `${p1}${newName}${p2}`));
        return out;
    });
}
let fsCustomUrlActiveService = "gpu";
function fsCustomUrlSetActiveTabUI(service) {
    document.querySelectorAll("#fs-custom-url-tabs .fs-miner-config-tab").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.service === service);
    });
}
// Refreshes the custom-url/name summary for the targeted flightsheets' service blocks
function refreshFsCustomUrlDialogForService(ids, service) {
    const byId = new Map(flightsheets.map((fs) => [fs.FlightsheetId, fs]));
    let withEitherCount = 0;
    const distinctUrls = new Set();
    const distinctNames = new Set();
    for (const id of ids) {
        const raw = byId.get(id)?.Value || "";
        const urls = customMinerUrlsInRaw(raw, service);
        const names = customMinerNamesInRaw(raw, service);
        if (urls.length > 0) urls.forEach((u) => distinctUrls.add(u));
        if (names.length > 0) names.forEach((n) => distinctNames.add(n));
        if (urls.length > 0 || names.length > 0) withEitherCount++;
    }
    const summaryEl = document.getElementById("fs-custom-url-summary");
    if (summaryEl) {
        const skipped = ids.length - withEitherCount;
        summaryEl.textContent = withEitherCount === 0
            ? `None of the ${ids.length} selected flightsheet${ids.length === 1 ? "" : "s"} have a custom ${service.toUpperCase()} miner to edit.`
            : `${withEitherCount} of ${ids.length} selected flightsheet${ids.length === 1 ? "" : "s"} have a custom ${service.toUpperCase()} miner url and/or name.`
                + (skipped > 0 ? ` The other ${skipped} will be left unchanged.` : "");
    }
    const nameInput = document.getElementById("fs-custom-miner-name-input");
    if (nameInput) nameInput.value = distinctNames.size === 1 ? [...distinctNames][0] : "";
    const urlInput = document.getElementById("fs-custom-url-input");
    if (urlInput) urlInput.value = distinctUrls.size === 1 ? [...distinctUrls][0] : "";
}
function fsCustomUrlSwitchTab(service) {
    if (!["gpu", "cpu", "aux"].includes(service) || service === fsCustomUrlActiveService) return;
    fsCustomUrlActiveService = service;
    fsCustomUrlSetActiveTabUI(service);
    refreshFsCustomUrlDialogForService(fsCustomUrlTargetIds(), service);
}
function openFsCustomUrlDialog() {
    const ids = fsCustomUrlTargetIds();
    if (ids.length === 0) {
        alert("No flightsheet selected");
        return;
    }
    fsCustomUrlActiveService = "gpu";
    fsCustomUrlSetActiveTabUI("gpu");
    refreshFsCustomUrlDialogForService(ids, "gpu");
    document.getElementById("fs-custom-url-modal")?.classList.remove("hidden");
}
function closeFsCustomUrlDialog() {
    document.getElementById("fs-custom-url-modal")?.classList.add("hidden");
}
async function applyFsCustomUrlDialog() {
    const newName = (document.getElementById("fs-custom-miner-name-input")?.value || "").trim();
    const newUrl = (document.getElementById("fs-custom-url-input")?.value || "").trim();
    if (!newName && !newUrl) {
        alert("Enter a miner name or URL first");
        return;
    }
    const service = fsCustomUrlActiveService;
    const ids = fsCustomUrlTargetIds();
    let updated = 0;
    let skipped = 0;
    const failed = [];
    for (const id of ids) {
        const fs = flightsheets.find((f) => f.FlightsheetId === id);
        const raw = fs?.Value || "";
        const hasUrl = customMinerUrlsInRaw(raw, service).length > 0;
        const hasName = customMinerNamesInRaw(raw, service).length > 0;
        if (!hasUrl && !hasName) {
            skipped++;
            continue;
        }
        let newRaw = raw;
        if (newUrl && hasUrl) newRaw = replaceCustomMinerUrlsInRaw(newRaw, service, newUrl);
        if (newName && hasName) newRaw = replaceCustomMinerNamesInRaw(newRaw, service, newName);
        if (newRaw === raw) {
            skipped++;
            continue;
        }
        try {
            await saveFlightsheet(id, [{ key: "RAW_COMMAND", gpu: 0, value: newRaw }]);
            updated++;
        } catch (err) {
            failed.push(id);
        }
    }
    await loadFlightsheets();
    if (selectedFlightsheetId && ids.includes(selectedFlightsheetId)) {
        const refreshed = flightsheets.find((f) => f.FlightsheetId === selectedFlightsheetId);
        if (refreshed) {
            const rawEl = document.getElementById("fs-raw");
            if (rawEl) rawEl.value = refreshed.Value || "";
            populateFsFieldsFromRaw(refreshed.Value || "");
            autoResizeFsRaw();
        }
    }
    const status = document.getElementById("fs-status");
    if (status) {
        status.textContent = `Custom ${service.toUpperCase()} miner updated in ${updated} flightsheet${updated === 1 ? "" : "s"}`
            + (skipped > 0 ? `, skipped ${skipped} (no custom ${service.toUpperCase()} miner)` : "")
            + (failed.length > 0 ? `, failed ${failed.length}` : "");
    }
    if (failed.length > 0) {
        alert(`Updated ${updated}. Failed: ${failed.join(", ")}`);
    }
    closeFsCustomUrlDialog();
}
function collectFsFieldValues() {
    const val = (id) => document.getElementById(id)?.value ?? "";
    const boolVal = (id) => (document.getElementById(id)?.checked ? "true" : "false");
    return {
        SERVICE_TYPE: val("fs-field-service-type"),
        COIN: val("fs-field-coin"),
        PODMAN_DOCKER: val("fs-field-podman-docker"),
        MC_ENGINE: val("fs-field-mc-engine"),
        MC_START_SCRIPT: val("fs-field-mc-start-script"),
        MC_STOP_SCRIPT: val("fs-field-mc-stop-script"),
        MC_ALWAYS_LOGS: val("fs-field-mc-always-logs"),
        MC_SCREEN_SESSION: val("fs-field-mc-screen-session"),
        IGNORE_CONTAINER_STARTS_WITH: val("fs-field-ignore-container-starts-with"),
        IGNORE_IMAGE_STARTS_WITH: val("fs-field-ignore-image-starts-with"),
        TARGET_CONTAINER_STARTS_WITH: val("fs-field-target-container-starts-with"),
        TARGET_IMAGE_STARTS_WITH: val("fs-field-target-image-starts-with"),
        MC_MINER_START_STOP: val("fs-field-mc-miner-start-stop"),
        MC_RESET_OC_ON_IDLE: val("fs-field-mc-reset-oc-on-idle"),
        MC_OC_ALGO: val("fs-field-mc-oc-algo"),
        MC_RESET_POWER_LIMIT: val("fs-field-mc-reset-power-limit"),
        IGNORE_IMAGE: val("fs-field-ignore-image"),
        IGNORE_CONTAINER: val("fs-field-ignore-container"),
        TARGET_IMAGE: val("fs-field-target-image"),
        TARGET_CONTAINER: val("fs-field-target-container"),
        APPLY_OC: boolVal("fs-field-apply-oc"),
        RESET_OC: boolVal("fs-field-reset-oc"),
        DISABLE: boolVal("fs-field-disable"),
        ENABLE: boolVal("fs-field-enable"),
        RESTART: boolVal("fs-field-restart"),
        VERSION: val("fs-field-miner-version"),
        MINER: val("fs-field-miner"),
        ALGO: val("fs-field-algo"),
        PASS: val("fs-field-pass"),
        POOL: val("fs-field-pool"),
        WALLET: val("fs-field-wallet"),
        TEMPLATE: val("fs-field-template"),
        TLS: boolVal("fs-field-tls"),
        ARGS_ONLY: boolVal("fs-field-args-only"),
        ARGS: val("fs-field-args"),
        CUSTOM_MINER: val("fs-field-custom-miner"),
        CUSTOM_MINER_URL: val("fs-field-custom-miner-url"),
    };
}
function fillKnownMinerPoolToken(tpl, poolValue) {
    return (tpl || "").split("%POOL%").join(poolValue);
}
function stripKnownMinerPassFlag(tpl) {
    return (tpl || "").replace(/\s*\S+\s+%PASS%/g, "");
}
function buildKnownMinerPoolArgs(minerName, poolUrls, poolSsl, tlsOn, argsText, passEmpty) {
    const miner = (minerName || "").trim().toLowerCase();
    const def = knownMinerDef(miner);
    if (!def) return "";
    const urls = poolUrls.length > 0 ? poolUrls : [""];
    const bareList = urls.map((u) => bareFsPoolUrl(u));
    const useUrls = def.url_mode === "bare" ? bareList : urls;
    const args = argsText || "";
    const poolTemplate = passEmpty ? stripKnownMinerPassFlag(def.pool_template) : def.pool_template;
    let poolPart;
    if (def.pool_join === "comma" || def.pool_join === "space") {
        const joined = useUrls.join(def.pool_join === "comma" ? "," : " ");
        poolPart = fillKnownMinerPoolToken(poolTemplate, joined);
    } else {
        poolPart = useUrls.map((u) => fillKnownMinerPoolToken(poolTemplate, u)).join(" ");
    }
    if (def.suffix_template) {
        poolPart += passEmpty ? stripKnownMinerPassFlag(def.suffix_template) : def.suffix_template;
    }
    return poolPart.trim();
}
function fsMinerTemplateText(minerName) {
    const raw = (minerName || "").trim();
    const lower = raw.toLowerCase();
    if (!raw) return "type or pick a miner to see its template";
    if (lower === "custom") return "custom: no template, ARGS is the whole command line after the miner name";
    const def = knownMinerDef(lower);
    if (!def) return raw + ": no known miner template, use custom with a download link";
    const joinText = def.pool_join === "comma" ? "pools joined with commas"
        : def.pool_join === "space" ? "pools joined with spaces"
        : "pool part repeated for each pool";
    const urlText = def.url_mode === "bare" ? "pool urls without stratum+tcp://" : "pool urls as typed";
    const lines = [
        raw + " template:",
        [def.algo_flag, "ALGO", def.pool_template + (def.suffix_template || ""), "ARGS"].filter(Boolean).join(" "),
        joinText + ", " + urlText,
        "empty PASS drops the pass flag"
    ];
    if (def.api_args) lines.push("api: " + def.api_args + " ( host " + (def.api_host || "127.0.0.1") + ", port " + (def.api_port || "-") + " ), not added when ARGS already set it");
    if (lower.startsWith("srbminer")) lines.push("ALGO: separate multiple algos with ;");
    return lines.join("\n");
}
function knownMinerAlgoFlag(minerLower) {
    const def = knownMinerDef(minerLower);
    return def ? (def.algo_flag || "") : "";
}
function isOcJsonBlob(argsText) {
    return /^\s*"/.test(argsText || "");
}
function resolveKnownMinerArgs(minerLower, argsText, cpuConfigText) {
    if (minerLower === "bzminer") {
        const uc = argsText || "";
        return isOcJsonBlob(uc) ? convertBzminerOcJsonToArgs(uc) : uc.replace(/\r\n|\r|\n/g, " ").replace(/\s+/g, " ").trim();
    }
    if (minerLower === "xmrig") {
        return buildXmrigArgsFromConfig(argsText || "", cpuConfigText || "");
    }
    return (argsText || "").replace(/\r\n|\r|\n/g, " ").replace(/\s+/g, " ").trim();
}
const FS_BUILTIN_INSTALL_MINERS = new Set([
    "xmrig", "wildrig-multi", "wildrig-ng", "wildrig", "bzminer", "srbminer", "srbminer-multi", "srbminer-cpu", "srbminer-multi-cpu", "srbminer-gpu",
    "rigel", "lolminer", "onezerominer", "gminer", "teamredminer", "trex", "t-rex",
]);
function templateShaUrl(def, versionOverride, installUrl) {
    const t = String((def && def.install_sha256_url) || "").trim();
    if (!t) return "";
    const v = String(versionOverride || "").trim() || String((def && def.version) || "").trim();
    let out = t.replace(/%INSTALL_URL%/g, installUrl || "");
    if (v) out = out.replace(/%VERSION%/g, v);
    return out;
}
function templateInstallUrl(def, versionOverride) {
    const url = String((def && def.install_url) || "").trim();
    if (!url) return "";
    const v = String(versionOverride || "").trim() || String((def && def.version) || "").trim();
    return v ? url.replace(/%VERSION%/g, v) : url;
}
const FS_KNOWN_MINER_ALIASES = { wildrig: "wildrig-multi" };
function knownMinerDef(name) {
    const km = TEMPLATES_CONFIG.known_miners || {};
    const key = String(name || "").trim().toLowerCase();
    return km[key] || km[FS_KNOWN_MINER_ALIASES[key]] || null;
}
function templateOnlyMinerDef(minerLower) {
    const key = String(minerLower || "").trim().toLowerCase();
    if (!key || key === "custom" || FS_BUILTIN_INSTALL_MINERS.has(key)) return null;
    const def = knownMinerDef(key);
    return def && def.pool_template ? def : null;
}
function fsRawNeedsApiRefresh(rawText) {
    let body;
    try { body = parseRigGpuItemsFromRaw(rawText); } catch (e) { return false; }
    const items = body && Array.isArray(body.items) ? body.items : [];
    return items.some((it) => {
        if (!it || typeof it !== "object" || it.miner === "custom") return false;
        const def = knownMinerDef(String(it.miner || "").toLowerCase());
        if (!def) return false;
        return (def.api_port !== undefined && !it.api_port) || (!!def.version && !it.version_fallback);
    });
}
function fsRefreshRawForMissingApi(rawText) {
    if (!fsRawNeedsApiRefresh(rawText)) return false;
    const rawEl = document.getElementById("fs-raw");
    if (!rawEl) return false;
    const fresh = buildFsActivePreview();
    if (!fresh || !String(fresh).trim()) return false;
    rawEl.value = fresh;
    return true;
}
function knownMinerApiEndpoint(def, service) {
    if (service && typeof service === "object") return { host: String(service.host || "127.0.0.1"), port: String(service.port || "") };
    const svc = String(service || "gpu").trim().toLowerCase();
    const portRaw = def["api_port_" + svc] !== undefined ? def["api_port_" + svc] : def.api_port;
    const port = portRaw === undefined || portRaw === null ? "" : String(portRaw).trim();
    return { host: String(def.api_host || "127.0.0.1").trim(), port: /^\d+$/.test(port) ? port : "" };
}
function knownMinerApiArgs(minerLower, argsText, service) {
    const def = knownMinerDef(minerLower);
    const tpl = def && typeof def.api_args === "string" ? def.api_args.trim() : "";
    if (!tpl) return "";
    const { host, port } = knownMinerApiEndpoint(def, service);
    if (tpl.includes("%API_PORT%") && !port) return "";
    const args = String(argsText || "");
    const flags = tpl.split(/\s+/).map((t) => t.split(/[=:]/)[0]).filter((t) => /^-/.test(t));
    for (const f of flags) {
        const esc = f.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        if (new RegExp("(^|\\s)" + esc + "(=|\\s|$)").test(args)) return "";
    }
    return tpl.replace(/%API_HOST%/g, host).replace(/%API_PORT%/g, port);
}
function buildKnownMinerCommand(minerName, algoText, poolUrls, poolSsl, tlsOn, argsText, cpuConfigText, passText, argsOnly, service, noApi) {
    const miner = (minerName || "").trim().toLowerCase();
    const algoFlag = knownMinerAlgoFlag(miner);
    if (!knownMinerDef(miner)) return "";
    if (argsOnly) {
        const onlyArgs = resolveKnownMinerArgs(miner, argsText, cpuConfigText);
        return `${onlyArgs} ${noApi ? "" : knownMinerApiArgs(miner, `${argsText || ""} ${onlyArgs}`, service)}`.replace(/\s+/g, " ").trim();
    }
    const passEmpty = passText !== undefined && String(passText || "").trim() === "";
    const poolArgs = buildKnownMinerPoolArgs(minerName, poolUrls, poolSsl, tlsOn, argsText, passEmpty);
    const resolvedArgs = resolveKnownMinerArgs(miner, argsText, cpuConfigText);
    const apiArgs = noApi ? "" : knownMinerApiArgs(miner, `${argsText || ""} ${resolvedArgs}`, service);
    const cmd = `${algoFlag ? `${algoFlag} ${algoText || ""}` : ""} ${poolArgs} ${resolvedArgs} ${apiArgs}`;
    return cmd.replace(/\s+/g, " ").trim();
}
function joinArgLines(text) {
    return (text || "").replace(/\s+/g, " ").trim();
}
function substituteFsCommandTokens(text, poolUrls, algo, pass, wallet, template) {
    let out = text || "";
    const urls = (poolUrls || []).filter((u) => u && !String(u).includes("%URL%"));
    out = out.replace(/%URL%\[(\d+)\]/g, (m, i) => (urls[Number(i)] !== undefined ? urls[Number(i)] : m));
    if (urls.length > 0) out = out.split("%URL%").join(urls[0]);
    if (algo) out = out.split("%ALGO%").join(algo);
    if (pass) out = out.split("%PASS%").join(pass);
    if (wallet) {
        const walletText = (template || "%WAL%").split("%WAL%").join(wallet);
        out = out.split("%WALLET%").join(walletText).split("%WAL%").join(wallet);
    }
    return out;
}
function buildRigGpuItemObject(values, stash) {
    const tplMinerDef = templateOnlyMinerDef(values.MINER);
    const isCustom = !tplMinerDef && !!values.CUSTOM_MINER && values.CUSTOM_MINER !== "0";
    const tplBin = tplMinerDef ? String(values.CUSTOM_MINER || "").trim() || String(tplMinerDef.bin || (values.MINER || "")).trim().toLowerCase() : "";
    const poolUrlOverrideRaw = (stash.fsPoolUrlToken || "").trim();
    const overrideHasUrlToken = poolUrlOverrideRaw.includes("%URL%");
    const hasLiteralPoolOverride = poolUrlOverrideRaw !== "" && !overrideHasUrlToken;
    let poolUrls;
    if (hasLiteralPoolOverride) {
        poolUrls = [poolUrlOverrideRaw];
    } else if (stash.fsPoolUrlsExplicitlySet) {
        poolUrls = [stash.fsPrimaryPoolUrl, ...stash.fsExtraPoolUrls];
    } else if (stash.fsExtraPoolUrls.length > 0) {
        poolUrls = [stash.fsPrimaryPoolUrl, ...stash.fsExtraPoolUrls];
    } else {
        const originalExtras = Array.isArray(stash.fsRigGpuItemOriginal && stash.fsRigGpuItemOriginal.pool_urls)
            ? stash.fsRigGpuItemOriginal.pool_urls.slice(1)
            : [];
        poolUrls = [values.POOL || "", ...originalExtras];
    }
    poolUrls = poolUrls.map((u) => (u || "").trim()).filter((u) => u !== "");
    let poolSsl = false;
    const poolUrl = poolUrls[0] || "";
    if (!poolUrl.includes("%URL%")) {
        if (poolUrl.startsWith("stratum+ssl://")) {
            poolSsl = true;
        } else if (poolUrl.startsWith("stratum+tcp://")) {
            poolSsl = false;
        }
    }
    let resolvedMinerUrl;
    if (hasLiteralPoolOverride) {
        resolvedMinerUrl = poolUrl;
    } else if (overrideHasUrlToken) {
        resolvedMinerUrl = poolUrlOverrideRaw;
    } else {
        resolvedMinerUrl = "%URL%";
    }
    const minerConfig = {
        ...(stash.fsMinerConfigOriginal ? stash.fsMinerConfigOriginal : {}),
        url: resolvedMinerUrl,
        algo: values.ALGO || "",
        pass: values.PASS || "",
        template: values.TEMPLATE || "",
    };
    if (values.ARGS_ONLY === "true") {
        minerConfig.args_only = 1;
    } else {
        delete minerConfig.args_only;
    }
    if (values.WALLET) {
        minerConfig.wallet_address = values.WALLET;
    } else {
        delete minerConfig.wallet_address;
    }
    if (isCustom) {
        minerConfig.miner = values.CUSTOM_MINER;
        if (values.CUSTOM_MINER_URL) minerConfig.install_url = values.CUSTOM_MINER_URL;
    }
    if (tplMinerDef) {
        minerConfig.miner = tplBin;
        const tplUrl = String(values.CUSTOM_MINER_URL || "").trim() || templateInstallUrl(tplMinerDef, values.VERSION);
        if (tplUrl) minerConfig.install_url = tplUrl;
        else delete minerConfig.install_url;
        minerConfig.tpl_miner = String(values.MINER || "").trim().toLowerCase();
        const tplOwnUrl = templateInstallUrl(tplMinerDef, values.VERSION);
        const tplShaUrl = (!String(values.CUSTOM_MINER_URL || "").trim() || String(values.CUSTOM_MINER_URL).trim() === tplOwnUrl) ? templateShaUrl(tplMinerDef, values.VERSION, tplOwnUrl) : "";
        if (tplShaUrl) minerConfig.install_sha256_url = tplShaUrl;
        else delete minerConfig.install_sha256_url;
    } else {
        delete minerConfig.tpl_args;
        delete minerConfig.tpl_miner;
    }
    const minerLowerForStash = (values.MINER || "").toLowerCase();
    const userConfigForJson =
        (!isCustom && minerLowerForStash === "bzminer" && stash.fsBzminerOcJsonUserConfig) ? stash.fsBzminerOcJsonUserConfig
        : (!isCustom && minerLowerForStash === "xmrig" && stash.fsXmrigOcJsonUserConfig) ? stash.fsXmrigOcJsonUserConfig
        : (!isCustom && isSrbminerFamily(minerLowerForStash) && stash.fsSrbminerOriginalUserConfig) ? stash.fsSrbminerOriginalUserConfig
        : (isCustom ? joinArgLines(values.ARGS) : values.ARGS);
    if (userConfigForJson) {
        minerConfig.user_config = userConfigForJson;
    } else {
        delete minerConfig.user_config;
    }
    if ("miner_command" in minerConfig) delete minerConfig.miner_command;
    if (isCustom) {
        const customLower = String(values.CUSTOM_MINER || "").trim().toLowerCase();
        if (knownMinerDef(customLower)) {
            const customApiExtra = knownMinerApiArgs(customLower, userConfigForJson || "", values.SERVICE_TYPE);
            if (customApiExtra) minerConfig.user_config = `${userConfigForJson || ""} ${customApiExtra}`.trim();
        }
    }
    let tplFullCmd = "";
    if (tplMinerDef) {
        const tplCmd = buildKnownMinerCommand(values.MINER, values.ALGO || "", poolUrls, poolSsl, values.TLS === "true", values.ARGS || "", "", values.PASS || "", values.ARGS_ONLY === "true", values.SERVICE_TYPE);
        tplFullCmd = tplCmd || "";
        const tplExtra = joinArgLines(values.ARGS || "");
        if (tplExtra) minerConfig.user_config = tplExtra; else delete minerConfig.user_config;
    }
    const plainArgsMiner = !isCustom && !tplMinerDef && userConfigForJson === values.ARGS && knownMinerDef(minerLowerForStash);
    if (plainArgsMiner) {
        const ucNow = minerConfig.user_config || "";
        const apiExtra = knownMinerApiArgs(minerLowerForStash, `${ucNow} ${resolveKnownMinerArgs(minerLowerForStash, ucNow, stash.fsXmrigCpuConfigJson || "")}`, values.SERVICE_TYPE);
        if (apiExtra) minerConfig.user_config = `${ucNow} ${apiExtra}`.trim();
    }
    const minerCommand = (!isCustom && !tplMinerDef)
        ? buildKnownMinerCommand(values.MINER, values.ALGO || "", poolUrls, poolSsl, values.TLS === "true", (plainArgsMiner ? minerConfig.user_config : userConfigForJson) || "", stash.fsXmrigCpuConfigJson || "", values.PASS || "", values.ARGS_ONLY === "true", values.SERVICE_TYPE, !!plainArgsMiner)
        : "";
    if (!isCustom && minerLowerForStash === "xmrig") {
        if (stash.fsXmrigCpuConfigJson) {
            minerConfig.cpu_config = stash.fsXmrigCpuConfigJson;
        } else if ("cpu_config" in minerConfig) {
            delete minerConfig.cpu_config;
        }
    }
    if (!isCustom && minerLowerForStash === "xmrig" && stash.fsXmrigHugepages) {
        minerConfig.hugepages = Number(stash.fsXmrigHugepages);
    }
    if (!isCustom && stash.fsMinerConfigFork) {
        minerConfig.fork = stash.fsMinerConfigFork;
    }
    const coinValue = (values.COIN || "").trim();
    const item = {
        ...(coinValue ? { coin: coinValue } : {}),
        ...(stash.fsRigGpuItemOriginal || {}),
        pool_ssl: poolSsl,
        miner: (isCustom || tplMinerDef) ? "custom" : (stash.fsMinerRawOriginal || values.MINER || ""),
    };
    if (coinValue) {
        item.coin = coinValue;
    } else {
        delete item.coin;
    }
    if (isCustom) {
        item.miner_alt = values.CUSTOM_MINER;
    } else if (tplMinerDef) {
        item.miner_alt = tplBin;
    } else if (!stash.fsMinerRawOriginal && "miner_alt" in item) {
        delete item.miner_alt;
    }
    delete item.target_name;
    delete item.target_podman;
    [["target_image", values.TARGET_IMAGE], ["target_container", values.TARGET_CONTAINER],
     ["ignore_image", values.IGNORE_IMAGE], ["ignore_container", values.IGNORE_CONTAINER],
     ["podman_docker", values.PODMAN_DOCKER],
     ["mc_engine", values.MC_ENGINE],
     ["mc_start_script", values.MC_START_SCRIPT],
     ["mc_stop_script", values.MC_STOP_SCRIPT],
     ["mc_always_logs", values.MC_ALWAYS_LOGS],
     ["mc_screen_session", values.MC_SCREEN_SESSION],
     ["ignore_container_starts_with", values.IGNORE_CONTAINER_STARTS_WITH],
     ["ignore_image_starts_with", values.IGNORE_IMAGE_STARTS_WITH],
     ["target_container_starts_with", values.TARGET_CONTAINER_STARTS_WITH],
     ["target_image_starts_with", values.TARGET_IMAGE_STARTS_WITH],
     ["mc_miner_start_stop", values.MC_MINER_START_STOP],
     ["mc_reset_oc_on_idle", values.MC_RESET_OC_ON_IDLE],
     ["mc_oc_algo", values.MC_OC_ALGO],
     ["mc_reset_power_limit", values.MC_RESET_POWER_LIMIT]].forEach(([k, v]) => {
        const t = (v || "").trim();
        if (t) item[k] = t; else delete item[k];
    });
    if (values.RESET_OC) item.reset_oc = values.RESET_OC;
    if (values.APPLY_OC) item.apply_oc = values.APPLY_OC;
    if (values.DISABLE) item.disable = values.DISABLE;
    if (values.ENABLE) item.enable = values.ENABLE;
    if (values.RESTART) item.restart = values.RESTART;
    if (values.VERSION && values.VERSION.trim()) item.version = values.VERSION.trim();
    item.pool_urls = poolUrls;
    item.miner_config = minerConfig;
    delete item.version_fallback;
    if (!isCustom && !tplMinerDef) {
        const verDef = knownMinerDef(minerLowerForStash);
        if (verDef && verDef.version) item.version_fallback = String(verDef.version).trim();
    }
    if (!isCustom) {
        delete item.api_host;
        delete item.api_port;
        delete item.log_path;
        delete item.log_style;
    }
    if (tplMinerDef) {
        if (tplMinerDef.log_path) item.log_path = String(tplMinerDef.log_path).trim();
        if (tplMinerDef.log_style) item.log_style = String(tplMinerDef.log_style).trim();
    }
    {
        const apiDef = knownMinerDef(isCustom ? String(values.CUSTOM_MINER || "").trim().toLowerCase() : minerLowerForStash);
        const apiEp = apiDef ? knownMinerApiEndpoint(apiDef, values.SERVICE_TYPE) : null;
        if (apiEp && apiEp.port) {
            item.api_host = apiEp.host;
            item.api_port = apiEp.port;
        }
    }
    if ("miner_command" in item) delete item.miner_command;
    const shownCommand = minerCommand || ((isCustom || tplMinerDef)
        ? substituteFsCommandTokens(String(tplMinerDef ? tplFullCmd : (minerConfig.user_config || "")).trim(), poolUrls, values.ALGO || "", values.PASS || "", (values.WALLET || "").trim(), (values.TEMPLATE || "").trim())
        : "");
    if (shownCommand) {
        item.miner_command = shownCommand;
    }
    {
        const originalPoolUrls = stash.fsRigGpuItemOriginal && Array.isArray(stash.fsRigGpuItemOriginal.pool_urls)
            ? stash.fsRigGpuItemOriginal.pool_urls
            : [];
        const originalPrimary = originalPoolUrls.length > 0 ? (originalPoolUrls[0] || "").trim() : "";
        const originalDerivedSlug = originalPrimary ? derivePoolSlugForClipboard(originalPrimary) : null;
        if (item.pool && originalDerivedSlug && String(item.pool).trim() === originalDerivedSlug) {
            delete item.pool;
        }
    }
    const [withPoolSlug] = addPoolSlugForClipboard([item]);
    const [withCoinTicker] = addCoinTickerForClipboard([withPoolSlug]);
    return withCoinTicker;
}
function buildRigGpuJsonBody(values) {
    const item = buildRigGpuItemObject(values, snapshotFsLiveStash());
    const body = fsWithFlightsheetId({ items: [item] });
    return JSON.stringify(body, null, 2);
}
function parseNativeRigGpuItemsFromRaw(rawText) {
    if (!rawText) return null;
    const match = rawText.match(/<<'EOF'\n([\s\S]*?)\n[ \t]*EOF[ \t]*(?=\n|$)/);
    const body = (match ? match[1] : rawText).trim();
    if (!body.startsWith("{")) return null;
    try {
        const parsed = JSON.parse(body);
        if (parsed && Array.isArray(parsed.items)) {
            const items = parsed.items.filter((it) => it && typeof it === "object");
            if (items.length > 0) {
                return {
                    items,
                    name: parsed.name,
                    apply_to_workers: Array.isArray(parsed.apply_to_workers) ? parsed.apply_to_workers : [],
                };
            }
        }
    } catch (err) {
    }
    return null;
}
const FS_KNOWN_MINER_NAMES = [
    "xmrig", "wildrig-multi", "wildrig-ng", "wildrig", "t-rex", "trex", "rigel", "bzminer", "gminer",
    "lolminer", "teamredminer", "onezerominer",
    "srbminer-multi-cpu", "srbminer-cpu", "srbminer-gpu", "srbminer-multi", "srbminer",
    "nbminer", "keryx",
];
const FS_MINER_NAME_CANONICAL = {
    "trex": "t-rex",
    "wildrig": "wildrig-multi",
    "srbminer": "SRBMiner-MULTI",
    "srbminer-multi": "SRBMiner-MULTI",
    "srbminer-cpu": "SRBMiner-MULTI-cpu",
    "srbminer-multi-cpu": "SRBMiner-MULTI-cpu",
    "lolminer": "lolMiner",
};
function guessMinerNameFromText(rawText) {
    const lower = rawText.toLowerCase();
    for (const name of Object.keys(TEMPLATES_CONFIG.known_miners || {}).sort((x, y) => y.length - x.length)) {
        if (!FS_KNOWN_MINER_NAMES.includes(name) && name.length > 2 && lower.includes(name.toLowerCase())) return name;
    }
    for (const name of FS_KNOWN_MINER_NAMES) {
        if (lower.includes(name)) return FS_MINER_NAME_CANONICAL[name] || name;
    }
    return "";
}
function parseMinerFlagsFromText(text) {
    const flags = {};
    const rawTokens = text.split(/\s+/).filter(Boolean);
    for (let i = 0; i < rawTokens.length; i++) {
        const tok = rawTokens[i];
        if (!/^-{1,2}[a-zA-Z]/.test(tok)) continue;
        let flagName;
        let value;
        const eqIdx = tok.indexOf("=");
        if (eqIdx !== -1) {
            flagName = tok.slice(0, eqIdx);
            value = tok.slice(eqIdx + 1);
        } else {
            flagName = tok;
            const next = rawTokens[i + 1];
            if (next !== undefined && !/^-{1,2}[a-zA-Z]/.test(next)) {
                value = next;
                i++;
            } else {
                value = "true";
            }
        }
        const key = flagName.replace(/^-+/, "").toLowerCase();
        if (!flags[key]) flags[key] = [];
        flags[key].push(value);
    }
    return flags;
}
const FS_IMPORT_FLAG_ALIASES = {
    pool: ["o", "url", "pool", "server", "stratum"],
    wallet: ["u", "user", "wallet", "wal", "w"],
    pass: ["pool_password", "password", "pass", "p"],
    algo: ["a", "algo", "algorithm", "algorithm-gpu", "coin"],
    threads: ["t", "threads", "cpu-threads", "cpu_threads"],
};
function looksLikePoolAddress(value) {
    if (!value) return false;
    return /^(?:stratum\+ssl:\/\/|stratum\+tcp:\/\/|ssl:\/\/|tcp:\/\/)?(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}:\d{2,5}$/.test(String(value).trim());
}
function findBarePoolAddressesInText(text) {
    if (!text) return [];
    const tokens = text.split(/[\s,]+/).filter(Boolean);
    const found = [];
    const seen = new Set();
    for (const tok of tokens) {
        const cleaned = tok.replace(/^["'(\[]+|["')\],;]+$/g, "");
        if (looksLikePoolAddress(cleaned) && !seen.has(cleaned)) {
            seen.add(cleaned);
            found.push(cleaned);
        }
    }
    return found;
}
function extractFlightsheetFieldsFromFlags(rawText) {
    const flags = parseMinerFlagsFromText(rawText);
    const fields = {};
    const consumedKeys = new Set();
    for (const [canonical, aliasKeys] of Object.entries(FS_IMPORT_FLAG_ALIASES)) {
        for (const aliasKey of aliasKeys) {
            if (flags[aliasKey] && flags[aliasKey].length > 0) {
                if (canonical === "pool") {
                    const allPools = flags[aliasKey]
                        .flatMap((v) => String(v).split(","))
                        .map((v) => v.trim())
                        .filter(Boolean);
                    if (allPools.length > 0) {
                        fields.pool = allPools[0];
                        if (allPools.length > 1) fields.extraPools = allPools.slice(1);
                    }
                } else {
                    fields[canonical] = flags[aliasKey][0];
                }
                consumedKeys.add(aliasKey);
                break;
            }
        }
    }
    const pFlagValue = flags.p && flags.p.length > 0 ? flags.p[0] : null;
    if (pFlagValue && looksLikePoolAddress(pFlagValue)) {
        if (fields.pass === pFlagValue) delete fields.pass;
        if (!fields.pool) fields.pool = pFlagValue;
        consumedKeys.add("p");
    }
    if (flags.tls || flags.ssl) {
        fields.tls = true;
        consumedKeys.add("tls");
        consumedKeys.add("ssl");
    }
    if (!fields.pool) {
        const barePools = findBarePoolAddressesInText(rawText);
        if (barePools.length > 0) {
            fields.pool = barePools[0];
            if (barePools.length > 1) fields.extraPools = barePools.slice(1);
        }
    }
    const minerGuess = guessMinerNameFromText(rawText);
    if (minerGuess) fields.miner = minerGuess;
    const extraArgParts = [];
    for (const [key, values] of Object.entries(flags)) {
        if (consumedKeys.has(key)) continue;
        const dashes = key.length === 1 ? "-" : "--";
        for (const value of values) {
            extraArgParts.push(value === "true" ? `${dashes}${key}` : `${dashes}${key} ${value}`);
        }
    }
    if (extraArgParts.length > 0) fields.extraArgs = extraArgParts.join(" ");
    return fields;
}
const FS_IMPORT_JSON_KEY_ALIASES = {
    pool: ["pool", "pool_url", "poolurl", "url", "server", "host", "stratum_url", "endpoint"],
    wallet: ["wallet", "wallet_address", "walletaddress", "address", "user", "username"],
    pass: ["pass", "password"],
    algo: ["algo", "algorithm", "coin_algo"],
    coin: ["coin", "ticker", "symbol"],
    worker: ["worker", "workername", "worker_name", "rig_name", "rig_id"],
    miner: ["miner", "miner_name", "software"],
    name: ["name", "flightsheet_name", "title"],
};
function walkJsonForFields(node, fields, depth) {
    if (depth > 6 || node === null || node === undefined) return;
    if (Array.isArray(node)) {
        node.forEach((child) => walkJsonForFields(child, fields, depth + 1));
        return;
    }
    if (typeof node !== "object") return;
    for (const [key, value] of Object.entries(node)) {
        const keyLower = key.toLowerCase();
        if (typeof value === "string" || typeof value === "number") {
            for (const [canonical, aliases] of Object.entries(FS_IMPORT_JSON_KEY_ALIASES)) {
                if (aliases.includes(keyLower) && !fields[canonical]) {
                    fields[canonical] = String(value);
                }
            }
        } else if (value && typeof value === "object") {
            walkJsonForFields(value, fields, depth + 1);
        }
    }
}
function extractFlightsheetFieldsFromJson(obj) {
    const fields = {};
    walkJsonForFields(obj, fields, 0);
    return fields;
}
function normalizePoolUrlForImport(rawPool) {
    if (!rawPool) return { url: "", ssl: false };
    let ssl = false;
    let url = String(rawPool).trim();
    if (url.startsWith("stratum+ssl://")) {
        ssl = true;
        url = url.slice(14);
    } else if (url.startsWith("stratum+tcp://")) {
        ssl = false;
        url = url.slice(14);
    }
    return { url, ssl };
}
function buildItemFromExtractedFields(fields) {
    const { url: pool, ssl } = normalizePoolUrlForImport(fields.pool || "");
    const algo = fields.algo || "";
    const coin = fields.coin || deriveCoinForClipboard(algo, pool) || undefined;
    const poolSlug = pool ? derivePoolSlugForClipboard(pool) : null;
    const item = {};
    if (coin) item.coin = coin;
    item.pool_ssl = ssl || !!fields.tls;
    item.miner = fields.miner || "";
    if (poolSlug) item.pool = poolSlug;
    item.miner_config = {
        url: pool,
        algo: algo,
        pass: fields.pass || "x",
        template: fields.wallet ? "%WAL%" : "",
    };
    if (fields.wallet) item.miner_config.wallet_address = fields.wallet;
    if (fields.threads) item.miner_config.user_config = `-t ${fields.threads}`;
    if (fields.extraArgs) {
        item.miner_config.user_config = item.miner_config.user_config
            ? `${item.miner_config.user_config} ${fields.extraArgs}`
            : fields.extraArgs;
    }
    if (pool) {
        const extras = (fields.extraPools || []).map((p) => normalizePoolUrlForImport(p).url);
        item.pool_urls = [pool, ...extras].filter(Boolean);
    }
    return item;
}
function looksLikeMmposConfig(parsed) {
    return !!(parsed && typeof parsed === "object" &&
        parsed.miner_profile && typeof parsed.miner_profile === "object" &&
        Array.isArray(parsed.pools));
}
function translateMmposLoginTemplate(tpl) {
    if (!tpl) return "";
    return String(tpl)
        .replace(/%wallet_address%/gi, "%WAL%")
        .replace(/%rig_name%%miner_id%/gi, "%WORKER_NAME%")
        .replace(/%rig_name%/gi, "%WORKER_NAME%")
        .replace(/%miner_id%/gi, "");
}
function extractMmposExtraArgs(commandline, algo) {
    if (typeof commandline !== "string" || !commandline.trim()) return "";
    let s = commandline.trim();
    s = s.replace(/^\S+\s*/, "");
    s = s.replace(/--address\s+\S+/gi, "");
    s = s.replace(/--worker\s+\S+/gi, "");
    if (algo) {
        s = s.replace(/--algo[= ]\S+/gi, "");
    }
    return s.replace(/\s+/g, " ").trim();
}
function buildItemFromMmposConfig(parsed) {
    const mp = parsed.miner_profile || {};
    const pools = Array.isArray(parsed.pools) ? parsed.pools : [];
    const pool0 = pools[0] || {};
    const isCustom = (mp.miner || "").toLowerCase() === "custom";
    let algo = "";
    const algoMatch = typeof mp.commandline === "string" ? mp.commandline.match(/--algo[= ]([^\s]+)/i) : null;
    if (algoMatch) algo = algoMatch[1];
    const item = {};
    if (mp.coin || pool0.coin) item.coin = mp.coin || pool0.coin;
    item.pool_ssl = false;
    item.miner = isCustom ? "custom" : (mp.miner || "");
    if (isCustom) {
        item.miner_alt = mp.name || "";
    }
    item.miner_config = {
        server: pool0.url || "",
        port: pool0.port !== undefined && pool0.port !== null ? String(pool0.port) : "",
        algo: algo,
        pass: pool0.password || "x",
        template: translateMmposLoginTemplate(pool0.username),
        user_config: extractMmposExtraArgs(mp.commandline, algo),
    };
    if (isCustom && mp.custom_url) item.miner_config.install_url = mp.custom_url;
    if (pools.length > 1) {
        item.pool_urls = pools
            .map((p) => (p && p.url) ? `${p.url}${p.port ? ":" + p.port : ""}` : "")
            .filter(Boolean);
    }
    return item;
}
function looksLikeRaveosConfig(parsed) {
    return !!(parsed && typeof parsed === "object" &&
        parsed.auth_config && typeof parsed.auth_config === "object" &&
        Array.isArray(parsed.coins));
}
function minerNameFromRaveosPath(path) {
    if (typeof path !== "string" || !path.trim()) return "";
    const parts = path.trim().replace(/\/+$/, "").split("/");
    return parts[parts.length - 1] || "";
}
function raveosPoolTypeIsSsl(poolType) {
    const v = Number(poolType);
    if (!Number.isFinite(v)) return false;
    return (v & 0x2) === 0x2 || (v & 0x8) === 0x8;
}
function buildItemFromRaveosConfig(parsed) {
    const auth = parsed.auth_config || {};
    const coins = Array.isArray(parsed.coins) ? parsed.coins : [];
    const coin0 = coins[0] || {};
    const pools = Array.isArray(coin0.pools) ? coin0.pools : [];
    const pool0 = pools[0] || {};
    const item = {};
    if (coin0.name) item.coin = coin0.name;
    item.pool_ssl = raveosPoolTypeIsSsl(pool0.pool_type);
    item.miner = minerNameFromRaveosPath(parsed.miner_dir) || minerNameFromRaveosPath(parsed.work_dir) || "";
    item.miner_config = {
        url: pool0.url || "",
        algo: coin0.algo || "",
        pass: auth.pass || pool0.password || "x",
        template: auth.ewal ? "%WAL%.%WORKER_NAME%" : "",
        user_config: (parsed.args || "").trim(),
    };
    if (auth.ewal) item.miner_config.wallet_address = auth.ewal;
    const platformLower = (parsed.platform || "").toLowerCase();
    if (platformLower.includes("cpu")) item.miner_config.cpu = true;
    if (pools.length > 1) {
        item.pool_urls = pools.map((p) => (p && p.url) ? p.url : "").filter(Boolean);
    }
    return item;
}
function parseFlightsheetItemsFromAnyFormat(rawText) {
    if (!rawText || !rawText.trim()) return null;
    const trimmed = rawText.trim();
    const jsonMatch = trimmed.match(/\{[\s\S]*\}/);
    if (jsonMatch) {
        try {
            const parsed = JSON.parse(jsonMatch[0]);
            if (looksLikeMmposConfig(parsed)) {
                const item = buildItemFromMmposConfig(parsed);
                return { items: [item], name: (parsed.miner_profile && parsed.miner_profile.name) || undefined };
            }
            const fields = extractFlightsheetFieldsFromJson(parsed);
            if (fields.pool || fields.wallet || fields.algo) {
                const item = buildItemFromExtractedFields(fields);
                return { items: [item], name: fields.name };
            }
        } catch (err) {
        }
    }
    const flagFields = extractFlightsheetFieldsFromFlags(rawText);
    if (flagFields.pool || flagFields.wallet || flagFields.algo) {
        const item = buildItemFromExtractedFields(flagFields);
        return { items: [item], name: undefined };
    }
    return null;
}
function parseRigGpuItemsFromRaw(rawText) {
    const lineWorkers = getApplyToFromText(rawText);
    const cleanText = stripApplyToLine(rawText);
    const result = parseNativeRigGpuItemsFromRaw(cleanText) || parseFlightsheetItemsFromAnyFormat(cleanText);
    if (result && lineWorkers.length > 0) result.apply_to_workers = lineWorkers;
    return result;
}
function parseRigGpuJsonFromRaw(rawText) {
    const parsedItems = parseRigGpuItemsFromRaw(rawText);
    if (parsedItems && parsedItems.items[0]) {
        const item = parsedItems.items[0];
        item.__hiveosRoot = { name: parsedItems.name };
        return item;
    }
    return null;
}
function resolveHiveosUrlToken(url, poolUrls) {
    if (!url) return url || "";
    if (url === "%URL%") {
        return Array.isArray(poolUrls) && poolUrls.length > 0 && typeof poolUrls[0] === "string"
            ? poolUrls[0]
            : "";
    }
    if (url.includes("%URL%") && Array.isArray(poolUrls) && poolUrls.length > 0 && typeof poolUrls[0] === "string" && poolUrls[0]) {
        return url.split("%URL%").join(poolUrls[0]);
    }
    return url;
}
function resolveHiveosServerPortTokens(server, port, poolUrls) {
    if (!server && !port) return "";
    let host = server || "";
    let p = port || "";
    if (host === "%URL_HOST%" || p === "%URL_PORT%") {
        const primary = Array.isArray(poolUrls) && poolUrls.length > 0 && typeof poolUrls[0] === "string"
            ? bareFsPoolUrl(poolUrls[0])
            : "";
        const idx = primary.lastIndexOf(":");
        const fallbackHost = idx === -1 ? primary : primary.slice(0, idx);
        const fallbackPort = idx === -1 ? "" : primary.slice(idx + 1);
        if (host === "%URL_HOST%") host = fallbackHost;
        if (p === "%URL_PORT%") p = fallbackPort;
    }
    if (!host || !p) return "";
    return `${host}:${p}`;
}
const BZMINER_OC_JSON_KEY_TO_FLAG = {
    cpu_threads: "--cpu_threads",
    oc_lock_core_clock: "--oc_lock_core_clock",
    oc_core_clock_offset: "--oc_core_clock_offset",
    oc_lock_memory_clock: "--oc_lock_memory_clock",
    oc_memory_clock_offset: "--oc_memory_clock_offset",
    oc_power_limit: "--oc_power_limit",
    oc_core_volt_offset: "--oc_core_volt_offset",
    oc_memory_volt_offset: "--oc_memory_volt_offset",
    oc_fan_speed: "--oc_fan_speed",
    oc_pstate: "--oc_pstate",
};
function convertBzminerOcJsonToArgs(userConfig) {
    const lines = (userConfig || "")
        .split(/\r\n|\r|\n/)
        .map((l) => l.trim())
        .filter((l) => l !== "");
    const flags = [];
    for (const line of lines) {
        const m = line.match(/^"([a-zA-Z0-9_]+)"\s*:\s*(.+?),?$/);
        if (!m) continue;
        const key = m[1];
        let rawValue = m[2].trim();
        rawValue = rawValue.replace(/^"(.*)"$/, "$1");
        rawValue = rawValue.replace(/^\[(.*)\]$/, "$1");
        const value = rawValue.split(",").map((v) => v.trim()).filter((v) => v !== "").join(" ");
        if (value === "") continue;
        const flag = BZMINER_OC_JSON_KEY_TO_FLAG[key];
        if (flag) flags.push(`${flag} ${value}`);
    }
    return flags.join(" ");
}
const XMRIG_USER_CONFIG_KEY_TO_FLAG = {
    "donate-level": "--donate-level",
};
function xmrigValueIsTruthy(rawValue) {
    return rawValue === "true" || rawValue === "1";
}
function xmrigValueIsFalsy(rawValue) {
    return rawValue === "false" || rawValue === "0";
}
function convertXmrigUserConfigToArgs(userConfig) {
    const text = userConfig || "";
    const flags = [];
    const randomxMatch = text.match(/"randomx"\s*:\s*\{\s*"1gb-pages"\s*:\s*(true|false|1|0)\s*\}/);
    if (randomxMatch && xmrigValueIsTruthy(randomxMatch[1])) {
        flags.push("--randomx-1gb-pages");
    }
    const lines = text
        .split(/\r\n|\r|\n/)
        .map((l) => l.trim())
        .filter((l) => l !== "");
    for (const line of lines) {
        const m = line.match(/^"([a-zA-Z0-9_-]+)"\s*:\s*(.+?),?$/);
        if (!m) continue;
        const key = m[1];
        const rawValue = m[2].trim().replace(/^"(.*)"$/, "$1");
        if (rawValue === "") continue;
        if (key === "keepalive") {
            if (xmrigValueIsTruthy(rawValue)) flags.push("--keepalive");
            continue;
        }
        if (key === "tls") {
            if (xmrigValueIsTruthy(rawValue)) flags.push("--tls");
            continue;
        }
        if (key === "cpu") {
            if (xmrigValueIsFalsy(rawValue)) flags.push("--no-cpu");
            continue;
        }
        const flag = XMRIG_USER_CONFIG_KEY_TO_FLAG[key];
        if (flag) flags.push(`${flag} ${rawValue}`);
    }
    return flags.join(" ");
}
function convertXmrigCpuConfigToArgs(cpuConfig) {
    const text = cpuConfig || "";
    const wrapped = text.match(/"cpu"\s*:\s*\{([\s\S]*)\}\s*$/);
    const body = wrapped ? wrapped[1] : text;
    const flags = [];
    const entryRe = /"([a-zA-Z0-9_-]+)"\s*:\s*(\[[^\]]*\]|"[^"]*"|null|true|false|-?\d+(?:\.\d+)?)/g;
    let m;
    while ((m = entryRe.exec(body)) !== null) {
        const key = m[1];
        const raw = m[2];
        switch (key) {
            case "huge-pages":
                if (xmrigValueIsFalsy(raw)) flags.push("--no-huge-pages");
                break;
            case "priority":
                if (raw !== "null") flags.push(`--cpu-priority=${raw}`);
                break;
            case "memory-pool":
                if (xmrigValueIsFalsy(raw)) flags.push("--cpu-memory-pool=0");
                break;
            case "asm":
                if (xmrigValueIsTruthy(raw)) flags.push("--asm=auto");
                else if (xmrigValueIsFalsy(raw)) flags.push("--asm=none");
                else if (raw.startsWith('"')) flags.push(`--asm=${raw.replace(/^"(.*)"$/, "$1")}`);
                break;
            case "rx": {
                const nums = raw
                    .replace(/^\[|\]$/g, "")
                    .split(",")
                    .map((s) => s.trim())
                    .filter((s) => s !== "")
                    .map(Number)
                    .filter((n) => Number.isInteger(n) && n >= 0);
                if (nums.length > 0) {
                    let mask = 0n;
                    for (const n of nums) mask |= (1n << BigInt(n));
                    flags.push(`--threads=${nums.length}`);
                    flags.push(`--cpu-affinity=0x${mask.toString(16).toUpperCase()}`);
                }
                break;
            }
            default:
                break;
        }
    }
    return flags.join(" ");
}
function buildXmrigArgsFromConfig(userConfig, cpuConfig) {
    const parts = [];
    const uc = userConfig || "";
    parts.push(/^\s*"/.test(uc) ? convertXmrigUserConfigToArgs(uc) : uc.replace(/\r\n|\r|\n/g, " ").replace(/\s+/g, " ").trim());
    const cc = cpuConfig || "";
    if (/^\s*"cpu"\s*:/.test(cc)) {
        const ccFlags = convertXmrigCpuConfigToArgs(cc);
        if (ccFlags) parts.push(ccFlags);
    }
    return parts.filter((p) => p !== "").join(" ");
}
function fsFieldsFromRigGpuJsonItem(item) {
    const mc = item.miner_config || {};
    const tplLoadName = (item.miner === "custom" && (typeof mc.tpl_miner === "string" || typeof mc.tpl_args === "string")) ? String(mc.tpl_miner || item.miner_alt || "").trim().toLowerCase() : "";
    const tplLoadDef = tplLoadName ? templateOnlyMinerDef(tplLoadName) : null;
    const isTplLoad = !!tplLoadDef;
    const tplDefaultBin = isTplLoad ? String(tplLoadDef.bin || tplLoadName).trim().toLowerCase() : "";
    const tplDefaultUrl = isTplLoad ? templateInstallUrl(tplLoadDef, item.version) : "";
    const isCustom = item.miner === "custom" && !isTplLoad;
    let pool = "";
    {
        let resolvedUrl = resolveHiveosUrlToken(mc.url || "", item.pool_urls);
        if (!resolvedUrl && (mc.server || mc.port)) {
            resolvedUrl = resolveHiveosServerPortTokens(mc.server || "", mc.port || "", item.pool_urls);
        }
        if (resolvedUrl) {
            pool = resolvedUrl;
        }
    }
    return {
        COIN: item.coin || "",
        PODMAN_DOCKER: item.podman_docker || "",
        MC_ENGINE: item.mc_engine || "",
        MC_START_SCRIPT: item.mc_start_script || "",
        MC_STOP_SCRIPT: item.mc_stop_script || "",
        MC_ALWAYS_LOGS: item.mc_always_logs || "",
        MC_SCREEN_SESSION: item.mc_screen_session || "",
        IGNORE_CONTAINER_STARTS_WITH: item.ignore_container_starts_with || "",
        IGNORE_IMAGE_STARTS_WITH: item.ignore_image_starts_with || "",
        TARGET_CONTAINER_STARTS_WITH: item.target_container_starts_with || "",
        TARGET_IMAGE_STARTS_WITH: item.target_image_starts_with || "",
        MC_MINER_START_STOP: item.mc_miner_start_stop || "",
        MC_RESET_OC_ON_IDLE: item.mc_reset_oc_on_idle || "",
        MC_OC_ALGO: item.mc_oc_algo || "",
        MC_RESET_POWER_LIMIT: item.mc_reset_power_limit || "",
        IGNORE_IMAGE: item.ignore_image || "",
        IGNORE_CONTAINER: item.ignore_container || "",
        TARGET_IMAGE: item.target_image || "",
        TARGET_CONTAINER: item.target_container || item.target_name || "",
        RESET_OC: item.reset_oc || "",
        APPLY_OC: item.apply_oc || "",
        DISABLE: item.disable || "",
        ENABLE: item.enable || "",
        RESTART: item.restart || "",
        VERSION: item.version || "",
        ARGS_ONLY: (mc.args_only === 1 || mc.args_only === "1" || mc.args_only === true) ? "true" : "false",
        MINER: isCustom ? "custom" : (isTplLoad ? tplLoadName : (item.miner_alt || mc.fork || item.miner || "")),
        ALGO: mc.algo || "",
        POOL: pool,
        TEMPLATE: mc.template || "",
        WALLET: mc.wallet_address || "",
        PASS: mc.pass || "",
        ARGS: (() => {
            const resolvedMinerLower = (item.miner_alt || mc.fork || item.miner || "").toLowerCase();
            if (isTplLoad) return String(typeof mc.tpl_args === "string" ? mc.tpl_args : (mc.user_config || "")).replace(/\r\n|\r|\n/g, " ").replace(/\s+/g, " ").trim();
            if (isCustom) {
                return (mc.user_config || "").replace(/\r\n|\r|\n/g, " ").replace(/\s+/g, " ").trim();
            }
            if (resolvedMinerLower === "bzminer" && /^\s*"/.test(mc.user_config || "")) {
                return convertBzminerOcJsonToArgs(mc.user_config || "");
            }
            if (resolvedMinerLower === "xmrig") {
                let args = buildXmrigArgsFromConfig(mc.user_config || "", mc.cpu_config || "");
                const cpuDisabled = mc.cpu === 0 || mc.cpu === false || mc.cpu === "0" || mc.cpu === "false";
                if (cpuDisabled && !/(^|\s)--no-cpu(\s|$)/.test(args)) {
                    args = (args ? args + " " : "") + "--no-cpu";
                }
                return args;
            }
            if (isSrbminerFamily(resolvedMinerLower)) {
                let args = (mc.user_config || "").replace(/\r\n|\r|\n/g, " ").replace(/\s+/g, " ").trim();
                return args;
            }
            return (mc.user_config || "").replace(/\r\n|\r|\n/g, " ").replace(/\s+/g, " ").trim();
        })(),
        CUSTOM_MINER: isCustom ? (item.miner_alt || mc.miner || "") : (isTplLoad ? (String(item.miner_alt || "").trim() || tplDefaultBin) : ""),
        CUSTOM_MINER_URL: isCustom ? (mc.install_url || "") : (isTplLoad ? (String(mc.install_url || "").trim() || tplDefaultUrl) : ""),
    };
}
function fsApplyRestartLine(blockText, svc, restartOn) {
    const stripped = blockText.replace(new RegExp(`\\n?sudo systemctl restart ${svcRefPattern(svc)}\\s*$`), "");
    return restartOn ? `${stripped}\nsudo systemctl restart ${svcRef(svc)}` : stripped;
}
function fsApplyEnableLine(blockText, svc, enableOn) {
    const stripped = blockText.replace(new RegExp(`\\n?sudo systemctl enable ${svcRefPattern(svc)}\\s*$`), "");
    return enableOn ? `${stripped}\nsudo systemctl enable ${svcRef(svc)}` : stripped;
}
function fsApplyDisableLine(blockText, svc, disableOn) {
    const stripped = blockText.replace(new RegExp(`\\n?sudo systemctl disable ${svcRefPattern(svc)}\\s*$`), "");
    return disableOn ? `${stripped}\nsudo systemctl disable ${svcRef(svc)}` : stripped;
}
function fsTemplateForService(svc) {
    const fsCfg = TEMPLATES_CONFIG.flightsheet;
    return svc === "cpu" ? fsCfg.cpu_template : svc === "aux" ? fsCfg.aux_template : fsCfg.gpu_template;
}
function buildFsBlock(mode) {
    const values = collectFsFieldValues();
    const block = fillPlaceholders(fsTemplateForService(mode), {
        RIG_GPU_JSON: buildRigGpuJsonBody(values),
    });
    const withRestart = fsApplyRestartLine(block, mode, values.RESTART === "true");
    const withEnable = fsApplyEnableLine(withRestart, mode, values.ENABLE === "true");
    const withDisable = fsApplyDisableLine(withEnable, mode, values.DISABLE === "true");
    return withApplyToLine(withDisable, fsApplyToRigs);
}
function buildFsCombinedBlock() {
    const activeService = getCurrentFsServiceType();
    const blocks = [];
    for (const svc of ["gpu", "cpu", "aux"]) {
        if (svc === activeService) {
            if (!fsSlotChecked[svc]) continue;
            const values = collectFsFieldValues();
            const block = fillPlaceholders(fsTemplateForService(svc), {
                RIG_GPU_JSON: buildRigGpuJsonBody(values),
            });
            const withRestart = fsApplyRestartLine(block, svc, values.RESTART === "true");
            const withEnable = fsApplyEnableLine(withRestart, svc, values.ENABLE === "true");
            const withDisable = fsApplyDisableLine(withEnable, svc, values.DISABLE === "true");
            blocks.push(withDisable);
            continue;
        }
        const slot = fsDualModeSlots[svc];
        if (!slot || !fsSlotChecked[svc]) continue;
        const item = buildRigGpuItemObject(slot.values, slot.stash);
        const body = fsWithFlightsheetId({ items: [item] });
        const block = fillPlaceholders(fsTemplateForService(svc), {
            RIG_GPU_JSON: JSON.stringify(body, null, 2),
        });
        const withRestart = fsApplyRestartLine(block, svc, slot.values.RESTART === "true");
        const withEnable = fsApplyEnableLine(withRestart, svc, slot.values.ENABLE === "true");
        const withDisable = fsApplyDisableLine(withEnable, svc, slot.values.DISABLE === "true");
        blocks.push(withDisable);
    }
    if (blocks.length === 0) return "";
    return withApplyToLine(blocks.join("\n"), fsApplyToRigs);
}
function fsHasOtherRealSlot(activeService) {
    return ["gpu", "cpu", "aux"].some((svc) => svc !== activeService && !!fsDualModeSlots[svc]);
}
const FS_ADVANCED_VALUE_KEYS = [
    "ALGO", "POOL", "WALLET", "TEMPLATE", "PASS", "ARGS", "COIN", "VERSION",
    "TARGET_IMAGE", "TARGET_CONTAINER", "IGNORE_IMAGE", "IGNORE_CONTAINER", "PODMAN_DOCKER",
    "IGNORE_CONTAINER_STARTS_WITH", "IGNORE_IMAGE_STARTS_WITH", "TARGET_CONTAINER_STARTS_WITH", "TARGET_IMAGE_STARTS_WITH",
    "MC_ENGINE", "MC_ALWAYS_LOGS", "MC_SCREEN_SESSION", "MC_MINER_START_STOP", "MC_OC_ALGO", "MC_RESET_OC_ON_IDLE",
    "MC_RESET_POWER_LIMIT", "MC_START_SCRIPT", "MC_STOP_SCRIPT"
];
const FS_TEMPLATE_DEFAULT = "%WAL%.%WORKER_NAME%";
function fsSetDefaultTemplate() {
    const el = document.getElementById("fs-field-template");
    if (el && !el.value) el.value = FS_TEMPLATE_DEFAULT;
}
function buildFsActivePreview() {
    const activeService = getCurrentFsServiceType();
    if (!fsSlotChecked[activeService]) return "";
    return buildFsBlock(activeService);
}
function fsFinalizeRawForAction() {
    const rawEl = document.getElementById("fs-raw");
    if (!rawEl) return "";
    const combined = buildFsCombinedBlock();
    if (combined) {
        rawEl.value = combined;
        autoResizeFsRaw();
    }
    return rawEl.value;
}
function resolveUrlTokenForClipboard(items) {
    return items.map((item) => {
        if (!item || typeof item !== "object" || !item.miner_config) return item;
        const url = item.miner_config.url;
        if (typeof url !== "string" || !url.includes("%URL%")) return item;
        if (item.pool && String(item.pool).trim()) return item;
        let realUrl = Array.isArray(item.pool_urls) && item.pool_urls.length > 0
            ? (item.pool_urls[0] || "").trim()
            : "";
        if (!realUrl) return item;
        if (/^stratum\+(ssl|tcp):\/\/%URL%/i.test(url) && /^stratum\+(ssl|tcp):\/\//i.test(realUrl)) {
            realUrl = bareFsPoolUrl(realUrl);
        }
        return {
            ...item,
            miner_config: { ...item.miner_config, url: url.split("%URL%").join(realUrl) },
        };
    });
}
function deriveHostLabelForClipboard(poolUrlValue) {
    if (!poolUrlValue) return null;
    const token = String(poolUrlValue).trim().split(/[\s,]+/)[0] || "";
    const host = token.replace(/^stratum\+(ssl|tcp):\/\//, "").split(":")[0].trim();
    if (!host) return null;
    if (/^\d{1,3}(\.\d{1,3}){3}$/.test(host)) return null;
    const labels = host.split(".").filter(Boolean);
    if (labels.length === 0) return null;
    return labels.length >= 2 ? labels[labels.length - 2] : labels[0];
}
function derivePoolSlugForClipboard(poolUrlValue) {
    const derived = deriveHostLabelForClipboard(poolUrlValue);
    if (!derived) return null;
    return TEMPLATES_CONFIG.flightsheet_derivation.pool_slug_overrides[derived] || derived;
}
function addPoolSlugForClipboard(items) {
    return items.map((item) => {
        if (!item || typeof item !== "object") return item;
        if (item.pool && String(item.pool).trim()) return item;
        const primary = Array.isArray(item.pool_urls) && item.pool_urls.length > 0
            ? (item.pool_urls[0] || "").trim()
            : "";
        if (!primary) return item;
        const poolSlug = derivePoolSlugForClipboard(primary);
        if (!poolSlug) return item;
        const newItem = {};
        let inserted = false;
        for (const [k, v] of Object.entries(item)) {
            newItem[k] = v;
            if (k === "miner" && !inserted) {
                newItem.pool = poolSlug;
                inserted = true;
            }
        }
        if (!inserted) newItem.pool = poolSlug;
        return newItem;
    });
}
function vowelStrippedFallback(text) {
    if (!text) return null;
    const stripped = String(text).replace(/[aeiou]/gi, "").toUpperCase();
    return stripped || null;
}
function deriveCoinForClipboard(algo, poolUrlValue) {
    const deriv = TEMPLATES_CONFIG.flightsheet_derivation;
    const algoKey = algo ? String(algo).trim().toLowerCase() : "";
    if (algoKey && deriv.algo_to_coin[algoKey]) return deriv.algo_to_coin[algoKey];
    const token = (poolUrlValue || "").trim().split(/[\s,]+/)[0] || "";
    const host = token.replace(/^stratum\+(ssl|tcp):\/\//, "").split(":")[0].toLowerCase();
    for (const [hint, ticker] of deriv.pool_coin_hints) {
        if (host.includes(hint)) return ticker;
    }
    if (algoKey && algoKey in deriv.ambiguous_algo_defaults && deriv.ambiguous_algo_defaults[algoKey]) {
        return deriv.ambiguous_algo_defaults[algoKey];
    }
    return vowelStrippedFallback(deriveHostLabelForClipboard(poolUrlValue));
}
function addCoinTickerForClipboard(items) {
    return items.map((item) => {
        if (!item || typeof item !== "object") return item;
        if (item.coin && String(item.coin).trim()) return item;
        const algo = item.miner_config && item.miner_config.algo;
        const primary = Array.isArray(item.pool_urls) && item.pool_urls.length > 0
            ? (item.pool_urls[0] || "").trim()
            : "";
        const coin = deriveCoinForClipboard(algo, primary);
        if (!coin) return item;
        return { coin, ...item };
    });
}
function addMinerCommandForClipboard(items) {
    return items.map((item) => {
        if (!item || typeof item !== "object") return item;
        const isCustomItem = item.miner === "custom";
        let computed = "";
        if (isCustomItem && item.miner_config && typeof item.miner_config.tpl_miner === "string") return item;
        if (isCustomItem) {
            const mc = (item.miner_config && typeof item.miner_config === "object") ? item.miner_config : {};
            const poolUrls = Array.isArray(item.pool_urls) ? item.pool_urls : [];
            computed = substituteFsCommandTokens(String(mc.user_config || "").trim(), poolUrls, mc.algo || "", mc.pass || "", String(mc.wallet_address || "").trim(), String(mc.template || "").trim());
        } else {
            const mc = (item.miner_config && typeof item.miner_config === "object") ? item.miner_config : {};
            const poolUrls = Array.isArray(item.pool_urls) ? item.pool_urls : [];
            const poolSsl = item.pool_ssl === true;
            const tlsOn = mc.tls === 1 || mc.tls === "1" || mc.tls === true;
            computed = buildKnownMinerCommand(item.miner || "", mc.algo || "", poolUrls, poolSsl, tlsOn, mc.user_config || "", mc.cpu_config || "", mc.pass || "", mc.args_only === 1 || mc.args_only === "1" || mc.args_only === true, item.api_port ? { host: item.api_host, port: item.api_port } : undefined);
        }
        if (!computed) {
            if (!("miner_command" in item)) return item;
            const newItem = { ...item };
            delete newItem.miner_command;
            return newItem;
        }
        if (item.miner_command === computed) return item;
        const newItem = { ...item };
        delete newItem.miner_command;
        newItem.miner_command = computed;
        return newItem;
    });
}
const FS_CLIPBOARD_STRIP_KEYS = [
    "target_image", "target_container", "target_name", "target_podman", "podman_docker",
    "ignore_image", "ignore_container", "ignore_image_starts_with", "ignore_container_starts_with",
    "target_image_starts_with", "target_container_starts_with",
    "apply_oc", "reset_oc", "enable", "disable", "restart", "miner_command", "flightsheetID"
];
function stripMinerControlKeysForClipboard(items) {
    return items.map((item) => {
        if (!item || typeof item !== "object") return item;
        const out = {};
        for (const [k, v] of Object.entries(item)) {
            if (FS_CLIPBOARD_STRIP_KEYS.includes(k) || k.startsWith("mc_")) continue;
            out[k] = v;
        }
        return out;
    });
}
function buildFsCombinedJson() {
    const serviceType = (document.getElementById("fs-field-service-type")?.value || "").trim().toLowerCase();
    const activeService = serviceType === "cpu" ? "cpu" : serviceType === "aux" ? "aux" : "gpu";
    const activeItem = buildRigGpuItemObject(collectFsFieldValues(), snapshotFsLiveStash());
    if (activeService === "aux") {
        const withPoolSlugAux = addPoolSlugForClipboard(stripMinerControlKeysForClipboard([activeItem]));
        const clipboardItemsAux = resolveUrlTokenForClipboard(withPoolSlugAux);
        const bodyAux = { items: clipboardItemsAux };
        return JSON.stringify(bodyAux, null, 2);
    }
    const otherService = activeService === "cpu" ? "gpu" : "cpu";
    const otherSlot = fsDualModeSlots[otherService];
    const otherItem = otherSlot ? buildRigGpuItemObject(otherSlot.values, otherSlot.stash) : null;
    const items = otherItem
        ? (activeService === "cpu" ? [activeItem, otherItem] : [otherItem, activeItem])
        : [activeItem];
    const withPoolSlug = addPoolSlugForClipboard(stripMinerControlKeysForClipboard(items));
    const clipboardItems = resolveUrlTokenForClipboard(withPoolSlug);
    const body = { items: clipboardItems };
    return JSON.stringify(body, null, 2);
}
async function copyFsCombinedJsonToClipboard() {
    const btn = document.getElementById("btn-fs-copy-json");
    const json = buildFsCombinedJson();
    let copied = false;
    if (window.isSecureContext && navigator.clipboard?.writeText) {
        try {
            await navigator.clipboard.writeText(json);
            copied = true;
        } catch (e) {
            console.error("navigator.clipboard.writeText failed, falling back", e);
        }
    }
    if (!copied) {
        try {
            const ta = document.createElement("textarea");
            ta.value = json;
            ta.style.position = "fixed";
            ta.style.top = "0";
            ta.style.left = "0";
            ta.style.opacity = "0";
            document.body.appendChild(ta);
            ta.focus();
            ta.select();
            copied = document.execCommand("copy");
            document.body.removeChild(ta);
        } catch (e) {
            console.error("Fallback clipboard copy failed", e);
        }
    }
    if (btn) {
        const original = btn.innerHTML;
        btn.classList.add(copied ? "copied" : "copy-failed");
        btn.innerHTML = copied ? "&#10003; Copied!" : "&#10007; Copy failed";
        btn.title = copied
            ? "Copied!"
            : "Copy failed - your browser blocked clipboard access. Select the JSON manually instead.";
        setTimeout(() => {
            btn.classList.remove("copied", "copy-failed");
            btn.innerHTML = original;
            btn.title = "Copies current raw content to clipboard in HiveOS compatible flightsheet JSON";
        }, 1500);
    }
    if (!copied) {
        console.error("Unable to copy flightsheet JSON to clipboard - no clipboard API available and the execCommand fallback also failed");
    }
}
function getCurrentFsServiceType() {
    return fsCurrentServiceType;
}
function setFsCurrentServiceType(v) {
    const norm = (v || "").trim().toLowerCase();
    fsCurrentServiceType = (norm === "cpu" || norm === "aux") ? norm : "gpu";
    fsSyncServiceTabsUI();
}
function resetFsFieldInputsForNewSlot() {
    fsExtraPoolUrls = [];
    fsPrimaryPoolUrl = "";
    fsPoolUrlsExplicitlySet = false;
    fsBzminerOcJsonUserConfig = "";
    fsSrbminerOriginalUserConfig = "";
    fsXmrigHugepages = "";
    fsMinerConfigFork = "";
    fsXmrigOcJsonUserConfig = "";
    fsXmrigCpuConfigJson = "";
    fsMinerConfigOriginal = null;
    fsPoolUrlToken = "%URL%";
    fsPoolUrlNeedsToken = true;
    fsRigGpuItemOriginal = null;
    fsMinerRawOriginal = "";
    refreshFsPoolFieldDisplay();
    updateManagePoolsBtnLabel();
    for (const id of Object.keys(FS_FIELD_DEFAULTS)) {
        const el = document.getElementById(id);
        if (!el) continue;
        el.value = id === "fs-field-service-type" ? "gpu" : "";
    }
    fsSetDefaultTemplate();
    for (const id of Object.keys(FS_CHECKBOX_FIELD_DEFAULTS)) {
        const el = document.getElementById(id);
        if (el) el.checked = false;
    }
    syncFsMcPoolTokenField();
    fsUpdateRestartCheckboxDisabled();
}
function syncFsMcPoolTokenField() {
    const el = document.getElementById("fs-mc-pool-token");
    if (el) el.value = fsPoolUrlToken || "%URL%";
}
function fsSlotHasRealContent(values) {
    return !!((values.MINER && values.MINER.trim()) || (values.CUSTOM_MINER && values.CUSTOM_MINER.trim())
        || (values.MC_MINER_START_STOP || "").trim() === "false");
}
function fsUpdateRestartCheckboxDisabled() {
    for (const id of ["fs-field-disable", "fs-field-enable", "fs-field-restart"]) {
        const el = document.getElementById(id);
        if (el) el.disabled = false;
    }
    fsSyncServiceTabsUI();
    updateFsMinerConfigCustomVisibility();
    fsUpdateEngineTooltips();
}
function fsUpdateEngineTooltips() {
    const eng = (document.getElementById("fs-field-mc-engine") || {}).value === "podman" ? "podman" : "docker";
    const E = eng.toUpperCase();
    const lists = {
        "fs-field-ignore-container": ["ignored container name keywords ( comma separated ) that never start / stop the miner", "IGNORED_CONTAINERS"],
        "fs-field-ignore-image": ["ignored image keywords ( comma separated ) that never start / stop the miner", "IGNORED_IMAGES"],
        "fs-field-target-container": ["container name keywords ( comma separated ) to watch", "WATCH_CONTAINERS"],
        "fs-field-target-image": ["image keywords ( comma separated ) to watch", "WATCH_IMAGES"]
    };
    for (const id of Object.keys(lists)) {
        const el = document.getElementById(id);
        if (!el) continue;
        el.title = "miner-control: " + eng + " " + lists[id][0] + ". Replaces the conf list " + E + "_" + lists[id][1] + " when filled, applies when miner-control restarts";
    }
    const sw = {
        "fs-field-ignore-container-starts-with": "IGNORED_CONTAINERS_STARTS_WITH",
        "fs-field-ignore-image-starts-with": "IGNORED_IMAGES_STARTS_WITH",
        "fs-field-target-container-starts-with": "WATCH_CONTAINERS_STARTS_WITH",
        "fs-field-target-image-starts-with": "WATCH_IMAGES_STARTS_WITH"
    };
    for (const id of Object.keys(sw)) {
        const el = document.getElementById(id);
        if (!el) continue;
        const old = el.getAttribute("data-base-title") || el.title;
        el.setAttribute("data-base-title", old);
        el.title = old.replace(/, docker or podman lists of the ENGINE\. Replaces the conf list when filled/, ", " + eng + " list. Replaces the conf list " + E + "_" + sw[id] + " when filled");
    }
}
function handleFsServiceSwitch(newServiceRaw) {
    const rawNewService = (newServiceRaw || "").trim().toLowerCase();
    const newService = rawNewService === "cpu" ? "cpu" : rawNewService === "aux" ? "aux" : "gpu";
    const oldService = getCurrentFsServiceType();
    if (newService === oldService) return;
    const oldValues = collectFsFieldValuesWithExtras();
    oldValues.SERVICE_TYPE = oldService;
    fsDualModeSlots[oldService] = (fsSlotChecked[oldService] || fsSlotHasRealContent(oldValues))
        ? { stash: snapshotFsLiveStash(), values: oldValues }
        : null;
    const targetSlot = fsDualModeSlots[newService];
    if (targetSlot) {
        restoreFsLiveStash(targetSlot.stash);
        applyFsFieldValuesToForm(targetSlot.values);
        refreshFsPoolFieldDisplay();
        updateManagePoolsBtnLabel();
        syncFsMcPoolTokenField();
    } else {
        resetFsFieldInputsForNewSlot();
    }
    const serviceTypeEl = document.getElementById("fs-field-service-type");
    if (serviceTypeEl) serviceTypeEl.value = newService;
    fsCurrentServiceType = newService;
    fsSyncServiceTabsUI();
    fsDualModeActive = fsHasOtherRealSlot(newService);
    const rawEl = document.getElementById("fs-raw");
    if (rawEl) {
        rawEl.value = buildFsActivePreview();
        autoResizeFsRaw();
    }
}
let fsMcCancelSnapshot = null;
let fsMcPortalRecords = [];
function fsMcMoveIntoSlot(el, slotId) {
    if (!el) return;
    const slot = document.getElementById(slotId);
    if (!slot) return;
    fsMcPortalRecords.push({ el, parent: el.parentNode, nextSibling: el.nextSibling });
    slot.appendChild(el);
}
function fsMcRestoreAllPortals() {
    for (let i = fsMcPortalRecords.length - 1; i >= 0; i--) {
        const rec = fsMcPortalRecords[i];
        if (!rec.parent) continue;
        rec.parent.insertBefore(rec.el, rec.nextSibling);
    }
    fsMcPortalRecords = [];
}
function fsMcFieldGroup(inputId) {
    const el = document.getElementById(inputId);
    return el ? el.closest(".field-group") : null;
}
function updateFsMinerConfigTitle() {
    const titleEl = document.getElementById("fs-miner-config-title");
    if (!titleEl) return;
    const minerName = (document.getElementById("fs-field-miner")?.value || "").trim();
    if (!minerName) {
        titleEl.textContent = "Miner configuration";
    } else if (minerName.toLowerCase() === "custom") {
        titleEl.textContent = "Custom configuration";
    } else {
        titleEl.textContent = `${minerName} configuration`;
    }
}
function fsStripTemplateFlags(def, argsText) {
    const valueFlags = new Set();
    const boolFlags = new Set();
    const algoFlag = String(def.algo_flag || "").trim();
    if (/^-/.test(algoFlag)) valueFlags.add(algoFlag);
    for (const tpl of [def.pool_template, def.suffix_template, def.api_args]) {
        const toks = String(tpl || "").split(/\s+/).filter(Boolean);
        toks.forEach((t, i) => {
            if (!/^-/.test(t)) return;
            const eq = t.indexOf("=");
            if (eq > 0) { valueFlags.add(t.slice(0, eq)); return; }
            const nxt = toks[i + 1] || "";
            if (nxt.startsWith("%")) valueFlags.add(t); else boolFlags.add(t);
        });
    }
    const toks = String(argsText || "").trim().split(/\s+/).filter(Boolean);
    const out = [];
    for (let i = 0; i < toks.length; i++) {
        const t = toks[i];
        const eq = t.indexOf("=");
        const base = (/^-/.test(t) && eq > 0) ? t.slice(0, eq) : t;
        if (valueFlags.has(base)) {
            if (eq < 0 && toks[i + 1] !== undefined && !/^-/.test(toks[i + 1])) i++;
            continue;
        }
        if (boolFlags.has(base)) continue;
        out.push(t);
    }
    return out.join(" ");
}
function fsFillTemplateMinerFields() {
    const minerEl = document.getElementById("fs-field-miner");
    const def = minerEl ? templateOnlyMinerDef(minerEl.value) : null;
    if (!def) return;
    const nameEl = document.getElementById("fs-field-custom-miner");
    const urlEl = document.getElementById("fs-field-custom-miner-url");
    if (nameEl) nameEl.value = String(def.bin || minerEl.value).trim().toLowerCase();
    if (urlEl) urlEl.value = templateInstallUrl(def, document.getElementById("fs-field-miner-version")?.value);
}
function fsClearCustomFieldsForTemplateMiner() {
    const minerEl = document.getElementById("fs-field-miner");
    const tplDef = minerEl ? templateOnlyMinerDef(minerEl.value) : null;
    if (!tplDef) return;
    if (!(document.getElementById("fs-field-custom-miner")?.value || "").trim()) {
        fsFillTemplateMinerFields();
        updateFsMinerConfigCustomVisibility();
        return;
    }
    if (fsMinerConfigOriginal && (typeof fsMinerConfigOriginal.tpl_miner === "string" || typeof fsMinerConfigOriginal.tpl_args === "string")) return;
    const keptArgs = fsStripTemplateFlags(tplDef, document.getElementById("fs-field-args")?.value || "");
    for (const id of ["fs-field-custom-miner", "fs-field-custom-miner-url", "fs-field-args"]) {
        const el = document.getElementById(id);
        if (el) el.value = "";
    }
    const argsEl = document.getElementById("fs-field-args");
    if (argsEl) argsEl.value = keptArgs;
    fsFillTemplateMinerFields();
    if (fsRigGpuItemOriginal) {
        fsRigGpuItemOriginal = { ...fsRigGpuItemOriginal };
        delete fsRigGpuItemOriginal.miner_alt;
    }
    updateFsMinerConfigCustomVisibility();
}
function updateFsMinerConfigCustomVisibility() {
    const isCustom = (document.getElementById("fs-field-miner")?.value || "").trim().toLowerCase() === "custom";
    const tplDef = templateOnlyMinerDef(document.getElementById("fs-field-miner")?.value || "");
    const slot = document.getElementById("fs-mc-slot-custom");
    if (slot) slot.classList.toggle("hidden", !(isCustom || tplDef));
    document.getElementById("btn-fs-reset-miner-template")?.classList.toggle("hidden", !tplDef);
    const nameEl = document.getElementById("fs-field-custom-miner");
    const urlEl = document.getElementById("fs-field-custom-miner-url");
    if (nameEl) nameEl.placeholder = tplDef ? `template: ${String(tplDef.bin || document.getElementById("fs-field-miner").value).trim().toLowerCase()}` : "";
    if (urlEl) urlEl.placeholder = tplDef ? `template: ${templateInstallUrl(tplDef, document.getElementById("fs-field-miner-version")?.value) || "( none )"}` : "";
    const versionEl = document.getElementById("fs-field-miner-version");
    if (versionEl) {
        const hasNoMiner = !fsSlotHasRealContent(collectFsFieldValues());
        const shouldDisable = isCustom || hasNoMiner;
        versionEl.disabled = shouldDisable;
        if (shouldDisable) versionEl.value = "";
    }
}
const FS_MC_CUSTOM_LABEL_OVERRIDES = {
    "fs-field-custom-miner": "Miner name",
    "fs-field-custom-miner-url": "Installation URL",
    "fs-field-template": "Wallet and worker template",
};
let fsMcLabelOriginals = {};
function fsMcApplyCustomLabels() {
    for (const [inputId, newText] of Object.entries(FS_MC_CUSTOM_LABEL_OVERRIDES)) {
        const label = document.querySelector(`label[for="${inputId}"]`);
        if (!label) continue;
        if (!(inputId in fsMcLabelOriginals)) fsMcLabelOriginals[inputId] = label.innerHTML;
        label.textContent = newText;
    }
}
function fsMcRestoreCustomLabels() {
    for (const [inputId, originalHtml] of Object.entries(fsMcLabelOriginals)) {
        const label = document.querySelector(`label[for="${inputId}"]`);
        if (label) label.innerHTML = originalHtml;
    }
    fsMcLabelOriginals = {};
}
function fsTabHasRestart(svc) {
    if (svc === getCurrentFsServiceType()) {
        return !!document.getElementById("fs-field-restart")?.checked;
    }
    const slot = fsDualModeSlots[svc];
    return !!(slot && slot.values && slot.values.RESTART === "true");
}
function fsSyncServiceTabsUI() {
    const active = getCurrentFsServiceType();
    document.querySelectorAll("#fs-miner-config-tabs .fs-miner-config-tab").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.service === active);
        btn.classList.toggle("restart-on", fsTabHasRestart(btn.dataset.service));
    });
    document.querySelectorAll("#fs-service-tabs .fs-service-tab, #raw-content-service-tabs .fs-service-tab").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.service === active);
        btn.classList.toggle("restart-on", fsTabHasRestart(btn.dataset.service));
    });
    fsSyncSlotChecksUI();
}
function fsSwitchServiceTab(service) {
    handleFsServiceSwitch(service);
    fsSyncServiceTabsUI();
}
function openFsMinerConfigModal() {
    const modal = document.getElementById("fs-miner-config-modal");
    if (!modal) return;
    fsMcMoveIntoSlot(fsMcFieldGroup("fs-field-algo"), "fs-mc-slot-algo");
    fsMcMoveIntoSlot(fsMcFieldGroup("fs-field-template"), "fs-mc-slot-wallet");
    fsMcMoveIntoSlot(fsMcFieldGroup("fs-field-pass"), "fs-mc-slot-pass");
    fsMcMoveIntoSlot(fsMcFieldGroup("fs-field-args"), "fs-mc-slot-args");
    fsMcMoveIntoSlot(document.getElementById("fs-field-args-only")?.closest("label.checkbox-label"), "fs-mc-slot-args-only");
    fsMcMoveIntoSlot(document.getElementById("fs-custom-miner-row"), "fs-mc-slot-custom");
    fsMcMoveIntoSlot(document.querySelector(".fs-click-to-fill-group"), "fs-mc-slot-tokens");
    for (const id of ["fs-field-ssl", "fs-field-tls", "fs-field-apply-oc", "fs-field-reset-oc"]) {
        const inputEl = document.getElementById(id);
        const label = inputEl ? inputEl.closest("label.checkbox-label") : null;
        fsMcMoveIntoSlot(label, "fs-mc-slot-checks");
    }
    {
        const disableEl = document.getElementById("fs-field-disable");
        const disableLabel = disableEl ? disableEl.closest("label.checkbox-label") : null;
        fsMcMoveIntoSlot(disableLabel, "fs-mc-slot-disable");
    }
    {
        const enableEl = document.getElementById("fs-field-enable");
        const enableLabel = enableEl ? enableEl.closest("label.checkbox-label") : null;
        fsMcMoveIntoSlot(enableLabel, "fs-mc-slot-enable");
    }
    {
        const restartEl = document.getElementById("fs-field-restart");
        const restartLabel = restartEl ? restartEl.closest("label.checkbox-label") : null;
        fsMcMoveIntoSlot(restartLabel, "fs-mc-slot-restart");
    }
    fsMcCancelSnapshot = {
        slots: JSON.parse(JSON.stringify(fsDualModeSlots)),
        dualActive: fsDualModeActive,
        liveStash: snapshotFsLiveStash(),
        liveValues: collectFsFieldValuesWithExtras(),
        rawValue: document.getElementById("fs-raw")?.value ?? "",
    };
    fsMcApplyCustomLabels();
    updateFsMinerConfigTitle();
    updateFsMinerConfigCustomVisibility();
    fsSyncServiceTabsUI();
    syncFsMcPoolTokenField();
    restoreFsMcDialogSize();
    modal.classList.remove("hidden");
}
function closeFsMinerConfigModal() {
    const modal = document.getElementById("fs-miner-config-modal");
    if (!modal) return;
    fsMcRestoreCustomLabels();
    fsMcRestoreAllPortals();
    modal.classList.add("hidden");
    fsMcCancelSnapshot = null;
    fsSyncServiceTabsUI();
}
function fsMcCancel() {
    if (fsMcCancelSnapshot) {
        fsDualModeSlots = JSON.parse(JSON.stringify(fsMcCancelSnapshot.slots));
        fsDualModeActive = fsMcCancelSnapshot.dualActive;
        restoreFsLiveStash(fsMcCancelSnapshot.liveStash);
        applyFsFieldValuesToForm(fsMcCancelSnapshot.liveValues);
        const serviceTypeEl = document.getElementById("fs-field-service-type");
        if (serviceTypeEl) serviceTypeEl.value = fsMcCancelSnapshot.liveValues.SERVICE_TYPE || "gpu";
        refreshFsPoolFieldDisplay();
        updateManagePoolsBtnLabel();
        syncFsMcPoolTokenField();
        const rawEl = document.getElementById("fs-raw");
        if (rawEl) {
            rawEl.value = fsMcCancelSnapshot.rawValue;
            autoResizeFsRaw();
        }
    }
    closeFsMinerConfigModal();
}
function fsMcClearCurrentTab() {
    const service = getCurrentFsServiceType();
    resetFsFieldInputsForNewSlot();
    fsDualModeSlots[service] = null;
    fsDualModeActive = fsHasOtherRealSlot(service);
    const serviceTypeEl = document.getElementById("fs-field-service-type");
    if (serviceTypeEl) serviceTypeEl.value = service;
    fsSyncServiceTabsUI();
    const rawEl = document.getElementById("fs-raw");
    if (rawEl) {
        rawEl.value = buildFsActivePreview();
        autoResizeFsRaw();
    }
}
function fsMcSwitchTab(service) {
    handleFsServiceSwitch(service);
    fsSyncServiceTabsUI();
    updateFsMinerConfigTitle();
    updateFsMinerConfigCustomVisibility();
}
function applyFsItemToFields(jsonItem, hiveosName, rawTextHint) {
    const values = fsFieldsFromRigGpuJsonItem(jsonItem);
    values.SERVICE_TYPE = classifyFsItemService(jsonItem, rawTextHint);
    const tlsFromArgsPreview = /(^|\s)--tls(\s|$)/.test(values.ARGS || "");
    {
        const mcForStash = jsonItem.miner_config || {};
        const rawUserConfig = mcForStash.user_config || "";
        fsBzminerOcJsonUserConfig =
            (jsonItem.miner === "custom" || (jsonItem.miner || "").toLowerCase() !== "bzminer" || !/^\s*"/.test(rawUserConfig))
                ? ""
                : rawUserConfig;
    }
    {
        const mcForSrbStash = jsonItem.miner_config || {};
        fsSrbminerOriginalUserConfig =
            (jsonItem.miner === "custom" || !isSrbminerFamily(jsonItem.miner))
                ? ""
                : (mcForSrbStash.user_config || "");
    }
    {
        const mcForHugepages = jsonItem.miner_config || {};
        const resolvedMinerLowerForHp = (jsonItem.miner_alt || mcForHugepages.fork || jsonItem.miner || "").toLowerCase();
        const hp = mcForHugepages.hugepages;
        const hpStr = (typeof hp === "number" || typeof hp === "string") ? String(hp).trim() : "";
        fsXmrigHugepages =
            (jsonItem.miner === "custom" || resolvedMinerLowerForHp !== "xmrig" || hpStr === "" || !/^\d+$/.test(hpStr))
                ? ""
                : hpStr;
    }
    {
        const rawFork = (jsonItem.miner_config || {}).fork;
        fsMinerConfigFork =
            (jsonItem.miner === "custom" || typeof rawFork !== "string" || rawFork.trim() === "")
                ? ""
                : rawFork.trim();
    }
    {
        const mcForXmrigStash = jsonItem.miner_config || {};
        const resolvedMinerLowerForStash = (jsonItem.miner_alt || mcForXmrigStash.fork || jsonItem.miner || "").toLowerCase();
        const isXmrig = jsonItem.miner !== "custom" && resolvedMinerLowerForStash === "xmrig";
        const rawUc = mcForXmrigStash.user_config || "";
        fsXmrigOcJsonUserConfig = (isXmrig && /^\s*"/.test(rawUc)) ? rawUc : "";
        const rawCc = mcForXmrigStash.cpu_config || "";
        fsXmrigCpuConfigJson = (isXmrig && rawCc.trim() !== "") ? rawCc : "";
    }
    fsMinerConfigOriginal = (jsonItem.miner_config && typeof jsonItem.miner_config === "object")
        ? JSON.parse(JSON.stringify(jsonItem.miner_config))
        : null;
    {
        const origUrlRaw = (jsonItem.miner_config || {}).url;
        const origUrlTrimmed = typeof origUrlRaw === "string" ? origUrlRaw.trim() : "";
        const looksLikeMirroredPool =
            origUrlTrimmed !== "" &&
            origUrlTrimmed !== "%URL%" &&
            bareFsPoolUrl(origUrlTrimmed) === bareFsPoolUrl(values.POOL);
        fsPoolUrlToken = (origUrlTrimmed !== "" && !looksLikeMirroredPool) ? origUrlTrimmed : "%URL%";
        fsPoolUrlNeedsToken = fsPoolUrlToken === "%URL%";
        const poolTokenEl = document.getElementById("fs-mc-pool-token");
        if (poolTokenEl) poolTokenEl.value = fsPoolUrlToken;
    }
    fsRigGpuItemOriginal = (() => {
        const clone = JSON.parse(JSON.stringify(jsonItem));
        delete clone.__hiveosRoot;
        return clone;
    })();
    fsMinerRawOriginal = typeof jsonItem.miner === "string" ? jsonItem.miner : "";
    fsExtraPoolUrls = (() => {
        if (!Array.isArray(jsonItem.pool_urls)) return [];
        const primaryBare = bareFsPoolUrl(values.POOL);
        const seen = new Set();
        const out = [];
        for (const u of jsonItem.pool_urls) {
            if (typeof u !== "string" || u.trim() === "") continue;
            const trimmed = u.trim();
            const bare = bareFsPoolUrl(trimmed);
            if (bare === primaryBare) continue;
            if (seen.has(bare)) continue;
            seen.add(bare);
            out.push(trimmed);
        }
        return out;
    })();
    fsPrimaryPoolUrl = fsExtraPoolUrls.length > 0 ? values.POOL : "";
    fsPoolUrlsExplicitlySet = false;
    {
        const sslOn = forcedSchemeFromPoolToken(fsPoolUrlToken);
        if (sslOn !== null) {
            if (fsExtraPoolUrls.length > 0) {
                fsPrimaryPoolUrl = applyForcedPoolScheme(fsPrimaryPoolUrl, sslOn);
                fsExtraPoolUrls = fsExtraPoolUrls.map((u) => applyForcedPoolScheme(u, sslOn));
            } else {
                values.POOL = applyForcedPoolScheme(values.POOL, sslOn);
            }
        }
    }
    updateManagePoolsBtnLabel();
    const nameEl = document.getElementById("fs-name");
    if (hiveosName && nameEl && !nameEl.value.trim()) {
        nameEl.value = hiveosName;
    }
    for (const [key, info] of Object.entries(FS_RAW_KEY_MAP)) {
        if (!(key in values)) continue;
        const el = document.getElementById(info.id);
        if (!el) continue;
        if (info.type === "checkbox") {
            el.checked = values[key] === "true";
        } else {
            el.value = values[key];
        }
    }
    const sslEl = document.getElementById("fs-field-ssl");
    if (sslEl) sslEl.checked = jsonItem.pool_ssl === true;
    const tlsEl = document.getElementById("fs-field-tls");
    if (tlsEl) tlsEl.checked = tlsFromArgsPreview;
    const argsOnlyEl = document.getElementById("fs-field-args-only");
    if (argsOnlyEl) argsOnlyEl.checked = values.ARGS_ONLY === "true";
    refreshFsPoolFieldDisplay();
    if ("SERVICE_TYPE" in values) setFsCurrentServiceType(values.SERVICE_TYPE);
    fsUpdateRestartCheckboxDisabled();
    return values;
}
function populateFsFieldsFromRaw(rawText) {
    clearFsFields();
    setFsApplyToRigs([]);
    if (!rawText) return;
    const idInText = fsExtractFlightsheetId(rawText);
    if (idInText) fsCurrentFlightsheetId = idInText;
    const parsedItems = parseRigGpuItemsFromRaw(rawText);
    if (parsedItems) {
        const fsItemsWithPool = addPoolSlugForClipboard(parsedItems.items);
        const fsItemsWithCoin = addCoinTickerForClipboard(fsItemsWithPool);
        const fsItemsEnriched = addMinerCommandForClipboard(fsItemsWithCoin);
        const wasFsItemsEnriched = fsItemsEnriched.some((it, i) => it !== parsedItems.items[i]);
        parsedItems.items = fsItemsEnriched;
        setFsApplyToRigs(parsedItems.apply_to_workers || []);
        const classified = parsedItems.items.map((it) => ({
            item: it,
            service: classifyFsItemService(it, rawText),
        }));
        classified.forEach((c) => { fsSlotChecked[c.service] = true; });
        const gpuEntry = classified.find((c) => c.service === "gpu");
        const cpuEntry = classified.find((c) => c.service === "cpu");
        const isDual = !!(gpuEntry && cpuEntry && gpuEntry.item !== cpuEntry.item);
        const activeEntry = classified[0];
        const activeValues = applyFsItemToFields(activeEntry.item, parsedItems.name, rawText);
        if (isDual) {
            fsDualModeActive = true;
            fsDualModeSlots[activeEntry.service] = {
                stash: snapshotFsLiveStash(),
                values: collectFsFieldValuesWithExtras(),
            };
            const otherEntry = activeEntry.service === "cpu" ? gpuEntry : cpuEntry;
            const savedStash = snapshotFsLiveStash();
            const savedValues = collectFsFieldValuesWithExtras();
            applyFsItemToFields(otherEntry.item, parsedItems.name, rawText);
            fsDualModeSlots[otherEntry.service] = {
                stash: snapshotFsLiveStash(),
                values: collectFsFieldValuesWithExtras(),
            };
            restoreFsLiveStash(savedStash);
            applyFsFieldValuesToForm(savedValues);
            refreshFsPoolFieldDisplay();
            updateManagePoolsBtnLabel();
            syncFsMcPoolTokenField();
        }
        const rawEl = document.getElementById("fs-raw");
        if (rawEl) {
            if (isDual) {
                rawEl.value = buildFsActivePreview();
                autoResizeFsRaw();
            } else if (!/<<'EOF'\n[\s\S]*?\n[ \t]*EOF[ \t]*(?=\n|$)/.test(rawText)) {
                rawEl.value = buildFsBlock(activeValues.SERVICE_TYPE);
                autoResizeFsRaw();
            } else {
                const enrichedBody = fsWithFlightsheetId({ items: parsedItems.items });
                rawEl.value = withApplyToLine(rawText.replace(
                    /(<<'EOF'\n)[\s\S]*?(\n[ \t]*EOF[ \t]*)(?=\n|$)/,
                    (_full, pre, post) => `${pre}${JSON.stringify(enrichedBody, null, 2)}${post}`
                ), fsApplyToRigs);
                autoResizeFsRaw();
            }
        }
        return;
    }
    for (const [key, info] of Object.entries(FS_RAW_KEY_MAP)) {
        const match = rawText.match(new RegExp(`^${key}\\s+(?:0\\s+)?"([^"]*)"`, "m"));
        if (!match) continue;
        const el = document.getElementById(info.id);
        if (!el) continue;
        if (info.type === "checkbox") {
            el.checked = match[1] === "true";
        } else {
            el.value = match[1];
        }
    }
    const legacyPoolMatch = rawText.match(/^POOL\s+(?:0\s+)?"([^"]*)"/m);
    const legacySslEl = document.getElementById("fs-field-ssl");
    if (legacySslEl) {
        legacySslEl.checked = !!(legacyPoolMatch && legacyPoolMatch[1].startsWith("stratum+ssl://"));
    }
    const legacyTlsEl = document.getElementById("fs-field-tls");
    if (legacyTlsEl) legacyTlsEl.checked = false;
    fsSlotChecked[getCurrentFsServiceType()] = true;
    fsSyncServiceTabsUI();
}
function insertFsRawLine(text, key, value) {
    const newLine = `${key} "${value}"`;
    const idx = FS_KEY_ORDER.indexOf(key);
    for (let i = idx - 1; i >= 0; i--) {
        const priorPattern = new RegExp(`^${FS_KEY_ORDER[i]}\\s+(?:0\\s+)?".*"$`, "m");
        const match = text.match(priorPattern);
        if (match) {
            const lineEnd = text.indexOf(match[0]) + match[0].length;
            return text.slice(0, lineEnd) + "\n" + newLine + text.slice(lineEnd);
        }
    }
    const eofMatch = text.match(/^EOF$/m);
    if (eofMatch) {
        const eofIdx = text.indexOf(eofMatch[0]);
        return text.slice(0, eofIdx) + newLine + "\n" + text.slice(eofIdx);
    }
    return text.replace(/\s+$/, "") + "\n" + newLine;
}
function updateRawFromFieldChange(target) {
    if (!target || !target.id) return;
    const mapping = FS_FIELD_ID_TO_KEY[target.id];
    if (!mapping) return;
    if (target.id === "fs-field-service-type") {
        handleFsServiceSwitch(target.value);
        return;
    }
    if (target.id === "fs-field-restart" || target.id === "fs-field-enable" || target.id === "fs-field-disable") {
        if (target.checked && (target.id === "fs-field-enable" || target.id === "fs-field-disable")) {
            const otherId = target.id === "fs-field-enable" ? "fs-field-disable" : "fs-field-enable";
            const otherEl = document.getElementById(otherId);
            if (otherEl) otherEl.checked = false;
        }
        fsSyncServiceTabsUI();
        const rawEl = document.getElementById("fs-raw");
        if (rawEl) {
            rawEl.value = buildFsActivePreview();
            autoResizeFsRaw();
        }
        return;
    }
    if (target.id === "fs-field-miner" || target.id === "fs-field-custom-miner" || target.id === "fs-field-mc-miner-start-stop" || target.id === "fs-field-mc-engine") {
        fsUpdateRestartCheckboxDisabled();
    }
    if (target.id === "fs-field-miner-version") {
        const rawEl = document.getElementById("fs-raw");
        if (rawEl) {
            rawEl.value = buildFsActivePreview();
            autoResizeFsRaw();
        }
        return;
    }
    const rawEl = document.getElementById("fs-raw");
    if (!rawEl) return;
    if (rawEl.value.trim() === "") {
        syncFsRawFromFields();
        return;
    }
    if (fsDualModeActive) {
        rawEl.value = buildFsActivePreview();
        autoResizeFsRaw();
        return;
    }
    const jsonItem = parseRigGpuJsonFromRaw(rawEl.value);
    if (jsonItem) {
        const values = collectFsFieldValues();
        const newBody = buildRigGpuJsonBody(values);
        rawEl.value = rawEl.value.replace(
            /(<<'EOF'\n)[\s\S]*?(\n[ \t]*EOF[ \t]*)(?=\n|$)/,
            (_full, pre, post) => `${pre}${newBody}${post}`
        );
        autoResizeFsRaw();
        return;
    }
    const value = mapping.type === "checkbox" ? (target.checked ? "true" : "false") : target.value;
    const pattern = new RegExp(`^(${mapping.key}\\s+(?:0\\s+)?")([^"]*)(")`, "gm");
    if (!pattern.test(rawEl.value)) {
        rawEl.value = insertFsRawLine(rawEl.value, mapping.key, value);
        autoResizeFsRaw();
        return;
    }
    pattern.lastIndex = 0;
    rawEl.value = rawEl.value.replace(pattern, (_full, pre, _oldValue, post) => `${pre}${value}${post}`);
    autoResizeFsRaw();
}
function syncFsRawFromFields() {
    const serviceType = (document.getElementById("fs-field-service-type")?.value || "").trim().toLowerCase();
    const mode = serviceType === "cpu" ? "cpu" : serviceType === "aux" ? "aux" : "gpu";
    document.getElementById("fs-raw").value = buildFsBlock(mode);
    autoResizeFsRaw();
}
function autoResizeFsRaw() {
}
function wireUpFsTemplateToken(tokenId, tokenText) {
    const el = document.getElementById(tokenId);
    if (!el) return;
    el.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const active = document.activeElement;
        const isFsField = active && active.classList && active.classList.contains("fs-field-input");
        const isFsRaw = active && active.id === "fs-raw";
        if (!isFsField && !isFsRaw) return;
        const start = active.selectionStart ?? active.value.length;
        const end = active.selectionEnd ?? active.value.length;
        active.value = active.value.slice(0, start) + tokenText + active.value.slice(end);
        const caretPos = start + tokenText.length;
        active.setSelectionRange(caretPos, caretPos);
        if (isFsRaw) {
            autoResizeFsRaw();
            populateFsFieldsFromRaw(active.value);
        } else {
            updateRawFromFieldChange(active);
        }
    });
    el.addEventListener("click", (e) => {
        e.preventDefault();
        e.stopPropagation();
    });
}
function wireUpFsFieldToken(tokenId, fieldId, tokenText) {
    const el = document.getElementById(tokenId);
    if (!el) return;
    el.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const field = document.getElementById(fieldId);
        if (!field || document.activeElement !== field) return;
        const start = field.selectionStart ?? field.value.length;
        const end = field.selectionEnd ?? field.value.length;
        field.value = field.value.slice(0, start) + tokenText + field.value.slice(end);
        const caretPos = start + tokenText.length;
        field.setSelectionRange(caretPos, caretPos);
        updateRawFromFieldChange(field);
    });
    el.addEventListener("click", (e) => {
        e.preventDefault();
        e.stopPropagation();
    });
}
function wireUpFsPoolsSchemeToken(tokenId, tokenText) {
    const el = document.getElementById(tokenId);
    const ta = document.getElementById("fs-pools-textarea");
    if (!el || !ta) return;
    el.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const start = ta.selectionStart ?? ta.value.length;
        const end = ta.selectionEnd ?? ta.value.length;
        ta.value = ta.value.slice(0, start) + tokenText + ta.value.slice(end);
        const caretPos = start + tokenText.length;
        ta.focus();
        ta.setSelectionRange(caretPos, caretPos);
    });
    el.addEventListener("click", (e) => {
        e.preventDefault();
        e.stopPropagation();
    });
}
async function sendSelectedFlightsheets(ids) {
    const items = ids
        .map(id => flightsheets.find(f => f.FlightsheetId === id))
        .filter(fs => fs && (fs.Value || "").trim());
    if (items.length === 0) {
        alert("Selected flightsheets are empty");
        return;
    }
    const prepared = items.map(fs => {
        const workers = extractFsApplyToFromRaw(fs.Value);
        return {
            id: fs.Name,
            workers,
            raw: withApplyToLine(fs.Value.trim(), new Set(workers)),
        };
    });
    if (selectedRigs.size === 0 && prepared.some(p => p.workers.length === 0)) {
        alert("No workers selected - pick workers in the main list, or set 'Apply to' on each flightsheet.");
        return;
    }
    if (prepared.length > 1) {
        const names = prepared.map(p => p.id).join(", ");
        if (!confirm(`Send ${prepared.length} flightsheets?\n\n${names}`)) return;
    }
    if (prepared.length === 1 && document.getElementById("confirm-fs")?.checked) {
        document.getElementById("cmd-input").value = prepared[0].raw;
        cmdModalRigOverride = prepared[0].workers.length > 0 ? prepared[0].workers : null;
        openCmdModal();
        pendingSendLabel = `Sending flightsheet ${prepared[0].id} to {n}`;
        return;
    }
    for (const p of prepared) {
        cmdModalRigOverride = p.workers.length > 0 ? p.workers : null;
        pendingSendLabel = `Sending flightsheet ${p.id} to {n}`;
        await sendDirect(p.raw);
    }
    const status = document.getElementById("fs-status");
    if (status) status.textContent = `Sent ${prepared.length} flightsheet${prepared.length === 1 ? "" : "s"}`;
}
function fsInstallServiceCommand(slot) {
    return "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/Miner-scripts/Miner-control/install.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"Miner-scripts/Miner-control/install.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\" --service " + slot + "; rc=$?; rm -f \"$f\"; (exit $rc)";
}
function fsInstallService(slot) {
    const targets = fsApplyToRigs.size > 0 ? Array.from(fsApplyToRigs) : Array.from(selectedRigs);
    if (targets.length === 0) {
        alert("No workers selected");
        return;
    }
    const cmd = fsInstallServiceCommand(slot);
    const label = `Installing the ${slot.toUpperCase()} service on {n}`;
    cmdModalRigOverride = targets;
    if (document.getElementById("confirm-fs")?.checked) {
        document.getElementById("cmd-input").value = (fsApplyToRigs.size > 0 ? `# APPLY_TO=${targets.join(",")}\n` : "") + cmd;
        openCmdModal();
        pendingSendLabel = label;
    } else {
        pendingSendLabel = label;
        sendDirect(cmd);
    }
}
function sendItFs() {
    const checkedIds = Array.from(selectedFlightsheetIds).filter(id => flightsheets.some(f => f.FlightsheetId === id));
    if (checkedIds.length > 1 || (checkedIds.length === 1 && checkedIds[0] !== selectedFlightsheetId)) {
        sendSelectedFlightsheets(checkedIds);
        return;
    }
    if (!fsConfirmNoMiner()) return;
    const raw = fsFinalizeRawForAction().trim();
    if (!raw) {
        alert("Flightsheet is empty");
        return;
    }
    cmdModalRigOverride = fsApplyToRigs.size > 0 ? Array.from(fsApplyToRigs) : null;
    const sendLabel = `Sending flightsheet ${(flightsheets.find((f) => f.FlightsheetId === selectedFlightsheetId) || {}).Name || fsCurrentFlightsheetId || "(unsaved)"} to {n}`;
    if (document.getElementById("confirm-fs")?.checked) {
        document.getElementById("cmd-input").value = raw;
        openCmdModal();
        pendingSendLabel = sendLabel;
    } else {
        pendingSendLabel = sendLabel;
        sendDirect(raw);
    }
}
async function deleteFlightsheet() {
    if (selectedFlightsheetIds.size > 0) {
        const ids = [...selectedFlightsheetIds];
        if (!confirm(`Delete ${ids.length} flightsheet${ids.length !== 1 ? "s" : ""}?\n\n${ids.map((i) => (flightsheets.find((f) => f.FlightsheetId === i) || {}).Name || i).join(", ")}`)) {
            return;
        }
        const failed = [];
        for (const id of ids) {
            try {
                const res = await fetch(`${API}/api/flightsheets/${encodeURIComponent(id)}`, { method: "DELETE" });
                if (!res.ok) failed.push(id);
            } catch (err) {
                failed.push(id);
            }
        }
        selectedFlightsheetIds.clear();
        if (selectedFlightsheetId && ids.includes(selectedFlightsheetId)) {
            document.getElementById("fs-name").value = "";
            document.getElementById("fs-raw").value = "";
            fsCurrentFlightsheetId = "";
            selectedFlightsheetId = null;
        }
        loadFlightsheets();
        const status = document.getElementById("fs-status");
        if (status) status.textContent = `Deleted ${ids.length - failed.length} flightsheet${ids.length !== 1 ? "s" : ""}`;
        if (failed.length > 0) {
            alert(`Deleted ${ids.length - failed.length} of ${ids.length}. Failed: ${failed.join(", ")}`);
        }
        return;
    }
    if (!selectedFlightsheetId) {
        alert("No flightsheet selected");
        return;
    }
    const delFs = flightsheets.find((f) => f.FlightsheetId === selectedFlightsheetId);
    if (!confirm(`Delete flightsheet "${delFs ? delFs.Name : selectedFlightsheetId}"?`)) {
        return;
    }
    try {
        const deletedId = delFs ? delFs.Name : selectedFlightsheetId;
        const res = await fetch(
            `${API}/api/flightsheets/${encodeURIComponent(selectedFlightsheetId)}`,
            { method: "DELETE" }
        );
        if (!res.ok) throw new Error("Failed to delete");
		loadFlightsheets();
        document.getElementById("fs-name").value = "";
        document.getElementById("fs-raw").value = "";
        fsCurrentFlightsheetId = "";
        selectedFlightsheetId = null;
        const status = document.getElementById("fs-status");
        if (status) status.textContent = `Deleted "${deletedId}"`;
    } catch (err) {
        alert(err.message);
    }
}
const SCHED_CONF_PATH = "/etc/rigcontrol/rigcontrol-scheduler.json";
const SCHED_DAYS = [["mon", "Mon"], ["tue", "Tue"], ["wed", "Wed"], ["thu", "Thu"], ["fri", "Fri"], ["sat", "Sat"], ["sun", "Sun"]];
const SCHED_INSTALL_CMD = "f=$(mktemp); curl -fsSL \"https://raw.githubusercontent.com/greenfirn/RigControl-public/main/rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh\" -o \"$f\" && echo \"$(curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/SHA256SUMS | awk '$2==\"rigcontrol_agent/ubuntu/rigcontrol_scheduler.sh\" {print $1}')  $f\" | sha256sum -c - && sudo bash \"$f\"; rc=$?; rm -f \"$f\"; (exit $rc)";
let pendingSchedFetchRig = null;
let schedApplyToRigs = new Set();
let schedRowSeq = 0;
function schedParseFlightsheet(value) {
    const blocks = [];
    const re = /tee\s+\/etc\/rigcontrol\/rig-(cpu|gpu|aux)\.json[^\n]*<<\s*['"]?(\w+)['"]?[ \t]*\n([\s\S]*?)\n\2[ \t]*(?:\n|$)/g;
    let m;
    while ((m = re.exec(String(value || ""))) !== null) {
        try {
            const json = JSON.parse(m[3]);
            if (json && typeof json === "object") blocks.push({ slot: m[1], json });
        } catch (e) {}
    }
    return blocks;
}
function schedFlightsheetById(id) {
    return flightsheets.find((f) => f.FlightsheetId === id) || null;
}
function schedTargetRigs() {
    return schedApplyToRigs.size > 0 ? Array.from(schedApplyToRigs) : Array.from(selectedRigs);
}
function schedUpdateTargetCount() {
    const n = schedTargetRigs().length;
    const c = document.getElementById("sched-target-count");
    const l = document.getElementById("sched-target-label");
    if (c) c.textContent = n;
    if (l) l.textContent = n === 1 ? "worker" : "workers";
}
function schedDaysLabel(days) {
    const set = new Set(days);
    if (set.size === 7) return "Every day";
    if (set.size === 0) return "None";
    const order = SCHED_DAYS.filter(([k]) => set.has(k)).map(([k]) => k);
    if (order.join() === "mon,tue,wed,thu,fri") return "Mon - Fri";
    if (order.join() === "sat,sun") return "Sat, Sun";
    return SCHED_DAYS.filter(([k]) => set.has(k)).map(([, l]) => l).join(", ");
}
let schedFilter = { q: "", algo: "", miner: "" };
function schedFsMeta(fs) {
    const raw = fs.Value || "";
    const minerRaw = extractFsRawValue(raw, "MINER");
    return {
        algo: extractFsRawValue(raw, "ALGO"),
        pool: extractFsPoolListDisplay(raw),
        miner: (!minerRaw || minerRaw === "custom") ? (extractFsRawValue(raw, "CUSTOM_MINER") || minerRaw) : minerRaw,
    };
}
function schedFlightsheetOptions(selectedId) {
    const sorted = [...flightsheets].sort((a, b) => naturalCompare(a.Name, b.Name));
    const q = schedFilter.q.trim().toLowerCase();
    let html = `<option value="">- select flightsheet -</option>`;
    let found = false;
    sorted.forEach((fs) => {
        if (!schedParseFlightsheet(fs.Value).length) return;
        const keep = fs.FlightsheetId === selectedId;
        if (!keep) {
            const m = schedFsMeta(fs);
            if (q && !fs.Name.toLowerCase().includes(q) && !(m.pool || "").toLowerCase().includes(q)) return;
            if (schedFilter.algo && (schedFilter.algo === FS_ALGO_FILTER_NONE ? m.algo !== "" : m.algo !== schedFilter.algo)) return;
            if (schedFilter.miner && m.miner !== schedFilter.miner) return;
        }
        if (keep) found = true;
        html += `<option value="${wdEsc(fs.FlightsheetId)}"${keep ? " selected" : ""}>${wdEsc(fs.Name)}</option>`;
    });
    if (selectedId && !found) html += `<option value="${wdEsc(selectedId)}" selected>${wdEsc(selectedId)} ( not in the dashboard )</option>`;
    return html;
}
function schedRefreshFilterLists() {
    const metas = flightsheets.filter((fs) => schedParseFlightsheet(fs.Value).length).map(schedFsMeta);
    const algos = [...new Set(metas.map((m) => m.algo).filter(Boolean))].sort((a, b) => a.localeCompare(b));
    const miners = [...new Set(metas.map((m) => m.miner).filter(Boolean))].sort((a, b) => a.localeCompare(b));
    if (!algos.includes(schedFilter.algo) && schedFilter.algo !== FS_ALGO_FILTER_NONE) schedFilter.algo = "";
    if (!miners.includes(schedFilter.miner)) schedFilter.miner = "";
    const algoSel = document.getElementById("sched-algo-filter");
    const minerSel = document.getElementById("sched-miner-filter");
    if (algoSel) {
        algoSel.innerHTML = `<option value="">All algos</option><option value="${FS_ALGO_FILTER_NONE}">(no algo)</option>` + algos.map((a) => `<option value="${wdEsc(a)}">${wdEsc(a)}</option>`).join("");
        algoSel.value = schedFilter.algo;
    }
    if (minerSel) {
        minerSel.innerHTML = `<option value="">All miners</option>` + miners.map((m) => `<option value="${wdEsc(m)}">${wdEsc(m)}</option>`).join("");
        minerSel.value = schedFilter.miner;
    }
}
function schedApplyFilters() {
    document.querySelectorAll("#sched-rows .sched-row").forEach((tr) => {
        const sel = tr.querySelector(".sched-fs");
        if (sel) sel.innerHTML = schedFlightsheetOptions(sel.value);
    });
}
function schedAddRow(data) {
    const d = data || {};
    const tr = document.createElement("tr");
    tr.className = "sched-row";
    tr.dataset.id = d.id || `s${Date.now().toString(36)}${schedRowSeq++}`;
    const days = Array.isArray(d.days) ? d.days : ["mon", "tue", "wed", "thu", "fri", "sat", "sun"];
    const dayBoxes = SCHED_DAYS.map(([k, l]) => `<label class="checkbox-label"><input type="checkbox" class="sched-day" value="${k}"${days.includes(k) ? " checked" : ""}> ${l}</label>`).join("");
    tr.innerHTML =
        `<td><input type="checkbox" class="sched-on"${d.enabled === false ? "" : " checked"} title="Off: this row is kept but not run"></td>` +
        `<td><select class="sched-fs fs-field-input">${schedFlightsheetOptions(d.flightsheet_id || "")}</select></td>` +
        `<td><input type="time" class="sched-start fs-field-input" value="${wdEsc(d.start || "22:00")}"></td>` +
        `<td><input type="time" class="sched-stop fs-field-input" value="${wdEsc(d.stop || "06:00")}"></td>` +
        `<td><details class="sched-days"><summary class="sched-days-summary">${wdEsc(schedDaysLabel(days))}</summary><div class="sched-days-list">${dayBoxes}</div></details></td>` +
        `<td class="sched-slot"></td>` +
        `<td><button type="button" class="cmd-btn danger sched-del" title="Delete this row">Delete</button></td>`;
    document.getElementById("sched-rows")?.appendChild(tr);
    schedRefreshRow(tr);
    return tr;
}
function schedRowSlots(tr) {
    const fs = schedFlightsheetById(tr.querySelector(".sched-fs")?.value || "");
    return fs ? Array.from(new Set(schedParseFlightsheet(fs.Value).map((b) => b.slot))) : [];
}
function schedRefreshRow(tr) {
    const days = Array.from(tr.querySelectorAll(".sched-day:checked")).map((c) => c.value);
    const sum = tr.querySelector(".sched-days-summary");
    if (sum) sum.textContent = schedDaysLabel(days);
    const slotCell = tr.querySelector(".sched-slot");
    if (slotCell) slotCell.textContent = schedRowSlots(tr).join(" + ") || "--";
}
function schedRowData(tr) {
    return {
        el: tr,
        id: tr.dataset.id,
        enabled: !!tr.querySelector(".sched-on")?.checked,
        fsId: tr.querySelector(".sched-fs")?.value || "",
        start: tr.querySelector(".sched-start")?.value || "",
        stop: tr.querySelector(".sched-stop")?.value || "",
        days: Array.from(tr.querySelectorAll(".sched-day:checked")).map((c) => c.value),
        slots: schedRowSlots(tr),
    };
}
function schedHhmm(text) {
    const m = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(String(text || ""));
    return m ? Number(m[1]) * 60 + Number(m[2]) : null;
}
function schedIntervals(row) {
    const a = schedHhmm(row.start), b = schedHhmm(row.stop);
    if (a === null || b === null || a === b) return [];
    const week = 10080;
    const out = [];
    SCHED_DAYS.forEach(([k], i) => {
        if (!row.days.includes(k)) return;
        const s = i * 1440 + a;
        const e = a < b ? i * 1440 + b : i * 1440 + 1440 + b;
        if (e > week) { out.push([s, week]); out.push([0, e - week]); } else out.push([s, e]);
    });
    return out;
}
function schedOverlaps(rowA, rowB) {
    const ia = schedIntervals(rowA), ib = schedIntervals(rowB);
    return ia.some(([s1, e1]) => ib.some(([s2, e2]) => s1 < e2 && s2 < e1));
}
function schedFindConflicts(rows) {
    const live = rows.filter((r) => r.enabled && r.slots.length);
    const out = [];
    for (let i = 0; i < live.length; i++) {
        for (let j = i + 1; j < live.length; j++) {
            const shared = live[i].slots.filter((s) => live[j].slots.includes(s));
            if (shared.length && schedOverlaps(live[i], live[j])) out.push({ a: live[i], b: live[j], slots: shared });
        }
    }
    return out;
}
function schedCheckOverlaps() {
    const rows = Array.from(document.querySelectorAll("#sched-rows .sched-row")).map(schedRowData);
    const conflicts = schedFindConflicts(rows);
    const bad = new Set();
    conflicts.forEach((c) => { bad.add(c.a.el); bad.add(c.b.el); });
    rows.forEach((r) => r.el.classList.toggle("sched-overlap", bad.has(r.el)));
    const box = document.getElementById("sched-warning");
    if (box) {
        box.classList.toggle("hidden", conflicts.length === 0);
        box.textContent = conflicts.map((c) => `Row ${rows.indexOf(c.a) + 1} and row ${rows.indexOf(c.b) + 1} overlap in the ${c.slots.join(" + ")} slot. Change the times or days, or switch one row off.`).join("\n");
    }
    return conflicts;
}
function schedCollectValidated() {
    const rows = Array.from(document.querySelectorAll("#sched-rows .sched-row")).map(schedRowData);
    for (let i = 0; i < rows.length; i++) {
        const r = rows[i];
        const n = i + 1;
        const fs = schedFlightsheetById(r.fsId);
        if (!fs || !r.slots.length) { alert(`Row ${n}: select a flightsheet`); return null; }
        if (schedHhmm(r.start) === null || schedHhmm(r.stop) === null) { alert(`Row ${n}: set a start and a stop time`); return null; }
        if (r.start === r.stop) { alert(`Row ${n}: start and stop time are the same`); return null; }
        if (!r.days.length) { alert(`Row ${n}: select at least one day`); return null; }
    }
    const conflicts = schedCheckOverlaps();
    if (conflicts.length) { alert("Overlapping schedules can't be saved or sent, see the warning under the table."); return null; }
    return rows;
}
function schedBuildConf() {
    const rows = schedCollectValidated();
    if (rows === null) return null;
    const schedules = [];
    rows.forEach((r) => {
        const fs = schedFlightsheetById(r.fsId);
        schedParseFlightsheet(fs.Value).forEach((b) => {
            schedules.push({
                id: `${r.id}-${b.slot}`, row: r.id, enabled: r.enabled,
                flightsheet_id: fs.FlightsheetId, name: fs.Name, slot: b.slot,
                start: r.start, stop: r.stop, days: r.days, json: b.json,
            });
        });
    });
    return { enabled: true, schedules };
}
function schedBuildCommand(conf, mode) {
    const tag = "RIGCONTROL_SCHEDULER_CONF_EOF";
    let cmd =
        `sudo mkdir -p /etc/rigcontrol\n` +
        `tee ${SCHED_CONF_PATH} > /dev/null <<'${tag}'\n` +
        JSON.stringify(conf, null, 2) + "\n" + tag + "\n";
    if (mode === "start") {
        cmd += `if systemctl cat rigcontrol_scheduler.service > /dev/null 2>&1; then sudo systemctl enable --now rigcontrol_scheduler.service && echo "scheduler service enabled and running"; else echo "scheduler service is not installed on this worker, use Install service first"; fi`;
    } else {
        cmd += `if systemctl is-active --quiet rigcontrol_scheduler.service; then echo "schedule saved, the running scheduler service picks it up within seconds"; else echo "schedule saved, the scheduler service is not running ( use Save and start scheduler )"; fi`;
    }
    return cmd;
}
let schedProfiles = [];
let schedSelectedId = "";
async function schedLoadProfiles() {
    try {
        const res = await fetch(`${API}/api/schedules`);
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const data = await res.json();
        schedProfiles = (Array.isArray(data) ? data : []).sort((a, b) => naturalCompare(a.name || "", b.name || ""));
    } catch (e) {
        console.error("Failed to load schedules", e);
        schedProfiles = [];
    }
    schedRenderList();
}
function schedRenderList() {
    const list = document.getElementById("sched-list");
    if (!list) return;
    list.innerHTML = "";
    schedProfiles.forEach((p) => {
        const rows = Array.isArray(p.rows) ? p.rows : [];
        const fsName = (r) => { const f = schedFlightsheetById(r.flightsheet_id); return f ? f.Name : (r.fs_name || r.flightsheet_id || ""); };
        const slotsOf = (r) => { const f = schedFlightsheetById(r.flightsheet_id); return f ? Array.from(new Set(schedParseFlightsheet(f.Value).map((b) => b.slot))).join("+") : ""; };
        const join = (fn) => rows.map(fn).join(" | ");
        const cols = [
            p.name || "",
            (p.apply_to && p.apply_to.length) ? p.apply_to.join(", ") : "Workers",
            `${rows.filter((r) => r.enabled !== false).length}/${rows.length}`,
            join(fsName),
            join(slotsOf),
            join((r) => r.start || ""),
            join((r) => r.stop || ""),
            join((r) => schedDaysLabel(r.days || [])),
        ];
        const item = document.createElement("div");
        item.className = "fs-item" + (p.id === schedSelectedId ? " selected" : "");
        item.dataset.id = p.id;
        item.innerHTML = `<div class="fs-item-grid sched-item-grid">${cols.map((c) => `<span class="fs-item-col" title="${wdEsc(c)}">${wdEsc(c)}</span>`).join("")}</div>`;
        item.addEventListener("click", () => schedSelectProfile(p.id));
        list.appendChild(item);
    });
}
function schedSelectProfile(id) {
    const p = schedProfiles.find((x) => x.id === id);
    if (!p) return;
    schedSelectedId = id;
    const nameEl = document.getElementById("sched-name");
    if (nameEl) nameEl.value = p.name || "";
    const rigNames = new Set(Object.keys(rigsState || {}).filter((n) => n !== "rigs"));
    schedApplyToRigs = new Set((p.apply_to || []).filter((n) => rigNames.has(n)));
    schedUpdateApplyToLabel();
    const tbody = document.getElementById("sched-rows");
    if (tbody) tbody.innerHTML = "";
    (p.rows || []).forEach((r) => schedAddRow({ id: r.id, enabled: r.enabled !== false, flightsheet_id: r.flightsheet_id, start: r.start, stop: r.stop, days: r.days }));
    schedCheckOverlaps();
    schedRenderList();
    const st = document.getElementById("sched-status");
    if (st) st.textContent = `Loaded "${p.name}"`;
}
async function schedSaveProfile() {
    const name = (document.getElementById("sched-name")?.value || "").trim();
    if (!name) { alert("Enter a scheduler name"); return; }
    const rows = schedCollectValidated();
    if (rows === null) return;
    const existing = schedProfiles.find((p) => p.name === name);
    const id = existing ? existing.id : `sched-${Date.now().toString(36)}${Math.floor(Math.random() * 1000)}`;
    const body = {
        name,
        apply_to: Array.from(schedApplyToRigs),
        rows: rows.map((r) => ({ id: r.id, enabled: r.enabled, flightsheet_id: r.fsId, fs_name: (schedFlightsheetById(r.fsId) || {}).Name || "", start: r.start, stop: r.stop, days: r.days })),
    };
    const st = document.getElementById("sched-status");
    try {
        const res = await fetch(`${API}/api/schedules/${encodeURIComponent(id)}`, { method: "PUT", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        schedSelectedId = id;
        await schedLoadProfiles();
        if (st) st.textContent = `Saved "${name}"`;
    } catch (e) {
        console.error("Failed to save the schedule", e);
        alert("Failed to save the schedule");
    }
}
async function schedDeleteProfile() {
    const p = schedProfiles.find((x) => x.id === schedSelectedId);
    if (!p) { alert("Select a saved schedule in the list first"); return; }
    if (!confirm(`Delete the saved schedule "${p.name}"?\n\nThe workers are not changed.`)) return;
    try {
        const res = await fetch(`${API}/api/schedules/${encodeURIComponent(p.id)}`, { method: "DELETE" });
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        schedSelectedId = "";
        await schedLoadProfiles();
        const st = document.getElementById("sched-status");
        if (st) st.textContent = `Deleted "${p.name}"`;
    } catch (e) {
        console.error("Failed to delete the schedule", e);
        alert("Failed to delete the schedule");
    }
}
function schedClearEditor() {
    const rows = document.getElementById("sched-rows");
    if (rows) rows.innerHTML = "";
    const nameEl = document.getElementById("sched-name");
    if (nameEl) nameEl.value = "";
    schedSelectedId = "";
    schedCheckOverlaps();
    schedRenderList();
}
function schedSend(command, label) {
    const targets = schedTargetRigs();
    if (targets.length === 0) { alert("No workers selected"); return; }
    cmdModalRigOverride = targets;
    if (document.getElementById("confirm-sched")?.checked) {
        const input = document.getElementById("cmd-input");
        if (input) input.value = (schedApplyToRigs.size > 0 ? `# APPLY_TO=${targets.join(",")}\n` : "") + command;
        openCmdModal();
        pendingSendLabel = label;
    } else {
        pendingSendLabel = label;
        sendDirect(command);
    }
}
function schedSendIt() {
    const conf = schedBuildConf();
    if (conf === null) return;
    const mode = document.getElementById("sched-send-mode")?.value === "start" ? "start" : "save";
    schedSend(schedBuildCommand(conf, mode), mode === "start" ? "Sending schedule and starting the scheduler on {n}" : "Sending schedule to {n}");
}
function schedLoadFromWorker() {
    const targets = schedTargetRigs();
    const statusEl = document.getElementById("sched-status");
    if (targets.length !== 1) { if (statusEl) statusEl.textContent = "Select one worker to load its schedule"; return; }
    const rig = targets[0];
    pendingSchedFetchRig = rig;
    if (statusEl) statusEl.textContent = `Loading the schedule from ${rig}…`;
    cmdModalRigOverride = [rig];
    sendCommandToSelectedRigs(`cat ${SCHED_CONF_PATH}`, { silent: true }).catch((err) => {
        console.error("Failed to request the schedule", err);
        if (pendingSchedFetchRig === rig) pendingSchedFetchRig = null;
        if (statusEl) statusEl.textContent = "";
        alert(`Failed to load the schedule from ${rig}`);
    });
}
function schedHandleFetchResult(r) {
    const statusEl = document.getElementById("sched-status");
    let conf = null;
    if (r.returncode === 0 && r.stdout && r.stdout.trim()) {
        try { conf = JSON.parse(stripAnsi(r.stdout).replace(/^\[RAW EXECUTION\]\r?\n/, "")); } catch (e) { conf = null; }
    }
    if (!conf || !Array.isArray(conf.schedules)) {
        if (statusEl) statusEl.textContent = `No schedule found on ${r.rig}`;
        return;
    }
    const tbody = document.getElementById("sched-rows");
    if (tbody) tbody.innerHTML = "";
    const seen = new Map();
    conf.schedules.forEach((s) => {
        const key = s.row || s.id;
        if (seen.has(key)) return;
        seen.set(key, true);
        schedAddRow({ id: key, enabled: s.enabled !== false, flightsheet_id: s.flightsheet_id, start: s.start, stop: s.stop, days: s.days });
    });
    schedCheckOverlaps();
    if (statusEl) statusEl.textContent = `Loaded the schedule from ${r.rig}`;
}
function schedTick() {
    const el = document.getElementById("sched-worker-time");
    if (el) el.textContent = "Times are the worker's local time";
}
function openSchedulerModal() {
    closeCmdModal();
    switchViewTab("scheduler");
    loadFlightsheets().then(() => {
        schedLoadProfiles();
        schedRefreshFilterLists();
        schedApplyFilters();
        document.querySelectorAll("#sched-rows .sched-row").forEach((tr) => schedRefreshRow(tr));
        schedCheckOverlaps();
    });
    schedTick();
    schedUpdateTargetCount();
    const status = document.getElementById("sched-status");
    if (status) status.textContent = "";
}
function schedPopulateApplyToList() {
    const container = document.getElementById("sched-apply-to-workers");
    if (!container) return;
    container.innerHTML = "";
    Object.keys(rigsState || {}).filter((n) => n !== "rigs").sort().forEach((name) => {
        const row = document.createElement("label");
        row.className = "fs-apply-to-worker-row";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = schedApplyToRigs.has(name);
        cb.addEventListener("change", () => {
            if (cb.checked) schedApplyToRigs.add(name); else schedApplyToRigs.delete(name);
            schedUpdateApplyToLabel();
        });
        const span = document.createElement("span");
        span.textContent = name;
        row.appendChild(cb);
        row.appendChild(span);
        container.appendChild(row);
    });
}
function schedUpdateApplyToLabel() {
    const btn = document.getElementById("btn-sched-apply-to-toggle");
    if (btn) btn.textContent = schedApplyToRigs.size === 0 ? "Workers" : schedApplyToRigs.size === 1 ? Array.from(schedApplyToRigs)[0] : `${schedApplyToRigs.size} workers`;
    document.getElementById("sched-apply-to-workers-option")?.classList.toggle("fs-apply-to-active", schedApplyToRigs.size === 0);
    schedUpdateTargetCount();
}
function schedCloseApplyTo() {
    document.getElementById("sched-apply-to-list")?.classList.add("hidden");
}
function initScheduler() {
    const rows = document.getElementById("sched-rows");
    if (!rows || rows.dataset.wired) return;
    rows.dataset.wired = "1";
    const onEdit = (e) => {
        const tr = e.target.closest && e.target.closest(".sched-row");
        if (tr) schedRefreshRow(tr);
        schedCheckOverlaps();
    };
    rows.addEventListener("change", onEdit);
    rows.addEventListener("input", onEdit);
    rows.addEventListener("click", (e) => {
        const del = e.target.closest && e.target.closest(".sched-del");
        if (del) { del.closest(".sched-row")?.remove(); schedCheckOverlaps(); }
    });
    document.addEventListener("click", (e) => {
        document.querySelectorAll(".sched-days[open]").forEach((d) => { if (!d.contains(e.target)) d.removeAttribute("open"); });
        const wrap = document.getElementById("sched-apply-to-wrap");
        if (wrap && !wrap.contains(e.target)) schedCloseApplyTo();
    });
    document.getElementById("sched-fs-search")?.addEventListener("input", (e) => { schedFilter.q = e.target.value; schedApplyFilters(); });
    document.getElementById("sched-algo-filter")?.addEventListener("change", (e) => { schedFilter.algo = e.target.value; schedApplyFilters(); });
    document.getElementById("sched-miner-filter")?.addEventListener("change", (e) => { schedFilter.miner = e.target.value; schedApplyFilters(); });
    document.getElementById("btn-sched-add-row")?.addEventListener("click", () => { schedAddRow(); schedCheckOverlaps(); });
    document.getElementById("btn-sched-clear")?.addEventListener("click", schedClearEditor);
    document.getElementById("btn-sched-save")?.addEventListener("click", schedSaveProfile);
    document.getElementById("btn-sched-delete")?.addEventListener("click", schedDeleteProfile);
    document.getElementById("btn-sched-load")?.addEventListener("click", schedLoadFromWorker);
    document.getElementById("btn-sched-send-it")?.addEventListener("click", schedSendIt);
    document.getElementById("btn-sched-install")?.addEventListener("click", () => schedSend(SCHED_INSTALL_CMD, "Installing the scheduler service on {n}"));
    document.getElementById("btn-sched-apply-to-toggle")?.addEventListener("click", (e) => {
        e.stopPropagation();
        const list = document.getElementById("sched-apply-to-list");
        if (!list) return;
        if (list.classList.contains("hidden")) {
            schedPopulateApplyToList();
            list.classList.remove("hidden");
            positionApplyToDropdown("btn-sched-apply-to-toggle", "sched-apply-to-list");
        } else list.classList.add("hidden");
    });
    document.getElementById("sched-apply-to-workers-option")?.addEventListener("click", () => { schedApplyToRigs.clear(); schedUpdateApplyToLabel(); schedCloseApplyTo(); });
    document.getElementById("sched-apply-to-select-all-btn")?.addEventListener("click", () => {
        schedApplyToRigs = new Set(Object.keys(rigsState || {}).filter((n) => n !== "rigs"));
        schedUpdateApplyToLabel();
        schedPopulateApplyToList();
    });
    document.getElementById("sched-apply-to-clear-btn")?.addEventListener("click", () => { schedApplyToRigs.clear(); schedUpdateApplyToLabel(); schedPopulateApplyToList(); });
}
function openFlightsheetsModal() {
    closeCmdModal();
    switchViewTab("flightsheets");
    loadFlightsheets();
    loadWallets();
    const fsCount = selectedRigs.size;
    const fsCountEl = document.getElementById("fs-target-count");
    const fsLabelEl = document.getElementById("fs-target-label");
    if (fsCountEl) fsCountEl.textContent = fsCount;
    if (fsLabelEl) fsLabelEl.textContent = fsCount === 1 ? "worker" : "workers";
    const status = document.getElementById("fs-status");
    if (status) status.textContent = "";
}
let fsWalletSaveContext = null;
function openFsWalletSaveDialog() {
    const address = (document.getElementById("fs-field-wallet")?.value || "").trim();
    if (!address) {
        alert("WALLET field is empty - nothing to save.");
        return;
    }
    const coin = (document.getElementById("fs-field-algo")?.value || "").trim();
    const poolEl = document.getElementById("fs-field-pool");
    const primarySource = fsExtraPoolUrls.length > 0 ? fsPrimaryPoolUrl : (poolEl?.value || "");
    const pools = [bareFsPoolUrl(primarySource), ...fsExtraPoolUrls.map((u) => bareFsPoolUrl(u))]
        .filter((p) => (p || "").trim() !== "");
    fsWalletSaveContext = { address, coin, pools };
    const input = document.getElementById("fs-wallet-save-name-input");
    if (input) input.value = "";
    document.getElementById("fs-wallet-save-modal")?.classList.remove("hidden");
    input?.focus();
}
function closeFsWalletSaveDialog() {
    document.getElementById("fs-wallet-save-modal")?.classList.add("hidden");
    fsWalletSaveContext = null;
}
async function confirmFsWalletSave() {
    const context = fsWalletSaveContext;
    if (!context) {
        closeFsWalletSaveDialog();
        return;
    }
    const rawName = (document.getElementById("fs-wallet-save-name-input")?.value || "").trim();
    if (!rawName) {
        alert("Wallet name is required.");
        return;
    }
    const existingWallet = walletFindByNameCoin(rawName, context.coin);
    const walletId = existingWallet ? existingWallet.WalletId : walletNewId(rawName);
    let finalPools = context.pools;
    if (existingWallet) {
        const existingPools = Array.isArray(existingWallet.Pools) ? existingWallet.Pools : [];
        const existingBare = new Set(existingPools.map((p) => bareFsPoolUrl(p || "")).filter(Boolean));
        const hasNewPool = context.pools.some((p) => {
            const bare = bareFsPoolUrl(p || "");
            return bare && !existingBare.has(bare);
        });
        if (hasNewPool) {
            const merge = confirm(`A wallet named "${rawName}" already exists. Merge its saved pools with these and save?`);
            if (!merge) return;
        } else {
            const overwrite = confirm("Wallet and pool already exist in wallets. Overwrite? This will overwrite the existing pool list.");
            if (!overwrite) return;
        }
        const seen = new Set();
        finalPools = [...existingPools, ...context.pools].filter((p) => {
            const bare = bareFsPoolUrl(p || "");
            if (!bare || seen.has(bare)) return false;
            seen.add(bare);
            return true;
        });
    }
    const entries = [
        { key: "COIN", gpu: 0, value: context.coin },
        { key: "ADDRESS", gpu: 0, value: context.address },
        { key: "NOTES", gpu: 0, value: existingWallet ? (existingWallet.Notes || "") : "" },
        { key: "NAME", gpu: 0, value: rawName },
    ];
    finalPools.forEach((pool, idx) => {
        entries.push({ key: "POOL", gpu: idx, value: pool });
    });
    try {
        await saveWallet(walletId, entries);
        loadWallets();
        closeFsWalletSaveDialog();
    } catch (err) {
        alert(`Error saving wallet: ${err.message}`);
    }
}
function goToAddWalletForAlgo(algo, pools) {
    openWalletsModal();
    document
        .querySelectorAll("#wallet-list .fs-item.selected")
        .forEach(e => e.classList.remove("selected"));
    selectedWalletId = null;
    const nameEl = document.getElementById("wallet-name");
    if (nameEl) nameEl.value = "";
    const coinEl = document.getElementById("wallet-field-coin");
    if (coinEl) coinEl.value = algo || "";
    const addressEl = document.getElementById("wallet-field-address");
    if (addressEl) addressEl.value = "";
    const notesEl = document.getElementById("wallet-field-notes");
    if (notesEl) notesEl.value = "";
    linkifyWalletNotesOverlay();
    setWalletPoolsSelect(pools || []);
    nameEl?.focus();
}
function createClearSelectionItem(itemClass, box, onClear) {
    const item = document.createElement("div");
    item.className = `${itemClass} fs-suggestion-clear-item`;
    item.textContent = "-clear selection-";
    item.addEventListener("mousedown", (e) => {
        e.preventDefault();
        box.classList.add("hidden");
        box.innerHTML = "";
        onClear();
    });
    return item;
}
function walletCoinList(w) {
    return String((w && w.Coin) || "").split(",").map(c => c.trim()).filter(Boolean);
}
function walletHasAlgo(w, algoLower) {
    return walletCoinList(w).some(c => c.toLowerCase() === algoLower);
}
function walletAllCoins() {
    return [...new Set(wallets.flatMap(walletCoinList))].sort((a, b) => a.localeCompare(b));
}
function renderFsWalletSuggestions(query) {
    const box = document.getElementById("fs-wallet-suggestions");
    if (!box) return;
    const algoRaw = (document.getElementById("fs-field-algo")?.value || "").trim();
    const algo = algoRaw.toLowerCase();
    const pool = algo ? wallets.filter(w => walletHasAlgo(w, algo)) : wallets;
    const q = (query || "").trim().toLowerCase();
    const matches = (algo && q)
        ? pool.filter(w =>
              w.Name.toLowerCase().includes(q) || (w.Coin || "").toLowerCase().includes(q)
          )
        : pool;
    box.innerHTML = "";
    box.appendChild(createClearSelectionItem("fs-wallet-suggestion-item", box, () => {
        const walletInput = document.getElementById("fs-field-wallet");
        if (walletInput) {
            walletInput.value = "";
            updateRawFromFieldChange(walletInput);
        }
    }));
    matches.slice(0, FS_WALLET_SUGGESTIONS_MAX).forEach(w => {
        const item = document.createElement("div");
        item.className = "fs-wallet-suggestion-item";
        item.textContent = w.Name;
        item.addEventListener("mousedown", (e) => {
            e.preventDefault();
            const walletInput = document.getElementById("fs-field-wallet");
            walletInput.value = w.Address || "";
            box.classList.add("hidden");
            box.innerHTML = "";
            updateRawFromFieldChange(walletInput);
        });
        box.appendChild(item);
    });
    const addItem = document.createElement("div");
    addItem.className = "fs-wallet-suggestion-item fs-wallet-suggestion-add";
    addItem.textContent = algoRaw ? `+ Add wallet for ${algoRaw}` : "+ Add new wallet";
    addItem.addEventListener("mousedown", (e) => {
        e.preventDefault();
        box.classList.add("hidden");
        box.innerHTML = "";
        const poolEl = document.getElementById("fs-field-pool");
        const primarySource = fsExtraPoolUrls.length > 0 ? fsPrimaryPoolUrl : (poolEl?.value || "");
        const pools = [bareFsPoolUrl(primarySource), ...fsExtraPoolUrls.map((u) => bareFsPoolUrl(u))]
            .filter(p => (p || "").trim() !== "");
        goToAddWalletForAlgo(algoRaw, pools);
    });
    box.appendChild(addItem);
    box.classList.remove("hidden");
}
function renderFsSimpleSuggestions(list, boxId, itemClass, inputId, query) {
    const box = document.getElementById(boxId);
    if (!box) return;
    const q = (query || "").trim().toLowerCase();
    const matches = q ? list.filter(v => v.toLowerCase().includes(q)) : list;
    box.innerHTML = "";
    box.appendChild(createClearSelectionItem(itemClass, box, () => {
        const input = document.getElementById(inputId);
        if (input) {
            input.value = "";
            updateRawFromFieldChange(input);
        }
    }));
    matches.forEach(v => {
        const item = document.createElement("div");
        item.className = itemClass;
        item.textContent = v;
        item.addEventListener("mousedown", (e) => {
            e.preventDefault();
            const input = document.getElementById(inputId);
            input.value = v;
            box.classList.add("hidden");
            box.innerHTML = "";
            if (inputId === "fs-field-miner") fsClearCustomFieldsForTemplateMiner();
            updateRawFromFieldChange(input);
        });
        box.appendChild(item);
    });
    box.classList.remove("hidden");
}
function renderFsMinerSuggestions(query) {
    const have = new Set([...FS_MINER_LIST, ...FS_KNOWN_MINER_NAMES, ...Object.keys(FS_MINER_NAME_CANONICAL)].map((n) => n.toLowerCase()));
    const added = Object.keys(TEMPLATES_CONFIG.known_miners || {}).filter((n) => !have.has(n.toLowerCase()));
    renderFsSimpleSuggestions([...FS_MINER_LIST, ...added], "fs-miner-suggestions", "fs-miner-suggestion-item", "fs-field-miner", "");
}
function renderFsAlgoSuggestions(query) {
    const coins = walletAllCoins();
    renderFsSimpleSuggestions(coins, "fs-algo-suggestions", "fs-algo-suggestion-item", "fs-field-algo", query);
}
function renderFsPassSuggestions(query) {
    renderFsSimpleSuggestions(FS_PASS_LIST, "fs-pass-suggestions", "fs-pass-suggestion-item", "fs-field-pass", query);
}
function renderFsPoolSuggestions(query) {
    const box = document.getElementById("fs-pool-suggestions");
    if (!box) return;
    const algoRaw = (document.getElementById("fs-field-algo")?.value || "").trim();
    const algo = algoRaw.toLowerCase();
    const walletsForPools = algo
        ? wallets.filter(w => walletHasAlgo(w, algo))
        : wallets;
    const pools = walletsForPools.flatMap(w => w.Pools || []);
    const uniquePools = [...new Set(pools)];
    if (uniquePools.length === 0) {
        showFsPoolHint(box, algo ? `No pools saved for "${algoRaw}" yet` : "No pools saved yet");
        return;
    }
    renderFsSimpleSuggestions(uniquePools, "fs-pool-suggestions", "fs-pool-suggestion-item", "fs-field-pool", query);
}
function showFsPoolHint(box, text) {
    box.innerHTML = "";
    box.appendChild(createClearSelectionItem("fs-pool-suggestion-item", box, () => {
        const input = document.getElementById("fs-field-pool");
        if (input) {
            input.value = "";
            updateRawFromFieldChange(input);
        }
    }));
    const hint = document.createElement("div");
    hint.className = "fs-pool-suggestion-hint";
    hint.textContent = text;
    box.appendChild(hint);
    box.classList.remove("hidden");
}
function getOverclockName() {
    const el = document.getElementById("oc-name");
    if (!el) return "";
    return el.value
        .trim()
        .toLowerCase()
        .replace(/\s+/g, "-")
        .replace(/[^a-z0-9\-]/g, "");
}
let ocCurrentOverclockingId = "";
function ocExtractOverclockingId(raw) {
    const m = String(raw || "").match(/^[ \t]*#[ \t]*overclockingID[ \t]*[=:][ \t]*(\S+)/m);
    return m ? m[1] : "";
}
function ocWithOverclockingId(raw, id) {
    let text = String(raw || "").replace(/^[ \t]*#[ \t]*overclockingID[ \t]*[=:].*\n?/gm, "");
    if (!id) return text;
    const line = `# overclockingID=${id}\n`;
    let m = text.match(/^#!\/bin\/bash[ \t]*\n/m);
    if (!m) m = text.match(/<<'EOF'\n/);
    if (!m) return line + text;
    const at = m.index + m[0].length;
    return text.slice(0, at) + line + text.slice(at);
}
function ocGenerateOverclockingId(name, takenIds) {
    const base = (name || "").trim() || "overclock";
    let id = "";
    for (let i = 0; i < 50; i++) {
        id = `${base}-${Math.floor(100000 + Math.random() * 900000)}`;
        if (!takenIds.has(id)) break;
    }
    return id;
}
let ocSaveAsNewFlag = false;
function ocEnsureOverclockingIdForSave(name) {
    const overwriteId = ocSaveAsNewFlag ? null : selectedOverclockId;
    const otherIds = new Set();
    for (const o of overclocks) {
        otherIds.add(o.OverclockId);
        if (o.OverclockId === overwriteId) continue;
        const id = ocExtractOverclockingId(o.Value);
        if (id) otherIds.add(id);
    }
    if (overwriteId) otherIds.delete(overwriteId);
    const keep = !ocSaveAsNewFlag && ocCurrentOverclockingId && !otherIds.has(ocCurrentOverclockingId);
    if (!keep) ocCurrentOverclockingId = idsNewId(name, otherIds);
    return ocCurrentOverclockingId;
}
function collectOverclockEntries() {
    const rawEl = document.getElementById("oc-raw");
    const ocName = getOverclockName();
    if (ocName && rawEl.value.trim()) {
        ocEnsureOverclockingIdForSave(ocName);
        rawEl.value = ocWithOverclockingId(rawEl.value, ocCurrentOverclockingId);
    }
    const cmd = rawEl.value.trim();
    if (!cmd) {
        alert("Cannot save empty overclock! Please enter a command in the overclock editor.");
        throw new Error("Empty command");
    }
    console.log("Saving overclock with command length:", cmd.length);
    return [
        { key: "RAW_COMMAND", gpu: 0, value: cmd }
    ];
}
let ocApplyToRigs = new Set();
function isOcApplyToDropdownOpen() {
    const list = document.getElementById("oc-apply-to-list");
    return !!list && !list.classList.contains("hidden");
}
function openOcApplyToDropdown() {
    populateOcApplyToWorkerList();
    document.getElementById("oc-apply-to-list")?.classList.remove("hidden");
    positionApplyToDropdown("btn-oc-apply-to-toggle", "oc-apply-to-list");
}
function closeOcApplyToDropdown() {
    document.getElementById("oc-apply-to-list")?.classList.add("hidden");
}
function toggleOcApplyToDropdown() {
    if (isOcApplyToDropdownOpen()) {
        closeOcApplyToDropdown();
    } else {
        openOcApplyToDropdown();
    }
}
function updateOcApplyToToggleLabel() {
    const btn = document.getElementById("btn-oc-apply-to-toggle");
    if (!btn) return;
    if (ocApplyToRigs.size === 0) {
        btn.textContent = "Workers";
    } else if (ocApplyToRigs.size === 1) {
        btn.textContent = Array.from(ocApplyToRigs)[0];
    } else {
        btn.textContent = `${ocApplyToRigs.size} workers`;
    }
}
function updateOcApplyToWorkersOptionCheckedState() {
    const opt = document.getElementById("oc-apply-to-workers-option");
    if (opt) opt.classList.toggle("fs-apply-to-active", ocApplyToRigs.size === 0);
}
function populateOcApplyToWorkerList() {
    const container = document.getElementById("oc-apply-to-workers");
    if (!container) return;
    container.innerHTML = "";
    const rigNames = Object.keys(rigsState || {})
        .filter(name => name !== "rigs")
        .sort();
    rigNames.forEach((name) => {
        const row = document.createElement("label");
        row.className = "fs-apply-to-worker-row";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = ocApplyToRigs.has(name);
        cb.addEventListener("change", () => {
            if (cb.checked) {
                ocApplyToRigs.add(name);
            } else {
                ocApplyToRigs.delete(name);
            }
            updateOcApplyToToggleLabel();
            updateOcApplyToWorkersOptionCheckedState();
            syncOcRawAfterApplyToChange();
        });
        const span = document.createElement("span");
        span.textContent = name;
        row.appendChild(cb);
        row.appendChild(span);
        container.appendChild(row);
    });
    updateOcApplyToWorkersOptionCheckedState();
}
function setOcApplyToRigs(names) {
    const rigNames = new Set(Object.keys(rigsState || {}).filter(name => name !== "rigs"));
    ocApplyToRigs = new Set((Array.isArray(names) ? names : []).filter(name => rigNames.has(name)));
    updateOcApplyToToggleLabel();
    if (isOcApplyToDropdownOpen()) populateOcApplyToWorkerList();
}
function clearOcApplyToSelection() {
    ocApplyToRigs.clear();
    updateOcApplyToToggleLabel();
    populateOcApplyToWorkerList();
    syncOcRawAfterApplyToChange();
}
function selectAllOcApplyTo() {
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs");
    ocApplyToRigs = new Set(rigNames);
    updateOcApplyToToggleLabel();
    populateOcApplyToWorkerList();
    syncOcRawAfterApplyToChange();
}
function getOcApplyToFromScript(scriptText) {
    const m = (scriptText || "").match(/^# APPLY_TO=(.*)$/m);
    if (!m) return [];
    return m[1].split(",").map(s => s.trim()).filter(Boolean);
}
function syncOcRawAfterApplyToChange() {
    const rawEl = document.getElementById("oc-raw");
    if (!rawEl) return;
    let text = rawEl.value.replace(/^# APPLY_TO=.*\n?/m, "");
    if (ocApplyToRigs.size > 0) {
        text = `# APPLY_TO=${Array.from(ocApplyToRigs).join(",")}\n${text}`;
    }
    rawEl.value = text;
    autoResizeOcRaw();
}
async function loadOverclocks() {
    const res = await fetch(`${API}/api/overclocks`);
    if (!res.ok) {
        alert("Failed to load overclocks");
        return;
    }
    overclocks = idsSplitNames(await res.json(), "OverclockId");
    renderOverclocks();
}
function renderOverclocks() {
    const list = document.getElementById("oc-list");
    if (!list) return;
    list.innerHTML = "";
    const sortedOverclocks = [...overclocks].sort((a, b) => {
        return naturalCompare(a.Name, b.Name);
    });
    for (const oc of sortedOverclocks) {
        const row = document.createElement("div");
        row.className = "fs-item";
        const algoSummary = getOcScriptAlgoSummary(oc.Value || "");
        const applyAlgo = getOcApplyInvokeAlgoFromScript(oc.Value || "");
        const applyToWorkers = getOcApplyToFromScript(oc.Value || "");
        const applyToDisplay = applyToWorkers.length > 0 ? applyToWorkers.join(", ") : "Workers";
        row.innerHTML = `
            <input type="checkbox" class="rig-select-checkbox oc-select-checkbox" title="Select overclock profile">
            <div class="fs-item-grid">
                <span class="fs-item-col fs-item-col-name">${escapeHtml(oc.Name)}</span>
                <span class="fs-item-col fs-item-col-applyto" title="${escapeHtml(applyToDisplay)}">${escapeHtml(applyToDisplay)}</span>
                <span class="fs-item-col">${escapeHtml(applyAlgo || "--")}</span>
                <span class="fs-item-col">${escapeHtml(algoSummary)}</span>
            </div>
        `;
        row.dataset.id = oc.OverclockId;
        row.dataset.name = oc.Name;
        row.dataset.value = oc.Value || "";
        row.dataset.applyAlgo = applyAlgo || "";
        if (oc.OverclockId === selectedOverclockId) {
            row.classList.add("selected");
        }
        const checkbox = row.querySelector(".oc-select-checkbox");
        checkbox.checked = selectedOverclockIds.has(oc.OverclockId);
        checkbox.addEventListener("click", (ev) => {
            ev.stopPropagation();
            if (checkbox.checked) {
                selectedOverclockIds.add(oc.OverclockId);
            } else {
                selectedOverclockIds.delete(oc.OverclockId);
            }
            syncOcSelectAllCheckbox();
        });
        row.addEventListener("click", () => {
            document
                .querySelectorAll("#oc-list .fs-item.selected")
                .forEach(e => e.classList.remove("selected"));
            row.classList.add("selected");
            selectedOverclockId = oc.OverclockId;
            setOcApplyToRigs(getOcApplyToFromScript(oc.Value || ""));
            document.getElementById("oc-name").value = oc.Name;
            ocCurrentOverclockingId = ocExtractOverclockingId(oc.Value || "");
            document.getElementById("oc-raw").value = oc.Value || "";
            loadOcRowsFromScript(oc.Value || "");
            autoResizeOcRaw();
            const status = document.getElementById("oc-status");
            if (status) status.textContent = `Loaded "${oc.Name}"`;
        });
        list.appendChild(row);
    }
    populateOcApplyAlgoFilter();
    filterOverclockList();
    syncOcSelectAllCheckbox();
    autoSizeOcListColumns();
}
function autoSizeOcListColumns() {
    const header = document.querySelector("#oc-modal .oc-list-header .fs-item-grid");
    if (!header) return;
    const rowGrids = document.querySelectorAll("#oc-list .fs-item .fs-item-grid");
    const headerNameEl = header.children[0];
    const headerApplyToEl = header.children[1];
    const headerApplyAlgoEl = header.children[2];
    const headerAlgoEl = header.children[3];
    const headerFont = headerNameEl ? fsListColumnFont(headerNameEl) : null;
    const sampleRowNameEl = rowGrids.length > 0 ? rowGrids[0].children[0] : null;
    const rowFont = sampleRowNameEl ? fsListColumnFont(sampleRowNameEl) : headerFont;
    const titleNamePx = headerNameEl && headerFont ? Math.ceil(fsListHeaderTextWidth(headerNameEl, headerFont)) : 0;
    const titleApplyToPx = headerApplyToEl && headerFont ? Math.ceil(fsListHeaderTextWidth(headerApplyToEl, headerFont)) : 0;
    const titleApplyAlgoPx = headerApplyAlgoEl && headerFont ? Math.ceil(fsListHeaderTextWidth(headerApplyAlgoEl, headerFont)) : 0;
    const titleAlgoPx = headerAlgoEl && headerFont ? Math.ceil(fsListHeaderTextWidth(headerAlgoEl, headerFont)) : 0;
    let nameWidth = titleNamePx;
    let applyToWidth = titleApplyToPx;
    let applyAlgoWidth = titleApplyAlgoPx;
    if (rowFont) {
        rowGrids.forEach((grid) => {
            if (grid.children[0]) nameWidth = Math.max(nameWidth, measureFsListTextWidth(grid.children[0].textContent, rowFont));
            if (grid.children[1]) applyToWidth = Math.max(applyToWidth, measureFsListTextWidth(grid.children[1].textContent, rowFont));
            if (grid.children[2]) applyAlgoWidth = Math.max(applyAlgoWidth, measureFsListTextWidth(grid.children[2].textContent, rowFont));
        });
    }
    const namePx = Math.ceil(nameWidth) + FS_LIST_AUTOSIZE_PADDING_PX;
    const applyToPx = Math.min(FS_LIST_APPLYTO_MAX_PX, Math.ceil(applyToWidth) + FS_LIST_AUTOSIZE_PADDING_PX);
    const applyAlgoPx = Math.ceil(applyAlgoWidth) + FS_LIST_AUTOSIZE_PADDING_PX;
    const algoMinPx = titleAlgoPx + FS_LIST_AUTOSIZE_PADDING_PX;
    const template = `${namePx}px ${applyToPx}px ${applyAlgoPx}px minmax(${algoMinPx}px, 1fr)`;
    header.style.gridTemplateColumns = template;
    rowGrids.forEach((grid) => {
        grid.style.gridTemplateColumns = template;
    });
}
function syncOcSelectAllCheckbox() {
    const headerCb = document.getElementById("oc-select-all-checkbox");
    if (!headerCb) return;
    const visible = Array.from(document.querySelectorAll("#oc-list .fs-item"))
        .filter(item => item.style.display !== "none");
    const anySelected = visible.some(item => selectedOverclockIds.has(item.dataset.id));
    const allSelected = visible.length > 0 && visible.every(item => selectedOverclockIds.has(item.dataset.id));
    headerCb.checked = allSelected;
    headerCb.indeterminate = !allSelected && anySelected;
}
function toggleSelectAllOverclocks() {
    const visible = Array.from(document.querySelectorAll("#oc-list .fs-item"))
        .filter(item => item.style.display !== "none");
    if (visible.length === 0) return;
    const allSelected = visible.every(item => selectedOverclockIds.has(item.dataset.id));
    visible.forEach(item => {
        if (allSelected) {
            selectedOverclockIds.delete(item.dataset.id);
        } else {
            selectedOverclockIds.add(item.dataset.id);
        }
        const cb = item.querySelector(".oc-select-checkbox");
        if (cb) cb.checked = !allSelected;
    });
    syncOcSelectAllCheckbox();
}
function populateOcApplyAlgoFilter() {
    const select = document.getElementById("oc-algo-filter");
    if (!select) return;
    const previousValue = select.value;
    const algos = [...new Set(
        Array.from(document.querySelectorAll("#oc-list .fs-item"))
            .map((item) => item.dataset.applyAlgo || "")
            .filter((a) => a !== "")
    )].sort((a, b) => a.localeCompare(b));
    select.innerHTML = "";
    const allOption = document.createElement("option");
    allOption.value = "";
    allOption.textContent = "All algos";
    select.appendChild(allOption);
    for (const algo of algos) {
        const option = document.createElement("option");
        option.value = algo;
        option.textContent = algo;
        select.appendChild(option);
    }
    select.value = algos.includes(previousValue) ? previousValue : "";
}
function filterOverclockList() {
    const query = (document.getElementById("oc-search")?.value || "").trim().toLowerCase();
    const algoFilter = document.getElementById("oc-algo-filter")?.value || "";
    document.querySelectorAll("#oc-list .fs-item").forEach(item => {
        const matchesQuery = !query || item.textContent.toLowerCase().includes(query);
        const matchesAlgo = !algoFilter || item.dataset.applyAlgo === algoFilter;
        item.style.display = (matchesQuery && matchesAlgo) ? "" : "none";
    });
    syncOcSelectAllCheckbox();
}
async function saveOverclock(overclockId, entries) {
    if (!overclockId) {
        throw new Error("Overclock name is required");
    }
    if (!Array.isArray(entries) || entries.length === 0) {
        throw new Error("Overclock has no entries to save");
    }
    const res = await fetch(
        `${API}/api/overclocks/${encodeURIComponent(overclockId)}`,
        {
            method: "PUT",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ entries })
        }
    );
    if (!res.ok) {
        const errorData = await res.json().catch(() => ({}));
        const errorMsg = errorData.detail || errorData.message || "Failed to save overclock";
        throw new Error(errorMsg);
    }
    return await res.json();
}
async function saveOverclockFromDialog(asNew) {
    const name = getOverclockName();
    if (!name) {
        alert("Overclock name is required");
        return;
    }
    try {
        const selectedOc = (asNew !== true && selectedOverclockId) ? overclocks.find((o) => o.OverclockId === selectedOverclockId) : null;
        const existing = selectedOc && (selectedOc.Name || "").trim() === name.trim() ? selectedOc : null;
        ocSaveAsNewFlag = asNew === true || !existing;
        let entries;
        try {
            entries = collectOverclockEntries();
        } finally {
            ocSaveAsNewFlag = false;
        }
        const dbId = existing ? existing.OverclockId : ocCurrentOverclockingId;
        entries.push({ key: "NAME", gpu: 0, value: name });
        await saveOverclock(dbId, entries);
        selectedOverclockId = dbId;
        await loadOverclocks();
        const status = document.getElementById("oc-status");
        if (status) status.textContent = (selectedOc && !existing) ? `Saved "${name}" as a new overclock ( the name changed, "${selectedOc.Name}" is unchanged )` : `Saved "${name}"`;
    } catch (err) {
        alert(`Error saving overclock: ${err.message}`);
    }
}
function classifyOcFanValue(raw) {
    const v = (raw || "").trim();
    if (/^-?\d+(\.\d+)?$/.test(v)) return { type: "percent", value: v };
    if (/^\d+:\d+(\s*,\s*\d+:\d+)*$/.test(v)) return { type: "curve", value: v.replace(/\s+/g, "") };
    return { type: "none", value: "" };
}
function fillPlaceholders(template, values) {
    let result = template;
    for (const [key, value] of Object.entries(values)) {
        result = result.split(`%${key}%`).join(value === undefined || value === null ? "" : String(value));
    }
    return result;
}
function autoResizeOcRaw() {
}
let ocRowIdCounter = 0;
function renderOcAlgoSuggestions(inputEl) {
    const box = inputEl.parentElement.querySelector(".wdconfig-algo-suggestions");
    if (!box) return;
    const prevScrollTop = box.scrollTop;
    const rect = inputEl.getBoundingClientRect();
    box.style.left = `${rect.left}px`;
    box.style.top = `${rect.bottom + 4}px`;
    box.style.width = `${rect.width}px`;
    const parts = inputEl.value.split(",");
    const selected = new Set(parts.map(p => p.trim().toLowerCase()).filter(Boolean));
    const current = inputEl.dataset.clearAlgoFilter
        ? ""
        : (parts[parts.length - 1] || "").trim().toLowerCase();
    const matches = current
        ? wdAlgoSuggestionsList.filter(name => name.toLowerCase().includes(current))
        : wdAlgoSuggestionsList;
    box.innerHTML = "";
    box.appendChild(createClearSelectionItem("wdconfig-algo-suggestion-item", box, () => {
        inputEl.value = "";
        inputEl.dataset.suppressSuggestions = "1";
        inputEl.dispatchEvent(new Event("input", { bubbles: true }));
        delete inputEl.dataset.suppressSuggestions;
    }));
    matches.forEach(name => {
        const lower = name.toLowerCase();
        const item = document.createElement("label");
        item.className = "wdconfig-algo-suggestion-item wdconfig-algo-suggestion-checkbox-item";
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.className = "wdconfig-algo-suggestion-checkbox";
        checkbox.checked = selected.has(lower);
        checkbox.addEventListener("change", () => {
            const allParts = inputEl.value.split(",").map(p => p.trim()).filter(Boolean);
            const idx = allParts.findIndex(p => p.toLowerCase() === lower);
            if (checkbox.checked) {
                if (idx === -1) allParts.push(name);
            } else if (idx !== -1) {
                allParts.splice(idx, 1);
            }
            inputEl.value = allParts.join(", ");
            inputEl.dataset.clearAlgoFilter = "1";
            inputEl.dispatchEvent(new Event("input", { bubbles: true }));
            delete inputEl.dataset.clearAlgoFilter;
        });
        const text = document.createElement("span");
        text.textContent = name;
        item.appendChild(checkbox);
        item.appendChild(text);
        box.appendChild(item);
    });
    box.classList.remove("hidden");
    box.scrollTop = prevScrollTop;
}
function addOcRow(row, opts) {
    const r = row || { algo: "", lockCore: 0, coreOffset: 0, powerLimit: "", lockMem: 0, memOffset: 0, fan: "" };
    const tbody = document.getElementById("oc-rows");
    if (!tbody) return;
    const rowId = String(++ocRowIdCounter);
    const tr = document.createElement("tr");
    tr.className = "oc-row";
    tr.dataset.ocRowId = rowId;
    tr.innerHTML = `
        <td>
            <span class="wdconfig-algo-autocomplete">
                <input type="text" class="wdconfig-input oc-input oc-algo" value="${escapeHtml(r.algo)}" placeholder="e.g. kheavyhash, kawpow" autocomplete="off" />
                <div class="wdconfig-algo-suggestions hidden"></div>
            </span>
        </td>
        <td><input type="text" class="wdconfig-input oc-input" data-oc-field="lockMem" value="${escapeHtml(String(r.lockMem ?? 0))}" /></td>
        <td><input type="text" class="wdconfig-input oc-input" data-oc-field="memOffset" value="${escapeHtml(String(r.memOffset ?? 0))}" /></td>
        <td><input type="text" class="wdconfig-input oc-input" data-oc-field="lockCore" value="${escapeHtml(String(r.lockCore ?? 0))}" /></td>
        <td><input type="text" class="wdconfig-input oc-input" data-oc-field="coreOffset" value="${escapeHtml(String(r.coreOffset ?? 0))}" /></td>
        <td><input type="text" class="wdconfig-input oc-input" data-oc-field="powerLimit" value="${escapeHtml(String(r.powerLimit ?? ""))}" placeholder="blank = unchanged" title="Blank = leave the power limit unchanged, 0 = reset to the default power limit" /></td>
        <td><input type="text" class="wdconfig-input oc-input" data-oc-field="fan" value="${escapeHtml(r.fan ?? "")}" placeholder="e.g. 75 or 30:30,40:45,50:65,55:90,65:100" /></td>
        <td><button class="oc-remove-row" title="Remove row">&times;</button></td>
    `;
    tr.querySelector(".oc-remove-row").addEventListener("click", (ev) => {
        ev.stopPropagation();
        tr.remove();
        rebuildOcRawFromRows();
    });
    tr.querySelectorAll(".oc-input").forEach(inp => {
        inp.addEventListener("input", () => rebuildOcRawFromRows());
        inp.addEventListener("focus", () => { activeOcRow = tr; updateOcCmdPreview(); });
    });
    const algoInput = tr.querySelector(".oc-algo");
    algoInput.addEventListener("input", () => {
        if (!algoInput.dataset.suppressSuggestions) renderOcAlgoSuggestions(algoInput);
    });
    algoInput.addEventListener("focus", () => renderOcAlgoSuggestions(algoInput));
    const fanInput = tr.querySelector('[data-oc-field="fan"]');
    fanInput.addEventListener("focus", () => { activeOcFanInput = fanInput; });
    tbody.appendChild(tr);
    if (!opts || !opts.skipRebuild) rebuildOcRawFromRows();
}
let activeOcFanInput = null;
let activeOcRow = null;
function getActiveOcRow() {
    if (activeOcRow && document.body.contains(activeOcRow)) return activeOcRow;
    return document.querySelector("#oc-rows .oc-row");
}
function updateOcCmdPreview() {
    const out = document.getElementById("oc-cmd-preview");
    if (!out) return;
    const tr = getActiveOcRow();
    if (!tr) {
        out.value = "";
        return;
    }
    const field = (name) => {
        const el = tr.querySelector(`[data-oc-field="${name}"]`);
        const raw = (el?.value ?? "").trim();
        return raw === "" ? "0" : raw;
    };
    const plRaw = (tr.querySelector('[data-oc-field="powerLimit"]')?.value ?? "").trim();
    out.value = buildNvtoolLines(field("lockMem"), field("memOffset"), field("lockCore"), field("coreOffset"), plRaw);
}
async function copyOcCmdPreviewToClipboard() {
    const btn = document.getElementById("btn-oc-copy-cmd-preview");
    const input = document.getElementById("oc-cmd-preview");
    const text = input ? input.value : "";
    let copied = false;
    if (window.isSecureContext && navigator.clipboard?.writeText) {
        try {
            await navigator.clipboard.writeText(text);
            copied = true;
        } catch (e) {
            console.error("navigator.clipboard.writeText failed, falling back", e);
        }
    }
    if (!copied) {
        try {
            const ta = document.createElement("textarea");
            ta.value = text;
            ta.style.position = "fixed";
            ta.style.top = "0";
            ta.style.left = "0";
            ta.style.opacity = "0";
            document.body.appendChild(ta);
            ta.focus();
            ta.select();
            copied = document.execCommand("copy");
            document.body.removeChild(ta);
        } catch (e) {
            console.error("Fallback clipboard copy failed", e);
        }
    }
    if (btn) {
        const original = btn.innerHTML;
        btn.classList.add(copied ? "copied" : "copy-failed");
        btn.innerHTML = copied ? "&#10003;" : "&#10007;";
        btn.title = copied
            ? "Copied!"
            : "Copy failed - your browser blocked clipboard access. Select the command manually instead.";
        setTimeout(() => {
            btn.classList.remove("copied", "copy-failed");
            btn.innerHTML = original;
            btn.title = "Copy the py-nvtool command line to clipboard";
        }, 1500);
    }
    if (!copied) {
        console.error("Unable to copy py-nvtool command to clipboard - no clipboard API available and the execCommand fallback also failed");
    }
}
function sendOcCmdPreview() {
    const raw = (document.getElementById("oc-cmd-preview")?.value || "").trim();
    if (!raw) {
        alert("No command to send");
        return;
    }
    cmdModalRigOverride = ocApplyToRigs.size > 0 ? Array.from(ocApplyToRigs) : null;
    const sendLabel = "Sending overclock manual command to {n}";
    if (document.getElementById("confirm-oc")?.checked) {
        document.getElementById("cmd-input").value = raw;
        openCmdModal();
        pendingSendLabel = sendLabel;
    } else {
        pendingSendLabel = sendLabel;
        sendDirect(raw);
    }
}
function initOcFanCurveExampleButton() {
    const btn = document.getElementById("oc-fan-curve-example-btn");
    if (!btn) return;
    btn.addEventListener("click", (ev) => {
        ev.stopPropagation();
        ev.preventDefault();
        let target = activeOcFanInput;
        if (!target || !document.body.contains(target)) {
            target = document.querySelector('#oc-rows .oc-row [data-oc-field="fan"]');
        }
        if (!target) return;
        target.value = "30:30,40:45,50:65,55:90,65:100";
        target.dispatchEvent(new Event("input", { bubbles: true }));
        activeOcFanInput = target;
    });
}
function clearOcRows() {
    const tbody = document.getElementById("oc-rows");
    if (tbody) tbody.innerHTML = "";
}
function collectOcRows() {
    const rows = [];
    for (const tr of document.querySelectorAll("#oc-rows .oc-row")) {
        const algoRaw = tr.querySelector(".oc-algo").value.trim();
        const algoNames = algoRaw.split(",").map(a => a.trim()).filter(Boolean);
        if (algoNames.length === 0) continue;
        const algo = algoNames.join(", ");
        const field = (name) => tr.querySelector(`[data-oc-field="${name}"]`).value.trim();
        const numFieldNames = ["lockCore", "coreOffset", "powerLimit", "lockMem", "memOffset"];
        const nums = {};
        for (const name of numFieldNames) {
            const raw = field(name);
            if (name === "powerLimit" && raw === "") { nums[name] = ""; continue; }
            const v = Number(raw === "" ? "0" : raw);
            if (Number.isNaN(v)) {
                alert(`Row "${algo}" has a non-numeric value - fix it before applying.`);
                return null;
            }
            nums[name] = v;
        }
        rows.push({
            algo,
            algoNames,
            lockCore: nums.lockCore,
            coreOffset: nums.coreOffset,
            powerLimit: nums.powerLimit,
            lockMem: nums.lockMem,
            memOffset: nums.memOffset,
            fan: field("fan"),
        });
    }
    return rows;
}
function buildOcScriptFromRows() {
    const rows = collectOcRows();
    if (rows === null) return document.getElementById("oc-raw")?.value || "";
    const ocCfg = TEMPLATES_CONFIG.overclocking;
    let body = ocCfg.apply_script_header;
    for (const r of rows) {
        const fan = classifyOcFanValue(r.fan);
        const algoPattern = r.algoNames.map(a => a.toLowerCase()).join("|");
        body += fillPlaceholders(ocCfg.apply_script_algo_block, {
            "ALGO": algoPattern,
            "Lock Core Clock": r.lockCore,
            "Core Clock Offset": r.coreOffset,
            "Power Limit": r.powerLimit,
            "Lock Memory Clock": r.lockMem,
            "Memory Clock Offset": r.memOffset,
            "Fan Mode": fan.type,
            "Fan Value": fan.value,
        });
    }
    return body + ocCfg.apply_script_footer;
}
function getOcCurrentAlgoNames() {
    const names = [];
    document.querySelectorAll("#oc-rows .oc-row .oc-algo").forEach(input => {
        (input.value || "").split(",").map(a => a.trim()).filter(Boolean).forEach(n => {
            if (!names.includes(n)) names.push(n);
        });
    });
    return names;
}
function rebuildOcRawFromRows() {
    const el = document.getElementById("oc-raw");
    if (el) {
        let text = buildOcScriptFromRows();
        if (ocApplyToRigs.size > 0) {
            text = `# APPLY_TO=${Array.from(ocApplyToRigs).join(",")}\n${text}`;
        }
        if (ocApplyInvokeAlgo && !getOcCurrentAlgoNames().includes(ocApplyInvokeAlgo)) {
            ocApplyInvokeAlgo = "";
        }
        text = setOcApplyInvokeLine(text, ocApplyInvokeAlgo);
        if (ocCurrentOverclockingId) text = ocWithOverclockingId(text, ocCurrentOverclockingId);
        el.value = text;
    }
    autoResizeOcRaw();
    populateOcAlgoApplySelect();
    updateOcCmdPreview();
}
function populateOcAlgoApplySelect() {
    const select = document.getElementById("oc-algo-apply-select");
    if (!select) return;
    const names = getOcCurrentAlgoNames();
    select.innerHTML = "";
    const saveOnlyOpt = document.createElement("option");
    saveOnlyOpt.value = "";
    saveOnlyOpt.textContent = "-save only-";
    select.appendChild(saveOnlyOpt);
    names.forEach(name => {
        const opt = document.createElement("option");
        opt.value = name;
        opt.textContent = name;
        select.appendChild(opt);
    });
    if (ocApplyInvokeAlgo && names.includes(ocApplyInvokeAlgo)) {
        select.value = ocApplyInvokeAlgo;
    } else {
        ocApplyInvokeAlgo = "";
        select.value = "";
    }
}
const OC_INVOKE_LINE_RE = /sudo[ \t]+\/usr\/local\/bin\/gpu_apply_ocs\.sh[ \t]+(\S+)[ \t]*/;
const OC_CHMOD_ANCHOR_RE = /sudo[ \t]+chmod[ \t]+\+x[ \t]+\/usr\/local\/bin\/gpu_apply_ocs\.sh[ \t]*/;
function onOcAlgoApplySelectChange() {
    const select = document.getElementById("oc-algo-apply-select");
    const rawEl = document.getElementById("oc-raw");
    if (!select || !rawEl) return;
    ocApplyInvokeAlgo = select.value;
    rawEl.value = setOcApplyInvokeLine(rawEl.value, ocApplyInvokeAlgo);
    autoResizeOcRaw();
}
function setOcApplyInvokeLine(scriptText, algo) {
    let text = (scriptText || "").replace(new RegExp("\\n*" + OC_INVOKE_LINE_RE.source + "\\s*"), "");
    if (!algo) {
        return text.replace(/\s+$/, "") + "\n";
    }
    const invokeLine = `sudo /usr/local/bin/gpu_apply_ocs.sh ${algo}`;
    const anchor = text.match(OC_CHMOD_ANCHOR_RE);
    if (anchor) {
        const insertAt = anchor.index + anchor[0].length;
        const before = text.slice(0, insertAt).replace(/[ \t]+$/, "");
        const after = text.slice(insertAt).replace(/^[ \t]*\n?/, "");
        return `${before}\n\n${invokeLine}\n${after ? "\n" + after : ""}`.replace(/\n{3,}/g, "\n\n").replace(/\s+$/, "\n");
    }
    return text.replace(/\s+$/, "") + `\n\n${invokeLine}\n`;
}
function parseOcScriptRows(scriptText) {
    const rows = [];
    if (!scriptText) return rows;
    const blockRe = /^ {4}([a-z0-9_\-|]+)\)\s*\n\s*CORE=(-?\d+(?:\.\d+)?)\s*\n\s*CORE_OFFSET=(-?\d+(?:\.\d+)?)\s*\n\s*MEM=(-?\d+(?:\.\d+)?)\s*\n\s*MEM_OFFSET=(-?\d+(?:\.\d+)?)\s*\n\s*POWER_LIMIT=(-?\d*(?:\.\d+)?)[ \t]*\n\s*FAN_MODE="([^"]*)"\s*\n\s*FAN_VALUE="([^"]*)"/gm;
    let m;
    while ((m = blockRe.exec(scriptText)) !== null) {
        rows.push({
            algo: m[1].split("|").join(", "),
            algoNames: m[1].split("|"),
            lockCore: Number(m[2]),
            coreOffset: Number(m[3]),
            lockMem: Number(m[4]),
            memOffset: Number(m[5]),
            powerLimit: m[6] === "" ? "" : Number(m[6]),
            fan: m[8] || "",
        });
    }
    return rows;
}
function loadOcRowsFromScript(scriptText) {
    clearOcRows();
    const rows = parseOcScriptRows(scriptText);
    ocApplyInvokeAlgo = getOcApplyInvokeAlgoFromScript(scriptText);
    if (rows.length === 0) {
        addOcRow(null, { skipRebuild: true });
    } else {
        for (const row of rows) {
            addOcRow(row, { skipRebuild: true });
        }
    }
    populateOcAlgoApplySelect();
    updateOcCmdPreview();
}
function getOcScriptAlgoSummary(scriptText) {
    const rows = parseOcScriptRows(scriptText);
    const names = [];
    rows.forEach(r => r.algoNames.forEach(n => { if (n && !names.includes(n)) names.push(n); }));
    return names.join(", ");
}
function getOcApplyInvokeAlgoFromScript(scriptText) {
    const m = (scriptText || "").match(OC_INVOKE_LINE_RE);
    return m ? m[1] : "";
}
function newOverclock() {
    const raw = document.getElementById("oc-raw").value.trim();
    if (raw) {
        alert("Overclock is not empty");
        return;
    }
    document.getElementById("oc-name").value = "";
    clearOcRows();
    ocApplyInvokeAlgo = "";
    addOcRow(null, { skipRebuild: true });
    rebuildOcRawFromRows();
}
function sendItOc() {
    const raw = document.getElementById("oc-raw").value.trim();
    if (!raw) {
        alert("Overclock is empty");
        return;
    }
    cmdModalRigOverride = ocApplyToRigs.size > 0 ? Array.from(ocApplyToRigs) : null;
    const sendLabel = `Sending overclock ${(overclocks.find((o) => o.OverclockId === selectedOverclockId) || {}).Name || "(unsaved)"} to {n}`;
    if (document.getElementById("confirm-oc")?.checked) {
        document.getElementById("cmd-input").value = raw;
        openCmdModal();
        pendingSendLabel = sendLabel;
    } else {
        pendingSendLabel = sendLabel;
        sendDirect(raw);
    }
}
async function deleteOverclock() {
    if (selectedOverclockIds.size > 0) {
        const ids = [...selectedOverclockIds];
        if (!confirm(`Delete ${ids.length} overclock profile${ids.length !== 1 ? "s" : ""}?\n\n${ids.map((i) => (overclocks.find((o) => o.OverclockId === i) || {}).Name || i).join(", ")}`)) {
            return;
        }
        const failed = [];
        for (const id of ids) {
            try {
                const res = await fetch(`${API}/api/overclocks/${encodeURIComponent(id)}`, { method: "DELETE" });
                if (!res.ok) failed.push(id);
            } catch (err) {
                failed.push(id);
            }
        }
        selectedOverclockIds.clear();
        if (selectedOverclockId && ids.includes(selectedOverclockId)) {
            document.getElementById("oc-name").value = "";
            clearOcRows();
            addOcRow(null, { skipRebuild: true });
            rebuildOcRawFromRows();
            selectedOverclockId = null;
        }
        loadOverclocks();
        const status = document.getElementById("oc-status");
        if (status) status.textContent = `Deleted ${ids.length - failed.length} overclock${ids.length !== 1 ? "s" : ""}`;
        if (failed.length > 0) {
            alert(`Deleted ${ids.length - failed.length} of ${ids.length}. Failed: ${failed.join(", ")}`);
        }
        return;
    }
    if (!selectedOverclockId) {
        alert("No overclock selected");
        return;
    }
    const delOc = overclocks.find((o) => o.OverclockId === selectedOverclockId);
    if (!confirm(`Delete overclock "${delOc ? delOc.Name : selectedOverclockId}"?`)) {
        return;
    }
    try {
        const deletedId = delOc ? delOc.Name : selectedOverclockId;
        const res = await fetch(
            `${API}/api/overclocks/${encodeURIComponent(selectedOverclockId)}`,
            { method: "DELETE" }
        );
        if (!res.ok) throw new Error("Failed to delete");
        loadOverclocks();
        document.getElementById("oc-name").value = "";
        clearOcRows();
        addOcRow(null, { skipRebuild: true });
        rebuildOcRawFromRows();
        selectedOverclockId = null;
        const status = document.getElementById("oc-status");
        if (status) status.textContent = `Deleted "${deletedId}"`;
    } catch (err) {
        alert(err.message);
    }
}
function openOverclocksModal() {
    closeCmdModal();
    switchViewTab("overclocking");
    loadOverclocks();
    loadWallets();
    populateWdAlgoSuggestions();
    const tbody = document.getElementById("oc-rows");
    if (tbody && tbody.children.length === 0) {
        addOcRow(null, { skipRebuild: true });
        rebuildOcRawFromRows();
    } else {
        updateOcCmdPreview();
    }
    const ocCount = selectedRigs.size;
    const ocCountEl = document.getElementById("oc-target-count");
    const ocLabelEl = document.getElementById("oc-target-label");
    if (ocCountEl) ocCountEl.textContent = ocCount;
    if (ocLabelEl) ocLabelEl.textContent = ocCount === 1 ? "worker" : "workers";
    const status = document.getElementById("oc-status");
    if (status) status.textContent = "";
}
function clearWalletFields() {
    document.getElementById("wallet-field-coin").value = "";
    document.getElementById("wallet-field-address").value = "";
    document.getElementById("wallet-field-notes").value = "";
    linkifyWalletNotesOverlay();
    setWalletPoolsSelect([]);
}
function setWalletPoolsSelect(pools) {
    const select = document.getElementById("wallet-field-pools");
    if (!select) return;
    select.innerHTML = "";
    (pools || []).forEach(pool => {
        const opt = document.createElement("option");
        opt.value = pool;
        opt.textContent = pool;
        select.appendChild(opt);
    });
}
function getWalletPoolsFromSelect() {
    const select = document.getElementById("wallet-field-pools");
    if (!select) return [];
    return Array.from(select.options).map(o => o.value);
}
function collectWalletEntries() {
    const coin = document.getElementById("wallet-field-coin").value.trim();
    const address = document.getElementById("wallet-field-address").value.trim();
    const notes = document.getElementById("wallet-field-notes").value;
    const pools = getWalletPoolsFromSelect();
    if (!coin || !address) {
        alert("Algo and Wallet Address are both required.");
        throw new Error("Missing coin or address");
    }
    const entries = [
        { key: "COIN", gpu: 0, value: coin },
        { key: "ADDRESS", gpu: 0, value: address },
        { key: "NOTES", gpu: 0, value: notes }
    ];
    pools.forEach((pool, idx) => {
        entries.push({ key: "POOL", gpu: idx, value: pool });
    });
    return entries;
}
function escapeHtmlForNotesOverlay(text) {
    return text
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;");
}
function stripTrailingPunctuation(url) {
    return url.replace(/[.,;:!?'")\]]+$/, "");
}
function linkifyWalletNotesOverlay() {
    const textarea = document.getElementById("wallet-field-notes");
    const overlay = document.getElementById("wallet-field-notes-overlay");
    if (!textarea || !overlay) return;
    const raw = textarea.value;
    const escaped = escapeHtmlForNotesOverlay(raw);
    const html = escaped.replace(NOTES_URL_REGEX, (match) => {
        const trimmed = stripTrailingPunctuation(match);
        const trailing = match.slice(trimmed.length);
        return `<a href="${trimmed}" target="_blank" rel="noopener noreferrer">${trimmed}</a>${trailing}`;
    });
    overlay.innerHTML = html;
    overlay.scrollTop = textarea.scrollTop;
    overlay.scrollLeft = textarea.scrollLeft;
}
function getWalletName() {
    const el = document.getElementById("wallet-name");
    return el ? el.value.trim() : "";
}
async function loadWallets() {
    const res = await fetch(`${API}/api/wallets`);
    if (!res.ok) {
        alert("Failed to load wallets");
        return;
    }
    const items = await res.json();
    const byId = {};
    for (const item of items) {
        if (!byId[item.WalletId]) {
            byId[item.WalletId] = { WalletId: item.WalletId, Name: item.WalletId, Coin: "", Address: "", Notes: "", Pools: [] };
        }
        if (item.Key === "NAME") { byId[item.WalletId].Name = item.Value || item.WalletId; continue; }
        if (item.Key === "COIN") byId[item.WalletId].Coin = item.Value || "";
        if (item.Key === "ADDRESS") byId[item.WalletId].Address = item.Value || "";
        if (item.Key === "NOTES") byId[item.WalletId].Notes = item.Value || "";
        if (item.Key === "POOL" && item.Value) byId[item.WalletId].Pools.push(item.Value);
    }
    wallets = Object.values(byId);
    renderWallets();
    refreshTabDefaultStatus("wallet-status");
    populateWdAlgoSuggestions();
}
let walletMultiSelected = new Set();
function syncWalletSelectAllCheckbox() {
    const headerCb = document.getElementById("wallet-select-all-checkbox");
    if (!headerCb) return;
    const visible = Array.from(document.querySelectorAll("#wallet-list .fs-item"))
        .filter(item => item.style.display !== "none");
    const anySelected = visible.some(item => walletMultiSelected.has(item.dataset.id));
    const allSelected = visible.length > 0 && visible.every(item => walletMultiSelected.has(item.dataset.id));
    headerCb.checked = allSelected;
    headerCb.indeterminate = !allSelected && anySelected;
}
function toggleSelectAllWallets() {
    const visible = Array.from(document.querySelectorAll("#wallet-list .fs-item"))
        .filter(item => item.style.display !== "none");
    if (visible.length === 0) return;
    const allSelected = visible.every(item => walletMultiSelected.has(item.dataset.id));
    visible.forEach(item => {
        if (allSelected) walletMultiSelected.delete(item.dataset.id);
        else walletMultiSelected.add(item.dataset.id);
        const cb = item.querySelector(".wallet-select-checkbox");
        if (cb) cb.checked = !allSelected;
    });
    syncWalletSelectAllCheckbox();
}
function selectWalletById(walletId) {
    const wallet = wallets.find(w => w.WalletId === walletId);
    if (!wallet) return;
    document
        .querySelectorAll("#wallet-list .fs-item.selected")
        .forEach(e => e.classList.remove("selected"));
    const row = document.querySelector(`#wallet-list .fs-item[data-id="${CSS.escape(wallet.WalletId)}"]`);
    if (row) row.classList.add("selected");
    selectedWalletId = wallet.WalletId;
    document.getElementById("wallet-name").value = wallet.Name;
    document.getElementById("wallet-field-coin").value = wallet.Coin || "";
    document.getElementById("wallet-field-address").value = wallet.Address || "";
    document.getElementById("wallet-field-notes").value = wallet.Notes || "";
    linkifyWalletNotesOverlay();
    setWalletPoolsSelect(wallet.Pools || []);
    const status = document.getElementById("wallet-status");
    if (status) status.textContent = `Loaded "${wallet.Name}"`;
}
function renderWalletNameSuggestions() {
    const box = document.getElementById("wallet-name-suggestions");
    if (!box) return;
    const algo = (document.getElementById("wallet-field-coin")?.value || "").trim().toLowerCase();
    const pool = algo ? wallets.filter(w => walletHasAlgo(w, algo)) : wallets;
    const sorted = [...pool].sort((a, b) => naturalCompare(a.Name, b.Name));
    box.innerHTML = "";
    box.appendChild(createClearSelectionItem("fs-wallet-suggestion-item", box, () => {
        newWallet();
    }));
    sorted.slice(0, FS_WALLET_SUGGESTIONS_MAX).forEach(w => {
        const item = document.createElement("div");
        item.className = "fs-wallet-suggestion-item";
        item.textContent = w.Name;
        item.addEventListener("mousedown", (e) => {
            e.preventDefault();
            box.classList.add("hidden");
            box.innerHTML = "";
            selectWalletById(w.WalletId);
        });
        box.appendChild(item);
    });
    box.classList.remove("hidden");
}
function renderWalletAlgoSuggestions() {
    const box = document.getElementById("wallet-algo-suggestions");
    if (!box) return;
    const coins = walletAllCoins();
    box.innerHTML = "";
    box.appendChild(createClearSelectionItem("fs-wallet-suggestion-item", box, () => {
        const input = document.getElementById("wallet-field-coin");
        if (input) input.value = "";
    }));
    coins.forEach(coin => {
        const item = document.createElement("div");
        item.className = "fs-wallet-suggestion-item";
        item.textContent = coin;
        item.addEventListener("mousedown", (e) => {
            e.preventDefault();
            box.classList.add("hidden");
            box.innerHTML = "";
            const input = document.getElementById("wallet-field-coin");
            if (input) input.value = coin;
        });
        box.appendChild(item);
    });
    box.classList.remove("hidden");
}
function renderWallets() {
    const list = document.getElementById("wallet-list");
    list.innerHTML = "";
    const sortedWallets = [...wallets].sort((a, b) => naturalCompare(a.Name, b.Name));
    for (const wallet of sortedWallets) {
        const row = document.createElement("div");
        row.className = "fs-item";
        const nameCell = document.createElement("span");
        nameCell.textContent = wallet.Name;
        nameCell.title = wallet.Name;
        const algoCell = document.createElement("span");
        algoCell.textContent = wallet.Coin || "";
        algoCell.title = wallet.Coin || "";
        const addressCell = document.createElement("span");
        addressCell.textContent = wallet.Address || "";
        addressCell.title = wallet.Address || "";
        const poolsText = (wallet.Pools || []).join(", ");
        const poolsCell = document.createElement("span");
        poolsCell.textContent = poolsText;
        poolsCell.title = poolsText;
        const selectCb = document.createElement("input");
        selectCb.type = "checkbox";
        selectCb.className = "rig-select-checkbox wallet-select-checkbox";
        selectCb.title = "Select wallet";
        selectCb.checked = walletMultiSelected.has(wallet.WalletId);
        selectCb.addEventListener("click", (ev) => {
            ev.stopPropagation();
            if (selectCb.checked) walletMultiSelected.add(wallet.WalletId);
            else walletMultiSelected.delete(wallet.WalletId);
            syncWalletSelectAllCheckbox();
        });
        row.append(selectCb, nameCell, algoCell, addressCell, poolsCell);
        row.dataset.id = wallet.WalletId;
        row.dataset.coin = (wallet.Coin || "").toLowerCase();
        row.dataset.algo = wallet.Coin || "";
        row.dataset.name = wallet.Name.toLowerCase();
        if (wallet.WalletId === selectedWalletId) {
            row.classList.add("selected");
        }
        row.addEventListener("click", () => {
            selectWalletById(wallet.WalletId);
        });
        list.appendChild(row);
    }
    populateWalletAlgoFilter();
    filterWalletList();
    syncWalletSelectAllCheckbox();
}
const WALLET_ALGO_FILTER_NONE = "__none__";
function populateWalletAlgoFilter() {
    const select = document.getElementById("wallet-algo-filter");
    if (!select) return;
    const previousValue = select.value;
    const algos = [...new Set(
        Array.from(document.querySelectorAll("#wallet-list .fs-item"))
            .flatMap((item) => (item.dataset.algo || "").split(",").map((a) => a.trim()))
            .filter((a) => a !== "")
    )].sort((a, b) => a.localeCompare(b));
    select.innerHTML = "";
    const allOption = document.createElement("option");
    allOption.value = "";
    allOption.textContent = "All algos";
    select.appendChild(allOption);
    const noneOption = document.createElement("option");
    noneOption.value = WALLET_ALGO_FILTER_NONE;
    noneOption.textContent = "(no algo)";
    select.appendChild(noneOption);
    for (const algo of algos) {
        const option = document.createElement("option");
        option.value = algo;
        option.textContent = algo;
        select.appendChild(option);
    }
    const validValues = new Set(["", WALLET_ALGO_FILTER_NONE, ...algos]);
    select.value = validValues.has(previousValue) ? previousValue : "";
}
function filterWalletList() {
    const query = (document.getElementById("wallet-search")?.value || "").trim().toLowerCase();
    const algoFilter = document.getElementById("wallet-algo-filter")?.value || "";
    document.querySelectorAll("#wallet-list .fs-item").forEach(item => {
        const cells = item.children;
        const searchable = cells.length >= 5
            ? `${cells[1].textContent} ${cells[2].textContent} ${cells[4].textContent}`
            : item.textContent;
        const matchesQuery = !query || searchable.toLowerCase().includes(query);
        const matchesAlgo = !algoFilter
            || (algoFilter === WALLET_ALGO_FILTER_NONE ? (item.dataset.algo || "") === "" : (item.dataset.algo || "").split(",").map((a) => a.trim()).includes(algoFilter));
        item.style.display = (matchesQuery && matchesAlgo) ? "" : "none";
    });
    syncWalletSelectAllCheckbox();
}
async function saveWallet(walletId, entries) {
    if (!walletId) {
        throw new Error("Wallet name is required");
    }
    const res = await fetch(
        `${API}/api/wallets/${encodeURIComponent(walletId)}`,
        {
            method: "PUT",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ entries })
        }
    );
    if (!res.ok) {
        const errorData = await res.json().catch(() => ({}));
        const errorMsg = errorData.detail || errorData.message || "Failed to save wallet";
        throw new Error(errorMsg);
    }
    return await res.json();
}
function walletFindByNameCoin(name, coin) {
    const n = (name || "").trim().toLowerCase();
    const c = String(coin || "").split(",").map(x => x.trim().toLowerCase()).filter(Boolean).sort().join(",");
    return wallets.find(w => (w.Name || "").trim().toLowerCase() === n
        && walletCoinList(w).map(x => x.toLowerCase()).sort().join(",") === c);
}
function walletNewId(name) {
    return idsNewId(name, new Set(wallets.map(w => w.WalletId)));
}
async function saveWalletFromDialog(asNew) {
    const name = getWalletName();
    if (!name) {
        alert("Wallet name is required.");
        return;
    }
    try {
        const entries = collectWalletEntries();
        const selectedWallet = !asNew && selectedWalletId ? wallets.find(w => w.WalletId === selectedWalletId) : null;
        const existing = selectedWallet && (selectedWallet.Name || "").trim() === name.trim() ? selectedWallet : null;
        const walletId = existing ? existing.WalletId : walletNewId(name);
        entries.push({ key: "NAME", gpu: 0, value: name });
        await saveWallet(walletId, entries);
        selectedWalletId = walletId;
        await loadWallets();
        const status = document.getElementById("wallet-status");
        if (status) status.textContent = (selectedWallet && !existing) ? `Saved "${name}" as a new wallet ( the name changed, "${selectedWallet.Name}" is unchanged )` : `Saved "${name}"`;
    } catch (err) {
        alert(`Error saving wallet: ${err.message}`);
    }
}
function newWallet() {
    document
        .querySelectorAll("#wallet-list .fs-item.selected")
        .forEach(e => e.classList.remove("selected"));
    selectedWalletId = null;
    document.getElementById("wallet-name").value = "";
    clearWalletFields();
    const status = document.getElementById("wallet-status");
    if (status) status.textContent = "Cleared";
}
async function deleteWallet() {
    const ids = walletMultiSelected.size > 0
        ? Array.from(walletMultiSelected)
        : (selectedWalletId ? [selectedWalletId] : []);
    if (!ids.length) {
        alert("No wallet selected");
        return;
    }
    const wName = (id) => (wallets.find(w => w.WalletId === id)?.Name) || id;
    const msg = ids.length > 1
        ? `WARNING: delete ${ids.length} wallets?\n\n${ids.slice(0, 15).map(wName).join("\n")}${ids.length > 15 ? `\n...and ${ids.length - 15} more` : ""}\n\nThis cannot be undone.`
        : `Delete wallet "${wName(ids[0])}"?`;
    if (!confirm(msg)) return;
    const failed = [];
    for (const id of ids) {
        try {
            const res = await fetch(`${API}/api/wallets/${encodeURIComponent(id)}`, { method: "DELETE" });
            if (!res.ok) failed.push(id);
        } catch (err) {
            failed.push(id);
        }
    }
    walletMultiSelected = new Set();
    if (ids.includes(selectedWalletId)) {
        document.getElementById("wallet-name").value = "";
        clearWalletFields();
        selectedWalletId = null;
    }
    await loadWallets();
    const status = document.getElementById("wallet-status");
    if (status) status.textContent = failed.length
        ? `Deleted ${ids.length - failed.length} of ${ids.length} - failed: ${failed.map(wName).join(", ")}`
        : (ids.length > 1 ? `Deleted ${ids.length} wallets` : `Deleted "${wName(ids[0])}"`);
    if (failed.length) alert(`Failed to delete: ${failed.map(wName).join(", ")}`);
}
function openWalletsModal() {
    closeCmdModal();
    switchViewTab("wallets");
    loadWallets();
    const status = document.getElementById("wallet-status");
    if (status) status.textContent = "";
}
function populateWdAlgoSuggestions() {
    const algoNames = new Set();
    for (const rigName of Object.keys(rigsState || {})) {
        if (rigName === "rigs") continue;
        const data = rigsState[rigName]?.data;
        if (!data) continue;
        DataHelper.getAllAlgorithms(data).forEach(algo => {
            const name = DataHelper.getAlgorithmName(algo);
            if (name && name !== "--") algoNames.add(name);
        });
    }
    for (const w of wallets || []) {
        walletCoinList(w).forEach(coin => algoNames.add(coin));
    }
    wdAlgoSuggestionsList = [...algoNames].sort();
}
function renderWdAlgoSuggestions(inputEl) {
    const box = inputEl.parentElement.querySelector(".wdconfig-algo-suggestions");
    if (!box) return;
    const rect = inputEl.getBoundingClientRect();
    box.style.left = `${rect.left}px`;
    box.style.top = `${rect.bottom + 4}px`;
    box.style.width = `${rect.width}px`;
    const q = (inputEl.value || "").trim().toLowerCase();
    const matches = q
        ? wdAlgoSuggestionsList.filter(name => name.toLowerCase().includes(q))
        : wdAlgoSuggestionsList;
    box.innerHTML = "";
    box.appendChild(createClearSelectionItem("wdconfig-algo-suggestion-item", box, () => {
        inputEl.value = "";
        inputEl.dataset.suppressSuggestions = "1";
        inputEl.dispatchEvent(new Event("input", { bubbles: true }));
        delete inputEl.dataset.suppressSuggestions;
    }));
    matches.forEach(name => {
        const item = document.createElement("div");
        item.className = "wdconfig-algo-suggestion-item";
        item.textContent = name;
        item.addEventListener("mousedown", (e) => {
            e.preventDefault();
            inputEl.value = name;
            box.classList.add("hidden");
            box.innerHTML = "";
            inputEl.dataset.suppressSuggestions = "1";
            inputEl.dispatchEvent(new Event("input", { bubbles: true }));
            delete inputEl.dataset.suppressSuggestions;
        });
        box.appendChild(item);
    });
    box.classList.remove("hidden");
}
let wdApplyToRigs = new Set();
function isWdApplyToDropdownOpen() {
    const list = document.getElementById("wd-apply-to-list");
    return !!list && !list.classList.contains("hidden");
}
function openWdApplyToDropdown() {
    populateWdApplyToWorkerList();
    document.getElementById("wd-apply-to-list")?.classList.remove("hidden");
    positionApplyToDropdown("btn-wd-apply-to-toggle", "wd-apply-to-list");
}
function closeWdApplyToDropdown() {
    document.getElementById("wd-apply-to-list")?.classList.add("hidden");
}
function toggleWdApplyToDropdown() {
    if (isWdApplyToDropdownOpen()) {
        closeWdApplyToDropdown();
    } else {
        openWdApplyToDropdown();
    }
}
function updateWdApplyToToggleLabel() {
    const btn = document.getElementById("btn-wd-apply-to-toggle");
    if (!btn) return;
    if (wdApplyToRigs.size === 0) {
        btn.textContent = "Workers";
    } else if (wdApplyToRigs.size === 1) {
        btn.textContent = Array.from(wdApplyToRigs)[0];
    } else {
        btn.textContent = `${wdApplyToRigs.size} workers`;
    }
}
function updateWdApplyToWorkersOptionCheckedState() {
    const opt = document.getElementById("wd-apply-to-workers-option");
    if (opt) opt.classList.toggle("fs-apply-to-active", wdApplyToRigs.size === 0);
}
function populateWdApplyToWorkerList() {
    const container = document.getElementById("wd-apply-to-workers");
    if (!container) return;
    container.innerHTML = "";
    const rigNames = Object.keys(rigsState || {})
        .filter(name => name !== "rigs")
        .sort();
    rigNames.forEach((name) => {
        const row = document.createElement("label");
        row.className = "fs-apply-to-worker-row";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = wdApplyToRigs.has(name);
        cb.addEventListener("change", () => {
            if (cb.checked) {
                wdApplyToRigs.add(name);
            } else {
                wdApplyToRigs.delete(name);
            }
            updateWdApplyToToggleLabel();
            updateWdApplyToWorkersOptionCheckedState();
            syncWdRawAfterApplyToChange();
        });
        const span = document.createElement("span");
        span.textContent = name;
        row.appendChild(cb);
        row.appendChild(span);
        container.appendChild(row);
    });
    updateWdApplyToWorkersOptionCheckedState();
}
function setWdApplyToRigs(names) {
    const rigNames = new Set(Object.keys(rigsState || {}).filter(name => name !== "rigs"));
    wdApplyToRigs = new Set((Array.isArray(names) ? names : []).filter(name => rigNames.has(name)));
    updateWdApplyToToggleLabel();
    if (isWdApplyToDropdownOpen()) populateWdApplyToWorkerList();
}
function clearWdApplyToSelection() {
    wdApplyToRigs.clear();
    updateWdApplyToToggleLabel();
    populateWdApplyToWorkerList();
    syncWdRawAfterApplyToChange();
}
function selectAllWdApplyTo() {
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs");
    wdApplyToRigs = new Set(rigNames);
    updateWdApplyToToggleLabel();
    populateWdApplyToWorkerList();
    syncWdRawAfterApplyToChange();
}
function getWdApplyToFromScript(scriptText) {
    const m = (scriptText || "").match(/^# APPLY_TO=(.*)$/m);
    if (!m) return [];
    return m[1].split(",").map(s => s.trim()).filter(Boolean);
}
function syncWdRawAfterApplyToChange() {
    const rawEl = document.getElementById("wdconfig-raw");
    if (!rawEl) return;
    let text = rawEl.value.replace(/^# APPLY_TO=.*\n?/m, "");
    if (wdApplyToRigs.size > 0) {
        text = `# APPLY_TO=${Array.from(wdApplyToRigs).join(",")}\n${text}`;
    }
    rawEl.value = text;
    autoResizeWdRaw();
}
function openWdConfigModal() {
    closeCmdModal();
    switchViewTab("watchdog");
    loadWatchdogProfiles();
    updateWdHashrateUnitLabel();
    loadWallets();
    populateWdAlgoSuggestions();
    const minerList = document.getElementById("wdconfig-miner-list");
    if (minerList) minerList.innerHTML = [...new Set(Object.values(DataHelper.MINER_NAMES))].map(n => `<option value="${escapeHtml(n)}"></option>`).join("");
    const tbody = document.getElementById("wdconfig-rows");
    if (tbody && tbody.children.length === 0) {
        addWdConfigRow();
    }
    const count = selectedRigs.size;
    const countEl = document.getElementById("wdconfig-target-count");
    const labelEl = document.getElementById("wdconfig-target-label");
    if (countEl) countEl.textContent = count;
    if (labelEl) labelEl.textContent = count === 1 ? "worker" : "workers";
    const statusEl = document.getElementById("wdconfig-status");
    if (statusEl) statusEl.textContent = "";
    resetWdTabBodyHeight();
    setWdConfigTab("raw");
    rebuildWdRawFromSettings();
    autoLoadWdConfigForSelectedRig();
    lastSyncedWdConfigRig = selectedRigs.size === 1 ? Array.from(selectedRigs)[0] : null;
}
function closeWdConfigModal() {
    pendingWdConfigFetchRig = null;
}
function createDefaultWdRowSettings() {
    return {
        actions: { ...WD_ACTION_CHECKBOX_DEFAULTS },
        customScript: "",
    };
}
function saveWdPanelStateToSelectedRow() {
    if (!selectedWdRowId) return;
    const val = id => document.getElementById(id)?.value ?? "";
    const flag = id => !!document.getElementById(id)?.checked;
    const actions = {};
    for (const id of Object.keys(WD_ACTION_CHECKBOX_DEFAULTS)) {
        actions[id] = flag(id);
    }
    wdRowSettings.set(selectedWdRowId, {
        actions,
        customScript: val("wdconfig-custom-script"),
    });
}
function loadWdRowSettingsIntoPanel(rowId) {
    const settings = wdRowSettings.get(rowId) || createDefaultWdRowSettings();
    for (const [id, defaultChecked] of Object.entries(WD_ACTION_CHECKBOX_DEFAULTS)) {
        const el = document.getElementById(id);
        if (el) el.checked = settings.actions[id] ?? defaultChecked;
    }
    const scriptEl = document.getElementById("wdconfig-custom-script");
    if (scriptEl) scriptEl.value = settings.customScript || "";
    updateWdCustomScriptEnabled();
}
function updateWdEditingAlgoLabel() {
    const label = document.getElementById("wdconfig-editing-algo-label");
    const scriptLabel = document.getElementById("wdconfig-custom-script-selected-label");
    const triggerLabel = document.getElementById("wdconfig-when-triggered-selected-label");
    if (!selectedWdRowId) {
        if (label) label.textContent = "— select an algorithm row below to edit its settings";
        if (scriptLabel) scriptLabel.textContent = "";
        if (triggerLabel) triggerLabel.textContent = "";
        return;
    }
    const tr = document.querySelector(`#wdconfig-rows .wdconfig-row[data-wd-row-id="${selectedWdRowId}"]`);
    const algoOnly = tr?.querySelector(".wdconfig-algo")?.value.trim();
    const dockerOnly = tr?.querySelector(".wdconfig-docker")?.value.trim();
    const minerPart = tr?.querySelector(".wdconfig-miner")?.value.trim();
    const minerOnly = [dockerOnly ? `docker ${dockerOnly}` : "", minerPart].filter(Boolean).join(" ");
    const algoName = algoOnly && minerOnly ? `${minerOnly} ${algoOnly}` : algoOnly;
    if (label) label.textContent = `— editing "${algoName || "(unnamed algorithm)"}"`;
    if (scriptLabel) scriptLabel.textContent = `(${algoName || "unnamed algorithm"})`;
    if (triggerLabel) triggerLabel.textContent = `(${algoName || "unnamed algorithm"})`;
}
function selectWdRow(rowId) {
    if (rowId === selectedWdRowId) return;
    saveWdPanelStateToSelectedRow();
    selectedWdRowId = rowId;
    document.querySelectorAll("#wdconfig-rows .wdconfig-row").forEach(tr => {
        tr.classList.toggle("wdconfig-row-selected", tr.dataset.wdRowId === rowId);
    });
    loadWdRowSettingsIntoPanel(rowId);
    updateWdEditingAlgoLabel();
    rebuildWdRawFromSettings();
}
function selectFirstWdRow() {
    const firstTr = document.querySelector("#wdconfig-rows .wdconfig-row");
    if (firstTr) {
        selectWdRow(firstTr.dataset.wdRowId);
    } else {
        selectedWdRowId = null;
        updateWdEditingAlgoLabel();
        rebuildWdRawFromSettings();
    }
}
function getWdHashrateMultiplier() {
    return HASHRATE_UNIT_MULTIPLIERS[wdHashrateUnit] || 1;
}
function formatWdHashrateForDisplay(trueHs) {
    const n = Number(trueHs);
    if (Number.isNaN(n)) return 0;
    const displayValue = n / getWdHashrateMultiplier();
    return Math.round(displayValue * 100) / 100;
}
function updateWdHashrateUnitLabel() {
    document.querySelectorAll(".wdconfig-hashrate-unit-label").forEach(label => {
        label.textContent = wdHashrateUnit;
    });
    document.getElementById("wdconfig-hashrate-unit-down")?.toggleAttribute(
        "disabled", WD_HASHRATE_UNITS.indexOf(wdHashrateUnit) === 0
    );
    document.getElementById("wdconfig-hashrate-unit-up")?.toggleAttribute(
        "disabled", WD_HASHRATE_UNITS.indexOf(wdHashrateUnit) === WD_HASHRATE_UNITS.length - 1
    );
}
function setWdHashrateUnit(newUnit) {
    if (!HASHRATE_UNIT_MULTIPLIERS[newUnit] || newUnit === wdHashrateUnit) return;
    const oldMultiplier = getWdHashrateMultiplier();
    wdHashrateUnit = newUnit;
    document.querySelectorAll("#wdconfig-rows .wdconfig-row .wdconfig-hashrate").forEach(input => {
        const current = Number(input.value);
        if (Number.isNaN(current)) return;
        const trueHs = current * oldMultiplier;
        input.value = formatWdHashrateForDisplay(trueHs);
    });
    updateWdHashrateUnitLabel();
    rebuildWdRawFromSettings();
}
function stepWdHashrateUnit(direction) {
    const idx = WD_HASHRATE_UNITS.indexOf(wdHashrateUnit);
    const newIdx = idx + direction;
    if (newIdx < 0 || newIdx >= WD_HASHRATE_UNITS.length) return;
    setWdHashrateUnit(WD_HASHRATE_UNITS[newIdx]);
}
function stepWdInterval(inputId, direction) {
    const el = document.getElementById(inputId);
    if (!el) return;
    const next = Math.max(5, (Number(el.value) || 60) + direction * 5);
    el.value = next;
    rebuildWdRawFromSettings();
}
function addWdConfigRow(row, opts) {
    const r = row || { miner: "", docker: "", algo: "", minHashrate: 1, minWatts: 20, maxWatts: 0, grace: 3, cooldown: 600, stopAfterFails: WD_STOP_AFTER_FAILS_DEFAULT };
    const tbody = document.getElementById("wdconfig-rows");
    if (!tbody) return;
    const rowId = String(++wdRowIdCounter);
    wdRowSettings.set(rowId, (opts && opts.settings) || createDefaultWdRowSettings());
    const tr = document.createElement("tr");
    tr.className = "wdconfig-row";
    tr.dataset.wdRowId = rowId;
    tr.innerHTML = `
        <td><input type="text" class="wdconfig-miner" list="wdconfig-miner-list" value="${escapeHtml(r.miner || "")}" placeholder="any" title="Miner this row applies to ( blank = any miner ). Matched without case, dashes or spaces against the miner name in the dashboard, e.g. WildRig, XMRig, T-Rex. With a Docker word: the miner running in that container." autocomplete="off" /></td>
        <td><input type="text" class="wdconfig-docker" value="${escapeHtml(r.docker || "")}" placeholder="off" title="Word in the name of the docker container the miner runs in, e.g. octa_idle_job_ ( anywhere in the name, no case ). Blank = not a docker row. While a container with that word is running only the docker rows are checked, otherwise they are ignored." autocomplete="off" /></td>
        <td>
            <span class="wdconfig-algo-autocomplete">
                <input type="text" class="wdconfig-input wdconfig-algo" value="${escapeHtml(r.algo)}" placeholder="e.g. kheavyhash" autocomplete="off" />
                <div class="wdconfig-algo-suggestions hidden"></div>
            </span>
        </td>
        <td><input type="number" class="wdconfig-input wdconfig-hashrate" min="0" step="any" value="${formatWdHashrateForDisplay(r.minHashrate)}" /></td>
        <td><input type="number" class="wdconfig-input" min="0" step="1" value="${r.minWatts}" /></td>
        <td><input type="number" class="wdconfig-input" min="0" step="1" value="${r.maxWatts}" /></td>
        <td><input type="number" class="wdconfig-input" min="1" step="1" value="${r.grace}" /></td>
        <td><input type="number" class="wdconfig-input" min="0" step="1" value="${r.cooldown}" /></td>
        <td><input type="number" class="wdconfig-input" min="0" step="1" value="${r.stopAfterFails ?? WD_STOP_AFTER_FAILS_DEFAULT}" title="Stops the watchdog SERVICE itself once this algorithm has acted this many times since it last started. 0 disables this - the service never stops itself for this algo." /></td>
        <td class="wdconfig-taken" title="Times this algorithm has actually acted since the worker's watchdog service last (re)started - click Refresh Counts above to update">—</td>
        <td><button class="wdconfig-remove-row" title="Remove row">&times;</button></td>
    `;
    tr.querySelector(".wdconfig-remove-row").addEventListener("click", (ev) => {
        ev.stopPropagation();
        const wasSelected = rowId === selectedWdRowId;
        wdRowSettings.delete(rowId);
        tr.remove();
        if (wasSelected) {
            selectedWdRowId = null;
            selectFirstWdRow();
        }
        rebuildWdRawFromSettings();
    });
    tr.addEventListener("click", () => selectWdRow(rowId));
    const algoInput = tr.querySelector(".wdconfig-algo");
    const wdMinerInput = tr.querySelector(".wdconfig-miner");
    const wdDockerInput = tr.querySelector(".wdconfig-docker");
    wdMinerInput.addEventListener("input", () => {
        if (rowId === selectedWdRowId) updateWdEditingAlgoLabel();
        rebuildWdRawFromSettings();
    });
    wdDockerInput.addEventListener("input", () => {
        if (rowId === selectedWdRowId) updateWdEditingAlgoLabel();
        rebuildWdRawFromSettings();
    });
    algoInput.addEventListener("input", () => {
        if (rowId === selectedWdRowId) updateWdEditingAlgoLabel();
        if (!algoInput.dataset.suppressSuggestions) renderWdAlgoSuggestions(algoInput);
    });
    algoInput.addEventListener("focus", () => renderWdAlgoSuggestions(algoInput));
    tbody.appendChild(tr);
    if (!opts || !opts.skipSelect) selectWdRow(rowId);
    if (!opts || !opts.skipRebuild) rebuildWdRawFromSettings();
}
function collectWdConfigRows() {
    const rows = [];
    for (const tr of document.querySelectorAll("#wdconfig-rows .wdconfig-row")) {
        const inputs = tr.querySelectorAll(".wdconfig-input");
        const algo = inputs[0].value.trim();
        if (!algo) continue;
        const nums = [inputs[1].value, inputs[2].value, inputs[3].value, inputs[4].value, inputs[5].value, inputs[6].value]
            .map(v => Number(v));
        if (nums.some(n => Number.isNaN(n))) {
            alert(`Row "${algo}" has a non-numeric value - fix it before applying.`);
            return null;
        }
        rows.push({
            miner: (tr.querySelector(".wdconfig-miner")?.value || "").trim(),
            docker: (tr.querySelector(".wdconfig-docker")?.value || "").trim(),
            algo,
            minHashrate: nums[0] * getWdHashrateMultiplier(),
            minWatts: nums[1],
            maxWatts: nums[2],
            grace: nums[3],
            cooldown: nums[4],
            stopAfterFails: nums[5],
        });
    }
    return rows;
}
function b64EncodeUtf8(str) {
    try {
        return btoa(unescape(encodeURIComponent(str || "")));
    } catch (e) {
        return "";
    }
}
function b64DecodeUtf8(b64) {
    try {
        return decodeURIComponent(escape(atob(b64 || "")));
    } catch (e) {
        return "";
    }
}
function saveWdLogTermScriptFromPanel() {
    if (!selectedWdLogTermRowId) return;
    const el = document.getElementById("wdconfig-logwatcher-custom-script");
    wdLogTermScripts.set(selectedWdLogTermRowId, el ? el.value : "");
    const actions = {};
    for (const [id, key] of WD_LOGTERM_ACTION_CHECKBOX_DEFS) {
        actions[key] = !!document.getElementById(id)?.checked;
    }
    wdLogTermActions.set(selectedWdLogTermRowId, actions);
}
function loadWdLogTermScriptIntoPanel(rowId) {
    const el = document.getElementById("wdconfig-logwatcher-custom-script");
    if (el) el.value = wdLogTermScripts.get(rowId) || "";
    const actions = wdLogTermActions.get(rowId) || {};
    for (const [id, key] of WD_LOGTERM_ACTION_CHECKBOX_DEFS) {
        const cb = document.getElementById(id);
        if (cb) cb.checked = !!actions[key];
    }
    updateWdLogTermScriptEnabled();
}
function updateWdLogTermScriptEnabled() {
    const el = document.getElementById("wdconfig-logwatcher-custom-script");
    if (el) el.disabled = !selectedWdLogTermRowId;
    for (const [id] of WD_LOGTERM_ACTION_CHECKBOX_DEFS) {
        const cb = document.getElementById(id);
        if (cb) cb.disabled = !selectedWdLogTermRowId;
    }
}
function updateWdEditingLogTermLabel() {
    const label = document.getElementById("wdconfig-editing-logterm-label");
    const scriptLabel = document.getElementById("wdconfig-logterm-script-selected-label");
    const triggerLabel = document.getElementById("wdconfig-logterm-when-triggered-label");
    if (!selectedWdLogTermRowId) {
        if (label) label.textContent = "— select a term row below to edit it";
        if (scriptLabel) scriptLabel.textContent = "";
        if (triggerLabel) triggerLabel.textContent = "";
        return;
    }
    const tr = document.querySelector(`#wdconfig-logterm-rows .wdconfig-logterm-row[data-wd-log-term-row-id="${selectedWdLogTermRowId}"]`);
    const contains = tr?.querySelector(".wdconfig-logterm-contains")?.value.trim();
    const notContains = tr?.querySelector(".wdconfig-logterm-notcontains")?.value.trim();
    const display = notContains ? `${contains || "unnamed term"} | ${notContains}` : (contains || "unnamed term");
    if (label) label.textContent = `— editing "${contains || "(unnamed term)"}"`;
    if (scriptLabel) scriptLabel.textContent = `(${display})`;
    if (triggerLabel) triggerLabel.textContent = `(${display})`;
}
function selectWdLogTermRow(rowId) {
    if (rowId === selectedWdLogTermRowId) return;
    saveWdLogTermScriptFromPanel();
    selectedWdLogTermRowId = rowId;
    document.querySelectorAll("#wdconfig-logterm-rows .wdconfig-logterm-row").forEach(tr => {
        tr.classList.toggle("wdconfig-row-selected", tr.dataset.wdLogTermRowId === rowId);
    });
    loadWdLogTermScriptIntoPanel(rowId);
    updateWdEditingLogTermLabel();
}
function selectFirstWdLogTermRow() {
    const firstTr = document.querySelector("#wdconfig-logterm-rows .wdconfig-logterm-row");
    if (firstTr) {
        selectWdLogTermRow(firstTr.dataset.wdLogTermRowId);
    } else {
        selectedWdLogTermRowId = null;
        updateWdEditingLogTermLabel();
        updateWdLogTermScriptEnabled();
    }
}
function addWdLogTermRow(row, opts) {
    const r = row || { contains: "", notContains: "", severity: "warn", actions: {}, customScript: "", slot: "gpu", grace: 1, cooldown: 600, stopAfterFails: WD_STOP_AFTER_FAILS_DEFAULT };
    const tbody = document.getElementById("wdconfig-logterm-rows");
    if (!tbody) return;
    const rowId = String(++wdLogTermRowIdCounter);
    wdLogTermScripts.set(rowId, r.customScript || "");
    wdLogTermActions.set(rowId, r.actions || {});
    const tr = document.createElement("tr");
    tr.className = "wdconfig-logterm-row";
    tr.dataset.wdLogTermRowId = rowId;
    const slotValue = WD_LOG_WATCHER_SLOT_IDS.includes(r.slot) ? r.slot : "all";
    const slotOptions = [["all", "All"], ...WD_LOG_WATCHER_SLOT_IDS.map(s => [s, s.toUpperCase()])]
        .map(([val, label]) => `<option value="${val}"${val === slotValue ? " selected" : ""}>${label}</option>`)
        .join("");
    const severityOptions = WD_LOG_WATCHER_SEVERITIES
        .map(sev => `<option value="${sev}"${sev === r.severity ? " selected" : ""}>${WD_LOG_WATCHER_SEVERITY_LABELS[sev]}</option>`)
        .join("");
    tr.innerHTML = `
        <td><select class="wdconfig-logterm-slot" title="Which worker log this term scans - All checks every enabled Watch Slot above">${slotOptions}</select></td>
        <td><input type="text" class="wdconfig-input wdconfig-logterm-contains" value="${escapeHtml(r.contains)}" placeholder="e.g. error, timeout" autocomplete="off" title="Comma-separated list - line must contain ALL of these to match" /></td>
        <td><input type="text" class="wdconfig-input wdconfig-logterm-notcontains" value="${escapeHtml(r.notContains)}" placeholder="e.g. debug" autocomplete="off" title="Comma-separated list - line must contain NONE of these to match" /></td>
        <td><select class="wdconfig-severity-select" data-severity="${r.severity}">${severityOptions}</select></td>
        <td><input type="number" class="wdconfig-input wdconfig-logterm-grace" min="1" step="1" value="${r.grace || 1}" title="Consecutive matching Log Watcher cycles required before it acts" /></td>
        <td><input type="number" class="wdconfig-input wdconfig-logterm-cooldown" min="0" step="1" value="${r.cooldown || 0}" title="Minimum seconds between actions triggered by this term" /></td>
        <td><input type="number" class="wdconfig-input wdconfig-logterm-stop-after" min="0" step="1" value="${r.stopAfterFails ?? WD_STOP_AFTER_FAILS_DEFAULT}" title="Stops the watchdog SERVICE itself once this term has acted this many times since it last started. 0 disables this - the service never stops itself for this term." /></td>
        <td class="wdconfig-logterm-taken" title="Times this term has actually acted since the worker's watchdog service last (re)started - click Refresh Counts above to update">${wdLogTermTakenCounts.has(rowId) ? wdLogTermTakenCounts.get(rowId) : "—"}</td>
        <td><button class="wdconfig-remove-row" title="Remove term">&times;</button></td>
    `;
    const slotSelect = tr.querySelector(".wdconfig-logterm-slot");
    slotSelect.addEventListener("change", () => {
        if (rowId === selectedWdLogTermRowId) updateWdEditingLogTermLabel();
    });
    for (const cls of [".wdconfig-logterm-contains", ".wdconfig-logterm-notcontains"]) {
        const input = tr.querySelector(cls);
        input.addEventListener("input", () => {
            if (/[;|]/.test(input.value)) input.value = input.value.replace(/[;|]/g, "");
            if (rowId === selectedWdLogTermRowId) updateWdEditingLogTermLabel();
        });
    }
    const severitySelect = tr.querySelector(".wdconfig-severity-select");
    severitySelect.addEventListener("change", () => {
        severitySelect.dataset.severity = severitySelect.value;
    });
    tr.querySelector(".wdconfig-remove-row").addEventListener("click", (ev) => {
        ev.stopPropagation();
        const wasSelected = rowId === selectedWdLogTermRowId;
        wdLogTermScripts.delete(rowId);
        wdLogTermActions.delete(rowId);
        wdLogTermTakenCounts.delete(rowId);
        tr.remove();
        if (wasSelected) {
            selectedWdLogTermRowId = null;
            selectFirstWdLogTermRow();
        }
        rebuildWdRawFromSettings();
    });
    tr.addEventListener("click", () => selectWdLogTermRow(rowId));
    tbody.appendChild(tr);
    if (!opts || !opts.skipSelect) selectWdLogTermRow(rowId);
    if (!opts || !opts.skipRebuild) rebuildWdRawFromSettings();
}
function collectWdLogTermRows() {
    const rows = [];
    for (const tr of document.querySelectorAll("#wdconfig-logterm-rows .wdconfig-logterm-row")) {
        const contains = tr.querySelector(".wdconfig-logterm-contains")?.value.trim();
        if (!contains) continue;
        const notContains = tr.querySelector(".wdconfig-logterm-notcontains")?.value.trim() || "";
        const severity = tr.querySelector(".wdconfig-severity-select")?.value || "warn";
        const slot = tr.querySelector(".wdconfig-logterm-slot")?.value || "all";
        const grace = Math.max(1, Number(tr.querySelector(".wdconfig-logterm-grace")?.value) || 1);
        const cooldown = Math.max(0, Number(tr.querySelector(".wdconfig-logterm-cooldown")?.value) || 0);
        const stopAfterFails = Math.max(0, Number(tr.querySelector(".wdconfig-logterm-stop-after")?.value) || 0);
        const rowId = tr.dataset.wdLogTermRowId;
        const actions = rowId === selectedWdLogTermRowId
            ? Object.fromEntries(WD_LOGTERM_ACTION_CHECKBOX_DEFS.map(([id, key]) => [key, !!document.getElementById(id)?.checked]))
            : (wdLogTermActions.get(rowId) || {});
        const customScript = rowId === selectedWdLogTermRowId
            ? (document.getElementById("wdconfig-logwatcher-custom-script")?.value || "")
            : (wdLogTermScripts.get(rowId) || "");
        rows.push({ contains, notContains, severity, actions, customScript, slot, grace, cooldown, stopAfterFails });
    }
    return rows;
}
function buildWdConfigFileContent(rows) {
    const header = [
        "# rigcontrol-watchdog.conf - generated from the dashboard's Watchdog Config module",
        "# ALGO,MIN_HASHRATE_HS,MIN_WATTS_TOTAL,GRACE_CHECKS,COOLDOWN_SECONDS",
    ].join("\n");
    const lines = rows.map(r =>
        `${r.algo},${r.minHashrate},${r.minWatts},${r.grace},${r.cooldown}`
    );
    return `${header}\n${lines.join("\n")}\n`;
}
function getWatchdogProfileName() {
    const el = document.getElementById("wdconfig-name");
    if (!el) return "";
    return el.value
        .trim()
        .toLowerCase()
        .replace(/\s+/g, "-")
        .replace(/[^a-z0-9\-]/g, "");
}
async function loadWatchdogProfiles() {
    try {
        const res = await fetch(`${API}/api/watchdog-profiles`);
        if (!res.ok) {
            console.error("Failed to load watchdog profiles");
            return;
        }
        watchdogProfiles = await res.json();
        renderWatchdogProfiles();
    } catch (e) {
        console.error("Error loading watchdog profiles:", e);
    }
}
function extractWdListRawValue(rawText, key) {
    if (!rawText) return "";
    const m = rawText.match(new RegExp(`^${key}\\s+"([^"]*)"\\s*$`, "m"));
    return m ? m[1] : "";
}
function renderWatchdogProfiles() {
    const list = document.getElementById("wdconfig-list");
    if (!list) return;
    list.innerHTML = "";
    const sorted = [...watchdogProfiles].sort((a, b) =>
        naturalCompare(a.WatchdogProfileId, b.WatchdogProfileId)
    );
    for (const p of sorted) {
        const row = document.createElement("div");
        row.className = "fs-item";
        const raw = p.Value || "";
        const miningOn = extractWdListRawValue(raw, "MINING_WATCHDOG_ENABLED") === "1";
        const logsOn = extractWdListRawValue(raw, "LOG_WATCHER_ENABLED") === "1";
        const miningInterval = extractWdListRawValue(raw, "MINING_INTERVAL_SECONDS");
        const logsInterval = extractWdListRawValue(raw, "LOG_WATCHER_INTERVAL_SECONDS");
        const miningDisplay = miningOn ? `${miningInterval || WD_MINING_INTERVAL_DEFAULT}s` : "—";
        const logsDisplay = logsOn ? `${logsInterval || WD_LOG_WATCHER_INTERVAL_DEFAULT}s` : "—";
        const slotsRaw = extractWdListRawValue(raw, "LOG_WATCHER_SLOTS");
        const slotsDisplay = slotsRaw
            ? slotsRaw.split(",").filter(Boolean).map(s => s.toUpperCase()).join(", ")
            : "-";
        const blockHeaders = [...raw.matchAll(/^\[(.+?)\]\s*$/gm)].map(m => m[1].trim()).filter(Boolean);
        const algoNames = blockHeaders.map(h => (h.indexOf(":") > 0 ? h.slice(h.lastIndexOf(":") + 1).trim() : h)).filter(Boolean);
        const minerNames = [...new Set(blockHeaders.filter(h => h.indexOf(":") > 0).map(h => {
            const first = h.indexOf(":");
            const last = h.lastIndexOf(":");
            const head = h.slice(0, first).trim();
            const mid = last > first ? h.slice(first + 1, last).trim() : "";
            return /^docker=/i.test(head) ? `docker: ${head.slice(7).trim()}${mid ? " " + mid : ""}` : head;
        }).filter(Boolean))];
        const algoDisplay = algoNames.length ? algoNames.join(", ") : "-";
        const minerDisplay = minerNames.length ? minerNames.join(", ") : "-";
        const applyToWorkers = getWdApplyToFromScript(raw);
        const applyToDisplay = applyToWorkers.length > 0 ? applyToWorkers.join(", ") : "Workers";
        row.innerHTML = `
            <div class="fs-item-grid">
                <span class="fs-item-col fs-item-col-name">${escapeHtml(p.WatchdogProfileId)}</span>
                <span class="fs-item-col fs-item-col-applyto" title="${escapeHtml(applyToDisplay)}">${escapeHtml(applyToDisplay)}</span>
                <span class="fs-item-col fs-item-col-logs" title="Log Watcher ${logsOn ? `enabled, scans every ${logsInterval || WD_LOG_WATCHER_INTERVAL_DEFAULT}s` : "disabled"}">${logsDisplay}</span>
                <span class="fs-item-col fs-item-col-slots" title="${escapeHtml(slotsDisplay)}">${escapeHtml(slotsDisplay)}</span>
                <span class="fs-item-col fs-item-col-mining" title="Mining Watchdog ${miningOn ? `enabled, checks every ${miningInterval || WD_MINING_INTERVAL_DEFAULT}s` : "disabled"}">${miningDisplay}</span>
                <span class="fs-item-col fs-item-col-miner" title="${escapeHtml(minerDisplay)}">${escapeHtml(minerDisplay)}</span>
                <span class="fs-item-col fs-item-col-algo" title="${escapeHtml(algoDisplay)}">${escapeHtml(algoDisplay)}</span>
            </div>
        `;
        row.dataset.id = p.WatchdogProfileId;
        row.dataset.value = raw;
        row.dataset.mining = miningOn ? "1" : "0";
        row.dataset.logs = logsOn ? "1" : "0";
        row.dataset.algo = algoNames.join(",");
        row.addEventListener("click", () => {
            document
                .querySelectorAll("#wdconfig-list .fs-item.selected")
                .forEach(e => e.classList.remove("selected"));
            row.classList.add("selected");
            selectedWatchdogProfileId = p.WatchdogProfileId;
            document.getElementById("wdconfig-name").value = p.WatchdogProfileId;
        });
        row.addEventListener("dblclick", () => {
            selectedWatchdogProfileId = p.WatchdogProfileId;
            loadSelectedWatchdogProfile();
        });
        list.appendChild(row);
    }
    populateWdAlgoFilter();
    syncWdListColumnWidths();
}
function populateWdAlgoFilter() {
    const select = document.getElementById("wdconfig-algo-filter");
    if (!select) return;
    const previousValue = select.value;
    const algos = [...new Set(
        Array.from(document.querySelectorAll("#wdconfig-list .fs-item"))
            .flatMap((item) => (item.dataset.algo || "").split(",").filter(Boolean))
    )].sort((a, b) => a.localeCompare(b));
    select.innerHTML = "";
    const allOption = document.createElement("option");
    allOption.value = "";
    allOption.textContent = "All algos";
    select.appendChild(allOption);
    for (const algo of algos) {
        const option = document.createElement("option");
        option.value = algo;
        option.textContent = algo;
        select.appendChild(option);
    }
    select.value = algos.includes(previousValue) ? previousValue : "";
}
function syncWdListColumnWidths() {
    const panel = document.querySelector("#wdconfig-modal .fs-list-panel");
    if (!panel) return;
    const headerCols = document.querySelectorAll("#wdconfig-modal .fs-list-header .fs-item-col");
    if (!headerCols.length) return;
    const canvas = syncWdListColumnWidths._canvas || (syncWdListColumnWidths._canvas = document.createElement("canvas"));
    const ctx = canvas.getContext && canvas.getContext("2d");
    if (!ctx) return;
    function measuredWidth(el) {
        const cs = getComputedStyle(el);
        ctx.font = cs.font;
        let text = el.textContent;
        if (cs.textTransform === "uppercase") text = text.toUpperCase();
        else if (cs.textTransform === "lowercase") text = text.toLowerCase();
        const letterSpacing = parseFloat(cs.letterSpacing) || 0;
        return ctx.measureText(text).width + Math.max(0, text.length - 1) * letterSpacing;
    }
    const cols = ["name", "applyto", "logs", "slots", "mining", "miner"];
    const widths = {};
    for (const col of cols) {
        const headerEl = document.querySelector(`#wdconfig-modal .fs-list-header .fs-item-col-${col}`);
        widths[col] = headerEl ? measuredWidth(headerEl) : 0;
    }
    document.querySelectorAll("#wdconfig-list .fs-item").forEach(item => {
        for (const col of cols) {
            const el = item.querySelector(`.fs-item-col-${col}`);
            if (!el) continue;
            const w = measuredWidth(el);
            if (w > widths[col]) widths[col] = w;
        }
    });
    widths.applyto = Math.min(widths.applyto, FS_LIST_APPLYTO_MAX_PX);
    const PADDING = 16;
    for (const col of cols) {
        panel.style.setProperty(`--wd-col-${col}`, `${Math.ceil(widths[col] + PADDING)}px`);
    }
    filterWatchdogProfileList();
}
function loadSelectedWatchdogProfile() {
    const status = document.getElementById("wdconfig-status");
    if (!selectedWatchdogProfileId) {
        if (status) status.textContent = "Select a profile from the list first";
        return;
    }
    const p = watchdogProfiles.find(x => x.WatchdogProfileId === selectedWatchdogProfileId);
    if (!p) {
        if (status) status.textContent = "Selected profile no longer exists";
        return;
    }
    const storedValue = p.Value || "";
    const bare = stripWdApplyToComment(storedValue);
    document.getElementById("wdconfig-name").value = p.WatchdogProfileId;
    setWdApplyToRigs(getWdApplyToFromScript(storedValue));
    let wrapped = wrapWdConfigCommand(bare);
    if (wdApplyToRigs.size > 0) {
        wrapped = `# APPLY_TO=${Array.from(wdApplyToRigs).join(",")}\n${wrapped}`;
    }
    document.getElementById("wdconfig-raw").value = wrapped;
    populateWdSettingsFromRaw(bare);
    resetWdTabBodyHeight();
    setWdConfigTab("raw");
    if (status) status.textContent = `Loaded "${p.WatchdogProfileId}"`;
}
function filterWatchdogProfileList() {
    const query = (document.getElementById("wdconfig-search")?.value || "").trim().toLowerCase();
    const statusFilter = document.getElementById("wdconfig-status-filter")?.value || "";
    const algoFilter = document.getElementById("wdconfig-algo-filter")?.value || "";
    document.querySelectorAll("#wdconfig-list .fs-item").forEach(item => {
        const matchesQuery = !query || item.textContent.toLowerCase().includes(query);
        const matchesStatus = !statusFilter
            || (statusFilter === "mining" ? item.dataset.mining === "1" : item.dataset.logs === "1");
        const algoList = (item.dataset.algo || "").split(",").filter(Boolean);
        const matchesAlgo = !algoFilter || algoList.includes(algoFilter);
        item.style.display = (matchesQuery && matchesStatus && matchesAlgo) ? "" : "none";
    });
}
function collectWatchdogProfileEntries() {
    const raw = document.getElementById("wdconfig-raw").value.trim();
    if (!raw) {
        alert("Cannot save an empty watchdog profile! Configure the settings above first.");
        throw new Error("Empty watchdog config");
    }
    return [
        { key: "RAW_CONFIG", gpu: 0, value: raw }
    ];
}
async function saveWatchdogProfile(profileId, entries) {
    if (!profileId) {
        throw new Error("Watchdog profile name is required");
    }
    if (!Array.isArray(entries) || entries.length === 0) {
        throw new Error("Watchdog profile has no entries to save");
    }
    const res = await fetch(
        `${API}/api/watchdog-profiles/${encodeURIComponent(profileId)}`,
        {
            method: "PUT",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ entries })
        }
    );
    if (!res.ok) {
        const errorData = await res.json().catch(() => ({}));
        const errorMsg = errorData.detail || errorData.message || "Failed to save watchdog profile";
        throw new Error(errorMsg);
    }
    return await res.json();
}
async function saveWatchdogProfileFromDialog() {
    const profileId = getWatchdogProfileName();
    try {
        rebuildWdRawFromSettings();
        const entries = collectWatchdogProfileEntries();
        await saveWatchdogProfile(profileId, entries);
        loadWatchdogProfiles();
        const status = document.getElementById("wdconfig-status");
        if (status) status.textContent = `Saved "${profileId}"`;
    } catch (err) {
        alert(`Error saving watchdog profile: ${err.message}`);
    }
}
async function deleteWatchdogProfile() {
    if (!selectedWatchdogProfileId) {
        alert("No watchdog profile selected");
        return;
    }
    if (!confirm(`Delete watchdog profile "${selectedWatchdogProfileId}"?`)) {
        return;
    }
    try {
        const deletedId = selectedWatchdogProfileId;
        const res = await fetch(
            `${API}/api/watchdog-profiles/${encodeURIComponent(selectedWatchdogProfileId)}`,
            { method: "DELETE" }
        );
        if (!res.ok) throw new Error("Delete failed");
        loadWatchdogProfiles();
        const status = document.getElementById("wdconfig-status");
        if (status) status.textContent = `Deleted "${deletedId}"`;
    } catch (err) {
        alert(`Error deleting watchdog profile: ${err.message}`);
    } finally {
        selectedWatchdogProfileId = null;
    }
}
function clearWdConfigFields() {
    document
        .querySelectorAll("#wdconfig-list .fs-item.selected")
        .forEach(e => e.classList.remove("selected"));
    selectedWatchdogProfileId = null;
    wdApplyToRigs.clear();
    updateWdApplyToToggleLabel();
    const tbody = document.getElementById("wdconfig-rows");
    if (tbody) tbody.innerHTML = "";
    wdRowSettings.clear();
    selectedWdRowId = null;
    document.getElementById("wdconfig-name").value = "";
    const logTermTbody = document.getElementById("wdconfig-logterm-rows");
    if (logTermTbody) logTermTbody.innerHTML = "";
    wdLogTermScripts.clear();
    wdLogTermActions.clear();
    wdLogTermTakenCounts.clear();
    selectedWdLogTermRowId = null;
    updateWdEditingLogTermLabel();
    updateWdLogTermScriptEnabled();
    const miningEnabledEl = document.getElementById("wdconfig-mining-enabled");
    if (miningEnabledEl) miningEnabledEl.checked = false;
    const miningIntervalEl = document.getElementById("wdconfig-mining-interval");
    if (miningIntervalEl) miningIntervalEl.value = WD_MINING_INTERVAL_DEFAULT;
    resetWdGlobalNumberFields();
    const logWatcherEnabledEl = document.getElementById("wdconfig-logwatcher-enabled");
    if (logWatcherEnabledEl) logWatcherEnabledEl.checked = false;
    const logWatcherIntervalEl = document.getElementById("wdconfig-logwatcher-interval");
    if (logWatcherIntervalEl) logWatcherIntervalEl.value = WD_LOG_WATCHER_INTERVAL_DEFAULT;
    resetWdTabBodyHeight();
    setWdConfigTab("raw");
    addWdConfigRow();
    const status = document.getElementById("wdconfig-status");
    if (status) status.textContent = "Cleared";
}
function resetWdSettingsToDefaults() {
    for (const [id, checked] of Object.entries(WD_ACTION_CHECKBOX_DEFAULTS)) {
        const el = document.getElementById(id);
        if (el) el.checked = checked;
    }
    const script = document.getElementById("wdconfig-custom-script");
    if (script) script.value = "";
    updateWdCustomScriptEnabled();
    const miningEnabledEl = document.getElementById("wdconfig-mining-enabled");
    if (miningEnabledEl) miningEnabledEl.checked = false;
    const miningIntervalEl = document.getElementById("wdconfig-mining-interval");
    if (miningIntervalEl) miningIntervalEl.value = WD_MINING_INTERVAL_DEFAULT;
    resetWdGlobalNumberFields();
    const logWatcherEnabledEl = document.getElementById("wdconfig-logwatcher-enabled");
    if (logWatcherEnabledEl) logWatcherEnabledEl.checked = false;
    const logWatcherIntervalEl = document.getElementById("wdconfig-logwatcher-interval");
    if (logWatcherIntervalEl) logWatcherIntervalEl.value = WD_LOG_WATCHER_INTERVAL_DEFAULT;
    const logTermTbody = document.getElementById("wdconfig-logterm-rows");
    if (logTermTbody) logTermTbody.innerHTML = "";
    wdLogTermScripts.clear();
    wdLogTermActions.clear();
    wdLogTermTakenCounts.clear();
    selectedWdLogTermRowId = null;
    updateWdEditingLogTermLabel();
    updateWdLogTermScriptEnabled();
}
function updateWdCustomScriptEnabled() {
    const script = document.getElementById("wdconfig-custom-script");
    if (!script) return;
    script.disabled = !selectedWdRowId;
}
function buildWdConfigRawFromSettings() {
    saveWdPanelStateToSelectedRow();
    const miningEnabled = document.getElementById("wdconfig-mining-enabled")?.checked ?? true;
    const miningIntervalEl = document.getElementById("wdconfig-mining-interval");
    const miningInterval = miningIntervalEl ? Math.max(5, Number(miningIntervalEl.value) || 60) : 60;
    const logWatcherEnabled = document.getElementById("wdconfig-logwatcher-enabled")?.checked ?? false;
    const logWatcherIntervalEl = document.getElementById("wdconfig-logwatcher-interval");
    const logWatcherInterval = logWatcherIntervalEl ? Math.max(5, Number(logWatcherIntervalEl.value) || 60) : 60;
    const logTermRows = collectWdLogTermRows();
    const usedSlots = new Set(logTermRows.map(t => t.slot || "all"));
    const logWatcherSlots = (usedSlots.has("all") ? WD_LOG_WATCHER_SLOT_IDS : WD_LOG_WATCHER_SLOT_IDS.filter(s => usedSlots.has(s)))
        .join(",");
    const logWatcherTerms = logTermRows
        .map(t => {
            const actionKeys = Object.entries(t.actions)
                .filter(([, v]) => v)
                .map(([k]) => k)
                .join(",");
            return `${t.contains}|${t.notContains}|${t.severity}|${actionKeys}|${t.slot || "all"}|${t.grace || 1}|${t.cooldown || 0}|${t.stopAfterFails || 0}`;
        })
        .join(";");
    const lines = [
        "# rigcontrol-watchdog.conf - generated from the dashboard's Watchdog Config module",
        "# Each algorithm below owns its own full settings block - click its row",
        "# in the Per-Algorithm Thresholds table above to edit it.",
        "# Mining Watchdog and Log Watcher run as two independent loops - each has its",
        "# own check interval below and is unaffected by the other's cadence or enable state.",
        "# Each log-watcher term owns its own custom script, shown below as a readable",
        "# LOG_WATCHER_TERM_SCRIPT_BEGIN/END block per term (in the same order as the",
        "# terms listed in LOG_WATCHER_TERMS above) - click its row above to edit it.",
        "",
        `MINING_WATCHDOG_ENABLED "${miningEnabled ? "1" : "0"}"`,
        `MINING_INTERVAL_SECONDS "${miningInterval}"`,
        ...WD_GLOBAL_NUMBER_FIELDS.map(([id, key, def]) => `${key} "${wdGlobalNumberValue(id, def)}"`),
        `LOG_WATCHER_ENABLED "${logWatcherEnabled ? "1" : "0"}"`,
        `LOG_WATCHER_INTERVAL_SECONDS "${logWatcherInterval}"`,
        `LOG_WATCHER_SLOTS "${logWatcherSlots}"`,
        `LOG_WATCHER_TERMS "${logWatcherTerms}"`,
        "",
    ];
    logTermRows.forEach((t, idx) => {
        lines.push(`LOG_WATCHER_TERM_SCRIPT_BEGIN ${idx}`);
        lines.push(...(t.customScript || "").split("\n"));
        lines.push("LOG_WATCHER_TERM_SCRIPT_END");
        lines.push("");
    });
    for (const tr of document.querySelectorAll("#wdconfig-rows .wdconfig-row")) {
        const inputs = tr.querySelectorAll(".wdconfig-input");
        const algo = inputs[0].value.trim();
        if (!algo) continue;
        const settings = wdRowSettings.get(tr.dataset.wdRowId) || createDefaultWdRowSettings();
        const scriptLines = (settings.customScript || "").split("\n");
        const trueHashrateHs = Math.round((Number(inputs[1].value) || 0) * getWdHashrateMultiplier());
        const minerName = (tr.querySelector(".wdconfig-miner")?.value || "").trim().replace(/[\[\]:\n]/g, "");
        const dockerName = (tr.querySelector(".wdconfig-docker")?.value || "").trim().replace(/[\[\]:\n]/g, "");
        lines.push(dockerName ? (minerName ? `[docker=${dockerName}:${minerName}:${algo}]` : `[docker=${dockerName}:${algo}]`) : minerName ? `[${minerName}:${algo}]` : `[${algo}]`);
        lines.push(`MIN_HASHRATE_HS "${trueHashrateHs}"`);
        lines.push(`MIN_WATTS_TOTAL "${inputs[2].value}"`);
        lines.push(`MAX_WATTS_TOTAL "${inputs[3].value}"`);
        lines.push(`GRACE_CHECKS "${inputs[4].value}"`);
        lines.push(`COOLDOWN_SECONDS "${inputs[5].value}"`);
        lines.push(`STOP_AFTER_FAILS "${inputs[6].value}"`);
        for (const [id, key] of WD_ACTION_RAW_KEYS) {
            lines.push(`${key} "${settings.actions[id] ? "1" : "0"}"`);
        }
        lines.push("CUSTOM_SCRIPT_BEGIN");
        lines.push(...scriptLines);
        lines.push("CUSTOM_SCRIPT_END");
        lines.push("");
    }
    return lines.join("\n").replace(/\n+$/, "\n");
}
function wrapWdConfigCommand(bareContent) {
    const heredocTag = "RIGCONTROL_WATCHDOG_CONF_EOF";
    return (
        `sudo mkdir -p ${TEMPLATES_CONFIG.watchdog.conf_dir}\n` +
        `tee ${TEMPLATES_CONFIG.watchdog.conf_path} > /dev/null <<'${heredocTag}'\n` +
        bareContent +
        (bareContent.endsWith("\n") ? "" : "\n") +
        heredocTag
    );
}
function stripWdApplyToComment(text) {
    return (text || "").replace(/^# APPLY_TO=.*\n?/, "");
}
function rebuildWdRawFromSettings() {
    const bare = buildWdConfigRawFromSettings();
    let raw = wrapWdConfigCommand(bare);
    if (wdApplyToRigs.size > 0) {
        raw = `# APPLY_TO=${Array.from(wdApplyToRigs).join(",")}\n${raw}`;
    }
    const el = document.getElementById("wdconfig-raw");
    if (el) el.value = raw;
    autoResizeWdRaw();
}
function setWdConfigTab(tab) {
}
function autoResizeWdRaw() {
}
function resetWdTabBodyHeight() {
}
function parseWdAlgoBlock(blockText) {
    const kv = {};
    for (const km of blockText.matchAll(/^([A-Z_]+)\s+"([^"]*)"\s*$/gm)) {
        kv[km[1]] = km[2];
    }
    const scriptMatch = blockText.match(/CUSTOM_SCRIPT_BEGIN\n([\s\S]*?)\nCUSTOM_SCRIPT_END/);
    const customScript = scriptMatch ? scriptMatch[1] : "";
    const actions = {};
    for (const [id, key] of WD_ACTION_RAW_KEYS) {
        actions[id] = kv[key] !== undefined ? kv[key] === "1" : WD_ACTION_CHECKBOX_DEFAULTS[id];
    }
    return {
        minHashrate: Number(kv.MIN_HASHRATE_HS) || 0,
        minWatts: Number(kv.MIN_WATTS_TOTAL) || 0,
        maxWatts: Number(kv.MAX_WATTS_TOTAL) || 0,
        grace: Number(kv.GRACE_CHECKS) || 1,
        cooldown: Number(kv.COOLDOWN_SECONDS) || 0,
        stopAfterFails: kv.STOP_AFTER_FAILS !== undefined ? Math.max(0, Number(kv.STOP_AFTER_FAILS) || 0) : WD_STOP_AFTER_FAILS_DEFAULT,
        settings: {
            actions,
            customScript,
        },
    };
}
function populateWdSettingsFromRaw(rawText) {
    const tbody = document.getElementById("wdconfig-rows");
    if (tbody) tbody.innerHTML = "";
    wdRowSettings.clear();
    selectedWdRowId = null;
    resetWdSettingsToDefaults();
    if (!rawText || !rawText.trim()) {
        selectFirstWdRow();
        return;
    }
    const miningEnabledEl = document.getElementById("wdconfig-mining-enabled");
    if (miningEnabledEl) {
        const mm = rawText.match(/^MINING_WATCHDOG_ENABLED\s+"(\d)"\s*$/m);
        if (mm) miningEnabledEl.checked = mm[1] === "1";
    }
    loadWdGlobalNumberFields(rawText);
    const miningIntervalEl = document.getElementById("wdconfig-mining-interval");
    if (miningIntervalEl) {
        const mim = rawText.match(/^MINING_INTERVAL_SECONDS\s+"(\d+)"\s*$/m);
        miningIntervalEl.value = mim ? Math.max(5, Number(mim[1]) || WD_MINING_INTERVAL_DEFAULT) : WD_MINING_INTERVAL_DEFAULT;
    }
    const logWatcherEnabledEl = document.getElementById("wdconfig-logwatcher-enabled");
    if (logWatcherEnabledEl) {
        const lm = rawText.match(/^LOG_WATCHER_ENABLED\s+"(\d)"\s*$/m);
        if (lm) logWatcherEnabledEl.checked = lm[1] === "1";
    }
    const logWatcherIntervalEl = document.getElementById("wdconfig-logwatcher-interval");
    if (logWatcherIntervalEl) {
        const im = rawText.match(/^LOG_WATCHER_INTERVAL_SECONDS\s+"(\d+)"\s*$/m);
        logWatcherIntervalEl.value = im ? Math.max(5, Number(im[1]) || WD_LOG_WATCHER_INTERVAL_DEFAULT) : WD_LOG_WATCHER_INTERVAL_DEFAULT;
    }
    const legacySharedScriptMatch = rawText.match(/LOG_WATCHER_SCRIPT_BEGIN\n([\s\S]*?)\nLOG_WATCHER_SCRIPT_END/);
    const legacySharedScript = legacySharedScriptMatch ? legacySharedScriptMatch[1] : "";
    wdLogTermScripts.clear();
    wdLogTermActions.clear();
    wdLogTermTakenCounts.clear();
    selectedWdLogTermRowId = null;
    const termScriptBlocks = new Map();
    for (const m of rawText.matchAll(/LOG_WATCHER_TERM_SCRIPT_BEGIN (\d+)\n([\s\S]*?)\nLOG_WATCHER_TERM_SCRIPT_END/g)) {
        termScriptBlocks.set(Number(m[1]), m[2]);
    }
    const termsMatch = rawText.match(/^LOG_WATCHER_TERMS\s+"([^"]*)"\s*$/m);
    if (termsMatch && termsMatch[1]) {
        termsMatch[1].split(";").forEach((entry, entryIdx) => {
            if (!entry.trim()) return;
            const rawParts = entry.split("|");
            let contains, notContains, severityRaw, actionsRaw, slotRaw, legacyScriptB64 = "", graceRaw = "", cooldownRaw = "", stopAfterRaw = "";
            if (rawParts.length >= 8) {
                [contains, notContains, severityRaw, actionsRaw, slotRaw, graceRaw, cooldownRaw, stopAfterRaw] = rawParts;
            } else if (rawParts.length === 7) {
                [contains, notContains, severityRaw, actionsRaw, slotRaw, graceRaw, cooldownRaw] = rawParts;
            } else if (rawParts.length === 6) {
                [contains, notContains, severityRaw, actionsRaw, legacyScriptB64, slotRaw] = rawParts;
            } else {
                const parts = rawParts.slice();
                while (parts.length < 5) parts.push("");
                [contains, notContains, severityRaw, actionsRaw, slotRaw] = parts;
            }
            if (!contains.trim()) return;
            const actionKeys = new Set(actionsRaw.split(",").map(a => a.trim()).filter(Boolean));
            const actions = {};
            for (const [, key] of WD_LOG_TERM_ACTION_DEFS) {
                actions[key] = actionKeys.has(key);
            }
            const customScript = termScriptBlocks.has(entryIdx)
                ? termScriptBlocks.get(entryIdx)
                : (legacyScriptB64 ? b64DecodeUtf8(legacyScriptB64) : legacySharedScript);
            const slot = WD_LOG_WATCHER_SLOT_IDS.includes((slotRaw || "").trim()) ? slotRaw.trim() : "all";
            const grace = Math.max(1, Number(graceRaw) || 1);
            const cooldown = Math.max(0, Number(cooldownRaw) || 0);
            const stopAfterFails = Math.max(0, Number(stopAfterRaw) || 0);
            addWdLogTermRow({
                contains,
                notContains,
                severity: WD_LOG_WATCHER_SEVERITIES.includes(severityRaw) ? severityRaw : "warn",
                actions,
                customScript,
                slot,
                grace,
                cooldown,
                stopAfterFails,
            }, { skipSelect: true, skipRebuild: true });
        });
    }
    selectFirstWdLogTermRow();
    const blockHeaderRe = /^\[(.+?)\]\s*$/gm;
    const blockStarts = [];
    let hm;
    while ((hm = blockHeaderRe.exec(rawText)) !== null) {
        blockStarts.push({ algo: hm[1].trim(), headerIndex: hm.index, headerEnd: hm.index + hm[0].length });
    }
    if (blockStarts.length > 0) {
        for (let i = 0; i < blockStarts.length; i++) {
            const { algo: headerText, headerEnd } = blockStarts[i];
            if (!headerText) continue;
            const colon = headerText.indexOf(":");
            const head = colon > 0 ? headerText.slice(0, colon).trim() : "";
            const isDocker = /^docker=/i.test(head) && head.length > 7;
            const docker = isDocker ? head.slice(7).trim() : "";
            const afterHead = colon > 0 && head ? headerText.slice(colon + 1).trim() : headerText;
            const innerColon = isDocker ? afterHead.indexOf(":") : -1;
            const miner = isDocker ? (innerColon > 0 ? afterHead.slice(0, innerColon).trim() : "") : head;
            const algo = innerColon > 0 ? afterHead.slice(innerColon + 1).trim() : afterHead;
            if (!algo) continue;
            const blockEnd = i + 1 < blockStarts.length ? blockStarts[i + 1].headerIndex : rawText.length;
            const parsed = parseWdAlgoBlock(rawText.slice(headerEnd, blockEnd));
            addWdConfigRow({
                miner,
                docker,
                algo,
                minHashrate: parsed.minHashrate,
                minWatts: parsed.minWatts,
                maxWatts: parsed.maxWatts,
                grace: parsed.grace,
                cooldown: parsed.cooldown,
                stopAfterFails: parsed.stopAfterFails,
            }, { skipRebuild: true, skipSelect: true, settings: parsed.settings });
        }
        selectFirstWdRow();
        return;
    }
    const kv = {};
    for (const km of rawText.matchAll(/^([A-Z_]+)\s+"([^"]*)"\s*$/gm)) {
        kv[km[1]] = km[2];
    }
    const legacyActions = {};
    for (const [id, key] of WD_ACTION_RAW_KEYS) {
        legacyActions[id] = kv[key] !== undefined ? kv[key] === "1" : WD_ACTION_CHECKBOX_DEFAULTS[id];
    }
    const legacyCombinedMap = {
        ACTION_RESTART_SERVICE: ["wdconfig-action-restart-cpu", "wdconfig-action-restart-gpu"],
        ACTION_NOTIFY: ["wdconfig-action-email-notify", "wdconfig-action-sms-notify"],
        ACTION_RESTART_FAN_SERVICE: ["wdconfig-action-restart-fan"],
    };
    for (const [key, ids] of Object.entries(legacyCombinedMap)) {
        if (kv[key] === undefined) continue;
        ids.forEach(id => { legacyActions[id] = kv[key] === "1"; });
    }
    const legacyScriptMatch = rawText.match(/CUSTOM_SCRIPT_BEGIN\n([\s\S]*?)\nCUSTOM_SCRIPT_END/);
    const legacyScript = legacyScriptMatch ? legacyScriptMatch[1] : "";
    for (const line of rawText.split("\n")) {
        const trimmed = line.trim();
        if (!trimmed || trimmed.startsWith("#")) continue;
        const parts = trimmed.split(",").map(p => p.trim());
        if (parts.length !== 5) continue;
        const [algo, minHashrate, minWatts, grace, cooldown] = parts;
        if (!algo || [minHashrate, minWatts, grace, cooldown].some(v => v === "" || isNaN(Number(v)))) continue;
        addWdConfigRow({
            algo,
            minHashrate: Number(minHashrate),
            minWatts: Number(minWatts),
            maxWatts: 0,
            grace: Number(grace),
            cooldown: Number(cooldown),
        }, {
            skipRebuild: true,
            skipSelect: true,
            settings: {
                actions: { ...legacyActions },
                customScript: legacyScript,
            },
        });
    }
    selectFirstWdRow();
}
function buildWdConfigCommand() {
    const rows = collectWdConfigRows();
    if (rows === null) return null;
    const miningEnabled = document.getElementById("wdconfig-mining-enabled")?.checked ?? true;
    if (rows.length === 0 && miningEnabled) {
        alert("Add at least one algorithm row before applying, or uncheck \"Enable Mining Watchdog\" on the Mining tab if you only want the Log Watcher.");
        return null;
    }
    return document.getElementById("wdconfig-raw").value;
}
function sendItWd() {
    if (selectedRigs.size === 0 && wdApplyToRigs.size === 0) {
        alert("No workers selected");
        return;
    }
    const command = buildWdConfigCommand();
    if (command === null) return;
    closeWdConfigModal();
    cmdModalRigOverride = wdApplyToRigs.size > 0 ? Array.from(wdApplyToRigs) : null;
    if (document.getElementById("confirm-wd")?.checked) {
        const input = document.getElementById("cmd-input");
        if (input) input.value = command;
        openCmdModal();
        pendingSendLabel = "Sending watchdog config to {n}";
    } else {
        pendingSendLabel = "Sending watchdog config to {n}";
        sendDirect(command);
    }
}
function autoLoadWdConfigForSelectedRig() {
    pendingWdConfigFetchRig = null;
    if (selectedRigs.size !== 1) return;
    const [rig] = selectedRigs;
    const statusEl = document.getElementById("wdconfig-status");
    pendingWdConfigFetchRig = rig;
    if (statusEl) statusEl.textContent = `Loading current config from ${rig}…`;
    sendCommandToSelectedRigs(`cat ${TEMPLATES_CONFIG.watchdog.conf_path}`, { silent: true }).catch(err => {
        console.error("Failed to request current watchdog config", err);
        if (pendingWdConfigFetchRig === rig) pendingWdConfigFetchRig = null;
        if (statusEl) statusEl.textContent = "";
        alert(`Failed to load current config from ${rig}`);
    });
}
const LOG_WATCHER_TERM_COUNTS_PATH = "/run/rigcontrol/log_watcher_term_counts.json";
function applyLogWatcherTermCounts(countsObj) {
    const rows = Array.from(document.querySelectorAll("#wdconfig-logterm-rows .wdconfig-logterm-row"));
    rows.forEach((tr, idx) => {
        const count = countsObj[String(idx)];
        if (count === undefined) return;
        wdLogTermTakenCounts.set(tr.dataset.wdLogTermRowId, count);
        const cell = tr.querySelector(".wdconfig-logterm-taken");
        if (cell) cell.textContent = count;
    });
}
const MINING_ALGO_COUNTS_PATH = "/run/rigcontrol/mining_watchdog_algo_counts.json";
function applyMiningAlgoCounts(countsObj) {
    const lowerCounts = {};
    for (const [k, v] of Object.entries(countsObj)) lowerCounts[k.toLowerCase()] = v;
    document.querySelectorAll("#wdconfig-rows .wdconfig-row").forEach(tr => {
        const algoOnly = tr.querySelector(".wdconfig-algo")?.value.trim().toLowerCase();
        const minerOnly = (tr.querySelector(".wdconfig-miner")?.value || "").trim().toLowerCase();
        const dockerOnly = (tr.querySelector(".wdconfig-docker")?.value || "").trim().toLowerCase();
        const algo = algoOnly && dockerOnly ? `docker=${dockerOnly}:${minerOnly ? minerOnly + ":" : ""}${algoOnly}` : algoOnly && minerOnly ? `${minerOnly}:${algoOnly}` : algoOnly;
        const cell = tr.querySelector(".wdconfig-taken");
        if (!algo || !cell) return;
        if (lowerCounts[algo] !== undefined) cell.textContent = lowerCounts[algo];
    });
}
function refreshMiningAlgoCounts() {
    const statusEl = document.getElementById("wdconfig-status");
    if (selectedRigs.size !== 1) {
        if (statusEl) statusEl.textContent = "Select one worker to refresh algo counts";
        return;
    }
    const [rig] = selectedRigs;
    pendingMiningCountsFetchRig = rig;
    if (statusEl) statusEl.textContent = `Fetching algo counts from ${rig}…`;
    sendCommandToSelectedRigs(`cat ${MINING_ALGO_COUNTS_PATH}`, { silent: true }).catch(err => {
        console.error("Failed to request mining algo counts", err);
        if (pendingMiningCountsFetchRig === rig) pendingMiningCountsFetchRig = null;
        if (statusEl) statusEl.textContent = "";
        alert(`Failed to fetch algo counts from ${rig}`);
    });
}
function refreshLogWatcherTermCounts() {
    const statusEl = document.getElementById("wdconfig-status");
    if (selectedRigs.size !== 1) {
        if (statusEl) statusEl.textContent = "Select one worker to refresh term counts";
        return;
    }
    const [rig] = selectedRigs;
    pendingLogWatcherCountsFetchRig = rig;
    if (statusEl) statusEl.textContent = `Fetching term counts from ${rig}…`;
    sendCommandToSelectedRigs(`cat ${LOG_WATCHER_TERM_COUNTS_PATH}`, { silent: true }).catch(err => {
        console.error("Failed to request log watcher term counts", err);
        if (pendingLogWatcherCountsFetchRig === rig) pendingLogWatcherCountsFetchRig = null;
        if (statusEl) statusEl.textContent = "";
        alert(`Failed to fetch term counts from ${rig}`);
    });
}
const AGENTCONF_RAW_HEIGHT_KEY = "rigcontrol_agentconf_raw_height";
function restoreAgentConfRawHeight() {
    const el = document.getElementById("agentconf-raw");
    const saved = localStorage.getItem(AGENTCONF_RAW_HEIGHT_KEY);
    if (el && saved) el.style.height = saved;
}
function saveAgentConfRawHeight() {
    const el = document.getElementById("agentconf-raw");
    if (el && el.style.height) localStorage.setItem(AGENTCONF_RAW_HEIGHT_KEY, el.style.height);
}
// Grows a textarea to fit its text without jumping the page scroll
function autoGrowTextareaKeepScroll(el) {
    if (!el) return;
    const saved = [];
    for (let n = el.parentElement; n; n = n.parentElement) {
        if (n.scrollTop || n.scrollLeft) saved.push([n, n.scrollTop, n.scrollLeft]);
    }
    const wx = window.scrollX, wy = window.scrollY;
    const caretTop = el.scrollTop;
    el.style.height = "auto";
    el.style.height = `${el.scrollHeight}px`;
    el.scrollTop = caretTop;
    saved.forEach(([n, t, l]) => { n.scrollTop = t; n.scrollLeft = l; });
    if (window.scrollX !== wx || window.scrollY !== wy) window.scrollTo(wx, wy);
}
function resizeAgentConfRaw() {
    autoGrowTextareaKeepScroll(document.getElementById("agentconf-raw"));
}
const CONF_EDIT_HEREDOC_TAG = "RIGCONTROL_CONF_EDIT_EOF";
function wrapConfEditCommand(confType, bareContent, includeRestart) {
    const cfg = CONF_EDIT_TYPES[confType];
    if (!cfg) return bareContent;
    let command =
        `sudo mkdir -p ${cfg.dir()}\n` +
        `tee ${cfg.path()} > /dev/null <<'${CONF_EDIT_HEREDOC_TAG}'\n` +
        bareContent +
        (bareContent.endsWith("\n") ? "" : "\n") +
        CONF_EDIT_HEREDOC_TAG;
    if (cfg.postCmd) command += `\n${cfg.postCmd()}`;
    if (cfg.reloadCmd) command += `\n${cfg.reloadCmd()}`;
    if (includeRestart && cfg.restartCmd) command += `\n${cfg.restartCmd()}`;
    return command;
}
function unwrapConfEditCommand(text) {
    const tag = CONF_EDIT_HEREDOC_TAG;
    const openIdx = text.indexOf(`<<'${tag}'\n`);
    if (openIdx === -1) return text || "";
    const bodyStart = openIdx + `<<'${tag}'\n`.length;
    const closeIdx = text.indexOf(`\n${tag}`, bodyStart);
    if (closeIdx === -1) return text || "";
    return text.slice(bodyStart, closeIdx) + "\n";
}
let agentconfApplyToRigs = new Set();
function isAgentconfApplyToDropdownOpen() {
    const list = document.getElementById("agentconf-apply-to-list");
    return !!list && !list.classList.contains("hidden");
}
function openAgentconfApplyToDropdown() {
    populateAgentconfApplyToWorkerList();
    document.getElementById("agentconf-apply-to-list")?.classList.remove("hidden");
    positionApplyToDropdown("btn-agentconf-apply-to-toggle", "agentconf-apply-to-list");
}
function closeAgentconfApplyToDropdown() {
    document.getElementById("agentconf-apply-to-list")?.classList.add("hidden");
}
function toggleAgentconfApplyToDropdown() {
    if (isAgentconfApplyToDropdownOpen()) closeAgentconfApplyToDropdown();
    else openAgentconfApplyToDropdown();
}
function updateAgentconfApplyToToggleLabel() {
    const btn = document.getElementById("btn-agentconf-apply-to-toggle");
    if (!btn) return;
    if (agentconfApplyToRigs.size === 0) btn.textContent = "Workers";
    else if (agentconfApplyToRigs.size === 1) btn.textContent = Array.from(agentconfApplyToRigs)[0];
    else btn.textContent = `${agentconfApplyToRigs.size} workers`;
}
function updateAgentconfApplyToWorkersOptionCheckedState() {
    const opt = document.getElementById("agentconf-apply-to-workers-option");
    if (opt) opt.classList.toggle("fs-apply-to-active", agentconfApplyToRigs.size === 0);
}
function populateAgentconfApplyToWorkerList() {
    const container = document.getElementById("agentconf-apply-to-workers");
    if (!container) return;
    container.innerHTML = "";
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs").sort();
    rigNames.forEach((name) => {
        const row = document.createElement("label");
        row.className = "fs-apply-to-worker-row";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        cb.checked = agentconfApplyToRigs.has(name);
        cb.addEventListener("change", () => {
            if (cb.checked) agentconfApplyToRigs.add(name);
            else agentconfApplyToRigs.delete(name);
            updateAgentconfApplyToToggleLabel();
            updateAgentconfApplyToWorkersOptionCheckedState();
            syncAgentconfRawApplyTo();
        });
        const span = document.createElement("span");
        span.textContent = name;
        row.appendChild(cb);
        row.appendChild(span);
        container.appendChild(row);
    });
    updateAgentconfApplyToWorkersOptionCheckedState();
}
function syncAgentconfRawApplyTo() {
    const rawEl = document.getElementById("agentconf-raw");
    if (!rawEl || rawEl.value.trim() === "") return;
    rawEl.value = withApplyToLine(rawEl.value, agentconfApplyToRigs);
    resizeAgentConfRaw();
}
function clearAgentconfApplyToSelection() {
    agentconfApplyToRigs.clear();
    updateAgentconfApplyToToggleLabel();
    populateAgentconfApplyToWorkerList();
    syncAgentconfRawApplyTo();
}
function selectAllAgentconfApplyTo() {
    const rigNames = Object.keys(rigsState || {}).filter(name => name !== "rigs");
    agentconfApplyToRigs = new Set(rigNames);
    updateAgentconfApplyToToggleLabel();
    populateAgentconfApplyToWorkerList();
    syncAgentconfRawApplyTo();
}
function updateConfEditTypeUi() {
    const cfg = CONF_EDIT_TYPES[selectedConfEditType];
    const labelEl = document.getElementById("agentconf-raw-label");
    if (labelEl) labelEl.textContent = cfg ? cfg.path() : "";
    const clearBtn = document.getElementById("btn-agentconf-clear");
    if (clearBtn) clearBtn.style.display = cfg?.isAgent ? "" : "none";
}
function loadDefaultConfEditTemplate() {
    if (selectedConfEditType !== "agent.conf") return;
    const rawEl = document.getElementById("agentconf-raw");
    const includeRestart = document.getElementById("agentconf-restart-after-apply")?.checked ?? false;
    if (rawEl) rawEl.value = withApplyToLine(wrapConfEditCommand("agent.conf", AGENT_CONF_DEFAULT_TEMPLATE, includeRestart), agentconfApplyToRigs);
    resizeAgentConfRaw();
    const statusEl = document.getElementById("agentconf-status");
    if (statusEl) statusEl.textContent = "Loaded blank example template (not read from any worker)";
}
function autoLoadConfForSelectedRig() {
    pendingAgentConfFetchRig = null;
    const statusEl = document.getElementById("agentconf-status");
    const confType = selectedConfEditType;
    const confLabel = LOGS_TYPE_LABELS[confType] || confType;
    const targetRigs = agentconfApplyToRigs.size > 0 ? agentconfApplyToRigs : selectedRigs;
    if (targetRigs.size !== 1) {
        return;
    }
    const [rig] = targetRigs;
    pendingAgentConfFetchRig = rig;
    if (statusEl) statusEl.textContent = `Loading current ${confLabel} from ${rig}…`;
    const catCmd = LOGS_COMMAND_BUILDERS[confType]?.() || `cat ${CONF_EDIT_TYPES[confType]?.path() ?? ""}`;
    cmdModalRigOverride = [rig];
    sendCommandToSelectedRigs(catCmd, { silent: true }).catch(err => {
        console.error(`Failed to request current ${confLabel}`, err);
        if (pendingAgentConfFetchRig === rig) pendingAgentConfFetchRig = null;
        if (statusEl) statusEl.textContent = "";
        alert(`Failed to load current ${confLabel} from ${rig}`);
    });
}
function restartAgentOnTargetRigs() {
    const statusEl = document.getElementById("agentconf-status");
    const targetRigs = agentconfApplyToRigs.size > 0 ? Array.from(agentconfApplyToRigs) : Array.from(selectedRigs);
    if (targetRigs.length === 0) {
        alert("No workers selected");
        return;
    }
    if (!confirm(`Restart the agent on ${targetRigs.join(", ")}?`)) return;
    const cmd = TEMPLATES_CONFIG.agentconf.restart_command;
    cmdModalRigOverride = targetRigs;
    if (statusEl) statusEl.textContent = `Restarting agent on ${targetRigs.join(", ")}…`;
    setActionOutputLabel("Restarting the agent on {n}");
    sendDirect(cmd).then((res) => {
        if (res === null) { if (statusEl) statusEl.textContent = ""; return; }
        if (statusEl) statusEl.textContent = `Agent restart sent to ${targetRigs.join(", ")} (the worker reconnects in a few seconds)`;
    }).catch(err => {
        console.error("Agent restart failed", err);
        if (statusEl) statusEl.textContent = "";
        alert(`Failed to send agent restart to ${targetRigs.join(", ")}`);
    });
}
function buildConfEditCommand() {
    return document.getElementById("agentconf-raw")?.value ?? "";
}
function sendItConfEdit() {
    const confType = selectedConfEditType;
    const confLabel = LOGS_TYPE_LABELS[confType] || confType;
    const command = withApplyToLine(buildConfEditCommand(), agentconfApplyToRigs);
    if (!command.trim()) {
        alert(`${confLabel} content is empty`);
        return;
    }
    const overrideRigs = agentconfApplyToRigs.size > 0 ? Array.from(agentconfApplyToRigs) : null;
    const targetLabel = overrideRigs ? overrideRigs.join(", ") : Array.from(selectedRigs).join(", ");
    const input = document.getElementById("cmd-input");
    const statusEl = document.getElementById("agentconf-status");
    cmdModalRigOverride = overrideRigs;
    if (document.getElementById("confirm-agentconf")?.checked) {
        if (input) input.value = command;
        openCmdModal();
        pendingSendLabel = `Sending ${confLabel} to {n}`;
    } else {
        const targetRigsForReply = overrideRigs || Array.from(selectedRigs);
        pendingAgentConfApplyRigs = new Set(targetRigsForReply);
        pendingAgentConfApplyLabel = confLabel;
        if (statusEl) statusEl.textContent = `Sending ${confLabel} to ${targetLabel}…`;
        pendingSendLabel = `Sending ${confLabel} to {n}`;
        sendDirect(command).then((result) => {
            if (result === null) {
                pendingAgentConfApplyRigs.clear();
            }
        });
    }
}
function resizeTemplatesConfigRaw() {
    autoGrowTextareaKeepScroll(document.getElementById("templates-config-raw"));
}
function scrollTemplatesPage(toBottom) {
    const rawEl = document.getElementById("templates-config-raw");
    if (!rawEl) return;
    for (let n = rawEl.parentElement; n; n = n.parentElement) {
        if (toBottom) { if (n.scrollHeight > n.clientHeight) n.scrollTop = n.scrollHeight; }
        else if (n.scrollTop) n.scrollTop = 0;
    }
    window.scrollTo(0, toBottom ? document.documentElement.scrollHeight : 0);
}
function scrollTemplatesConfigTop() { scrollTemplatesPage(false); }
function scrollTemplatesConfigBottom() { scrollTemplatesPage(true); }
function loadTemplatesConfigTab() {
    const rawEl = document.getElementById("templates-config-raw");
    const statusEl = document.getElementById("templates-config-status");
    if (statusEl) statusEl.textContent = "Loading templates.json from server…";
    fetch(`${API}/api/templates-config`)
        .then(res => {
            if (!res.ok) throw new Error(`HTTP ${res.status}`);
            return res.json();
        })
        .then(data => {
            if (rawEl) rawEl.value = data.content ?? "";
            resizeTemplatesConfigRaw();
            if (statusEl) statusEl.textContent = "Loaded from server";
            scrollTemplatesConfigTop();
        })
        .catch(err => {
            console.error("Failed to load templates.json", err);
            if (statusEl) statusEl.textContent = "";
            alert("Failed to load templates.json from server");
        });
}
const TEMPLATE_MINER_EXAMPLE = {
    "myminer": {
        algo_flag: "--algo",
        url_mode: "full",
        pool_join: "repeat",
        pool_template: "--pool %POOL% --user %WALLET% --pass %PASS%",
        api_host: "127.0.0.1",
        api_port: "4444",
        api_args: "--api-host %API_HOST% --api-port %API_PORT%",
        bin: "myminer",
        install_url: "https://example.com/releases/v%VERSION%/myminer-%VERSION%-linux-x64.tar.gz",
        version: "1.0.0",
        log_path: "/run/rigcontrol/%SLOT%_miner.log",
        log_style: "generic",
    },
};
function validateKnownMinerTemplateText(text) {
    let obj;
    try {
        obj = JSON.parse(text);
    } catch (err) {
        return { ok: false, message: "Not valid JSON: " + err.message };
    }
    if (!obj || typeof obj !== "object" || Array.isArray(obj) || Object.keys(obj).length === 0) {
        return { ok: false, message: "Expected an object like {\"minername\": { ... }}" };
    }
    const strFields = ["algo_flag", "pool_template", "suffix_template", "api_host", "api_args"];
    for (const [name, def] of Object.entries(obj)) {
        if (!name.trim() || name !== name.trim()) return { ok: false, message: "Miner name is empty or has spaces around it" };
        if (!def || typeof def !== "object" || Array.isArray(def)) return { ok: false, message: `"${name}" must be an object` };
        for (const f of ["url_mode", "pool_join", "pool_template"]) {
            if (typeof def[f] !== "string" || !def[f].trim()) return { ok: false, message: `"${name}": ${f} is required ( text )` };
        }
        if (typeof def.algo_flag !== "string") return { ok: false, message: `"${name}": algo_flag is required ( text, "" if the miner has no algo flag )` };
        if (!["full", "bare"].includes(def.url_mode)) return { ok: false, message: `"${name}": url_mode must be full or bare` };
        if (!["repeat", "comma", "space"].includes(def.pool_join)) return { ok: false, message: `"${name}": pool_join must be repeat, comma or space` };
        if (!def.pool_template.includes("%POOL%")) return { ok: false, message: `"${name}": pool_template needs %POOL%` };
        for (const f of strFields) {
            if (def[f] !== undefined && typeof def[f] !== "string") return { ok: false, message: `"${name}": ${f} must be text` };
        }
        if (def.api_port !== undefined && !/^\d{1,5}$/.test(String(def.api_port))) return { ok: false, message: `"${name}": api_port must be a port number` };
        if (def.api_port !== undefined && (Number(def.api_port) < 1 || Number(def.api_port) > 65535)) return { ok: false, message: `"${name}": api_port must be 1-65535` };
        if (def.api_args && /%API_PORT%/.test(def.api_args) && def.api_port === undefined) return { ok: false, message: `"${name}": api_args uses %API_PORT% but api_port is not set` };
        if (def.api_args && /%API_HOST%/.test(def.api_args) && def.api_host === undefined) return { ok: false, message: `"${name}": api_args uses %API_HOST% but api_host is not set` };
        for (const svc of ["cpu", "gpu", "aux"]) {
            const v = def["api_port_" + svc];
            if (v !== undefined && (!/^\d{1,5}$/.test(String(v)) || Number(v) < 1 || Number(v) > 65535)) return { ok: false, message: `"${name}": api_port_${svc} must be a port number` };
        }
        for (const f of ["bin", "install_url", "install_sha256_url", "log_path", "log_style", "version"]) {
            if (def[f] !== undefined && typeof def[f] !== "string") return { ok: false, message: `"${name}": ${f} must be text` };
        }
        if (def.install_url && def.install_url.includes("%VERSION%") && !String(def.version || "").trim()) return { ok: false, message: `"${name}": install_url uses %VERSION% but version is not set` };
        if (def.version && !/^[A-Za-z0-9._-]+$/.test(def.version)) return { ok: false, message: `"${name}": version may only have letters, digits . _ -` };
        if (def.install_url && !/^https?:\/\/\S+$/.test(def.install_url)) return { ok: false, message: `"${name}": install_url must be an http(s) link` };
        if (def.install_sha256_url && !/^(https?:\/\/\S+|%INSTALL_URL%\S*)$/.test(def.install_sha256_url)) return { ok: false, message: `"${name}": install_sha256_url must be an http(s) link or start with %INSTALL_URL%` };
        if (def.install_sha256_url && def.install_sha256_url.includes("%VERSION%") && !String(def.version || "").trim()) return { ok: false, message: `"${name}": install_sha256_url uses %VERSION% but version is not set` };
        if (def.bin && !/^[A-Za-z0-9._-]+$/.test(def.bin)) return { ok: false, message: `"${name}": bin may only have letters, digits . _ -` };
        if (def.log_style && !["blocks", "generic"].includes(def.log_style)) return { ok: false, message: `"${name}": log_style must be blocks or generic` };
        if (!def.api_port && !def.log_path && !def.log_style) { /* no stats source, allowed */ }
        const known = new Set([...strFields, "url_mode", "pool_join", "api_port", "api_port_cpu", "api_port_gpu", "api_port_aux", "bin", "install_url", "install_sha256_url", "log_path", "log_style", "version"]);
        const extra = Object.keys(def).filter((k) => !known.has(k));
        if (extra.length) return { ok: false, message: `"${name}": unknown field ${extra.join(", ")}` };
    }
    return { ok: true, obj, message: `OK: ${Object.keys(obj).join(", ")}` };
}
function setTemplatesMinerStatus(text) {
    const el = document.getElementById("templates-miner-status");
    if (el) el.textContent = text;
}
function templatesCurrentKnownMiners() {
    try {
        const cfg = JSON.parse(document.getElementById("templates-config-raw")?.value || "");
        if (cfg && cfg.known_miners && typeof cfg.known_miners === "object") return cfg.known_miners;
    } catch (e) { /* the text below is not valid JSON, use what the dashboard loaded */ }
    return TEMPLATES_CONFIG.known_miners || {};
}
function populateTemplatesMinerSelect() {
    const sel = document.getElementById("templates-miner-select");
    if (!sel) return;
    sel.innerHTML = "";
    const first = document.createElement("option");
    first.value = "";
    first.textContent = "New template ( example )";
    sel.appendChild(first);
    Object.keys(templatesCurrentKnownMiners()).sort((a, b) => a.localeCompare(b)).forEach((name) => {
        const opt = document.createElement("option");
        opt.value = name;
        opt.textContent = name;
        sel.appendChild(opt);
    });
}
function onTemplatesMinerSelect() {
    const sel = document.getElementById("templates-miner-select");
    const ta = document.getElementById("templates-miner-text");
    if (!sel || !ta) return;
    const name = sel.value;
    const def = name ? templatesCurrentKnownMiners()[name] : null;
    ta.value = JSON.stringify(name && def ? { [name]: def } : TEMPLATE_MINER_EXAMPLE, null, 4);
    setTemplatesMinerStatus(name ? `Loaded "${name}"` : "");
}
const TEMPLATES_REPO_DEFAULT_URL = "https://raw.githubusercontent.com/greenfirn/RigControl-public/main/static/config/templates.json";
async function resetTemplatesMiner() {
    const sel = document.getElementById("templates-miner-select");
    const ta = document.getElementById("templates-miner-text");
    const name = sel ? sel.value : "";
    if (!name || !ta) {
        onTemplatesMinerSelect();
        return;
    }
    setTemplatesMinerStatus("Loading the repo default from GitHub...");
    try {
        const res = await fetch(TEMPLATES_REPO_DEFAULT_URL, { cache: "no-cache" });
        if (!res.ok) throw new Error("HTTP " + res.status);
        const repo = await res.json();
        const def = repo && repo.known_miners ? repo.known_miners[name] : null;
        if (!def) {
            onTemplatesMinerSelect();
            setTemplatesMinerStatus(`"${name}" is not in the repo defaults, reloaded as it is now`);
            return;
        }
        ta.value = JSON.stringify({ [name]: def }, null, 4);
        setTemplatesMinerStatus(`"${name}" set to the repo default, press Apply to use it`);
    } catch (err) {
        setTemplatesMinerStatus("Could not load the repo default from GitHub ( " + err.message + " )");
    }
}
function deleteTemplatesMiner() {
    const sel = document.getElementById("templates-miner-select");
    const name = sel ? sel.value : "";
    if (!name) {
        setTemplatesMinerStatus("Pick a template to delete");
        return;
    }
    const rawEl = document.getElementById("templates-config-raw");
    let cfg;
    try {
        cfg = JSON.parse(rawEl?.value || "");
    } catch (err) {
        alert("The templates.json text below is not valid JSON, fix it first: " + err.message);
        return;
    }
    if (!cfg.known_miners || cfg.known_miners[name] === undefined) {
        setTemplatesMinerStatus(`"${name}" is not in known_miners`);
        return;
    }
    if (!confirm(`Remove the "${name}" template from the templates.json text? ( press Apply in the tab to save it on the server )`)) return;
    delete cfg.known_miners[name];
    rawEl.value = JSON.stringify(cfg, null, 4);
    resizeTemplatesConfigRaw();
    const statusEl = document.getElementById("templates-config-status");
    if (statusEl) statusEl.textContent = `"${name}" removed below, not saved yet - press Apply to save it on the server`;
    populateTemplatesMinerSelect();
    onTemplatesMinerSelect();
    setTemplatesMinerStatus(`Removed "${name}"`);
}
function openTemplatesMinerModal() {
    const ta = document.getElementById("templates-miner-text");
    populateTemplatesMinerSelect();
    if (ta && !ta.value.trim()) ta.value = JSON.stringify(TEMPLATE_MINER_EXAMPLE, null, 4);
    setTemplatesMinerStatus("");
    document.getElementById("templates-miner-modal")?.classList.remove("hidden");
}
function closeTemplatesMinerModal() {
    document.getElementById("templates-miner-modal")?.classList.add("hidden");
}
function testTemplatesMiner() {
    const res = validateKnownMinerTemplateText(document.getElementById("templates-miner-text")?.value || "");
    setTemplatesMinerStatus(res.message);
    return res;
}
function applyTemplatesMiner() {
    const res = testTemplatesMiner();
    if (!res.ok) return;
    const rawEl = document.getElementById("templates-config-raw");
    let cfg;
    try {
        cfg = JSON.parse(rawEl?.value || "");
    } catch (err) {
        alert("The templates.json text below is not valid JSON, fix it first: " + err.message);
        return;
    }
    if (!cfg.known_miners || typeof cfg.known_miners !== "object") cfg.known_miners = {};
    const existing = Object.keys(res.obj).filter((n) => cfg.known_miners[n] !== undefined);
    if (existing.length && !confirm("Replace the existing template(s): " + existing.join(", ") + "?")) return;
    Object.assign(cfg.known_miners, res.obj);
    rawEl.value = JSON.stringify(cfg, null, 4);
    resizeTemplatesConfigRaw();
    const statusEl = document.getElementById("templates-config-status");
    if (statusEl) statusEl.textContent = "Template added below, not saved yet - press Apply to save it on the server";
    const names = Object.keys(res.obj);
    populateTemplatesMinerSelect();
    const sel = document.getElementById("templates-miner-select");
    if (sel && names.length === 1) sel.value = names[0];
    setTemplatesMinerStatus(`Applied: ${names.join(", ")} ( not saved on the server yet )`);
}
const TEMPLATES_COIN_LISTS = {
    algocoin: {
        title: "Add/Edit algo to coin",
        example: { "my-algo": "COIN" },
        help: 'One entry per algo: the key is the algo name ( lower case, e.g. <code>rx/zecnero2</code> ), the value is the coin ticker ( upper case ). Several can be added at once. This is <code>flightsheet_derivation.algo_to_coin</code>, the flightsheet builder uses it to name the coin from the algo. Test checks the format, Apply adds it to the templates.json text ( then press Apply there to save it on the server ).',
    },
    poolhint: {
        title: "Add/Edit pool coin hints",
        example: [["my-pool-word", "COIN"]],
        help: 'A list of <code>["word", "COIN"]</code> pairs: when the pool url / name contains the lower case word, the coin is used. This is <code>flightsheet_derivation.pool_coin_hints</code>. The first matching hint wins. Test checks the format, Apply adds it to the templates.json text ( an existing word is replaced in place, a new one is added at the end ), then press Apply there to save it on the server.',
    },
};
let tcKindNow = "algocoin";
function tcStatus(kind, text) {
    const el = document.getElementById(`templates-coin-status`);
    if (el) el.textContent = text;
}
function tcCfg(showAlert) {
    try {
        const cfg = JSON.parse(document.getElementById("templates-config-raw")?.value || "");
        if (!cfg.flightsheet_derivation || typeof cfg.flightsheet_derivation !== "object") cfg.flightsheet_derivation = {};
        return cfg;
    } catch (err) {
        if (showAlert) alert("The templates.json text below is not valid JSON, fix it first: " + err.message);
        return null;
    }
}
function tcPairs(kind, fd) {
    if (kind === "poolhint") {
        return (Array.isArray(fd.pool_coin_hints) ? fd.pool_coin_hints : []).map((p) => [String(p[0]), String(p[1])]);
    }
    const m = fd.algo_to_coin && typeof fd.algo_to_coin === "object" ? fd.algo_to_coin : {};
    return Object.keys(m).sort((a, b) => a.localeCompare(b)).map((k) => [k, String(m[k])]);
}
function tcEntryJson(kind, pair) {
    if (!pair) return JSON.stringify(TEMPLATES_COIN_LISTS[kind].example, null, 4);
    return JSON.stringify(kind === "poolhint" ? [[pair[0], pair[1]]] : { [pair[0]]: pair[1] }, null, 4);
}
function tcPopulate(kind, selectKey) {
    const sel = document.getElementById(`templates-coin-select`);
    if (!sel) return;
    const cfg = tcCfg(false);
    sel.innerHTML = "";
    const first = document.createElement("option");
    first.value = "";
    first.textContent = "New entry ( example )";
    sel.appendChild(first);
    (cfg ? tcPairs(kind, cfg.flightsheet_derivation) : []).forEach(([k, c]) => {
        const opt = document.createElement("option");
        opt.value = k;
        opt.textContent = `${k}  ->  ${c}`;
        sel.appendChild(opt);
    });
    sel.value = selectKey && [...sel.options].some((o) => o.value === selectKey) ? selectKey : "";
    tcOnSelect(kind);
}
function tcOnSelect(kind) {
    const sel = document.getElementById(`templates-coin-select`);
    const ta = document.getElementById(`templates-coin-text`);
    if (!sel || !ta) return;
    const cfg = tcCfg(false);
    const pair = sel.value && cfg ? tcPairs(kind, cfg.flightsheet_derivation).find((p) => p[0] === sel.value) : null;
    ta.value = tcEntryJson(kind, pair);
    tcStatus(kind, pair ? `Loaded "${pair[0]}"` : "");
}
function tcValidate(kind, text) {
    let obj;
    try {
        obj = JSON.parse(text);
    } catch (err) {
        return { ok: false, message: "Not valid JSON: " + err.message };
    }
    const pairs = [];
    if (kind === "poolhint") {
        if (!Array.isArray(obj) || !obj.length) return { ok: false, message: 'Needs a list like [["word", "COIN"]]' };
        for (const p of obj) {
            if (!Array.isArray(p) || p.length !== 2 || typeof p[0] !== "string" || typeof p[1] !== "string" || !p[0].trim() || !p[1].trim()) {
                return { ok: false, message: 'Each hint must be ["word", "COIN"]' };
            }
            pairs.push([p[0].trim().toLowerCase(), p[1].trim().toUpperCase()]);
        }
    } else {
        if (!obj || typeof obj !== "object" || Array.isArray(obj) || !Object.keys(obj).length) return { ok: false, message: 'Needs an object like {"algo": "COIN"}' };
        for (const k of Object.keys(obj)) {
            if (typeof obj[k] !== "string" || !k.trim() || !obj[k].trim()) return { ok: false, message: `"${k}" needs a coin ticker text` };
            pairs.push([k.trim().toLowerCase(), obj[k].trim().toUpperCase()]);
        }
    }
    return { ok: true, message: `Format ok: ${pairs.map((p) => p[0]).join(", ")}`, pairs };
}
function tcTest(kind) {
    const res = tcValidate(kind, document.getElementById(`templates-coin-text`)?.value || "");
    tcStatus(kind, res.message);
    return res;
}
function tcWrite(cfg, msg) {
    const rawEl = document.getElementById("templates-config-raw");
    rawEl.value = JSON.stringify(cfg, null, 4);
    resizeTemplatesConfigRaw();
    const statusEl = document.getElementById("templates-config-status");
    if (statusEl) statusEl.textContent = msg + " below, not saved yet - press Apply to save it on the server";
}
function tcApply(kind) {
    const res = tcTest(kind);
    if (!res.ok) return;
    const cfg = tcCfg(true);
    if (!cfg) return;
    const fd = cfg.flightsheet_derivation;
    const existing = tcPairs(kind, fd).map((p) => p[0]);
    const clash = res.pairs.map((p) => p[0]).filter((k) => existing.includes(k));
    if (clash.length && !confirm("Replace the existing entr" + (clash.length > 1 ? "ies" : "y") + ": " + clash.join(", ") + "?")) return;
    if (kind === "poolhint") {
        const list = Array.isArray(fd.pool_coin_hints) ? fd.pool_coin_hints : [];
        res.pairs.forEach(([k, c]) => {
            const idx = list.findIndex((p) => String(p[0]) === k);
            if (idx >= 0) list[idx] = [k, c];
            else list.push([k, c]);
        });
        fd.pool_coin_hints = list;
    } else {
        const m = fd.algo_to_coin && typeof fd.algo_to_coin === "object" ? fd.algo_to_coin : {};
        res.pairs.forEach(([k, c]) => { m[k] = c; });
        fd.algo_to_coin = m;
    }
    tcWrite(cfg, "Entry added");
    const names = res.pairs.map((p) => p[0]);
    tcPopulate(kind, names.length === 1 ? names[0] : "");
    tcStatus(kind, `Applied: ${names.join(", ")} ( not saved on the server yet )`);
}
function tcDelete(kind) {
    const sel = document.getElementById(`templates-coin-select`);
    const name = sel ? sel.value : "";
    if (!name) {
        tcStatus(kind, "Pick an entry to delete");
        return;
    }
    const cfg = tcCfg(true);
    if (!cfg) return;
    if (!confirm(`Remove "${name}" from the templates.json text? ( press Apply in the tab to save it on the server )`)) return;
    const fd = cfg.flightsheet_derivation;
    if (kind === "poolhint") {
        fd.pool_coin_hints = (Array.isArray(fd.pool_coin_hints) ? fd.pool_coin_hints : []).filter((p) => String(p[0]) !== name);
    } else if (fd.algo_to_coin) {
        delete fd.algo_to_coin[name];
    }
    tcWrite(cfg, `"${name}" removed`);
    tcPopulate(kind, "");
    tcStatus(kind, `Removed "${name}"`);
}
async function tcReset(kind) {
    const sel = document.getElementById(`templates-coin-select`);
    const ta = document.getElementById(`templates-coin-text`);
    const name = sel ? sel.value : "";
    if (!name || !ta) {
        tcOnSelect(kind);
        return;
    }
    tcStatus(kind, "Loading the repo default from GitHub...");
    try {
        const res = await fetch(TEMPLATES_REPO_DEFAULT_URL, { cache: "no-cache" });
        if (!res.ok) throw new Error("HTTP " + res.status);
        const repo = await res.json();
        const pair = tcPairs(kind, (repo && repo.flightsheet_derivation) || {}).find((p) => p[0] === name);
        if (!pair) {
            tcOnSelect(kind);
            tcStatus(kind, `"${name}" is not in the repo defaults, reloaded as it is now`);
            return;
        }
        ta.value = tcEntryJson(kind, pair);
        tcStatus(kind, `"${name}" set to the repo default, press Apply to use it`);
    } catch (err) {
        tcStatus(kind, "Could not load the repo default from GitHub ( " + err.message + " )");
    }
}
function tcOpen(kind) {
    tcKindNow = kind;
    const def = TEMPLATES_COIN_LISTS[kind];
    const titleEl = document.getElementById("templates-coin-title");
    if (titleEl) titleEl.textContent = def.title;
    const helpEl = document.getElementById("templates-coin-help");
    if (helpEl) helpEl.innerHTML = def.help;
    tcPopulate(kind, "");
    tcStatus(kind, "");
    document.getElementById("templates-coin-modal")?.classList.remove("hidden");
}
function tcClose(kind) {
    document.getElementById("templates-coin-modal")?.classList.add("hidden");
}
const TEMPLATES_BUILTIN_REPOS = {
    "xmrig": "xmrig/xmrig", "bzminer": "bzminer/bzminer", "wildrig-multi": "andru-kun/wildrig-multi", "wildrig-ng": "andru-kun/wildrig-ng",
    "srbminer": "doktor83/SRBMiner-Multi", "srbminer-multi": "doktor83/SRBMiner-Multi", "srbminer-gpu": "doktor83/SRBMiner-Multi",
    "srbminer-cpu": "doktor83/SRBMiner-Multi", "srbminer-multi-cpu": "doktor83/SRBMiner-Multi", "rigel": "rigelminer/rigel",
    "lolminer": "Lolliedieb/lolMiner-releases", "onezerominer": "OneZeroMiner/OneZeroMiner", "gminer": "develsoftware/GMinerRelease",
    "teamredminer": "todxx/teamredminer", "trex": "trexminer/T-Rex", "t-rex": "trexminer/T-Rex",
};
const TEMPLATES_BUILTIN_STRIP_V = ["xmrig", "onezerominer", "teamredminer"];
function templatesMinerRepo(name, def) {
    const m = String((def && def.install_url) || "").match(/^https:\/\/github\.com\/([^/]+\/[^/]+)\/releases\/download\//);
    if (m) return { repo: m[1], stripV: String(def.install_url).includes("v%VERSION%") };
    if (TEMPLATES_BUILTIN_REPOS[name]) return { repo: TEMPLATES_BUILTIN_REPOS[name], stripV: TEMPLATES_BUILTIN_STRIP_V.includes(name) };
    return null;
}
async function templatesLatestTag(repo) {
    const hdr = { Accept: "application/vnd.github+json" };
    let res = await fetch(`https://api.github.com/repos/${repo}/releases/latest`, { headers: hdr });
    if (res.ok) {
        const j = await res.json();
        if (j && j.tag_name) return j.tag_name;
    } else if (res.status !== 404) {
        throw new Error(`HTTP ${res.status}${res.status === 403 ? " ( GitHub rate limit, try later )" : ""}`);
    }
    res = await fetch(`https://api.github.com/repos/${repo}/releases?per_page=10`, { headers: hdr });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const rel = (await res.json()).find((r) => !r.draft && r.tag_name);
    return rel ? rel.tag_name : null;
}
async function updateTemplatesMinerVersions() {
    const rawEl = document.getElementById("templates-config-raw");
    const statusEl = document.getElementById("templates-config-status");
    const btn = document.getElementById("btn-templates-update-versions");
    let cfg;
    try {
        cfg = JSON.parse(rawEl?.value || "");
    } catch (err) {
        alert(`Not valid JSON: ${err.message}`);
        return;
    }
    const known = cfg && cfg.known_miners;
    if (!known || typeof known !== "object" || Array.isArray(known)) {
        alert("known_miners not found in the templates.json text");
        return;
    }
    if (btn) btn.disabled = true;
    const cache = {};
    const lines = [];
    let changed = 0, failed = 0;
    try {
        for (const [name, def] of Object.entries(known)) {
            const info = templatesMinerRepo(name, def);
            if (!info || !def || typeof def !== "object") continue;
            if (statusEl) statusEl.textContent = `Checking ${name} ( ${info.repo} )...`;
            if (!(info.repo in cache)) {
                try { cache[info.repo] = await templatesLatestTag(info.repo); }
                catch (err) { cache[info.repo] = null; lines.push(`${info.repo}: ${err.message}`); }
            }
            const tag = cache[info.repo];
            if (!tag) { failed++; continue; }
            const next = info.stripV ? tag.replace(/^[vV]/, "") : tag;
            if (def.version !== next) {
                lines.push(`${name}: ${def.version || "-"} -> ${next}`);
                def.version = next;
                changed++;
            }
        }
        if (changed) {
            rawEl.value = JSON.stringify(cfg, null, 4) + "\n";
            autoGrowTextareaKeepScroll(rawEl);
        }
        const msg = changed
            ? `${changed} version(s) updated in the text below, not saved yet - press Apply to save${failed ? `, ${failed} could not be checked` : ""}`
            : (failed ? `No changes, ${failed} could not be checked` : "All miner template versions are up to date");
        if (statusEl) statusEl.textContent = msg;
        if (lines.length) alert(`${msg}\n\n${lines.join("\n")}`);
    } finally {
        if (btn) btn.disabled = false;
    }
}
function templatesAgentApiKeys(name, def) {
    const out = [];
    const lower = String(name || "").toLowerCase();
    const host = String(def.api_host || "127.0.0.1").trim() || "127.0.0.1";
    const add = (base, port) => {
        if (/^\d{1,5}$/.test(String(port || ""))) out.push([base, host, String(port)]);
    };
    if (lower === "xmrig") {
        add("XMRIG_CPU", def.api_port_cpu || def.api_port);
        add("XMRIG_GPU", def.api_port_gpu || def.api_port);
        return out;
    }
    let base;
    if (lower.startsWith("srbminer")) base = lower.includes("cpu") ? "SRBMINER_CPU" : "SRBMINER";
    else if (lower === "wildrig-ng") base = "WILDRIG_NG";
    else if (lower.startsWith("wildrig")) base = "WILDRIG";
    else if (lower === "t-rex" || lower === "trex") base = "TREX";
    else base = lower.replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "").toUpperCase();
    if (base) add(base, def.api_port);
    return out;
}
function buildAgentApiConfCommand(known) {
    const seen = new Set();
    const lines = [];
    for (const [name, def] of Object.entries(known || {})) {
        if (!def || typeof def !== "object") continue;
        for (const [base, host, port] of templatesAgentApiKeys(name, def)) {
            if (seen.has(base)) continue;
            seen.add(base);
            lines.push(`${base}_API_HOST=${host}`, `${base}_API_PORT=${port}`);
        }
    }
    if (!lines.length) return "";
    return [
        'f=/etc/rigcontrol/rigcontrol-agent.conf',
        'sudo touch "$f" && sudo sed -i -e \'$a\\\' "$f"',
        `for kv in ${lines.map((l) => `"${l}"`).join(" ")}; do`,
        '    k="${kv%%=*}"',
        '    if grep -q "^${k}=" "$f"; then sudo sed -i "s|^${k}=.*|${kv}|" "$f"; else echo "$kv" | sudo tee -a "$f" > /dev/null; fi',
        'done',
        'grep -E "_API_(HOST|PORT)=" "$f"',
    ].join("\n");
}
async function copyTemplatesAgentApiCmd() {
    const statusEl = document.getElementById("templates-config-status");
    const btn = document.getElementById("btn-templates-copy-api-cmd");
    const cmd = buildAgentApiConfCommand(templatesCurrentKnownMiners());
    if (!cmd) {
        if (statusEl) statusEl.textContent = "No known miner template has an api_port";
        return;
    }
    await wdCopyText(cmd, btn);
    const n = (cmd.match(/_API_PORT=/g) || []).length;
    if (statusEl) statusEl.textContent = `Copied: sets ${n} miner api host / port in /etc/rigcontrol/rigcontrol-agent.conf, run it on the worker`;
}
function applyTemplatesConfig() {
    const rawEl = document.getElementById("templates-config-raw");
    const statusEl = document.getElementById("templates-config-status");
    const content = rawEl?.value ?? "";
    let parsed;
    try {
        parsed = JSON.parse(content);
    } catch (err) {
        if (statusEl) statusEl.textContent = `Not valid JSON: ${err.message}`;
        alert(`Not valid JSON: ${err.message}`);
        return;
    }
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        if (statusEl) statusEl.textContent = "Top level must be a JSON object";
        alert("Top level must be a JSON object");
        return;
    }
    if (statusEl) statusEl.textContent = "JSON OK";
    if (parsed.known_miners !== undefined) {
        const km = parsed.known_miners;
        const kmCheck = (km && typeof km === "object" && !Array.isArray(km))
            ? (Object.keys(km).length ? validateKnownMinerTemplateText(JSON.stringify(km)) : { ok: true })
            : { ok: false, message: "known_miners must be an object" };
        if (!kmCheck.ok) {
            if (statusEl) statusEl.textContent = `known_miners: ${kmCheck.message}`;
            if (!confirm(`known_miners check failed:\n${kmCheck.message}\n\nSave anyway?`)) return;
        }
    }
    if (!confirm("Save this content to templates.json on the server? This affects every dashboard and rig, not just this one.")) {
        return;
    }
    if (statusEl) statusEl.textContent = "Saving…";
    fetch(`${API}/api/templates-config/save`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ content }),
    })
        .then(async res => {
            const data = await res.json().catch(() => ({}));
            if (!res.ok) throw new Error(data.detail || `HTTP ${res.status}`);
            return data;
        })
        .then(() => {
            if (statusEl) statusEl.textContent = "Saved - reloading into this dashboard...";
            return loadTemplatesConfig();
        })
        .then(() => {
            if (statusEl) statusEl.textContent = "Saved and applied";
            scrollTemplatesConfigTop();
        })
        .catch(err => {
            console.error("Failed to save templates.json", err);
            if (statusEl) statusEl.textContent = "";
            alert(`Failed to save templates.json: ${err.message}`);
        });
}
function populateStatusLogRigSelect() {
    const sel = document.getElementById("statuslog-rig-select");
    if (!sel) return;
    const prevValue = sel.value;
    const rigNames = Object.keys(rigsState || {})
        .filter(name => name !== "rigs")
        .sort();
    const totalCount = rigNames.reduce((sum, name) => sum + (statusLogCounts[name] || 0), 0);
    sel.innerHTML = "";
    const allOpt = document.createElement("option");
    allOpt.value = "";
    allOpt.textContent = totalCount > 0 ? `All Workers (${totalCount})` : "All Workers";
    sel.appendChild(allOpt);
    rigNames.forEach((name) => {
        const opt = document.createElement("option");
        opt.value = name;
        const count = statusLogCounts[name] || 0;
        opt.textContent = count > 0 ? `${name} (${count})` : name;
        sel.appendChild(opt);
    });
    if (selectedRigs && selectedRigs.size === 1) {
        const [only] = selectedRigs;
        if (rigNames.includes(only)) {
            sel.value = only;
            return;
        }
    }
    if (rigNames.includes(prevValue)) {
        sel.value = prevValue;
    }
}
let selectedBackupFileIds = new Set();
const BACKUPS_HSIZER_WIDTH_KEY = "rigcontrol_backups_hsizer_width";
const BACKUPS_TOP_HSIZER_WIDTH_KEY = "rigcontrol_backups_top_hsizer_width";
const BACKUPS_VSIZER_HEIGHT_KEY = "rigcontrol_backups_vsizer_height";
function initBackupsHSizer() {
    const bar = document.getElementById("backups-hsizer");
    const listEl = document.getElementById("backups-preview-list");
    if (!bar || !listEl || bar.dataset.wired) return;
    bar.dataset.wired = "1";
    bar.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const startX = e.clientX;
        const startWidth = listEl.getBoundingClientRect().width;
        bar.classList.add("dragging");
        document.body.style.userSelect = "none";
        function onMouseMove(moveEvent) {
            const deltaX = moveEvent.clientX - startX;
            const newWidth = Math.max(120, startWidth + deltaX);
            listEl.style.flex = "0 0 auto";
            listEl.style.width = `${newWidth}px`;
        }
        function onMouseUp() {
            bar.classList.remove("dragging");
            document.body.style.userSelect = "";
            document.removeEventListener("mousemove", onMouseMove);
            document.removeEventListener("mouseup", onMouseUp);
            if (listEl.style.width) localStorage.setItem(BACKUPS_HSIZER_WIDTH_KEY, listEl.style.width);
        }
        document.addEventListener("mousemove", onMouseMove);
        document.addEventListener("mouseup", onMouseUp);
    });
}
function initBackupsTopHSizer() {
    const bar = document.getElementById("backups-top-hsizer");
    const listPanel = document.getElementById("backups-list-panel") || document.querySelector("#backups-modal .backups-list-panel");
    if (!bar || !listPanel || bar.dataset.wired) return;
    bar.dataset.wired = "1";
    bar.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const startX = e.clientX;
        const startWidth = listPanel.getBoundingClientRect().width;
        bar.classList.add("dragging");
        document.body.style.userSelect = "none";
        function onMouseMove(moveEvent) {
            const deltaX = moveEvent.clientX - startX;
            const newWidth = Math.max(120, startWidth + deltaX);
            listPanel.style.flex = "0 0 auto";
            listPanel.style.width = `${newWidth}px`;
        }
        function onMouseUp() {
            bar.classList.remove("dragging");
            document.body.style.userSelect = "";
            document.removeEventListener("mousemove", onMouseMove);
            document.removeEventListener("mouseup", onMouseUp);
            if (listPanel.style.width) localStorage.setItem(BACKUPS_TOP_HSIZER_WIDTH_KEY, listPanel.style.width);
        }
        document.addEventListener("mousemove", onMouseMove);
        document.addEventListener("mouseup", onMouseUp);
    });
}
function initBackupsVSizer() {
    const bar = document.getElementById("backups-vsizer");
    const previewPanel = document.getElementById("backups-preview-panel");
    if (!bar || !previewPanel || bar.dataset.wired) return;
    bar.dataset.wired = "1";
    bar.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const startY = e.clientY;
        const startHeight = previewPanel.getBoundingClientRect().height;
        bar.classList.add("dragging");
        document.body.style.userSelect = "none";
        function onMouseMove(moveEvent) {
            const deltaY = startY - moveEvent.clientY;
            const newHeight = Math.max(80, startHeight + deltaY);
            previewPanel.style.flex = "0 0 auto";
            previewPanel.style.height = `${newHeight}px`;
        }
        function onMouseUp() {
            bar.classList.remove("dragging");
            document.body.style.userSelect = "";
            document.removeEventListener("mousemove", onMouseMove);
            document.removeEventListener("mouseup", onMouseUp);
            if (previewPanel.style.height) localStorage.setItem(BACKUPS_VSIZER_HEIGHT_KEY, previewPanel.style.height);
        }
        document.addEventListener("mousemove", onMouseMove);
        document.addEventListener("mouseup", onMouseUp);
    });
}
function restoreBackupsSizers() {
    const listEl = document.getElementById("backups-preview-list");
    const listPanel = document.getElementById("backups-list-panel") || document.querySelector("#backups-modal .backups-list-panel");
    const previewPanel = document.getElementById("backups-preview-panel");
    const savedListWidth = localStorage.getItem(BACKUPS_HSIZER_WIDTH_KEY);
    if (listEl && savedListWidth) {
        listEl.style.flex = "0 0 auto";
        listEl.style.width = savedListWidth;
    }
    const savedTopWidth = localStorage.getItem(BACKUPS_TOP_HSIZER_WIDTH_KEY);
    if (listPanel && savedTopWidth) {
        listPanel.style.flex = "0 0 auto";
        listPanel.style.width = savedTopWidth;
    }
    const savedPreviewHeight = localStorage.getItem(BACKUPS_VSIZER_HEIGHT_KEY);
    if (previewPanel && savedPreviewHeight) {
        previewPanel.style.flex = "0 0 auto";
        previewPanel.style.height = savedPreviewHeight;
    }
}
const CMD_HISTORY_HSIZER_WIDTH_KEY = "rigcontrol_cmd_history_hsizer_width";
const CMD_HISTORY_VSIZER_HEIGHT_KEY = "rigcontrol_cmd_history_vsizer_height";
function initCmdHistoryHSizer() {
    const bar = document.getElementById("cmd-history-hsizer");
    const listEl = document.querySelector("#cmd-modal .cmd-history-list-wrap");
    if (!bar || !listEl || bar.dataset.wired) return;
    bar.dataset.wired = "1";
    bar.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const startX = e.clientX;
        const startWidth = listEl.getBoundingClientRect().width;
        bar.classList.add("dragging");
        document.body.style.userSelect = "none";
        function onMouseMove(moveEvent) {
            const deltaX = moveEvent.clientX - startX;
            const newWidth = Math.max(120, startWidth + deltaX);
            listEl.style.flex = "0 0 auto";
            listEl.style.width = `${newWidth}px`;
        }
        function onMouseUp() {
            bar.classList.remove("dragging");
            document.body.style.userSelect = "";
            document.removeEventListener("mousemove", onMouseMove);
            document.removeEventListener("mouseup", onMouseUp);
            if (listEl.style.width) localStorage.setItem(CMD_HISTORY_HSIZER_WIDTH_KEY, listEl.style.width);
        }
        document.addEventListener("mousemove", onMouseMove);
        document.addEventListener("mouseup", onMouseUp);
    });
}
function initCmdHistoryVSizer() {
    const bar = document.getElementById("cmd-history-vsizer");
    const panel = document.querySelector("#cmd-modal .cmd-history-panel");
    if (!bar || !panel || bar.dataset.wired) return;
    bar.dataset.wired = "1";
    bar.addEventListener("mousedown", (e) => {
        e.preventDefault();
        const startY = e.clientY;
        const startHeight = panel.getBoundingClientRect().height;
        bar.classList.add("dragging");
        document.body.style.userSelect = "none";
        function onMouseMove(moveEvent) {
            const deltaY = moveEvent.clientY - startY;
            const newHeight = Math.max(80, startHeight + deltaY);
            panel.style.flex = "0 0 auto";
            panel.style.height = `${newHeight}px`;
        }
        function onMouseUp() {
            bar.classList.remove("dragging");
            document.body.style.userSelect = "";
            document.removeEventListener("mousemove", onMouseMove);
            document.removeEventListener("mouseup", onMouseUp);
            if (panel.style.height) localStorage.setItem(CMD_HISTORY_VSIZER_HEIGHT_KEY, panel.style.height);
        }
        document.addEventListener("mousemove", onMouseMove);
        document.addEventListener("mouseup", onMouseUp);
    });
}
function restoreCmdHistorySizers() {
    const listEl = document.querySelector("#cmd-modal .cmd-history-list-wrap");
    const panel = document.querySelector("#cmd-modal .cmd-history-panel");
    const savedListWidth = localStorage.getItem(CMD_HISTORY_HSIZER_WIDTH_KEY);
    if (listEl && savedListWidth) {
        listEl.style.flex = "0 0 auto";
        listEl.style.width = savedListWidth;
    }
    const savedPanelHeight = localStorage.getItem(CMD_HISTORY_VSIZER_HEIGHT_KEY);
    if (panel && savedPanelHeight) {
        panel.style.flex = "0 0 auto";
        panel.style.height = savedPanelHeight;
    }
}
function openBackupsModal() {
    closeCmdModal();
    switchViewTab("settings");
    switchSettingsMainTab("backups");
}
let lastBackupsActionOutput = "";
function setBackupsStatus(msg, isError, backupsOnly) {
    const el = document.getElementById("backups-status");
    if (backupsOnly) {
    } else if (msg) {
        const text = `Backups: ${msg}`;
        if (text !== lastBackupsActionOutput) {
            lastBackupsActionOutput = text;
            setActionOutput(text);
        }
    } else {
        lastBackupsActionOutput = "";
    }
    if (isError) {
        if (el) el.textContent = "";
        if (msg) alert(msg);
        return;
    }
    if (!el) return;
    el.textContent = msg || "";
}
function setBackupsActionOutput(msg) {
    const text = `Backups: ${msg}`;
    if (text === lastBackupsActionOutput) return;
    lastBackupsActionOutput = text;
    setActionOutput(text);
}
function backupSelectedText(ids) {
    const labels = ids.map(id => {
        const row = Array.from(document.querySelectorAll("#backups-list .backups-item")).find(r => r.dataset.id === id);
        const label = row && row.children[1] ? row.children[1].textContent.trim() : "";
        return label || id;
    });
    return `${labels.length} item${labels.length === 1 ? "" : "s"} selected:\n${labels.join("\n")}`;
}
function backupStepResultText(r, countable) {
    if (!r.ok) return `${r.id} - FAILED (${r.error || "unknown error"})`;
    if (!countable) return `${r.id} - deleted`;
    return `${r.id} - ${r.count} item${r.count === 1 ? "" : "s"}`;
}
function formatBackupBytes(n) {
    if (n === null || n === undefined) return "-";
    if (n < 1024) return `${n} B`;
    if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)} KB`;
    return `${(n / (1024 * 1024)).toFixed(1)} MB`;
}
function updateBackupsListSourceLabel() {
    const el = document.getElementById("backups-list-source-label");
    if (!el) return;
    const isDb = getBackupsPreviewSource() === "dynamo";
    el.textContent = isDb ? "DynamoDB backup (AWS)" : "Local files";
    el.classList.toggle("is-db", isDb);
}
async function loadBackupFiles() {
    updateBackupsListSourceLabel();
    setBackupsStatus("Loading...", false, true);
    try {
        const res = await fetch(`${API}/api/backups/files?source=${getBackupsPreviewSource()}`);
        if (!res.ok) {
            setBackupsStatus("Failed to load backup files", true, true);
            return;
        }
        const files = await res.json();
        renderBackupFilesList(files);
        const wantedDb = getBackupsPreviewSource() === "dynamo";
        const firstErr = files.find(f => f.error);
        if (wantedDb && !files.some(f => f.source === "dynamo")) {
            setBackupsStatus("Server is running an old version - DynamoDB counts need the updated rigcontrol_dashboard_server.py (replace it and restart the server)", true, true);
        } else if (firstErr) {
            setBackupsStatus(`DynamoDB count failed for ${firstErr.label}: ${firstErr.error}`, true, true);
        } else {
            setBackupsStatus("", false, true);
        }
    } catch (e) {
        console.error("Error loading backup files:", e);
        setBackupsStatus("Failed to load backup files", true, true);
    }
}
function renderBackupFilesList(files) {
    const list = document.getElementById("backups-list");
    if (!list) return;
    list.innerHTML = "";
    files.forEach(file => {
        const row = document.createElement("div");
        row.className = "fs-item backups-item";
        row.dataset.id = file.id;
        const checkCell = document.createElement("label");
        checkCell.className = "backups-item-checkbox";
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.checked = selectedBackupFileIds.has(file.id);
        checkbox.addEventListener("change", () => {
            if (checkbox.checked) selectedBackupFileIds.add(file.id);
            else selectedBackupFileIds.delete(file.id);
            updateBackupsSelectAllState();
        });
        checkCell.appendChild(checkbox);
        const nameCell = document.createElement("span");
        nameCell.textContent = file.label;
        nameCell.title = file.file_name;
        const countCell = document.createElement("span");
        countCell.textContent = file.item_count === null ? "?" : file.item_count;
        const sizeCell = document.createElement("span");
        sizeCell.textContent = file.exists ? formatBackupBytes(file.size_bytes) : "missing";
        row.append(checkCell, nameCell, countCell, sizeCell);
        list.appendChild(row);
    });
    updateBackupsSelectAllState();
}
function updateBackupsSelectAllState() {
    const selectAll = document.getElementById("backups-select-all");
    if (!selectAll) return;
    const rows = document.querySelectorAll("#backups-list .backups-item");
    const total = rows.length;
    const checkedCount = selectedBackupFileIds.size;
    selectAll.checked = total > 0 && checkedCount === total;
    selectAll.indeterminate = checkedCount > 0 && checkedCount < total;
}
function toggleAllBackupFiles(checked) {
    const rows = document.querySelectorAll("#backups-list .backups-item");
    rows.forEach(row => {
        const id = row.dataset.id;
        const checkbox = row.querySelector('input[type="checkbox"]');
        if (checkbox) checkbox.checked = checked;
        if (checked) selectedBackupFileIds.add(id);
        else selectedBackupFileIds.delete(id);
    });
    updateBackupsSelectAllState();
}
function getSelectedBackupFileIds() {
    return Array.from(selectedBackupFileIds);
}
function summarizeBackupResults(results) {
    return results.map(r => {
        if (r.ok) return `${r.id} OK`;
        return `${r.id} FAILED (${r.error || "unknown error"})`;
    }).join(", ");
}
async function backupsRunEach(ids, opts) {
    const results = [];
    let reported = 0;
    const reportSteps = () => {
        while (reported < results.length) setBackupsActionOutput(backupStepResultText(results[reported++], true));
    };
    for (let i = 0; i < ids.length; i++) {
        const id = ids[i];
        reportSteps();
        setBackupsActionOutput(`${opts.verb} (${i + 1}/${ids.length}): ${id}...`);
        try {
            const res = await fetch(`${API}${opts.url}`, {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify(opts.body(id)),
            });
            if (!res.ok) {
                const text = await res.text().catch(() => "");
                results.push({ id, ok: false, count: 0, error: `server returned ${res.status}${text ? ": " + text : ""}` });
                continue;
            }
            const data = await res.json();
            results.push((data.results || [])[0] || { id, ok: false, count: 0, error: "no result returned" });
        } catch (e) {
            console.error(`Error (${opts.verb}) ${id}:`, e);
            results.push({ id, ok: false, count: 0, error: "request failed" });
        }
    }
    reportSteps();
    return results;
}
async function runBackupsBackup() {
    const ids = getSelectedBackupFileIds();
    if (ids.length === 0) {
        setBackupsStatus("Select at least one file first", true);
        return;
    }
    if (!confirm(`Back up the selected LOCAL files to DynamoDB?\n\n${backupSelectedText(ids)}\n\nContinue?`)) return;
    try {
        const results = await backupsRunEach(ids, {
            verb: "Backing up to DynamoDB",
            url: "/api/backups/backup",
            body: (id) => ({ files: [id] }),
            summarize: summarizeBackupResults,
        });
        const summary = `Done: Backup - ${summarizeBackupCounts(results)}`;
        await loadBackupFiles();
        setActionOutput(summary);
    } catch (e) {
        console.error("Error backing up:", e);
        setBackupsActionOutput("Backup failed - see console");
    }
}
const BACKUP_SERVER_FILE_TARGET_IDS = new Set(["server_config", "templates"]);
async function runBackupsRestore() {
    const ids = getSelectedBackupFileIds();
    if (ids.length === 0) {
        setBackupsStatus("Select at least one file first", true);
        return;
    }
    const missingOnly = !!document.getElementById("backups-restore-missing-only")?.checked;
    const names = ids.join(", ");
    const restoreSelected = backupSelectedText(ids);
    const serverFileIds = ids.filter(id => BACKUP_SERVER_FILE_TARGET_IDS.has(id));
    if (serverFileIds.length > 0) {
        const confirmed1 = confirm(
            `Restore server file(s): ${serverFileIds.join(", ")}?\n\n${restoreSelected}\n\nThis pulls the backed-up JSON from DynamoDB and writes it to the local file(s) the server reads its configuration from. Continue?`
        );
        if (!confirmed1) return;
        const confirmed2 = confirm(
            `\u26A0\uFE0F WARNING! This overwrites the live configuration the server is CURRENTLY RUNNING from.\n\nIf the restored data is bad, outdated, or incompatible, this CAN BREAK THE CURRENTLY RUNNING SERVER and may require manual recovery.\n\nOnly continue if you're sure. Continue anyway?`
        );
        if (!confirmed2) return;
    } else if (!missingOnly) {
        const confirmed = confirm(
            `This replaces the LOCAL data for: ${names}\n\n${restoreSelected}\n\nEverything currently in these local files will be overwritten with what's in DynamoDB. Check "Import missing entries only" first if you want to merge instead. Continue?`
        );
        if (!confirmed) return;
    } else if (!confirm(`Import the missing entries from DynamoDB for: ${names}\n\n${restoreSelected}\n\nExisting local rows are kept. Continue?`)) {
        return;
    }
    try {
        const results = await backupsRunEach(ids, {
            verb: "Restoring from DynamoDB",
            url: "/api/backups/restore",
            body: (id) => ({ files: [id], missing_only: missingOnly }),
            summarize: summarizeBackupResults,
        });
        const summary = `Done: Restore - ${summarizeBackupCounts(results)}`;
        await loadBackupFiles();
        setActionOutput(summary);
    } catch (e) {
        console.error("Error restoring:", e);
        setBackupsActionOutput("Restore failed - see console");
    }
}
function summarizeBackupCounts(results) {
    const ok = results.filter(r => r.ok).length;
    return `${ok} OK, ${results.length - ok} failed`;
}
function summarizeBackupDeleteResults(results) {
    return results.map(r => {
        if (r.ok) return `${r.id} OK`;
        return `${r.id} FAILED (${r.error || "unknown error"})`;
    }).join(", ");
}
async function runBackupsDelete() {
    const ids = getSelectedBackupFileIds();
    if (ids.length === 0) {
        setBackupsStatus("Select at least one file first", true);
        return;
    }
    const source = getBackupsPreviewSource();
    const serverFileIds = ids.filter(id => BACKUP_SERVER_FILE_TARGET_IDS.has(id));
    if (source !== "dynamo" && serverFileIds.length > 0) {
        setBackupsStatus(
            `Deleting LOCAL server file(s) is not allowed: ${serverFileIds.join(", ")}. Deselect them to delete the rest, or switch to the DynamoDB backup to delete them there.`,
            true
        );
        return;
    }
    const scopeLabel = source === "dynamo" ? "DynamoDB backup" : "LOCAL data";
    const names = ids.join(", ");
    const deleteSelected = backupSelectedText(ids);
    const confirmed = confirm(
        `This PERMANENTLY deletes the ${scopeLabel} for: ${names}\n\n${deleteSelected}\n\nThis cannot be undone. Continue?`
    );
    if (!confirmed) return;
    const results = [];
    try {
        let reported = 0;
        const reportSteps = () => {
            while (reported < results.length) setBackupsActionOutput(backupStepResultText(results[reported++], false));
        };
        for (let i = 0; i < ids.length; i++) {
            const id = ids[i];
            reportSteps();
            setBackupsActionOutput(`Deleting ${scopeLabel} (${i + 1}/${ids.length}): ${id}...`);
            try {
                const res = await fetch(`${API}/api/backups/delete`, {
                    method: "POST",
                    headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({ files: [id], source }),
                });
                if (!res.ok) {
                    const text = await res.text().catch(() => "");
                    results.push({ id, ok: false, error: `server returned ${res.status}${text ? ": " + text : ""}` });
                    continue;
                }
                const data = await res.json();
                const r = (data.results || [])[0];
                results.push(r || { id, ok: false, error: "no result returned" });
            } catch (e) {
                console.error("Error deleting " + id + ":", e);
                results.push({ id, ok: false, error: "request failed" });
            }
        }
        reportSteps();
        const summary = `Done: Delete - ${summarizeBackupCounts(results)}`;
        await loadBackupFiles();
        if (backupsPreviewItems.length > 0) {
            setBackupsActionOutput("Refreshing item list...");
            await runBackupsPreview({ quiet: true });
        }
        setActionOutput(summary);
    } catch (e) {
        console.error("Error deleting:", e);
        setBackupsActionOutput("Delete failed - see console");
    }
}
let backupsPreviewItems = [];
function backupPreviewItemLabel(item) {
    const idKey = Object.keys(item).find(k => /Id$/.test(k) && k !== "GpuId");
    if (idKey && item.Key !== undefined) {
        const name = String(item[idKey]);
        if (/^RAW_/.test(item.Key)) {
            const preview = (item.Value || "").replace(/\s+/g, " ").trim().slice(0, 50);
            return `${name}${preview ? " \u00b7 " + preview : ""}`;
        }
        return `${name} \u00b7 ${item.Key}`;
    }
    if (item.title !== undefined) return `#${item.id} \u00b7 ${item.title}`;
    if (idKey) return String(item[idKey]);
    return JSON.stringify(item).slice(0, 60);
}
function getBackupsPreviewSource() {
    return document.getElementById("backups-preview-source-dynamo")?.checked ? "dynamo" : "local";
}
async function runBackupsPreview(opts) {
    const quiet = !!(opts && opts.quiet === true);
    const ids = getSelectedBackupFileIds();
    const listEl = document.getElementById("backups-preview-list");
    const textareaEl = document.getElementById("backups-preview-textarea");
    if (!listEl || !textareaEl) return;
    if (ids.length === 0) {
        if (!quiet) setBackupsStatus("Select at least one file first", true, true);
        return;
    }
    const source = getBackupsPreviewSource();
    if (!quiet) setBackupsStatus(source === "dynamo" ? "Loading preview from DynamoDB..." : "Loading preview from local files...", false, true);
    try {
        backupsPreviewItems = [];
        listEl.innerHTML = "";
        textareaEl.value = "";
        let anyFailed = false;
        for (const id of ids) {
            const res = await fetch(`${API}/api/backups/preview/${encodeURIComponent(id)}?source=${source}`);
            if (!res.ok) {
                anyFailed = true;
                continue;
            }
            const data = await res.json();
            (data.items || []).forEach(item => {
                backupsPreviewItems.push({ fileLabel: data.label, item });
            });
        }
        backupsPreviewItems.forEach((entry) => {
            const row = document.createElement("div");
            row.className = "fs-item backups-preview-item";
            row.textContent = `${entry.fileLabel} \u00b7 ${backupPreviewItemLabel(entry.item)}`;
            row.addEventListener("click", () => {
                document.querySelectorAll("#backups-preview-list .fs-item.selected").forEach(e => e.classList.remove("selected"));
                row.classList.add("selected");
                textareaEl.value = JSON.stringify(entry.item, null, 2);
            });
            listEl.appendChild(row);
        });
        const sourceLabel = source === "dynamo" ? "DynamoDB" : "local";
        if (!quiet) setBackupsStatus(
            `${backupsPreviewItems.length} item(s) from ${sourceLabel}${anyFailed ? " (one or more files failed to load)" : ""}`,
            anyFailed,
            true
        );
    } catch (e) {
        console.error("Error loading preview:", e);
        if (!quiet) setBackupsStatus("Preview failed - see console", true, true);
    }
}
async function runBackupsCheckConfig() {
    try {
        const res = await fetch(`${API}/api/backups/check-config`);
        const data = await res.json();
        alert(data.message);
    } catch (e) {
        console.error("Error checking config:", e);
        alert("Check config failed - see console");
    }
}
async function runBackupsTestConnection() {
    try {
        const res = await fetch(`${API}/api/backups/test-connection`, { method: "POST" });
        const data = await res.json();
        alert(data.message);
    } catch (e) {
        console.error("Error testing connection:", e);
        alert("Test connection failed - see console");
    }
}
async function importAccessKeysFile(file) {
    if (!file) return;
    setBackupsStatus(`Uploading ${file.name}...`, false, true);
    try {
        const formData = new FormData();
        formData.append("file", file);
        const res = await fetch(`${API}/api/backups/import-accesskeys`, {
            method: "POST",
            body: formData,
        });
        const data = await res.json();
        setBackupsStatus(data.message, !data.ok, true);
    } catch (e) {
        console.error("Error importing accessKeys.csv:", e);
        setBackupsStatus("Import failed - see console", true, true);
    }
}
function openStatusLogModal(autoSelectId) {
    closeCmdModal();
    statuslogPage = 0;
    populateStatusLogRigSelect();
    if (autoSelectId) {
        const sel = document.getElementById("statuslog-rig-select");
        if (sel) sel.value = "";
    }
    const statusEl = document.getElementById("statuslog-status");
    if (statusEl) statusEl.textContent = "";
    switchViewTab("statuslog");
    loadStatusLogList(autoSelectId);
    lastSyncedStatuslogRig = selectedRigs.size === 1 ? Array.from(selectedRigs)[0] : null;
    lastObservedStatuslogSelectionRig = lastSyncedStatuslogRig;
}
function openStatusLogForRig(rigName) {
    closeCmdModal();
    statuslogPage = 0;
    populateStatusLogRigSelect();
    switchViewTab("statuslog");
    const sel = document.getElementById("statuslog-rig-select");
    if (sel && Array.from(sel.options).some(opt => opt.value === rigName)) {
        sel.value = rigName;
    }
    lastSyncedStatuslogRig = rigName;
    lastObservedStatuslogSelectionRig = selectedRigs.size === 1 ? Array.from(selectedRigs)[0] : null;
    const statusEl = document.getElementById("statuslog-status");
    if (statusEl) statusEl.textContent = "";
    loadStatusLogList();
}
const STATUSLOG_QUERY_LIMIT = 200;
let statuslogPage = 0;
const STATUSLOG_SEVERITY_LABELS = { GOOD: "Good", WARN: "Warn", IMPORTANT: "Important", CRITICAL: "Critical", HISTORY: "History" };
function getStatusLogSeverityFilters() {
    const include = [];
    const exclude = [];
    document.querySelectorAll(".statuslog-severity-checkbox").forEach((cb) => {
        if (!cb.checked) return;
        if (cb.dataset.mode === "include") include.push(cb.dataset.severity);
        else if (cb.dataset.mode === "exclude") exclude.push(cb.dataset.severity);
    });
    return { include, exclude };
}
function updateStatusLogSeverityToggleLabel() {
    const btn = document.getElementById("btn-statuslog-severity-toggle");
    if (!btn) return;
    const { include, exclude } = getStatusLogSeverityFilters();
    if (!include.length && !exclude.length) {
        btn.textContent = "All Severities";
        return;
    }
    const parts = [];
    if (include.length) parts.push(include.map((s) => STATUSLOG_SEVERITY_LABELS[s] || s).join(", "));
    if (exclude.length) parts.push(`Hide: ${exclude.map((s) => STATUSLOG_SEVERITY_LABELS[s] || s).join(", ")}`);
    btn.textContent = parts.join(" · ");
}
function closeStatusLogSeverityDropdown() {
    document.getElementById("statuslog-severity-filter-list")?.classList.add("hidden");
}
function toggleStatusLogSeverityDropdown() {
    document.getElementById("statuslog-severity-filter-list")?.classList.toggle("hidden");
}
async function loadStatusLogList(autoSelectId) {
    const list = document.getElementById("statuslog-list");
    const statusEl = document.getElementById("statuslog-status");
    const rigSel = document.getElementById("statuslog-rig-select");
    const rig = rigSel ? rigSel.value : "";
    const titleQ = document.getElementById("statuslog-search-title")?.value.trim() || "";
    const contentQ = document.getElementById("statuslog-search-content")?.value.trim() || "";
    const titleExclude = document.getElementById("statuslog-search-title-exclude")?.checked || false;
    const contentExclude = document.getElementById("statuslog-search-content-exclude")?.checked || false;
    const { include: sevInclude, exclude: sevExclude } = getStatusLogSeverityFilters();
    if (statusEl) statusEl.textContent = "Loading...";
    try {
        const params = new URLSearchParams();
        params.set("limit", String(STATUSLOG_QUERY_LIMIT));
        params.set("offset", String(statuslogPage * STATUSLOG_QUERY_LIMIT));
        if (rig) params.set("rig", rig);
        if (titleQ) {
            params.set("title_q", titleQ);
            if (titleExclude) params.set("title_q_exclude", "1");
        }
        if (contentQ) {
            params.set("content_q", contentQ);
            if (contentExclude) params.set("content_q_exclude", "1");
        }
        if (sevInclude.length) params.set("severity_include", sevInclude.join(","));
        if (sevExclude.length) params.set("severity_exclude", sevExclude.join(","));
        const res = await fetch(`${API}/api/status-log?${params.toString()}`);
        if (!res.ok) {
            if (statusEl) statusEl.textContent = "Failed to load";
            return;
        }
        const data = await res.json();
        const items = data.items || [];
        const total = data.total ?? items.length;
        if (items.length === 0 && total > 0 && statuslogPage > 0) {
            statuslogPage = Math.max(0, Math.ceil(total / STATUSLOG_QUERY_LIMIT) - 1);
            return loadStatusLogList(autoSelectId);
        }
        renderStatusLogList(items);
        updateStatuslogPageDisplay(items.length, total);
        if (autoSelectId != null) {
            selectStatusLogEntry(autoSelectId);
        }
    } catch (e) {
        console.error("Error loading status log:", e);
        if (statusEl) statusEl.textContent = "Failed to load";
    }
}
function updateStatuslogPageDisplay(shownCount, total) {
    const statusEl = document.getElementById("statuslog-status");
    const prevBtn = document.getElementById("btn-statuslog-prev-page");
    const nextBtn = document.getElementById("btn-statuslog-next-page");
    const totalPages = Math.max(1, Math.ceil(total / STATUSLOG_QUERY_LIMIT));
    const pageNum = statuslogPage + 1;
    if (statusEl) {
        const startIdx = total === 0 ? 0 : statuslogPage * STATUSLOG_QUERY_LIMIT + 1;
        const endIdx = statuslogPage * STATUSLOG_QUERY_LIMIT + shownCount;
        statusEl.textContent = totalPages > 1
            ? `Page ${pageNum} of ${totalPages} · ${startIdx}-${endIdx} of ${total} entries`
            : `${total} entries`;
    }
    if (prevBtn) prevBtn.disabled = statuslogPage <= 0;
    if (nextBtn) nextBtn.disabled = pageNum >= totalPages;
}
function renderStatusLogList(items) {
    const list = document.getElementById("statuslog-list");
    if (!list) return;
    list.innerHTML = "";
    selectedStatusLogIds.clear();
    for (const item of items) {
        const row = document.createElement("div");
        row.className = "fs-item";
        row.dataset.id = item.id;
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.className = "statuslog-item-checkbox";
        checkbox.addEventListener("click", (ev) => ev.stopPropagation());
        checkbox.addEventListener("change", () => {
            if (checkbox.checked) selectedStatusLogIds.add(String(item.id));
            else selectedStatusLogIds.delete(String(item.id));
            updateStatuslogSelectAllState();
        });
        const textWrap = document.createElement("div");
        textWrap.className = "statuslog-item-text";
        const titleEl = document.createElement("div");
        titleEl.className = "statuslog-item-title";
        titleEl.textContent = item.title || `${item.rig || "unknown"}: ${item.algo || ""}`;
        const sevMatch = /\[(GOOD|WARN|IMPORTANT|CRITICAL)\]/.exec(titleEl.textContent);
        if (sevMatch) titleEl.dataset.severity = sevMatch[1].toLowerCase();
        const timeEl = document.createElement("div");
        timeEl.className = "statuslog-item-time";
        timeEl.textContent = item.created_at ? statsTimestampToLocalLabel(item.created_at) : "";
        textWrap.appendChild(titleEl);
        textWrap.appendChild(timeEl);
        row.appendChild(checkbox);
        row.appendChild(textWrap);
        row.addEventListener("click", () => selectStatusLogEntry(item.id));
        list.appendChild(row);
    }
    updateStatuslogSelectAllState();
}
function updateStatuslogSelectAllState() {
    const selectAll = document.getElementById("statuslog-select-all");
    if (!selectAll) return;
    const rows = document.querySelectorAll("#statuslog-list .fs-item");
    const total = rows.length;
    const checkedCount = selectedStatusLogIds.size;
    selectAll.checked = total > 0 && checkedCount === total;
    selectAll.indeterminate = checkedCount > 0 && checkedCount < total;
}
function toggleAllStatusLogEntries(checked) {
    const rows = document.querySelectorAll("#statuslog-list .fs-item");
    rows.forEach(row => {
        const id = row.dataset.id;
        const checkbox = row.querySelector('input[type="checkbox"]');
        if (checkbox) checkbox.checked = checked;
        if (checked) selectedStatusLogIds.add(String(id));
        else selectedStatusLogIds.delete(String(id));
    });
    updateStatuslogSelectAllState();
}
async function deleteStatusLogEntriesByIds(ids, statusEl) {
    if (ids.length === 0) {
        alert("No entries selected");
        return;
    }
    const confirmed = confirm(
        `Delete ${ids.length} status log ${ids.length === 1 ? "entry" : "entries"}? This cannot be undone.`
    );
    if (!confirmed) return;
    if (statusEl) statusEl.textContent = "Deleting...";
    try {
        const res = await fetch(`${API}/api/status-log?ids=${ids.join(",")}`, { method: "DELETE" });
        if (!res.ok) {
            if (statusEl) statusEl.textContent = "";
            alert("Failed to delete status log entries");
            return;
        }
        const details = document.getElementById("statuslog-details");
        if (details) details.value = "";
        await loadStatusLogList();
        fetchStatusLogCounts();
        fetchStatusLogSeverity();
    } catch (e) {
        console.error("Error deleting status log entries:", e);
        if (statusEl) statusEl.textContent = "";
        alert("Failed to delete status log entries");
    }
}
async function clearVisibleStatusLogEntries() {
    const statusEl = document.getElementById("statuslog-status");
    const ids = [...document.querySelectorAll("#statuslog-list .fs-item")]
        .map(row => row.dataset.id)
        .filter(Boolean);
    await deleteStatusLogEntriesByIds(ids, statusEl);
}
async function deleteSelectedStatusLogEntries() {
    const statusEl = document.getElementById("statuslog-status");
    const ids = [...selectedStatusLogIds];
    await deleteStatusLogEntriesByIds(ids, statusEl);
}
function localizeDetailsTimeLine(text) {
    if (!text) return text;
    return text.replace(
        /Time: (\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}) UTC/,
        (match, ts) => `Time: ${statsTimestampToLocalLabel(ts)}`
    );
}
async function selectStatusLogEntry(id) {
    document
        .querySelectorAll("#statuslog-list .fs-item.selected")
        .forEach(e => e.classList.remove("selected"));
    const row = document.querySelector(`#statuslog-list .fs-item[data-id="${id}"]`);
    if (row) {
        row.classList.add("selected");
        row.scrollIntoView({ block: "nearest" });
    }
    const details = document.getElementById("statuslog-details");
    if (details) details.value = "Loading...";
    try {
        const res = await fetch(`${API}/api/status-log/${encodeURIComponent(id)}`);
        if (!res.ok) {
            if (details) details.value = "Failed to load entry details.";
            return;
        }
        const entry = await res.json();
        if (details) details.value = localizeDetailsTimeLine(entry.details) || "(no details)";
    } catch (e) {
        console.error("Error loading status log entry:", e);
        if (details) details.value = "Failed to load entry details.";
    }
}
function parseStatsRangeHours(text) {
    const m = String(text || "").trim().match(/^(\d*)\s*:?\s*(\d*)$/);
    if (!m) return 6;
    const hasColon = String(text).includes(":");
    const d = hasColon ? (parseInt(m[1], 10) || 0) : 0;
    const h = hasColon ? (parseInt(m[2], 10) || 0) : (parseInt(m[1], 10) || 0);
    return Math.max(1, d * 24 + h);
}
function formatStatsRangeHours(totalHours) {
    const t = Math.max(1, Math.round(totalHours));
    return String(Math.floor(t / 24)).padStart(2, "0") + ":" + String(t % 24).padStart(2, "0");
}
function stepStatsRange(unit, dir) {
    const input = document.getElementById("stats-range-input");
    if (!input) return;
    const caretInDays = unit === "days";
    const next = parseStatsRangeHours(input.value) + dir * (caretInDays ? 24 : 1);
    input.value = formatStatsRangeHours(next);
    updateStatsStartDateFromDays();
    if (document.activeElement === input) {
        const colon = input.value.indexOf(":");
        if (caretInDays) input.setSelectionRange(0, colon);
        else input.setSelectionRange(colon + 1, input.value.length);
    }
}
function statsRangeUnitAtCaret(input) {
    const colon = input.value.indexOf(":");
    return colon >= 0 && (input.selectionStart ?? 0) <= colon ? "days" : "hours";
}
function initStatsRangeSpinner() {
    const input = document.getElementById("stats-range-input");
    if (!input) return;
    input.addEventListener("keydown", (e) => {
        if (e.key === "Enter") { loadStatsForSelectedRig(); return; }
        if (e.key === "ArrowUp" || e.key === "ArrowDown") {
            e.preventDefault();
            stepStatsRange(statsRangeUnitAtCaret(input), e.key === "ArrowUp" ? 1 : -1);
        }
    });
    input.addEventListener("wheel", (e) => {
        if (document.activeElement !== input) return;
        e.preventDefault();
        stepStatsRange(statsRangeUnitAtCaret(input), e.deltaY < 0 ? 1 : -1);
    }, { passive: false });
    input.addEventListener("input", updateStatsStartDateFromDays);
    input.addEventListener("blur", () => { input.value = formatStatsRangeHours(parseStatsRangeHours(input.value)); updateStatsStartDateFromDays(); });
    document.getElementById("btn-stats-range-up")?.addEventListener("click", () => stepStatsRange("hours", 1));
    document.getElementById("btn-stats-range-down")?.addEventListener("click", () => stepStatsRange("hours", -1));
}
function getStatsDays() {
    const totalHours = parseStatsRangeHours(document.getElementById("stats-range-input")?.value);
    return Math.round(totalHours / 24 * 10000) / 10000;
}
function formatStatsSpan(days) {
    const totalHours = Math.round(days * 24);
    const d = Math.floor(totalHours / 24);
    const h = totalHours % 24;
    return [d ? `${d} day${d === 1 ? "" : "s"}` : "", h ? `${h} hour${h === 1 ? "" : "s"}` : ""].filter(Boolean).join(" ");
}
function updateStatsStartDateFromDays() {
    const rangeInput = document.getElementById("stats-range-input");
    const startInput = document.getElementById("stats-start-date");
    if (!rangeInput || !startInput) return;
    const days = getStatsDays();
    startInput.value = formatLocalDateForInput(new Date(Date.now() - days * 86400000));
}
function openStatsModal() {
    closeCmdModal();
    switchViewTab("stats");
    populateStatsRigSelect();
    updateStatsStartDateFromDays();
    loadStatsForSelectedRig();
    lastSyncedStatsRig = selectedRigs.size === 1 ? Array.from(selectedRigs)[0] : null;
}
function populateStatsRigSelect() {
    const sel = document.getElementById("stats-rig-select");
    if (!sel) return;
    const prevValue = sel.value;
    const rigNames = Object.keys(rigsState || {})
        .filter(name => name !== "rigs")
        .sort();
    sel.innerHTML = "";
    rigNames.forEach((name) => {
        const opt = document.createElement("option");
        opt.value = name;
        opt.textContent = name;
        sel.appendChild(opt);
    });
    if (selectedRigs && selectedRigs.size === 1) {
        const [only] = selectedRigs;
        if (rigNames.includes(only)) {
            sel.value = only;
            return;
        }
    }
    if (rigNames.includes(prevValue)) {
        sel.value = prevValue;
    }
}
function clearStatsProgressStatus() {
    const statusEl = document.getElementById("stats-status");
    if (statusEl) statusEl.textContent = "";
}
function requestStatsHistory(rig, days, limit, startDateIso) {
    return new Promise((resolve, reject) => {
        const id = `stats-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
        const timeoutId = setTimeout(() => {
            delete pendingStatsRequests[id];
            clearStatsProgressStatus();
            reject(new Error("Timed out waiting for worker response"));
        }, 20000);
        pendingStatsRequests[id] = { resolve, reject, timeoutId };
        const body = { rig, days, limit, id };
        if (startDateIso) body.start_date = startDateIso;
        fetch(`${API}/api/stats/request`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify(body)
        }).catch((err) => {
            clearTimeout(timeoutId);
            delete pendingStatsRequests[id];
            clearStatsProgressStatus();
            reject(err);
        });
    });
}
function handleStatsResponse(resp) {
    const pending = pendingStatsRequests[resp.id];
    if (!pending) return;
    clearTimeout(pending.timeoutId);
    delete pendingStatsRequests[resp.id];
    clearStatsProgressStatus();
    if (resp.error) {
        pending.reject(new Error(resp.error));
    } else {
        pending.resolve(resp);
    }
}
function handleStatsResponseProgress(progress) {
    if (!progress || !pendingStatsRequests[progress.id]) return;
    const statusEl = document.getElementById("stats-status");
    if (statusEl) {
        statusEl.textContent = `Receiving stats ${progress.chunk_index + 1} of ${progress.chunk_count}...`;
    }
}
async function loadStatsForSelectedRig() {
    const sel = document.getElementById("stats-rig-select");
    const rig = sel ? sel.value : null;
    const days = getStatsDays();
    const startDateInput = document.getElementById("stats-start-date");
    const startDateStr = startDateInput ? startDateInput.value : "";
    const statusEl = document.getElementById("stats-status");
    if (!rig) {
        if (statusEl) statusEl.textContent = "No worker selected";
        return;
    }
    if (statusEl) statusEl.textContent = "Loading...";
    const autoStart = new Date(Date.now() - days * 86400000);
    const startDateIso = startDateStr === formatLocalDateForInput(autoStart) ? autoStart.toISOString() : (startDateStr ? startDateInputToIso(startDateStr) : null);
    try {
        const resp = await requestStatsHistory(rig, days, null, startDateIso);
        _lastStatsResp = resp;
        renderStatsCharts(resp);
        const count = resp.count ?? (resp.entries ? resp.entries.length : 0);
        if (statusEl) {
            const rangeLabel = startDateStr ? formatStatsRangeLabel(startDateStr, days) : `last ${formatStatsSpan(resp.days)}`;
            statusEl.textContent = `${count} entries (${rangeLabel})`;
        }
    } catch (err) {
        console.error("Stats history request failed", err);
        if (statusEl) statusEl.textContent = "Failed to load: " + err.message;
        clearStatsProgressStatus();
    }
}
function buildLabelsAndSeries(entries, extractFn) {
    const labels = entries.map((e) => statsTimestampToLocalLabel(e.timestamp));
    const seriesMap = {};
    entries.forEach((entry) => {
        const values = extractFn(entry.data) || {};
        Object.keys(values).forEach((name) => {
            if (!seriesMap[name]) seriesMap[name] = [];
        });
    });
    const allNames = Object.keys(seriesMap);
    entries.forEach((entry, i) => {
        const values = extractFn(entry.data) || {};
        allNames.forEach((name) => {
            seriesMap[name][i] = (name in values) ? values[name] : null;
        });
    });
    return { labels, seriesMap };
}
function setStatsChartBoxVisible(canvas, visible) {
    const box = canvas.closest(".stats-chart-box");
    if (box) box.style.display = visible ? "" : "none";
}
function renderStatsChart(canvasId, labels, seriesMap, yLabel, colorForName, opts) {
    const canvas = document.getElementById(canvasId);
    if (!canvas || typeof Chart === "undefined") return;
    if (statsCharts[canvasId]) {
        statsCharts[canvasId].destroy();
        delete statsCharts[canvasId];
    }
    const names = Object.keys(seriesMap);
    if (names.length === 0) {
        setStatsChartBoxVisible(canvas, false);
        return;
    }
    setStatsChartBoxVisible(canvas, true);
    const { axisForName, y1Label, dashForName, externalTooltip, segmentColorForName } = opts || {};
    const datasets = names.map((name, i) => ({
        label: name,
        data: seriesMap[name],
        borderColor: colorForName ? colorForName(name) : STATS_CHART_COLORS[i % STATS_CHART_COLORS.length],
        backgroundColor: "transparent",
        borderWidth: 2,
        borderDash: dashForName ? dashForName(name) : undefined,
        pointRadius: 0,
        tension: 0.15,
        spanGaps: true,
        yAxisID: axisForName ? axisForName(name) : "y",
        segment: segmentColorForName
            ? { borderColor: (ctx) => segmentColorForName(name, ctx.p1DataIndex) }
            : undefined
    }));
    const scales = {
        x: {
            afterBuildTicks: (axis) => {
                if (axis.ticks.length > 2) {
                    axis.ticks = [axis.ticks[0], axis.ticks[axis.ticks.length - 1]];
                }
            },
            ticks: { maxRotation: 0, color: "#9aa4b2" },
            grid: { color: "rgba(255,255,255,0.06)" }
        },
        y: {
            title: { display: !!yLabel, text: yLabel || "", color: "#9aa4b2" },
            ticks: { color: "#9aa4b2" },
            grid: { color: "rgba(255,255,255,0.06)" }
        }
    };
    if (axisForName && names.some((name) => axisForName(name) === "y1")) {
        scales.y1 = {
            position: "right",
            title: { display: !!y1Label, text: y1Label || "", color: "#9aa4b2" },
            ticks: { color: "#9aa4b2" },
            grid: { drawOnChartArea: false }
        };
    }
    const tooltipPlugin = externalTooltip
        ? { enabled: false, external: externalTooltip }
        : undefined;
    statsCharts[canvasId] = new Chart(canvas.getContext("2d"), {
        type: "line",
        data: { labels, datasets },
        options: {
            responsive: true,
            maintainAspectRatio: false,
            animation: false,
            interaction: { mode: "nearest", axis: "x", intersect: false },
            scales,
            plugins: {
                legend: { display: names.length > 1, labels: { color: "#c9d1d9", boxWidth: 12 } },
                ...(tooltipPlugin ? { tooltip: tooltipPlugin } : {})
            }
        }
    });
}
function buildHashrateTooltipHandler(contributors) {
    return (context) => {
        const { chart, tooltip } = context;
        const el = document.getElementById("stats-hashrate-tooltip");
        if (!el) return;
        if (!tooltip || tooltip.opacity === 0 || !(tooltip.dataPoints || []).length) {
            el.classList.add("hidden");
            return;
        }
        let html = `<div class="stats-hashrate-tooltip-title">${escapeHtml(tooltip.title?.[0] || "")}</div>`;
        tooltip.dataPoints.forEach((dp) => {
            const algoName = dp.dataset.label;
            const color = dp.dataset.borderColor;
            html += `<div class="stats-hashrate-tooltip-row"><span class="stats-hashrate-tooltip-swatch" style="background:${color}"></span>${escapeHtml(algoName)}: ${escapeHtml(dp.formattedValue)}</div>`;
            const miners = (contributors[algoName] && contributors[algoName][dp.dataIndex]) || [];
            miners.forEach((m) => {
                const mColor = stableColorForName(m.minerName);
                html += `<div class="stats-hashrate-tooltip-miner"><span class="stats-hashrate-tooltip-swatch" style="background:${mColor}"></span>${escapeHtml(m.minerName)}</div>`;
            });
        });
        el.innerHTML = html;
        el.classList.remove("hidden");
        const box = chart.canvas.parentElement;
        const boxWidth = box ? box.clientWidth : chart.width;
        const flip = tooltip.caretX > boxWidth / 2;
        el.style.left = flip ? "" : `${chart.canvas.offsetLeft + tooltip.caretX + 10}px`;
        el.style.right = flip ? `${boxWidth - (chart.canvas.offsetLeft + tooltip.caretX) + 10}px` : "";
        el.style.top = `${chart.canvas.offsetTop + tooltip.caretY}px`;
    };
}
function mostRecentStatsAlgoName(entries) {
    for (let i = (entries || []).length - 1; i >= 0; i--) {
        const algos = DataHelper.getAllAlgorithms(entries[i].data) || [];
        const name = algos.map((a) => DataHelper.getAlgorithmName(a)).find((n) => n && n !== "--");
        if (name) return name;
    }
    return "all";
}
function populateStatsAlgoSelect(entries) {
    const sel = document.getElementById("stats-algo-select");
    if (!sel) return;
    const prevValue = sel.value || "all";
    const userTouched = sel.dataset.userSet === "1";
    const algoNames = new Set();
    (entries || []).forEach((entry) => {
        (DataHelper.getAllAlgorithms(entry.data) || []).forEach((algo) => {
            const name = DataHelper.getAlgorithmName(algo);
            if (name && name !== "--") algoNames.add(name);
        });
    });
    const sortedNames = Array.from(algoNames).sort();
    document.getElementById("stats-hash-group")?.classList.toggle("hidden", sortedNames.length === 0);
    sel.innerHTML = "";
    const allOpt = document.createElement("option");
    allOpt.value = "all";
    allOpt.textContent = "-All-";
    sel.appendChild(allOpt);
    sortedNames.forEach((name) => {
        const opt = document.createElement("option");
        opt.value = name;
        opt.textContent = name;
        sel.appendChild(opt);
    });
    if (userTouched) {
        sel.value = (prevValue === "all" || sortedNames.includes(prevValue)) ? prevValue : "all";
    } else {
        const mostRecent = mostRecentStatsAlgoName(entries);
        sel.value = sortedNames.includes(mostRecent) ? mostRecent : "all";
    }
}
function buildNetworkHourlyUsage(entries) {
    const MB = 1024 * 1024;
    const buckets = new Map();
    let totalDownloadMb = 0;
    let totalUploadMb = 0;
    for (let i = 1; i < entries.length; i++) {
        const prev = entries[i - 1].data?.network;
        const cur = entries[i].data?.network;
        if (!prev || !cur) continue;
        const rxMb = Math.max(0, cur.rx_bytes - prev.rx_bytes) / MB;
        const txMb = Math.max(0, cur.tx_bytes - prev.tx_bytes) / MB;
        totalDownloadMb += rxMb;
        totalUploadMb += txMb;
        const ts = entries[i].timestamp;
        if (!ts) continue;
        const d = new Date(ts.replace(" ", "T") + "Z");
        if (isNaN(d.getTime())) continue;
        const pad = (n) => String(n).padStart(2, "0");
        const bucketLabel = `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:00`;
        const bucket = buckets.get(bucketLabel) || { downloadMb: 0, uploadMb: 0 };
        bucket.downloadMb += rxMb;
        bucket.uploadMb += txMb;
        buckets.set(bucketLabel, bucket);
    }
    const labels = [];
    const downloadMb = [];
    const uploadMb = [];
    for (const [label, bucket] of buckets) {
        labels.push(label);
        downloadMb.push(bucket.downloadMb);
        uploadMb.push(bucket.uploadMb);
    }
    return { labels, downloadMb, uploadMb, totalDownloadMb, totalUploadMb };
}
function formatNetworkTotalMb(totalMb) {
    return totalMb >= 1024 ? `${(totalMb / 1024).toFixed(2)} GB` : `${totalMb.toFixed(0)} MB`;
}
function renderStatsNetworkBarChart(labels, downloadMb, uploadMb) {
    const canvasId = "stats-chart-network-bar";
    const canvas = document.getElementById(canvasId);
    if (!canvas || typeof Chart === "undefined") return;
    if (statsCharts[canvasId]) {
        statsCharts[canvasId].destroy();
        delete statsCharts[canvasId];
    }
    if (labels.length === 0) {
        setStatsChartBoxVisible(canvas, false);
        return;
    }
    setStatsChartBoxVisible(canvas, true);
    statsCharts[canvasId] = new Chart(canvas.getContext("2d"), {
        type: "bar",
        data: {
            labels,
            datasets: [
                { label: "Download (MB)", data: downloadMb, backgroundColor: STATS_CHART_COLORS[0] },
                { label: "Upload (MB)", data: uploadMb, backgroundColor: STATS_CHART_COLORS[1] },
            ]
        },
        options: {
            responsive: true,
            maintainAspectRatio: false,
            animation: false,
            interaction: { mode: "index", axis: "x", intersect: false },
            scales: {
                x: {
                    ticks: { maxRotation: 45, minRotation: 0, autoSkip: true, color: "#9aa4b2" }, grid: { color: "rgba(255,255,255,0.06)" }
                },
                y: { title: { display: true, text: "MB", color: "#9aa4b2" }, ticks: { color: "#9aa4b2" }, grid: { color: "rgba(255,255,255,0.06)" }, beginAtZero: true }
            },
            plugins: {
                legend: { display: true, labels: { color: "#c9d1d9", boxWidth: 12 } }
            }
        }
    });
}
function renderStatsNetworkChart(entries) {
    const mbps = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        if (typeof d.network?.rx_mbps === "number") out["Download (Mbps)"] = d.network.rx_mbps;
        if (typeof d.network?.tx_mbps === "number") out["Upload (Mbps)"] = d.network.tx_mbps;
        return out;
    });
    renderStatsChart("stats-chart-network", mbps.labels, mbps.seriesMap, "Mbps");
    const { labels, downloadMb, uploadMb, totalDownloadMb, totalUploadMb } = buildNetworkHourlyUsage(entries);
    renderStatsNetworkBarChart(labels, downloadMb, uploadMb);
    const totalEl = document.getElementById("stats-network-total");
    if (totalEl) {
        totalEl.textContent = labels.length > 0
            ? `— Total: ${formatNetworkTotalMb(totalDownloadMb)} down, ${formatNetworkTotalMb(totalUploadMb)} up`
            : "";
    }
}
function renderStatsCharts(resp) {
    const entries = resp.entries || [];
    populateStatsAlgoSelect(entries);
    const algoFilter = document.getElementById("stats-algo-select")?.value || "all";
    const gpuWatts = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        (d.gpus || []).forEach((g) => { out[`GPU${g.index}`] = g.power_watts; });
        return out;
    });
    renderStatsChart("stats-chart-gpu-watts", gpuWatts.labels, gpuWatts.seriesMap, "Watts");
    const gpuTemp = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        (d.gpus || []).forEach((g) => {
            out[`GPU${g.index} Temp`] = g.temp;
            out[`GPU${g.index} Fan`] = g.fan_percent ?? g.fan_speed;
        });
        return out;
    });
    const STATS_FAN_COLOR = "#f0a860";
    renderStatsChart("stats-chart-gpu-temp", gpuTemp.labels, gpuTemp.seriesMap, "°C", (name) => {
        if (name.endsWith(" Fan")) return STATS_FAN_COLOR;
        const idx = parseInt(name.replace("GPU", "").replace(" Temp", ""), 10) || 0;
        return STATS_CHART_COLORS[idx % STATS_CHART_COLORS.length];
    }, {
        axisForName: (name) => (name.endsWith(" Fan") ? "y1" : "y"),
        y1Label: "Fan %",
        dashForName: (name) => (name.endsWith(" Fan") ? [4, 3] : undefined)
    });
    const gpuUtil = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        (d.gpus || []).forEach((g) => { out[`GPU${g.index}`] = g.util; });
        return out;
    });
    renderStatsChart("stats-chart-gpu-util", gpuUtil.labels, gpuUtil.seriesMap, "%");
    const gpuMemTemp = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        (d.gpus || []).forEach((g) => {
            const memTemp = DataHelper.getGpuMemTemp(g);
            if (memTemp !== null && memTemp !== undefined) out[`GPU${g.index}`] = memTemp;
        });
        return out;
    });
    renderStatsChart("stats-chart-gpu-mem-temp", gpuMemTemp.labels, gpuMemTemp.seriesMap, "°C", (name) => {
        const idx = parseInt(name.replace("GPU", ""), 10) || 0;
        return STATS_CHART_COLORS[idx % STATS_CHART_COLORS.length];
    });
    const gpuVram = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        (d.gpus || []).forEach((g) => {
            out[`GPU${g.index}`] = typeof g.vram_used === "number" ? (g.vram_used / 1024) : undefined;
        });
        return out;
    });
    renderStatsChart("stats-chart-gpu-vram", gpuVram.labels, gpuVram.seriesMap, "GB");
    const gpuCoreClock = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        (d.gpus || []).forEach((g) => { out[`GPU${g.index}`] = g.sm_clock ?? g.core_clock; });
        return out;
    });
    renderStatsChart("stats-chart-gpu-core-clock", gpuCoreClock.labels, gpuCoreClock.seriesMap, "MHz");
    const gpuMemClock = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        (d.gpus || []).forEach((g) => { out[`GPU${g.index}`] = g.mem_clock ?? g.memory_clock; });
        return out;
    });
    renderStatsChart("stats-chart-gpu-mem-clock", gpuMemClock.labels, gpuMemClock.seriesMap, "MHz");
    const cpuTemp = buildLabelsAndSeries(entries, (d) => ({ "CPU Temp": d.cpu_temp }));
    renderStatsChart("stats-chart-cpu-temp", cpuTemp.labels, cpuTemp.seriesMap, "°C");
    const cpuUsage = buildLabelsAndSeries(entries, (d) => ({ "CPU Usage": d.cpu_usage }));
    renderStatsChart("stats-chart-cpu-util", cpuUsage.labels, cpuUsage.seriesMap, "%");
    const ramUsage = buildLabelsAndSeries(entries, (d) => {
        const mem = d.memory || {};
        return { "RAM Usage": typeof mem.used_mb === "number" ? (mem.used_mb / 1024) : undefined };
    });
    renderStatsChart("stats-chart-ram", ramUsage.labels, ramUsage.seriesMap, "GB");
    const load = buildLabelsAndSeries(entries, (d) => {
        const l = d.load || {};
        return { "1m": l["1m"], "5m": l["5m"], "15m": l["15m"] };
    });
    renderStatsChart("stats-chart-load", load.labels, load.seriesMap, "Load");
    renderStatsNetworkChart(entries);
    let maxHashrateHs = 0;
    entries.forEach((entry) => {
        (DataHelper.getAllAlgorithms(entry.data) || []).forEach((algo) => {
            if (algoFilter !== "all" && DataHelper.getAlgorithmName(algo) !== algoFilter) return;
            const hr = DataHelper.getTotalHashrateHS(algo);
            if (hr > maxHashrateHs) maxHashrateHs = hr;
        });
    });
    const hashrateUnitOverride = document.getElementById("stats-hashrate-unit-select")?.value || "auto";
    const hashrateUnit = hashrateUnitOverride !== "auto" && HASHRATE_UNIT_MULTIPLIERS[hashrateUnitOverride]
        ? { unit: hashrateUnitOverride === "KH/s" ? "kH/s" : hashrateUnitOverride, divisor: HASHRATE_UNIT_MULTIPLIERS[hashrateUnitOverride] }
        : pickHashrateUnitForChart(maxHashrateHs);
    const hashrate = buildLabelsAndSeries(entries, (d) => {
        const out = {};
        (DataHelper.getAllAlgorithms(d) || []).forEach((algo) => {
            const algoName = DataHelper.getAlgorithmName(algo);
            if (algoFilter !== "all" && algoName !== algoFilter) return;
            const hr = DataHelper.getTotalHashrateHS(algo);
            if (hr > 0) {
                out[algoName] = (out[algoName] || 0) + hr / hashrateUnit.divisor;
            }
        });
        return out;
    });
    const hashrateMiners = {};
    entries.forEach((entry, i) => {
        (DataHelper.getAllAlgorithms(entry.data) || []).forEach((algo) => {
            const algoName = DataHelper.getAlgorithmName(algo);
            if (algoFilter !== "all" && algoName !== algoFilter) return;
            const hr = DataHelper.getTotalHashrateHS(algo);
            if (hr <= 0) return;
            if (!hashrateMiners[algoName]) hashrateMiners[algoName] = {};
            if (!hashrateMiners[algoName][i]) hashrateMiners[algoName][i] = [];
            hashrateMiners[algoName][i].push({ minerName: algo.minerName || "unknown" });
        });
    });
    const hashrateSegmentColor = buildHashrateSegmentColorFn(hashrateMiners);
    const hashrateLegendColorForName = (algoName) =>
        hashrateSegmentColor(algoName, hashrate.labels.length - 1);
    renderStatsChart("stats-chart-hashrate", hashrate.labels, hashrate.seriesMap, hashrateUnit.unit, hashrateLegendColorForName, {
        externalTooltip: buildHashrateTooltipHandler(hashrateMiners),
        segmentColorForName: hashrateSegmentColor
    });
    renderHashrateMinerLegend(hashrateMiners);
}
function buildHashrateSegmentColorFn(contributors) {
    return (algoName, dataIndex) => {
        const byIndex = contributors[algoName];
        if (byIndex) {
            for (let i = dataIndex; i >= 0; i--) {
                const miners = byIndex[i];
                if (miners && miners.length) return stableColorForName(miners[0].minerName);
            }
        }
        return stableColorForName(algoName);
    };
}
function renderHashrateMinerLegend(contributors) {
    const el = document.getElementById("stats-hashrate-miner-legend");
    if (!el) return;
    const minerNames = new Set();
    Object.values(contributors).forEach((byIndex) => {
        Object.values(byIndex).forEach((entries) => {
            entries.forEach((entry) => minerNames.add(entry.minerName));
        });
    });
    const sorted = Array.from(minerNames).sort((a, b) => a.localeCompare(b));
    el.innerHTML = sorted.map((name) => {
        const color = stableColorForName(name);
        return `<span class="stats-hashrate-miner-legend-item"><span class="stats-hashrate-miner-legend-swatch" style="background:${color}"></span>${escapeHtml(name)}</span>`;
    }).join("");
}
function openUnlockModal() {
    if (!viewOnlyMode) return;
    document.getElementById("unlock-modal").classList.remove("hidden");
    document.getElementById("unlock-code-row").classList.add("hidden");
    setUnlockStatus("", "");
    document.getElementById("unlock-code-input").value = "";
    document.getElementById("unlock-email-input").value = "";
}
function closeUnlockModal() {
    document.getElementById("unlock-modal").classList.add("hidden");
}
function setUnlockStatus(text, kind) {
    const el = document.getElementById("unlock-status");
    if (!el) return;
    el.textContent = text;
    el.className = "unlock-status" + (kind ? ` ${kind}` : "");
}
async function requestUnlockCode() {
    const emailInput = document.getElementById("unlock-email-input");
    const email = (emailInput?.value || "").trim();
    if (!email) {
        setUnlockStatus("Enter the configured email address first.", "error");
        emailInput?.focus();
        return;
    }
    const btn = document.getElementById("btn-unlock-request-code");
    if (btn) btn.disabled = true;
    setUnlockStatus("Sending code...", "");
    try {
        const res = await fetch(`${API}/api/view-only/request-code`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ email }),
        });
        const data = await res.json().catch(() => ({}));
        if (res.ok && data.status === "sent") {
            setUnlockStatus("Code sent - check your email.", "ok");
            document.getElementById("unlock-code-row").classList.remove("hidden");
            document.getElementById("unlock-code-input").focus();
        } else if (data.status === "already_unlocked") {
            setUnlockStatus("Already unlocked.", "ok");
        } else {
            setUnlockStatus(data.detail || "Failed to send code.", "error");
        }
    } catch (e) {
        setUnlockStatus("Network error sending code.", "error");
    } finally {
        if (btn) btn.disabled = false;
    }
}
async function submitUnlockCode() {
    const input = document.getElementById("unlock-code-input");
    const code = (input?.value || "").trim();
    if (!code) {
        setUnlockStatus("Enter the code from the email first.", "error");
        return;
    }
    const btn = document.getElementById("btn-unlock-submit-code");
    if (btn) btn.disabled = true;
    setUnlockStatus("Checking code...", "");
    try {
        const res = await fetch(`${API}/api/view-only/verify-code`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ code }),
        });
        const data = await res.json().catch(() => ({}));
        if (res.ok && data.status === "unlocked") {
            viewOnlyMode = false;
            applyViewOnlyMode();
            setUnlockStatus("Unlocked! Full control restored on this browser.", "ok");
            setTimeout(closeUnlockModal, 1200);
        } else {
            setUnlockStatus(data.detail || "Invalid or expired code.", "error");
        }
    } catch (e) {
        setUnlockStatus("Network error verifying code.", "error");
    } finally {
        if (btn) btn.disabled = false;
    }
}
async function logoutRemoteUnlock() {
    if (!confirm("Log out of remote unlock and return to view-only mode?")) {
        return;
    }
    const btn = document.getElementById("btn-remote-logout");
    if (btn) btn.disabled = true;
    try {
        await fetch(`${API}/api/view-only/logout`, { method: "POST" });
    } catch (e) {
        console.warn("[ViewOnly] Logout request failed:", e);
    } finally {
        viewOnlyMode = true;
        applyViewOnlyMode();
        if (btn) btn.disabled = false;
    }
}
console.log("Location pathname:", window.location.pathname);
console.log("Calculated BASE_PATH before config:", BASE_PATH);
function initModalCollapseToggle(modalId, buttonId) {
    const btn = document.getElementById(buttonId);
    const modal = document.getElementById(modalId);
    if (!btn || !modal || btn.dataset.wired) return;
    btn.dataset.wired = "1";
    btn.addEventListener("click", () => {
        const collapsed = modal.classList.toggle("row-collapsed");
        btn.classList.toggle("active", collapsed);
        setCollapseButtonState(btn, collapsed);
    });
}
function resetModalCollapseState(modalId, buttonId) {
    const modal = document.getElementById(modalId);
    const btn = document.getElementById(buttonId);
    modal?.classList.remove("row-collapsed");
    btn?.classList.remove("active");
    setCollapseButtonState(btn, false);
}
let statusLogCounts = {};
let statusLogSeverityByRig = {};
function refreshStatusLogRigSelectIfOpen() {
    if (!document.getElementById("statuslog-modal")?.classList.contains("hidden")) {
        populateStatusLogRigSelect();
    }
}
async function fetchStatusLogCounts() {
    try {
        const res = await fetch(`${API}/api/status-log-counts`);
        if (!res.ok) return;
        statusLogCounts = await res.json();
        queueRender();
        refreshStatusLogRigSelectIfOpen();
    } catch (e) {
        console.error("Error fetching status log counts:", e);
    }
}
async function fetchStatusLogSeverity() {
    try {
        const res = await fetch(`${API}/api/status-log-severity`);
        if (!res.ok) return;
        statusLogSeverityByRig = await res.json();
        queueRender();
    } catch (e) {
        console.error("Error fetching status log severity:", e);
    }
}
function updateStatusLogBadgeClass(badgeEl, rigName) {
    const sev = statusLogSeverityByRig[rigName];
    badgeEl.classList.toggle("has-critical", !!sev?.critical);
    badgeEl.classList.toggle("has-warn", !sev?.critical && !!sev?.warn);
}
let lastSyncedStatsRig = null;
let lastSyncedStatuslogRig = null;
let lastObservedStatuslogSelectionRig = null;
let lastSyncedWdConfigRig = null;
let lastSyncedAgentConfRig = null;
function syncOpenModulesToSelection() {
    const count = selectedRigs.size;
    const countLabel = count === 1 ? "worker" : "workers";
    const fsModal = document.getElementById("fs-modal");
    if (fsModal && !fsModal.classList.contains("hidden")) {
        const el = document.getElementById("fs-target-count");
        const label = document.getElementById("fs-target-label");
        if (el) el.textContent = count;
        if (label) label.textContent = countLabel;
    }
    const ocModal = document.getElementById("oc-modal");
    if (ocModal && !ocModal.classList.contains("hidden")) {
        const el = document.getElementById("oc-target-count");
        const label = document.getElementById("oc-target-label");
        if (el) el.textContent = count;
        if (label) label.textContent = countLabel;
    }
    const wdModal = document.getElementById("wdconfig-modal");
    if (wdModal && !wdModal.classList.contains("hidden")) {
        const el = document.getElementById("wdconfig-target-count");
        const label = document.getElementById("wdconfig-target-label");
        if (el) el.textContent = count;
        if (label) label.textContent = countLabel;
        if (count === 1) {
            const [onlyWd] = selectedRigs;
            if (onlyWd !== lastSyncedWdConfigRig) {
                lastSyncedWdConfigRig = onlyWd;
                autoLoadWdConfigForSelectedRig();
            }
        } else {
            lastSyncedWdConfigRig = null;
        }
    }
    const statsModal = document.getElementById("stats-modal");
    if (statsModal && !statsModal.classList.contains("hidden") && count === 1) {
        const [only] = selectedRigs;
        if (only !== lastSyncedStatsRig) {
            lastSyncedStatsRig = only;
            const sel = document.getElementById("stats-rig-select");
            if (sel && Array.from(sel.options).some(opt => opt.value === only)) {
                sel.value = only;
                loadStatsForSelectedRig();
            }
        }
    }
    const statuslogModal = document.getElementById("statuslog-modal");
    if (statuslogModal && !statuslogModal.classList.contains("hidden") && count === 1) {
        const [onlyLog] = selectedRigs;
        if (onlyLog !== lastObservedStatuslogSelectionRig) {
            lastObservedStatuslogSelectionRig = onlyLog;
            if (onlyLog !== lastSyncedStatuslogRig) {
                lastSyncedStatuslogRig = onlyLog;
                const sel = document.getElementById("statuslog-rig-select");
                if (sel && Array.from(sel.options).some(opt => opt.value === onlyLog)) {
                    sel.value = onlyLog;
                    loadStatusLogList();
                }
            }
        }
    }
    if (isLogsModuleVisible() && count === 1) {
        const [onlyLogs] = selectedRigs;
        if (onlyLogs !== lastSyncedLogsRig) {
            lastSyncedLogsRig = onlyLogs;
            const sel = document.getElementById("logs-rig-select");
            if (sel && Array.from(sel.options).some(opt => opt.value === onlyLogs)) {
                sel.value = onlyLogs;
                fetchLogs();
            }
        }
    }
}
document.addEventListener("DOMContentLoaded", async () => {
    initStatusTimestamps();
    setupHeaderBarHeightSync();
    setupActionOutputWidthSync();
    setupWorkerListWidthSync();
    restoreCmdAreaHeights();
    setupCmdAreaResizeSaving();
    restoreCmdOutputHeight();
    setupCmdOutputResizeSaving();
    restoreCmdModalSize();
    setupCmdModalSizeSaving();
    restoreLogsModalSize();
    setupLogsModalSizeSaving();
    const RESIZABLE_TAB_MODALS = [
        ["stats-modal", "rigcontrol_stats_modal_width"],
        ["wallet-modal", "rigcontrol_wallet_modal_width"],
        ["fs-modal", "rigcontrol_fs_modal_width"],
        ["scheduler-modal", "rigcontrol_scheduler_modal_width"],
        ["workers-modal", "rigcontrol_overview_modal_width"],
        ["worker-detail", "rigcontrol_worker_detail_width"],
        ["gpus-modal", "rigcontrol_gpus_modal_width"],
        ["cpus-modal", "rigcontrol_cpus_modal_width"],
        ["oc-modal", "rigcontrol_oc_modal_width"],
        ["wdconfig-modal", "rigcontrol_wdconfig_modal_width"],
        ["refresh-modal", "rigcontrol_refresh_modal_width"],
        ["statuslog-modal", "rigcontrol_statuslog_modal_width"],
        ["quick-actions-modal", "rigcontrol_quick_actions_modal_width"],
    ];
    resetSavedTabWidthsOnce();
    for (const [containerId, storageKey] of RESIZABLE_TAB_MODALS) {
        restoreResizableDialogWidth(containerId, storageKey);
        setupResizableDialogWidthSaving(containerId, storageKey);
    }
    initDialogResizeHandles();
    initStatuslogColResizer();
    restoreStatuslogListWidth();
    initRawContentTriggers();
    restoreResizableDialogSize("raw-content-modal", "rigcontrol_raw_content_modal_size");
    setupResizableDialogSizeSaving("raw-content-modal", "rigcontrol_raw_content_modal_size");
    setupFsPoolsDialogSizeSaving();
    setupFsMcDialogSizeSaving();
    try {
        initIconFieldSelect(".color-scheme-group-toolbar-icons", "toolbar-icon-field-select");
        initIconFieldSelect(".color-scheme-group-tab-icons", "tab-icon-field-select");
    } catch (e) { console.error("icon dropdowns failed", e); }
    initColorSchemeControls();
    initWallpaperControls();
    initStatPanelStyleControls();
    initToolbarBtnStyleControls();
    initActionOutputIndicatorControl();
    initPageAlignControl();
    initTabAlignControl();
    initToolbarAlignControl();
    initWorkersAlignControl();
    initInfoAlignControl();
    initInfoPanelsControl();
    document.getElementById("btn-reset-browser-data")?.addEventListener("click", () => {
        if (!confirm("Reset all browser data for this dashboard?\n\nThis clears saved themes, colours, column widths, filters and other preferences stored in this browser, then reloads the page. Server data is not affected.")) return;
        try { localStorage.clear(); } catch (e) {}
        try { sessionStorage.clear(); } catch (e) {}
        location.reload();
    });
    initTabLayoutControl();
    initSubTabStyleControl();
    initInfoLabelControls();
    initGpuClocksModal();
    initDocsViewer();
    initTabDefaultStatus();
    document.querySelectorAll(".action-tab").forEach(btn => {
        btn.addEventListener("click", (e) => {
            const mode = e.target.dataset.mode;
            if (mode) setActionMode(mode);
        });
    });
    document.getElementById("btn-wd-enable")?.addEventListener("click", toggleWdEnabled);
    setupHeaderClickHandlers();
    loadColumnState();
    applyHiddenColumnsToDOM();
    document.getElementById("btn-toggle-select")?.addEventListener("click", toggleSelectAll);
    document.getElementById("rig-select-all-checkbox")?.addEventListener("click", (ev) => {
        ev.stopPropagation();
        toggleSelectAllRows();
    });
    document.getElementById("btn-send-cmd")?.addEventListener("click", openCmdModal);
    document.getElementById("btn-close-cmd-modal")?.addEventListener("click", closeCmdModal);
    document.getElementById("btn-cmd-apply-to-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleCmdApplyToDropdown();
    });
    document.getElementById("cmd-apply-to-workers-option")?.addEventListener("click", () => {
        cmdApplyToRigs.clear();
        updateCmdApplyToToggleLabel();
        closeCmdApplyToDropdown();
        updateCmdTargetCount();
        syncCmdRawAfterApplyToChange();
    });
    document.getElementById("cmd-apply-to-select-all-btn")?.addEventListener("click", () => {
        selectAllCmdApplyTo();
    });
    document.getElementById("cmd-apply-to-clear-btn")?.addEventListener("click", () => {
        clearCmdApplyToSelection();
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("cmd-apply-to-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeCmdApplyToDropdown();
        }
    });
    document.getElementById("btn-open-logs")?.addEventListener("click", openLogsModal);
    document.getElementById("btn-close-logs-modal")?.addEventListener("click", closeLogsModal);
    document.getElementById("btn-logs-refresh")?.addEventListener("click", fetchLogs);
    document.getElementById("logs-filter-input")?.addEventListener("input", (e) => {
        localStorage.setItem("rigcontrol_logs_filter", e.target.value);
        applyLogsFilter(false);
    });
    window.addEventListener("resize", () => {
        if (isLogsModuleVisible()) syncLogsFilterWidth();
    });
    document.getElementById("logs-type-select")?.addEventListener("change", (e) => {
        localStorage.setItem("rigcontrol_logs_type", e.target.value);
        updateLogsLinesFieldVisibility();
        fetchLogs();
    });
    document.getElementById("logs-lines-input")?.addEventListener("change", (e) => {
        localStorage.setItem("rigcontrol_logs_lines", e.target.value);
    });
    document.getElementById("logs-auto-refresh-checkbox")?.addEventListener("change", (e) => {
        localStorage.setItem("rigcontrol_logs_auto", e.target.checked ? "1" : "0");
        handleLogsAutoRefreshToggle();
    });
    document.getElementById("logs-interval-input")?.addEventListener("change", (e) => {
        let secs = parseInt(e.target.value, 10);
        if (!Number.isFinite(secs) || secs < 2) secs = 2;
        if (secs > 300) secs = 300;
        e.target.value = secs;
        localStorage.setItem("rigcontrol_logs_interval", String(secs));
        if (document.getElementById("logs-auto-refresh-checkbox")?.checked) {
            startLogsAutoRefresh();
        }
    });
    document.getElementById("btn-logs-interval-up")?.addEventListener("click", () => adjustLogsInterval(1));
    document.getElementById("btn-logs-interval-down")?.addEventListener("click", () => adjustLogsInterval(-1));
    restoreLogsPrefs();
    initTypeFilters();
    initColumnPicker();
    initMinerDisplayFilter();
    document.getElementById("rig-search")?.addEventListener("input", (e) => {
        rigSearchQuery = (e.target.value || "").trim().toLowerCase();
        scheduleRender();
    });
    document.getElementById("view-only-banner")?.addEventListener("click", openUnlockModal);
    document.getElementById("btn-unlock-request-code")?.addEventListener("click", requestUnlockCode);
    document.getElementById("btn-unlock-submit-code")?.addEventListener("click", submitUnlockCode);
    document.getElementById("btn-unlock-close")?.addEventListener("click", closeUnlockModal);
    document.getElementById("btn-unlock-close-x")?.addEventListener("click", closeUnlockModal);
    document.getElementById("unlock-code-input")?.addEventListener("keydown", (e) => {
        if (e.key === "Enter") submitUnlockCode();
    });
    document.getElementById("unlock-email-input")?.addEventListener("keydown", (e) => {
        if (e.key === "Enter") requestUnlockCode();
    });
    document.getElementById("btn-remote-logout")?.addEventListener("click", logoutRemoteUnlock);
    document.getElementById("btn-action-start")?.addEventListener("click", actionStart);
    document.getElementById("btn-action-stop")?.addEventListener("click", actionStop);
    document.getElementById("btn-action-restart")?.addEventListener("click", actionRestart);
    document.getElementById("btn-action-enable")?.addEventListener("click", actionEnable);
    document.getElementById("btn-action-disable")?.addEventListener("click", actionDisable);
    document.getElementById("btn-action-gpureset")?.addEventListener("click", actionGpuReset);
    document.getElementById("btn-gpu-reset-yes")?.addEventListener("click", () => runGpuReset(true));
    document.getElementById("btn-gpu-reset-no")?.addEventListener("click", () => runGpuReset(false));
    document.getElementById("btn-gpu-reset-cancel")?.addEventListener("click", closeGpuResetModal);
    document.getElementById("btn-gpu-reset-close-x")?.addEventListener("click", closeGpuResetModal);
    document.getElementById("btn-action-reboot")?.addEventListener("click", actionReboot);
    document.getElementById("btn-action-shutdown")?.addEventListener("click", actionShutdown);
    document.getElementById("btn-update-agent")?.addEventListener("click", actionUpdateAgent);
    document.getElementById("btn-update-agent-yes")?.addEventListener("click", () => runUpdateAgent(false));
    document.getElementById("btn-update-agent-no")?.addEventListener("click", () => runUpdateAgent(true));
    document.getElementById("btn-update-agent-cancel")?.addEventListener("click", closeUpdateAgentModal);
    document.getElementById("btn-update-agent-close-x")?.addEventListener("click", closeUpdateAgentModal);
    document.getElementById("btn-update-server")?.addEventListener("click", handleUpdateServerClick);
    document.getElementById("btn-update-server-compare")?.addEventListener("click", compareServerFromModal);
    document.getElementById("btn-update-server-run")?.addEventListener("click", runUpdateServer);
    document.getElementById("btn-update-server-cancel")?.addEventListener("click", closeUpdateServerModal);
    document.getElementById("btn-update-server-close-x")?.addEventListener("click", closeUpdateServerModal);
    document.getElementById("btn-quick-a")?.addEventListener("click", (e) => handleQuickActionClick("a", e));
    document.getElementById("btn-quick-b")?.addEventListener("click", (e) => handleQuickActionClick("b", e));
    document.getElementById("btn-quick-c")?.addEventListener("click", (e) => handleQuickActionClick("c", e));
    document.getElementById("btn-qa-apply")?.addEventListener("click", applyQuickActionsModal);
    document.getElementById("btn-qa-cancel")?.addEventListener("click", closeQuickActionsModal);
    document.getElementById("btn-qa-close-x")?.addEventListener("click", closeQuickActionsModal);
    document.getElementById("btn-cmd-send")?.addEventListener("click", submitCmd);
    document.getElementById("btn-cmd-clear-send")?.addEventListener("click", clearOutputAndSend);
    document.getElementById('btn-cmd-clear').addEventListener('click', handleCmdClearAll);
    document.getElementById('btn-clear-fs').addEventListener('click', function() {
        document.getElementById("fs-raw").value = '';
        fsCurrentFlightsheetId = "";
        selectedFlightsheetId = null;
        autoResizeFsRaw();
        clearFsFields();
        fsSetDefaultTemplate();
        document.querySelectorAll('.selected').forEach(item => {
            item.classList.remove('active');
            item.classList.remove('selected');
            item.removeAttribute('aria-selected');
        });
        document.getElementById("fs-name").value = '';
        clearFsApplyToSelection();
        const status = document.getElementById("fs-status");
        if (status) status.textContent = "Cleared";
    });
    fsSetDefaultTemplate();
    document.getElementById("fs-slot-writes")?.addEventListener("change", (ev) => {
        const cb = ev.target.closest ? ev.target.closest(".fs-slot-write") : null;
        if (!cb) return;
        const svc = cb.dataset.service;
        fsSlotChecked[svc] = cb.checked;
        if (cb.checked && svc !== getCurrentFsServiceType()) fsSwitchServiceTab(svc);
        fsUpdateRestartCheckboxDisabled();
        const rawEl = document.getElementById("fs-raw");
        if (rawEl) {
            rawEl.value = buildFsActivePreview();
            autoResizeFsRaw();
        }
    });
    fsSyncSlotChecksUI();
    document.getElementById("fs-raw")?.addEventListener("input", (e) => {
        autoResizeFsRaw();
        populateFsFieldsFromRaw(e.target.value);
    });
    {
        const infoBtn = document.getElementById("btn-fs-miner-info");
        const minerInput = document.getElementById("fs-field-miner");
        const refreshInfoTip = () => { if (infoBtn) infoBtn.title = fsMinerTemplateText(minerInput?.value); };
        const closeInfoPop = () => document.getElementById("fs-miner-info-pop")?.remove();
        infoBtn?.addEventListener("mouseenter", refreshInfoTip);
        infoBtn?.addEventListener("focus", refreshInfoTip);
        minerInput?.addEventListener("input", refreshInfoTip);
        infoBtn?.addEventListener("click", (e) => {
            e.stopPropagation();
            if (document.getElementById("fs-miner-info-pop")) { closeInfoPop(); return; }
            const pop = document.createElement("div");
            pop.id = "fs-miner-info-pop";
            pop.className = "fs-miner-info-pop";
            pop.textContent = fsMinerTemplateText(minerInput?.value);
            infoBtn.parentNode.appendChild(pop);
        });
        document.addEventListener("click", (e) => {
            if (!e.target.closest("#fs-miner-info-pop")) closeInfoPop();
        });
        refreshInfoTip();
    }
    document.getElementById("btn-fs-open-miner-config")?.addEventListener("click", () => {
        openFsMinerConfigModal();
    });
    document.getElementById("btn-fs-miner-config-close")?.addEventListener("click", () => {
        closeFsMinerConfigModal();
    });
    document.getElementById("btn-fs-mc-apply")?.addEventListener("click", () => {
        const rawEl = document.getElementById("fs-raw");
        if (rawEl) {
            rawEl.value = buildFsActivePreview();
            autoResizeFsRaw();
        }
        closeFsMinerConfigModal();
    });
    document.getElementById("btn-fs-mc-cancel")?.addEventListener("click", () => {
        fsMcCancel();
    });
    document.getElementById("btn-fs-mc-clear")?.addEventListener("click", () => {
        fsMcClearCurrentTab();
    });
    document.getElementById("fs-miner-config-tabs")?.addEventListener("click", (e) => {
        const btn = e.target.closest(".fs-miner-config-tab");
        if (!btn) return;
        fsMcSwitchTab(btn.dataset.service);
    });
    document.getElementById("fs-service-tabs")?.addEventListener("click", (e) => {
        const btn = e.target.closest(".fs-service-tab");
        if (!btn) return;
        fsSwitchServiceTab(btn.dataset.service);
    });
    fsSyncServiceTabsUI();
    document.getElementById("btn-fs-apply-to-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleFsApplyToDropdown();
    });
    document.getElementById("fs-apply-to-workers-option")?.addEventListener("click", () => {
        fsApplyToRigs.clear();
        updateFsApplyToToggleLabel();
        closeFsApplyToDropdown();
        syncFsRawAfterApplyToChange();
    });
    document.getElementById("fs-apply-to-select-all-btn")?.addEventListener("click", () => {
        selectAllFsApplyTo();
    });
    document.getElementById("fs-apply-to-clear-btn")?.addEventListener("click", () => {
        clearFsApplyToSelection();
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("fs-apply-to-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeFsApplyToDropdown();
        }
    });
    document.getElementById("btn-send-it-fs")?.addEventListener("click", sendItFs);
    initSendConfirmCheckbox("confirm-fs", "fs");
    document.getElementById("btn-save-fs")?.addEventListener("click", () => saveFlightsheetFromDialog(false));
    document.getElementById("btn-save-fs-new")?.addEventListener("click", () => saveFlightsheetFromDialog(true));
    document.getElementById("btn-delete-fs")?.addEventListener("click", deleteFlightsheet);
    document.getElementById("fs-select-all-checkbox")?.addEventListener("click", toggleSelectAllFlightsheets);
    document.getElementById("wallet-select-all-checkbox")?.addEventListener("click", toggleSelectAllWallets);
    document.getElementById("fs-search")?.addEventListener("input", filterFlightsheetList);
    document.getElementById("fs-algo-filter")?.addEventListener("change", filterFlightsheetList);
    document.getElementById("fs-miner-filter")?.addEventListener("change", filterFlightsheetList);
    document.getElementById("fs-fields-panel")?.addEventListener("input", (e) => {
        updateRawFromFieldChange(e.target);
    });
    document.getElementById("fs-miner-config-modal")?.addEventListener("input", (e) => {
        updateRawFromFieldChange(e.target);
    });
    document.getElementById("fs-mc-pool-token")?.addEventListener("input", (e) => {
        fsPoolUrlToken = e.target.value;
        const poolEl = document.getElementById("fs-field-pool");
        const sslOn = forcedSchemeFromPoolToken(fsPoolUrlToken);
        if (sslOn !== null) {
            if (fsExtraPoolUrls.length > 0) {
                fsPrimaryPoolUrl = applyForcedPoolScheme(fsPrimaryPoolUrl, sslOn);
                fsExtraPoolUrls = fsExtraPoolUrls.map((u) => applyForcedPoolScheme(u, sslOn));
                refreshFsPoolFieldDisplay();
            } else if (poolEl) {
                poolEl.value = applyForcedPoolScheme(poolEl.value, sslOn);
            }
        }
        if (poolEl) updateRawFromFieldChange(poolEl);
    });
    const fsVerEl = document.getElementById("fs-field-miner-version");
    fsVerEl?.addEventListener("focus", () => { fsVerEl.dataset.prevVer = fsVerEl.value; });
    fsVerEl?.addEventListener("input", () => {
        const def = templateOnlyMinerDef(document.getElementById("fs-field-miner")?.value || "");
        const urlEl = document.getElementById("fs-field-custom-miner-url");
        if (def && urlEl) {
            const prevUrl = templateInstallUrl(def, fsVerEl.dataset.prevVer || "");
            if (!urlEl.value.trim() || urlEl.value.trim() === prevUrl) urlEl.value = templateInstallUrl(def, fsVerEl.value);
        }
        fsVerEl.dataset.prevVer = fsVerEl.value;
        updateFsMinerConfigCustomVisibility();
    });
    document.getElementById("btn-fs-reset-miner-template")?.addEventListener("click", () => {
        const nameEl = document.getElementById("fs-field-custom-miner");
        const urlEl = document.getElementById("fs-field-custom-miner-url");
        fsFillTemplateMinerFields();
        updateRawFromFieldChange(urlEl || nameEl);
    });
    document.getElementById("fs-field-miner")?.addEventListener("change", (e) => {
        fsClearCustomFieldsForTemplateMiner();
        updateRawFromFieldChange(e.target);
    });
    document.getElementById("fs-field-miner")?.addEventListener("input", () => {
        if (!document.getElementById("fs-miner-config-modal")?.classList.contains("hidden")) {
            updateFsMinerConfigTitle();
            updateFsMinerConfigCustomVisibility();
        }
    });
    ["fs-field-wallet", "fs-field-miner", "fs-field-algo", "fs-field-pass", "fs-field-pool"].forEach((id) => {
        document.querySelector(`label[for="${id}"]`)?.addEventListener("click", (e) => {
            e.preventDefault();
        });
    });
    document.getElementById("fs-field-wallet")?.addEventListener("input", (e) => {
        renderFsWalletSuggestions(e.target.value);
    });
    document.getElementById("fs-field-wallet")?.addEventListener("focus", (e) => {
        renderFsWalletSuggestions(e.target.value);
    });
    document.getElementById("fs-field-wallet")?.addEventListener("click", (e) => {
        renderFsWalletSuggestions(e.target.value);
    });
    document.getElementById("fs-field-miner")?.addEventListener("input", (e) => {
        fsMinerRawOriginal = "";
        renderFsMinerSuggestions(e.target.value);
        refreshFsPoolFieldDisplay();
    });
    document.getElementById("fs-field-miner")?.addEventListener("focus", (e) => {
        renderFsMinerSuggestions(e.target.value);
    });
    document.getElementById("fs-field-miner")?.addEventListener("click", (e) => {
        renderFsMinerSuggestions(e.target.value);
    });
    document.getElementById("fs-field-algo")?.addEventListener("input", (e) => {
        renderFsAlgoSuggestions(e.target.value);
    });
    document.getElementById("fs-field-algo")?.addEventListener("focus", (e) => {
        renderFsAlgoSuggestions(e.target.value);
    });
    document.getElementById("fs-field-algo")?.addEventListener("click", (e) => {
        renderFsAlgoSuggestions(e.target.value);
    });
    document.getElementById("fs-field-pass")?.addEventListener("input", (e) => {
        renderFsPassSuggestions(e.target.value);
    });
    document.getElementById("fs-field-pass")?.addEventListener("focus", (e) => {
        renderFsPassSuggestions(e.target.value);
    });
    document.getElementById("fs-field-pass")?.addEventListener("click", (e) => {
        renderFsPassSuggestions(e.target.value);
    });
    initFsSslTlsIndicators();
    document.getElementById("fs-field-pool")?.addEventListener("input", (e) => {
        fsPrimaryPoolUrl = e.target.value;
        renderFsPoolSuggestions(e.target.value);
    });
    document.getElementById("fs-field-pool")?.addEventListener("focus", (e) => {
        renderFsPoolSuggestions(e.target.value);
    });
    document.getElementById("fs-field-pool")?.addEventListener("click", (e) => {
        renderFsPoolSuggestions(e.target.value);
    });
    document.getElementById("fs-field-pool")?.addEventListener("paste", (e) => {
        const text = (e.clipboardData || window.clipboardData)?.getData("text") || "";
        const lines = extractPoolLinesFromText(text);
        if (lines.length === 0) return;
        if (lines.length === 1 && lines[0] === text.trim()) return;
        e.preventDefault();
        const poolEl = e.target;
        if (lines.length === 1) {
            poolEl.value = lines[0];
            fsExtraPoolUrls = [];
            fsPrimaryPoolUrl = "";
        } else {
            fsPrimaryPoolUrl = lines[0];
            fsExtraPoolUrls = lines.slice(1);
        }
        updateManagePoolsBtnLabel();
        refreshFsPoolFieldDisplay();
        updateRawFromFieldChange(poolEl);
    });
    document.getElementById("fs-field-ssl")?.addEventListener("change", (e) => {
        return;
        const poolEl = document.getElementById("fs-field-pool");
        if (!poolEl) return;
        const sslOn = e.target.checked;
        const flip = (full) => {
            const hasScheme = /^stratum\+(ssl|tcp):\/\//i.test((full || "").trim());
            return styledFsPoolUrlIfScheme(bareFsPoolUrl(full), sslOn, hasScheme);
        };
        if (fsExtraPoolUrls.length > 0) {
            fsPrimaryPoolUrl = flip(fsPrimaryPoolUrl);
            fsExtraPoolUrls = fsExtraPoolUrls.map(flip);
            refreshFsPoolFieldDisplay();
            updateRawFromFieldChange(poolEl);
            return;
        }
        const flipped = flip(poolEl.value);
        if (!flipped) return;
        poolEl.value = flipped;
        updateRawFromFieldChange(poolEl);
    });
    document.getElementById("fs-field-tls")?.addEventListener("change", (e) => {
        return;
        const argsEl = document.getElementById("fs-field-args");
        const minerLowerForTls = (document.getElementById("fs-field-miner")?.value || "").toLowerCase();
        if (argsEl) {
            if (isSrbminerFamily(minerLowerForTls)) {
                const hasTls = /(^|\s)--tls\s+\S+/.test(argsEl.value);
                if (e.target.checked) {
                    argsEl.value = hasTls
                        ? argsEl.value.replace(/(^|\s)--tls\s+\S+/, (m, pre) => `${pre}--tls true`)
                        : (argsEl.value.trim() ? argsEl.value.trim() + " " : "") + "--tls true";
                } else if (hasTls) {
                    argsEl.value = argsEl.value
                        .replace(/(^|\s)--tls\s+\S+/, " ")
                        .replace(/\s+/g, " ")
                        .trim();
                }
                fsSrbminerOriginalUserConfig = "";
            } else {
                const hasTls = /(^|\s)--tls(\s|$)/.test(argsEl.value);
                if (e.target.checked && !hasTls) {
                    argsEl.value = (argsEl.value.trim() ? argsEl.value.trim() + " " : "") + "--tls";
                } else if (!e.target.checked && hasTls) {
                    argsEl.value = argsEl.value
                        .replace(/(^|\s)--tls(?=\s|$)/, " ")
                        .replace(/\s+/g, " ")
                        .trim();
                }
            }
        }
        const poolEl = document.getElementById("fs-field-pool");
        if (poolEl) updateRawFromFieldChange(poolEl);
    });
    document.getElementById("btn-manage-pools")?.addEventListener("click", openManagePoolsDialog);
    document.getElementById("btn-fs-pools-save")?.addEventListener("click", saveManagePoolsDialog);
    document.getElementById("btn-fs-pools-cancel")?.addEventListener("click", closeManagePoolsDialog);
    document.getElementById("btn-fs-pools-close-x")?.addEventListener("click", closeManagePoolsDialog);
    document.getElementById("btn-fs-custom-url")?.addEventListener("click", openFsCustomUrlDialog);
    document.getElementById("btn-fs-custom-url-cancel")?.addEventListener("click", closeFsCustomUrlDialog);
    document.getElementById("btn-fs-custom-url-close-x")?.addEventListener("click", closeFsCustomUrlDialog);
    document.getElementById("btn-fs-custom-url-apply")?.addEventListener("click", applyFsCustomUrlDialog);
    document.getElementById("fs-custom-url-tabs")?.addEventListener("click", (e) => {
        const btn = e.target.closest(".fs-miner-config-tab");
        if (!btn) return;
        fsCustomUrlSwitchTab(btn.dataset.service);
    });
    restoreResizableDialogWidth("fs-custom-url-modal", "rigcontrol_fs_custom_url_modal_width");
    setupResizableDialogWidthSaving("fs-custom-url-modal", "rigcontrol_fs_custom_url_modal_width");
    document.getElementById("btn-save-fs-wallet")?.addEventListener("click", openFsWalletSaveDialog);
    document.getElementById("btn-fs-wallet-save-confirm")?.addEventListener("click", confirmFsWalletSave);
    document.getElementById("btn-fs-wallet-save-cancel")?.addEventListener("click", closeFsWalletSaveDialog);
    document.getElementById("btn-fs-wallet-save-close-x")?.addEventListener("click", closeFsWalletSaveDialog);
    document.getElementById("btn-fs-copy-json")?.addEventListener("click", copyFsCombinedJsonToClipboard);
    {
        const advToggle = document.getElementById("fs-adv-toggle");
        const toggleAdv = () => {
            const group = document.getElementById("fs-adv-group");
            const arrows = advToggle ? advToggle.querySelectorAll(".fs-adv-arrow") : [];
            if (!group || !advToggle) return;
            const show = group.hidden;
            group.hidden = !show;
            arrows.forEach((a) => { a.innerHTML = show ? "&#9650;" : "&#9660;"; });
            advToggle.setAttribute("aria-expanded", show ? "true" : "false");
        };
        advToggle?.addEventListener("click", toggleAdv);
        advToggle?.addEventListener("keydown", (e) => {
            if (e.key === "Enter" || e.key === " ") { e.preventDefault(); toggleAdv(); }
        });
    }
    document.getElementById("fs-field-args")?.addEventListener("input", () => {
        fsBzminerOcJsonUserConfig = "";
        fsSrbminerOriginalUserConfig = "";
        fsXmrigOcJsonUserConfig = "";
        fsXmrigCpuConfigJson = "";
    });
    document.getElementById("fs-pools-textarea")?.addEventListener("paste", (e) => {
        const text = (e.clipboardData || window.clipboardData)?.getData("text") || "";
        const lines = extractPoolLinesFromText(text);
        if (lines.length === 0) return;
        if (lines.length === 1 && lines[0] === text.trim()) return;
        e.preventDefault();
        const cleaned = lines.join("\n");
        const ta = e.target;
        const start = ta.selectionStart ?? ta.value.length;
        const end = ta.selectionEnd ?? ta.value.length;
        ta.value = ta.value.slice(0, start) + cleaned + ta.value.slice(end);
        const caret = start + cleaned.length;
        ta.setSelectionRange(caret, caret);
    });
    document.addEventListener("click", (e) => {
        const box = document.getElementById("fs-wallet-suggestions");
        if (box && !box.classList.contains("hidden") && !e.target.closest(".fs-wallet-autocomplete")) {
            box.classList.add("hidden");
        }
        const minerBox = document.getElementById("fs-miner-suggestions");
        if (minerBox && !minerBox.classList.contains("hidden") && !e.target.closest(".fs-miner-autocomplete")) {
            minerBox.classList.add("hidden");
        }
        const algoBox = document.getElementById("fs-algo-suggestions");
        if (algoBox && !algoBox.classList.contains("hidden") && !e.target.closest(".fs-algo-autocomplete")) {
            algoBox.classList.add("hidden");
        }
        const passBox = document.getElementById("fs-pass-suggestions");
        if (passBox && !passBox.classList.contains("hidden") && !e.target.closest(".fs-pass-autocomplete")) {
            passBox.classList.add("hidden");
        }
        const poolBox = document.getElementById("fs-pool-suggestions");
        if (poolBox && !poolBox.classList.contains("hidden") && !e.target.closest(".fs-pool-autocomplete")) {
            poolBox.classList.add("hidden");
        }
        const walletNameBox = document.getElementById("wallet-name-suggestions");
        if (walletNameBox && !walletNameBox.classList.contains("hidden") && !e.target.closest(".wallet-name-autocomplete")) {
            walletNameBox.classList.add("hidden");
        }
        const walletAlgoBox = document.getElementById("wallet-algo-suggestions");
        if (walletAlgoBox && !walletAlgoBox.classList.contains("hidden") && !e.target.closest(".wallet-algo-autocomplete")) {
            walletAlgoBox.classList.add("hidden");
        }
    });
    document.addEventListener("keydown", (e) => {
        if (e.key !== "Escape") return;
        const suggestionBoxIds = [
            "fs-wallet-suggestions",
            "fs-miner-suggestions",
            "fs-algo-suggestions",
            "fs-pass-suggestions",
            "fs-pool-suggestions",
            "wallet-name-suggestions",
            "wallet-algo-suggestions",
        ];
        suggestionBoxIds.forEach((id) => {
            const box = document.getElementById(id);
            if (box && !box.classList.contains("hidden")) {
                box.classList.add("hidden");
                box.innerHTML = "";
            }
        });
    });
    wireUpFsTemplateToken("worker-name-token", "%WORKER_NAME%");
    wireUpFsFieldToken("wallet-field-worker-name-token", "fs-field-wallet", "%WORKER_NAME%");
    wireUpFsTemplateToken("cpu-threads-token", "%CPU_THREADS%");
    wireUpFsTemplateToken("cpu-affinity-token", "%CPU_AFFINITY%");
    wireUpFsTemplateToken("warthog-target-token", "--warthog_verus_hr_target %WARTHOG_TARGET%");
    wireUpFsTemplateToken("url-value-token", "%URL%");
    wireUpFsTemplateToken("pass-value-token", "%PASS%");
    wireUpFsTemplateToken("algo-value-token", "%ALGO%");
    wireUpFsTemplateToken("wallet-full-token", "%WALLET%");
    wireUpFsTemplateToken("wallet-template-token-wal", "%WAL%");
    wireUpFsTemplateToken("wallet-worker-combo-token", "%WAL%.%WORKER_NAME%");
    wireUpFsPoolsSchemeToken("fs-pools-scheme-tcp", "stratum+tcp://");
    wireUpFsPoolsSchemeToken("fs-pools-scheme-ssl", "stratum+ssl://");
    document.getElementById('btn-clear-oc').addEventListener('click', function() {
        document.querySelectorAll('.selected').forEach(item => {
            item.classList.remove('active');
            item.classList.remove('selected');
            item.removeAttribute('aria-selected');
        });
        document.getElementById("oc-name").value = '';
        selectedOverclockId = null;
        ocCurrentOverclockingId = "";
        ocApplyToRigs.clear();
        updateOcApplyToToggleLabel();
        clearOcRows();
        addOcRow(null, { skipRebuild: true });
        rebuildOcRawFromRows();
        const status = document.getElementById("oc-status");
        if (status) status.textContent = "Cleared";
    });
    document.getElementById("btn-send-it-oc")?.addEventListener("click", sendItOc);
    initSendConfirmCheckbox("confirm-oc", "oc");
    document.getElementById("btn-save-oc")?.addEventListener("click", () => saveOverclockFromDialog(false));
    document.getElementById("btn-save-oc-new")?.addEventListener("click", () => saveOverclockFromDialog(true));
    document.getElementById("btn-delete-oc")?.addEventListener("click", deleteOverclock);
    document.getElementById("oc-select-all-checkbox")?.addEventListener("click", toggleSelectAllOverclocks);
    document.getElementById("oc-algo-apply-select")?.addEventListener("change", onOcAlgoApplySelectChange);
    document.getElementById("oc-search")?.addEventListener("input", filterOverclockList);
    document.getElementById("oc-algo-filter")?.addEventListener("change", filterOverclockList);
    document.getElementById("btn-oc-apply-to-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleOcApplyToDropdown();
    });
    document.getElementById("oc-apply-to-workers-option")?.addEventListener("click", () => {
        ocApplyToRigs.clear();
        updateOcApplyToToggleLabel();
        closeOcApplyToDropdown();
        syncOcRawAfterApplyToChange();
    });
    document.getElementById("oc-apply-to-select-all-btn")?.addEventListener("click", () => {
        selectAllOcApplyTo();
    });
    document.getElementById("oc-apply-to-clear-btn")?.addEventListener("click", () => {
        clearOcApplyToSelection();
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("oc-apply-to-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeOcApplyToDropdown();
        }
    });
    document.getElementById("btn-oc-add-row")?.addEventListener("click", () => addOcRow());
    document.getElementById("btn-oc-copy-cmd-preview")?.addEventListener("click", copyOcCmdPreviewToClipboard);
    document.getElementById("btn-oc-send-cmd-preview")?.addEventListener("click", sendOcCmdPreview);
    initOcFanCurveExampleButton();
    document.getElementById("oc-raw")?.addEventListener("input", (e) => {
        loadOcRowsFromScript(e.target.value);
        autoResizeOcRaw();
    });
    document.getElementById("btn-stats-load")?.addEventListener("click", loadStatsForSelectedRig);
    document.getElementById("stats-rig-select")?.addEventListener("change", () => {
        const algoSel = document.getElementById("stats-algo-select");
        if (algoSel) delete algoSel.dataset.userSet;
        loadStatsForSelectedRig();
    });
    document.getElementById("logs-rig-select")?.addEventListener("change", () => {
        fetchLogs();
    });
    document.getElementById("stats-hashrate-unit-select")?.addEventListener("change", () => {
        if (_lastStatsResp) renderStatsCharts(_lastStatsResp);
    });
    document.getElementById("stats-algo-select")?.addEventListener("change", (e) => {
        e.target.dataset.userSet = "1";
        if (_lastStatsResp) renderStatsCharts(_lastStatsResp);
    });
    initStatsRangeSpinner();
    document.getElementById("btn-wdconfig-add-row")?.addEventListener("click", () => addWdConfigRow());
    document.getElementById("btn-wdconfig-logterm-add")?.addEventListener("click", () => addWdLogTermRow());
    document.getElementById("btn-wdconfig-logterm-refresh-counts")?.addEventListener("click", refreshLogWatcherTermCounts);
    document.getElementById("btn-wdconfig-refresh-counts")?.addEventListener("click", refreshMiningAlgoCounts);
    document.getElementById("wdconfig-logwatcher-panel")?.addEventListener("input", (e) => {
        if (e.target && e.target.id === "wdconfig-logwatcher-custom-script") {
            rebuildWdRawFromSettings();
            return;
        }
        updateWdLogTermScriptEnabled();
        rebuildWdRawFromSettings();
    });
    document.getElementById("btn-send-it-wd")?.addEventListener("click", sendItWd);
    initSendConfirmCheckbox("confirm-wd", "wd");
    document.getElementById("btn-statuslog-refresh")?.addEventListener("click", () => loadStatusLogList());
    document.getElementById("btn-statuslog-clear")?.addEventListener("click", clearVisibleStatusLogEntries);
    document.getElementById("btn-statuslog-delete-selected")?.addEventListener("click", deleteSelectedStatusLogEntries);
    document.getElementById("statuslog-select-all")?.addEventListener("change", (e) => {
        toggleAllStatusLogEntries(e.target.checked);
    });
    document.getElementById("cmd-history-select-all")?.addEventListener("change", (e) => {
        toggleAllCmdHistoryEntries(e.target.checked);
    });
    let statuslogSearchDebounceTimer = null;
    const debounceStatuslogSearch = () => {
        clearTimeout(statuslogSearchDebounceTimer);
        statuslogSearchDebounceTimer = setTimeout(() => {
            statuslogPage = 0;
            loadStatusLogList();
        }, 300);
    };
    document.getElementById("statuslog-search-title")?.addEventListener("input", debounceStatuslogSearch);
    document.getElementById("statuslog-search-content")?.addEventListener("input", debounceStatuslogSearch);
    document.getElementById("statuslog-search-title-exclude")?.addEventListener("change", () => {
        statuslogPage = 0;
        loadStatusLogList();
    });
    document.getElementById("statuslog-search-content-exclude")?.addEventListener("change", () => {
        statuslogPage = 0;
        loadStatusLogList();
    });
    document.getElementById("btn-statuslog-prev-page")?.addEventListener("click", () => {
        if (statuslogPage > 0) {
            statuslogPage--;
            loadStatusLogList();
        }
    });
    document.getElementById("btn-statuslog-next-page")?.addEventListener("click", () => {
        statuslogPage++;
        loadStatusLogList();
    });
    document.getElementById("backups-select-all")?.addEventListener("change", (e) => {
        toggleAllBackupFiles(e.target.checked);
    });
    document.getElementById("btn-backups-backup")?.addEventListener("click", runBackupsBackup);
    document.getElementById("btn-backups-restore")?.addEventListener("click", runBackupsRestore);
    document.getElementById("btn-backups-delete")?.addEventListener("click", runBackupsDelete);
    document.getElementById("btn-backups-preview")?.addEventListener("click", runBackupsPreview);
    document.getElementById("btn-backups-refresh")?.addEventListener("click", () => { loadBackupFiles(); });
    document.getElementById("btn-backups-check-config")?.addEventListener("click", runBackupsCheckConfig);
    document.getElementById("btn-backups-test-connection")?.addEventListener("click", runBackupsTestConnection);
    document.getElementById("btn-backups-import-keys")?.addEventListener("click", () => {
        document.getElementById("backups-accesskeys-file-input")?.click();
    });
    document.getElementById("backups-accesskeys-file-input")?.addEventListener("change", (e) => {
        const file = e.target.files && e.target.files[0];
        importAccessKeysFile(file);
        e.target.value = "";
    });
    document.getElementById("statuslog-rig-select")?.addEventListener("change", () => {
        statuslogPage = 0;
        loadStatusLogList();
    });
    document.getElementById("btn-statuslog-severity-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleStatusLogSeverityDropdown();
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("statuslog-severity-filter-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeStatusLogSeverityDropdown();
        }
    });
    document.querySelectorAll(".statuslog-severity-checkbox").forEach((cb) => {
        cb.addEventListener("change", () => {
            if (cb.checked) {
                const otherMode = cb.dataset.mode === "include" ? "exclude" : "include";
                const other = document.querySelector(
                    `.statuslog-severity-checkbox[data-severity="${cb.dataset.severity}"][data-mode="${otherMode}"]`
                );
                if (other) other.checked = false;
            }
            updateStatusLogSeverityToggleLabel();
            statuslogPage = 0;
            loadStatusLogList();
        });
    });
    document.getElementById("btn-statuslog-severity-clear")?.addEventListener("click", () => {
        document.querySelectorAll(".statuslog-severity-checkbox").forEach((cb) => { cb.checked = false; });
        updateStatusLogSeverityToggleLabel();
        statuslogPage = 0;
        loadStatusLogList();
        closeStatusLogSeverityDropdown();
    });
    document.getElementById("wdconfig-hashrate-unit-up")?.addEventListener("click", () => stepWdHashrateUnit(1));
    document.getElementById("wdconfig-hashrate-unit-down")?.addEventListener("click", () => stepWdHashrateUnit(-1));
    document.getElementById("wdconfig-mining-interval-up")?.addEventListener("click", () => stepWdInterval("wdconfig-mining-interval", 1));
    document.getElementById("wdconfig-mining-interval-down")?.addEventListener("click", () => stepWdInterval("wdconfig-mining-interval", -1));
    document.getElementById("wdconfig-logwatcher-interval-up")?.addEventListener("click", () => stepWdInterval("wdconfig-logwatcher-interval", 1));
    document.getElementById("wdconfig-logwatcher-interval-down")?.addEventListener("click", () => stepWdInterval("wdconfig-logwatcher-interval", -1));
    document.getElementById("wdconfig-mining-interval")?.addEventListener("input", () => {
        const el = document.getElementById("wdconfig-mining-interval");
        if (el && Number(el.value) < 5) el.value = 5;
        rebuildWdRawFromSettings();
    });
    document.getElementById("wdconfig-logwatcher-interval")?.addEventListener("input", () => {
        const el = document.getElementById("wdconfig-logwatcher-interval");
        if (el && Number(el.value) < 5) el.value = 5;
        rebuildWdRawFromSettings();
    });
    for (const [id] of WD_GLOBAL_NUMBER_FIELDS) {
        document.getElementById(id)?.addEventListener("input", () => rebuildWdRawFromSettings());
    }
    document.getElementById("wdconfig-mining-enabled")?.addEventListener("input", () => {
        rebuildWdRawFromSettings();
    });
    document.getElementById("wdconfig-logwatcher-enabled")?.addEventListener("input", () => {
        rebuildWdRawFromSettings();
    });
    document.addEventListener("click", (e) => {
        if (e.target.closest(".wdconfig-algo-autocomplete")) return;
        document.querySelectorAll(".wdconfig-algo-suggestions").forEach(box => {
            box.classList.add("hidden");
            box.innerHTML = "";
        });
    });
    initFloatingSuggestionPlacement();
    document.getElementById("btn-load-wdconfig")?.addEventListener("click", loadSelectedWatchdogProfile);
    document.getElementById("btn-save-wdconfig")?.addEventListener("click", saveWatchdogProfileFromDialog);
    document.getElementById("btn-delete-wdconfig")?.addEventListener("click", deleteWatchdogProfile);
    document.getElementById("btn-clear-wdconfig")?.addEventListener("click", clearWdConfigFields);
    document.getElementById("wdconfig-search")?.addEventListener("input", filterWatchdogProfileList);
    document.getElementById("wdconfig-status-filter")?.addEventListener("change", filterWatchdogProfileList);
    document.getElementById("wdconfig-algo-filter")?.addEventListener("change", filterWatchdogProfileList);
    document.getElementById("btn-wd-apply-to-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleWdApplyToDropdown();
    });
    document.getElementById("wd-apply-to-workers-option")?.addEventListener("click", () => {
        wdApplyToRigs.clear();
        updateWdApplyToToggleLabel();
        closeWdApplyToDropdown();
        syncWdRawAfterApplyToChange();
    });
    document.getElementById("wd-apply-to-select-all-btn")?.addEventListener("click", () => {
        selectAllWdApplyTo();
    });
    document.getElementById("wd-apply-to-clear-btn")?.addEventListener("click", () => {
        clearWdApplyToSelection();
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("wd-apply-to-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeWdApplyToDropdown();
        }
    });
    document.getElementById("btn-save-saved-cmd")?.addEventListener("click", saveSavedCommandFromDialog);
    document.getElementById("btn-delete-saved-cmd")?.addEventListener("click", deleteActiveCmdSelection);
    document.getElementById("saved-cmd-search")?.addEventListener("input", () => {
        filterSavedCommandsList();
        filterCmdHistoryList();
    });
    document.getElementById("saved-cmd-select-all")?.addEventListener("change", (e) => {
        toggleAllSavedCommands(e.target.checked);
    });
    document.getElementById("wdconfig-settings-panel")?.addEventListener("input", (e) => {
        if (e.target && e.target.id === "wdconfig-raw") return;
        updateWdCustomScriptEnabled();
        saveWdPanelStateToSelectedRow();
        rebuildWdRawFromSettings();
    });
    document.getElementById("wdconfig-raw")?.addEventListener("input", (e) => {
        populateWdSettingsFromRaw(e.target.value);
        autoResizeWdRaw();
    });
    initWdconfigMainTabs();
    initSettingsMainTabs();
    document.getElementById("btn-agentconf-reload")?.addEventListener("click", autoLoadConfForSelectedRig);
    document.getElementById("btn-agentconf-agent-restart")?.addEventListener("click", restartAgentOnTargetRigs);
    document.getElementById("btn-agentconf-clear")?.addEventListener("click", loadDefaultConfEditTemplate);
    document.getElementById("btn-agentconf-apply")?.addEventListener("click", sendItConfEdit);
    document.getElementById("btn-agentconf-apply-to-toggle")?.addEventListener("click", (evt) => {
        evt.stopPropagation();
        toggleAgentconfApplyToDropdown();
    });
    document.getElementById("agentconf-apply-to-workers-option")?.addEventListener("click", () => {
        agentconfApplyToRigs.clear();
        updateAgentconfApplyToToggleLabel();
        closeAgentconfApplyToDropdown();
        syncAgentconfRawApplyTo();
    });
    document.getElementById("agentconf-apply-to-select-all-btn")?.addEventListener("click", () => {
        selectAllAgentconfApplyTo();
    });
    document.getElementById("agentconf-apply-to-clear-btn")?.addEventListener("click", () => {
        clearAgentconfApplyToSelection();
    });
    document.addEventListener("click", (evt) => {
        const wrap = document.getElementById("agentconf-apply-to-wrap");
        if (wrap && !wrap.contains(evt.target)) {
            closeAgentconfApplyToDropdown();
        }
    });
    document.getElementById("agentconf-raw")?.addEventListener("input", resizeAgentConfRaw);
    document.getElementById("agentconf-raw")?.addEventListener("mouseup", saveAgentConfRawHeight);
    restoreAgentConfRawHeight();
    document.getElementById("settings-conf-type-select")?.addEventListener("change", (e) => {
        selectedConfEditType = e.target.value;
        updateConfEditTypeUi();
        const targetRigs = agentconfApplyToRigs.size > 0 ? agentconfApplyToRigs : selectedRigs;
        if (targetRigs.size === 1) {
            autoLoadConfForSelectedRig();
        } else {
            const rawEl = document.getElementById("agentconf-raw");
            if (rawEl) rawEl.value = "";
            pendingAgentConfFetchRig = null;
        }
    });
    updateConfEditTypeUi();
    document.getElementById("btn-templates-config-reload")?.addEventListener("click", () => { loadTemplatesConfigTab(); loadTemplatesConfig(); });
    initScheduler();
    document.querySelectorAll(".fs-install-service").forEach((b) => b.addEventListener("click", () => fsInstallService(b.dataset.service)));
    document.getElementById("btn-templates-scroll-top")?.addEventListener("click", scrollTemplatesConfigTop);
    document.getElementById("btn-templates-scroll-bottom")?.addEventListener("click", scrollTemplatesConfigBottom);
    document.getElementById("btn-templates-config-apply")?.addEventListener("click", applyTemplatesConfig);
    document.getElementById("btn-templates-add-miner")?.addEventListener("click", openTemplatesMinerModal);
    document.getElementById("btn-templates-update-versions")?.addEventListener("click", updateTemplatesMinerVersions);
    document.getElementById("btn-templates-add-algocoin")?.addEventListener("click", () => tcOpen("algocoin"));
    document.getElementById("btn-templates-add-poolhint")?.addEventListener("click", () => tcOpen("poolhint"));
    document.getElementById("templates-coin-select")?.addEventListener("change", () => tcOnSelect(tcKindNow));
    document.getElementById("btn-templates-coin-test")?.addEventListener("click", () => tcTest(tcKindNow));
    document.getElementById("btn-templates-coin-apply")?.addEventListener("click", () => tcApply(tcKindNow));
    document.getElementById("btn-templates-coin-reset")?.addEventListener("click", () => tcReset(tcKindNow));
    document.getElementById("btn-templates-coin-delete")?.addEventListener("click", () => tcDelete(tcKindNow));
    document.getElementById("btn-templates-coin-close")?.addEventListener("click", () => tcClose(tcKindNow));
    document.getElementById("btn-templates-coin-close-x")?.addEventListener("click", () => tcClose(tcKindNow));
    document.getElementById("btn-templates-copy-api-cmd")?.addEventListener("click", copyTemplatesAgentApiCmd);
    document.getElementById("btn-templates-miner-test")?.addEventListener("click", testTemplatesMiner);
    document.getElementById("templates-miner-select")?.addEventListener("change", onTemplatesMinerSelect);
    document.getElementById("btn-templates-miner-reset")?.addEventListener("click", resetTemplatesMiner);
    document.getElementById("btn-templates-miner-delete")?.addEventListener("click", deleteTemplatesMiner);
    document.getElementById("btn-templates-miner-apply")?.addEventListener("click", applyTemplatesMiner);
    document.getElementById("btn-templates-miner-close")?.addEventListener("click", closeTemplatesMinerModal);
    document.getElementById("btn-templates-miner-close-x")?.addEventListener("click", closeTemplatesMinerModal);
    document.getElementById("templates-config-raw")?.addEventListener("input", resizeTemplatesConfigRaw);
    document.getElementById("agentconf-restart-after-apply")?.addEventListener("change", (e) => {
        const rawEl = document.getElementById("agentconf-raw");
        if (!rawEl) return;
        rawEl.value = withApplyToLine(wrapConfEditCommand(selectedConfEditType, unwrapConfEditCommand(rawEl.value), e.target.checked), agentconfApplyToRigs);
        resizeAgentConfRaw();
    });
    initSendConfirmCheckbox("confirm-agentconf", "agentconf");
    document.getElementById("btn-save-wallet")?.addEventListener("click", () => saveWalletFromDialog(false));
    document.getElementById("btn-save-wallet-new")?.addEventListener("click", () => saveWalletFromDialog(true));
    document.getElementById("btn-delete-wallet")?.addEventListener("click", deleteWallet);
    document.getElementById("btn-clear-wallet")?.addEventListener("click", newWallet);
    document.getElementById("btn-add-wallet-pool")?.addEventListener("click", () => {
        openWalletManagePoolsDialog();
    });
    document.getElementById("wallet-field-pools")?.addEventListener("dblclick", () => {
        const select = document.getElementById("wallet-field-pools");
        const selected = select.options[select.selectedIndex];
        if (!selected) return;
        if (confirm(`Remove pool "${selected.value}"?`)) {
            select.remove(select.selectedIndex);
        }
    });
    document.getElementById("wallet-search")?.addEventListener("input", filterWalletList);
    document.getElementById("wallet-algo-filter")?.addEventListener("change", filterWalletList);
    document.getElementById("wallet-name")?.addEventListener("input", (e) => {
        renderWalletNameSuggestions(e.target.value);
    });
    document.getElementById("wallet-name")?.addEventListener("focus", (e) => {
        renderWalletNameSuggestions(e.target.value);
    });
    document.getElementById("wallet-name")?.addEventListener("click", (e) => {
        renderWalletNameSuggestions(e.target.value);
    });
    document.querySelector('label[for="wallet-name"]')?.addEventListener("click", (e) => {
        e.preventDefault();
    });
    document.getElementById("wallet-field-coin")?.addEventListener("input", () => {
        renderWalletAlgoSuggestions();
    });
    document.getElementById("wallet-field-coin")?.addEventListener("focus", () => {
        renderWalletAlgoSuggestions();
    });
    document.getElementById("wallet-field-coin")?.addEventListener("click", () => {
        renderWalletAlgoSuggestions();
    });
    document.querySelector('label[for="wallet-field-coin"]')?.addEventListener("click", (e) => {
        e.preventDefault();
    });
    const walletNotesEl = document.getElementById("wallet-field-notes");
    walletNotesEl?.addEventListener("input", () => linkifyWalletNotesOverlay());
    walletNotesEl?.addEventListener("scroll", () => {
        const overlay = document.getElementById("wallet-field-notes-overlay");
        if (overlay) {
            overlay.scrollTop = walletNotesEl.scrollTop;
            overlay.scrollLeft = walletNotesEl.scrollLeft;
        }
    });
    document.getElementById("btn-reset")?.addEventListener("click", (ev) => {
        ev.preventDefault();
        ev.stopPropagation();
        hardReset(ev);
    });
    document.addEventListener("keydown", (e) => {
        if (e.key === "Escape") {
            const colorSchemeModal = document.getElementById("color-scheme-modal");
            const cmdModal = document.getElementById("cmd-modal");
            if (colorSchemeModal && !colorSchemeModal.classList.contains("hidden")) {
                closeColorSchemeModal();
            }
            else if (cmdModal && !cmdModal.classList.contains("hidden")) {
                closeCmdModal();
            }
            else if (workerDetailRig) {
                closeWorkerDetail();
            }
        }
        if ((e.ctrlKey || e.metaKey) && e.key === "Enter") {
            const cmdModal = document.getElementById("cmd-modal");
            if (cmdModal && !cmdModal.classList.contains("hidden")) {
                submitCmd();
                e.preventDefault();
            }
        }
        if ((e.ctrlKey || e.metaKey) && e.key === "s") {
            e.preventDefault();
            const fsModal = document.getElementById("fs-modal");
            if (fsModal && !fsModal.classList.contains("hidden")) {
                saveFlightsheetFromDialog();
            }
        }
        if ((e.ctrlKey || e.metaKey) && e.key === "a") {
            const activeElement = document.activeElement;
            if (activeElement.tagName !== "INPUT" && activeElement.tagName !== "TEXTAREA") {
                e.preventDefault();
                toggleSelectAll();
            }
        }
    });
    const actionBox = document.getElementById("action-output");
    if (actionBox) {
        actionBox.title = "Click to expand";
        actionBox.addEventListener("focus", () => {
            actionBox.classList.remove("collapsed");
            actionBox.classList.add("expanded");
            actionBox.title = "Click outside to collapse";
        });
        actionBox.addEventListener("blur", () => {
            actionBox.classList.remove("expanded");
            actionBox.classList.add("collapsed");
            actionBox.scrollTop = 0;
            actionBox.title = "Click to expand";
        });
    }
    document.getElementById("btn-action-output-clear")?.addEventListener("mousedown", (ev) => {
        ev.preventDefault();
    });
    document.getElementById("btn-action-output-clear")?.addEventListener("click", (ev) => {
        ev.stopPropagation();
        clearActionOutput();
    });
    setActionMode(currentActionMode);
    await loadConfig();
    syncTelemetryColumnsToServer();
    applyViewOnlyMode();
    loadQuickActionsConfig().then(updateQuickActionTooltips);
    initRefreshTimer();
    initAfterConfig();
    initViewTabs();
    initSideNav();
    initWorkerDetail();
    render();
    setupRigEventDelegation();
    window.addEventListener('beforeunload', cleanupWebSocket);
    console.log("Page initialization complete");
});
if (window.hasOwnProperty('webSocketInitialized')) {
    console.log('WebSocket already initialized in this window context');
} else {
    window.webSocketInitialized = false;
}
for (const [key, info] of Object.entries(FS_RAW_KEY_MAP)) {
    FS_FIELD_ID_TO_KEY[info.id] = { key, type: info.type };
}