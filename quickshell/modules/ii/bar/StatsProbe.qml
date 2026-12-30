import QtQuick
import Quickshell.Io

/**
 * StatsProbe — fuente de datos para StatsIsland. Sin UI.
 *
 * GPU: **AMD por sysfs**. Antes era `nvidia-smi`; al cambiar la RTX 4060 por una
 * RX 9060 XT ese binario dejó de existir, `gpuAvailable` pasaba a false y el
 * widget desaparecía de la barra sin decir nada.
 *
 * Ahora se leen ficheros de `/sys/class/drm/cardN/device`, que no cuesta ningún
 * proceso y no tiene el problema de despertar la GPU que tenía nvidia-smi:
 *
 *     gpu_busy_percent      uso %
 *     mem_info_vram_used    VRAM usada, en bytes
 *     mem_info_vram_total   VRAM total, en bytes
 *     pp_dpm_sclk           niveles DPM; el activo va marcado con '*'
 *     hwmon/temp1_input     temperatura, en milésimas de grado
 *     hwmon/power1_average  potencia, en microvatios
 *
 * Temperatura de CPU: se resuelve la ruta del sensor UNA vez con un proceso,
 * porque la numeración de `/sys/class/hwmon/hwmonN` cambia entre arranques y
 * fijarla sería un fallo silencioso tras el primer reinicio. Después son
 * lecturas de archivo, sin procesos.
 *
 * Se prueban varios nombres de driver, no solo `coretemp`: ése es el de INTEL,
 * y en esta máquina —un Ryzen 7 5800XT— el sensor se llama `k10temp`. Buscando
 * solo coretemp la temperatura salía «--» siempre, sin avisar de nada.
 */
Item {
    id: root
    visible: false
    implicitWidth: 0
    implicitHeight: 0

    property int gpuIntervalMs: 3000
    property bool gpuEnabled: true

    // ── GPU ──────────────────────────────────────────────────────────────
    property bool gpuAvailable: true
    property string gpuName: ""
    property int gpuUtilPct: -1
    property int gpuTempC: -1
    property real gpuVramUsedMb: -1
    property real gpuVramTotalMb: -1
    property real gpuPowerW: -1
    property int gpuClockMhz: -1

    readonly property real gpuVramFreeMb: (gpuVramTotalMb > 0 && gpuVramUsedMb >= 0) ? (gpuVramTotalMb - gpuVramUsedMb) : -1
    readonly property real gpuVramFraction: (gpuVramTotalMb > 0 && gpuVramUsedMb >= 0) ? (gpuVramUsedMb / gpuVramTotalMb) : 0
    readonly property real gpuUtilFraction: gpuUtilPct >= 0 ? (gpuUtilPct / 100) : 0
    readonly property bool gpuHasData: root.gpuAvailable && root.gpuVramTotalMb > 0

    // ── CPU ──────────────────────────────────────────────────────────────
    property int cpuTempC: -1
    property int cpuCores: 0

    // ── casco inalambrico ────────────────────────────────────────────────
    // Un minuto es de sobra y no es un numero al azar: con `time_to_empty` en
    // 774 min para un 89%, la bateria baja un 1% cada 8-9 minutos. Preguntar
    // cada minuto no se pierde ni un escalon y cuesta 37 ms medidos, o sea un
    // 0,06% de un nucleo.
    //
    // Se sondea porque NO hay alternativa: se comprobo que el casco no manda
    // nada por su cuenta mientras se descarga. Con el dispositivo HID en
    // exclusiva, cero informes en 90 s. Los informes de voltaje que si se ven
    // (`11 ff 08 00 <mV>`) solo aparecen MIENTRAS CARGA, asi que no sirven
    // para mover un indicador que tiene que actualizarse justo al usarlo.
    property int cascoIntervalMs: 60000
    property bool cascoDisponible: true
    property int cascoNivel: -1              // 0..100, -1 = sin dato
    property bool cascoCargando: false
    property int cascoVoltajeMv: -1
    property int cascoMinutos: -1            // autonomía que estima el propio casco

    readonly property real cascoFraccion: cascoNivel >= 0 ? (cascoNivel / 100) : 0
    readonly property bool cascoHayDato: root.cascoDisponible && root.cascoNivel >= 0

    // Los minutos crudos no se leen de un vistazo: 783 no dice nada, «13 h 3 min» sí.
    readonly property string cascoAutonomia: {
        if (root.cascoMinutos < 0)
            return "--";
        const h = Math.floor(root.cascoMinutos / 60);
        const m = root.cascoMinutos % 60;
        return h > 0 ? `${h} h ${m} min` : `${m} min`;
    }

    // ── UPS (Forza por USB, via NUT) ─────────────────────────────────────
    // El driver necesita root, asi que corre como servicio (nut-driver@forza +
    // upsd, solo en localhost) y aqui se lee con `upsc`, que no pide nada.
    //
    // Cada 10 s y no cada minuto como el casco: lo que importa del UPS es
    // enterarse de un APAGON, y la ultima vez la PC aguanto ~3 min en bateria.
    // `upsc` tarda 45 ms medidos, casi todo espera de red local.
    //
    // El % NO lo da el UPS: su protocolo (Voltronic-QS-Hex) solo manda el
    // voltaje de bateria y NUT lo estima entre 20,8 y 26,0 V. Mientras carga
    // marca de mas, y el voltaje va a escalones, no baja de forma continua.
    property int upsIntervalMs: 10000
    property bool upsDisponible: true
    property int upsNivel: -1                // 0..100, -1 = sin dato
    property string upsEstado: ""            // ups.status crudo: "OL", "OB", "OL BOOST"...
    property real upsVoltajeBat: -1
    property real upsEntrada: -1
    property real upsSalida: -1

    readonly property real upsFraccion: upsNivel >= 0 ? (upsNivel / 100) : 0
    readonly property bool upsHayDato: root.upsDisponible && root.upsNivel >= 0
    readonly property bool upsEnBateria: root.upsEstado.split(" ").indexOf("OB") >= 0
    readonly property bool upsBateriaBaja: root.upsEstado.split(" ").indexOf("LB") >= 0

    readonly property string upsEstadoTexto: {
        if (root.upsBateriaBaja)
            return "Batería baja";
        if (root.upsEnBateria)
            return "En batería";
        const s = root.upsEstado.split(" ");
        if (s.indexOf("OL") >= 0)
            return s.indexOf("BOOST") >= 0 ? "En red (sube voltaje)" : s.indexOf("TRIM") >= 0 ? "En red (baja voltaje)" : "En red";
        return root.upsEstado || "--";
    }

    function mbToGbString(mb) {
        return mb < 0 ? "--" : (mb / 1024).toFixed(1) + " GB";
    }

    // ── GPU: descubrimiento de rutas, UNA sola vez ───────────────────────
    // Mismo motivo que el sensor de CPU de más abajo: la numeración de `cardN`
    // y de `hwmonN` cambia entre arranques. Fijarlas sería un fallo silencioso
    // tras el primer reinicio.
    //
    // El nombre sale del Subsystem de lspci, que da el modelo comercial exacto
    // ("Radeon RX 9060 XT GAMING OC 16G"); el nombre del dispositivo a secas es
    // ambiguo entre modelos ("Navi 44 [Radeon RX 9050 / 9060 XT]").
    property string gpuCardPath: ""
    property string gpuHwmonPath: ""

    Process {
        running: true
        command: ["sh", "-c",
            "for d in /sys/class/drm/card*/device; do " +
            "[ -r \"$d/gpu_busy_percent\" ] || continue; " +
            "[ \"$(cat \"$d/vendor\" 2>/dev/null)\" = \"0x1002\" ] || continue; " +
            "hw=\"\"; for h in \"$d\"/hwmon/hwmon*; do " +
            "[ \"$(cat \"$h/name\" 2>/dev/null)\" = \"amdgpu\" ] && { hw=\"$h\"; break; }; done; " +
            "addr=$(basename \"$(readlink -f \"$d\")\"); " +
            "n=$(lspci -v -s \"${addr#0000:}\" 2>/dev/null | sed -n 's/.*Subsystem:.*\\[\\([^]]*\\)\\].*/\\1/p' | head -1); " +
            "[ -z \"$n\" ] && n=$(lspci -s \"${addr#0000:}\" 2>/dev/null | sed -n 's/.*\\[\\([^]]*\\)\\].*/\\1/p' | head -1); " +
            "echo \"$d\"; echo \"$hw\"; echo \"${n:-GPU}\"; exit 0; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                // Sin tarjeta AMD legible no hay nada que enseñar. Apagarlo evita
                // que el Timer relea rutas vacías cada 3 s para nada.
                if (l.length < 3 || !l[0]) {
                    root.gpuAvailable = false;
                    return;
                }
                root.gpuCardPath = l[0];
                root.gpuHwmonPath = l[1];
                root.gpuName = l[2];
                fileGpuUtil.path = l[0] + "/gpu_busy_percent";
                fileVramUsed.path = l[0] + "/mem_info_vram_used";
                fileVramTotal.path = l[0] + "/mem_info_vram_total";
                fileGpuClock.path = l[0] + "/pp_dpm_sclk";
                // El hwmon puede faltar; temperatura y potencia quedan en -1,
                // que la UI ya sabe rotular como «--».
                if (l[1]) {
                    fileGpuTemp.path = l[1] + "/temp1_input";
                    fileGpuPower.path = l[1] + "/power1_average";
                }
                root.gpuAvailable = true;
            }
        }
    }

    FileView { id: fileGpuUtil;   path: "" }
    FileView { id: fileVramUsed;  path: "" }
    FileView { id: fileVramTotal; path: "" }
    FileView { id: fileGpuTemp;   path: "" }
    FileView { id: fileGpuPower;  path: "" }
    FileView { id: fileGpuClock;  path: "" }

    // Un fichero de sysfs ausente o ilegible devuelve "" y parseInt("") es NaN.
    // NaN se propagaría a toda la UI sin avisar; -1 = sin dato.
    function leerInt(f) {
        if (f.path === "")
            return -1;
        f.reload();
        const v = parseInt(f.text());
        return isNaN(v) ? -1 : v;
    }

    Timer {
        running: root.gpuEnabled && root.gpuAvailable && root.gpuCardPath !== ""
        interval: root.gpuIntervalMs
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.gpuUtilPct = root.leerInt(fileGpuUtil);

            const vu = root.leerInt(fileVramUsed);
            const vt = root.leerInt(fileVramTotal);
            root.gpuVramUsedMb = vu >= 0 ? vu / 1048576 : -1;
            root.gpuVramTotalMb = vt >= 0 ? vt / 1048576 : -1;

            const t = root.leerInt(fileGpuTemp);
            root.gpuTempC = t >= 0 ? Math.round(t / 1000) : -1;

            const p = root.leerInt(fileGpuPower);
            root.gpuPowerW = p >= 0 ? p / 1000000 : -1;

            // pp_dpm_sclk lista los niveles DPM y marca el activo con '*'. La
            // línea "S:" es el reloj real en curso, no un escalón fijo.
            root.gpuClockMhz = -1;
            if (fileGpuClock.path !== "") {
                fileGpuClock.reload();
                const linea = fileGpuClock.text().split("\n").find(x => x.indexOf("*") >= 0);
                if (linea) {
                    const g = linea.match(/([0-9]+)\s*Mhz/i);
                    if (g)
                        root.gpuClockMhz = parseInt(g[1]);
                }
            }
        }
    }

    Process {
        id: cascoProc
        command: ["env", "LC_ALL=C", "timeout", "5", "headsetcontrol", "-o", "json"]
        onExited: (exitCode, exitStatus) => {
            // Solo 127 (no existe el binario) apaga esto. Un codigo distinto
            // suele ser "ahora mismo no hay casco", y eso se arregla solo en
            // cuanto lo enciendas: apagar el Timer ahi lo dejaria muerto.
            if (exitCode === 127)
                root.cascoDisponible = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const b = JSON.parse(text).devices[0].battery;
                    // UNAVAILABLE = apagado o fuera de alcance. Se borra el
                    // dato en vez de dejar el ultimo, que seria mentir.
                    if (b.status === "BATTERY_UNAVAILABLE") {
                        root.cascoNivel = -1;
                        root.cascoVoltajeMv = -1;
                        root.cascoMinutos = -1;
                        return;
                    }
                    root.cascoCargando = (b.status === "BATTERY_CHARGING");
                    root.cascoNivel = b.level;
                    // Los dos pueden faltar segun el estado; -1 = sin dato, que
                    // es lo que la UI sabe rotular como «--».
                    root.cascoVoltajeMv = b.voltage_mv ?? -1;
                    root.cascoMinutos = b.time_to_empty_min ?? -1;
                } catch (e) {
                    root.cascoNivel = -1;
                    root.cascoVoltajeMv = -1;
                    root.cascoMinutos = -1;
                }
            }
        }
    }

    Timer {
        running: root.cascoDisponible
        interval: root.cascoIntervalMs
        repeat: true
        triggeredOnStart: true
        // Misma guarda que la GPU: si la anterior sigue viva, se salta el turno.
        onTriggered: if (!cascoProc.running)
            cascoProc.running = true
    }

    Process {
        id: upsProc
        command: ["env", "LC_ALL=C", "timeout", "5", "upsc", "forza"]
        onExited: (exitCode, exitStatus) => {
            // Igual que el casco: solo 127 (no hay `upsc`) apaga el sondeo. Un
            // 1 es upsd caido o el UPS desenchufado, y eso vuelve solo.
            if (exitCode === 127)
                root.upsDisponible = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const v = {};
                for (const linea of text.split("\n")) {
                    const i = linea.indexOf(": ");
                    if (i > 0)
                        v[linea.slice(0, i)] = linea.slice(i + 2);
                }
                const num = k => {
                    const n = parseFloat(v[k]);
                    return isNaN(n) ? -1 : n;
                };
                // Sin respuesta se borra todo, en vez de dejar el ultimo dato
                // fingiendo que el UPS sigue en red.
                const c = num("battery.charge");
                root.upsNivel = c >= 0 ? Math.round(c) : -1;
                root.upsEstado = v["ups.status"] ?? "";
                root.upsVoltajeBat = num("battery.voltage");
                root.upsEntrada = num("input.voltage");
                root.upsSalida = num("output.voltage");
            }
        }
    }

    Timer {
        running: root.upsDisponible
        interval: root.upsIntervalMs
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!upsProc.running)
            upsProc.running = true
    }

    // ── resolución de la ruta del sensor de CPU, una sola vez ─────────────
    Process {
        running: true
        command: ["sh", "-c",
            "for n in k10temp coretemp zenpower; do for d in /sys/class/hwmon/hwmon*; do [ \"$(cat $d/name 2>/dev/null)\" = \"$n\" ] && { echo $d/temp1_input; break 2; }; done; done; nproc"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                if (l.length >= 2) {
                    fileCpuTemp.path = l[0];
                    root.cpuCores = parseInt(l[1]) || 0;
                } else if (l.length === 1 && l[0]) {
                    root.cpuCores = parseInt(l[0]) || 0;
                }
            }
        }
    }

    FileView {
        id: fileCpuTemp
        path: ""
    }

    Timer {
        running: fileCpuTemp.path !== ""
        interval: 3000
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            fileCpuTemp.reload();
            const t = parseInt(fileCpuTemp.text());
            root.cpuTempC = isNaN(t) ? -1 : Math.round(t / 1000);
        }
    }
}
