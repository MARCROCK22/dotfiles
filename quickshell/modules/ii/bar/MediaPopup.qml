import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris

/**
 * MediaPopup — el reproductor entero al pasar el ratón («tarjeta de color»):
 * carátula grande, pausa grande y toda la tarjeta teñida con el tono de la
 * carátula, que cambia con cada canción.
 *
 * Los controles se pueden usar: `StyledPopup` se mantiene abierto mientras el
 * ratón esté sobre el widget o sobre el propio popup.
 *
 * NO hay lista de reproducción, y no es un descuido: Quickshell expone de MPRIS
 * el objeto `MprisPlayer`, pero no las interfaces `TrackList` ni `Playlists`.
 */
StyledPopup {
    id: root

    // Se puede fijar QUE reproductor muestra, igual que en Media.qml. Sin esto
    // el popup seguía a lo ULTIMO que sonó: la barra enseñaba Spotify y el
    // detalle, un video de YouTube.
    property MprisPlayer reproductorFijo: null
    readonly property MprisPlayer player: reproductorFijo ?? MprisController.activePlayer

    contentPadding: 0
    cornerRadius: Appearance.rounding.normal

    ClippingRectangle {
        id: tarjeta

        readonly property string artUrl: root.player?.trackArtUrl ?? ""
        readonly property real duracion: root.player?.length ?? 0

        // De los colores de la carátula, el más vivo. Una carátula en blanco y
        // negro no tiene tono que sacar: null, y se usan los del tema.
        readonly property var tono: {
            let mejor = null;
            for (const c of cuantizador.colors) {
                const vivo = c.hslSaturation * (1 - Math.abs(2 * c.hslLightness - 1));
                if (vivo > 0.1 && (!mejor || vivo > mejor.vivo))
                    mejor = { vivo: vivo, h: c.hslHue, s: c.hslSaturation };
            }
            return mejor;
        }
        readonly property bool oscuro: Appearance.m3colors.darkmode

        // Solo se toma el TONO de la carátula; la luminosidad es fija para que
        // el texto se lea con cualquier portada.
        function tinte(sat, luzOscuro, luzClaro, delTema) {
            return tono ? Qt.hsla(tono.h, sat, oscuro ? luzOscuro : luzClaro, 1) : delTema;
        }
        property color fondo: tinte(0.4, 0.092, 0.93, ColorUtils.applyAlpha(Appearance.colors.colLayer0, 1))
        property color canal: tinte(0.46, 0.2, 0.8, Appearance.colors.colSecondaryContainer)
        property color acento: tinte(Math.max(0.4, Math.min(0.75, tono?.s ?? 0)), 0.71, 0.34, Appearance.colors.colPrimary)
        readonly property color texto: tinte(0.55, 0.9, 0.12, Appearance.m3colors.m3onSurface)
        readonly property color textoSuave: tinte(0.31, 0.7, 0.32, Appearance.m3colors.m3onSurfaceVariant)
        Behavior on fondo {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        Behavior on canal {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        Behavior on acento {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        anchors.centerIn: parent
        implicitWidth: 336
        implicitHeight: columna.implicitHeight + 32
        radius: root.cornerRadius
        color: tarjeta.fondo
        border.width: 1
        border.color: tarjeta.canal

        // ── carátula ─────────────────────────────────────────────────────
        // El cuantizador solo lee ficheros locales, así que se baja a la misma
        // caché que usa el PlayerControl de end-4.
        property string artLocal: ""
        onArtUrlChanged: tarjeta.bajarArte()
        Component.onCompleted: tarjeta.bajarArte()
        function bajarArte(): void {
            // Con una descarga en marcha no se lanza otra: al salir, onExited
            // revisa si la canción sigue siendo la misma.
            if (descarga.running) {
                if (descarga.url !== tarjeta.artUrl)
                    descarga.running = false;
                return;
            }
            descarga.url = tarjeta.artUrl;
            if (tarjeta.artUrl === "") {
                tarjeta.artLocal = "";
                return;
            }
            const destino = `${Directories.coverArt}/${Qt.md5(tarjeta.artUrl)}`;
            // Los datos van como argumentos y no dentro del script: la URL la
            // pone el reproductor. El temporal es único porque hay una barra
            // por monitor y todas bajan la misma carátula a la vez.
            descarga.command = ["bash", "-c", 'mkdir -p "${1%/*}"; [ -s "$1" ] || { t=$(mktemp "$1.XXXXXX") && { curl -4 -fsSL -m 15 -o "$t" -- "$2" && mv "$t" "$1" || { rm -f "$t"; false; }; }; } && echo "$1"', "_", destino, tarjeta.artUrl];
            descarga.running = true;
        }
        Process {
            id: descarga
            property string url: ""
            property string reintentada: ""
            stdout: StdioCollector {
                onStreamFinished: if (text.trim() !== "" && descarga.url === tarjeta.artUrl)
                    tarjeta.artLocal = `file://${text.trim()}`
            }
            onExited: codigo => {
                if (descarga.url !== tarjeta.artUrl)
                    Qt.callLater(tarjeta.bajarArte);
                else if (codigo !== 0) {
                    tarjeta.artLocal = ""; // mejor ninguna que la de otra canción
                    // Un solo reintento: al arrancar, Directories vacía esta
                    // carpeta y puede llevarse la descarga por delante.
                    if (descarga.reintentada !== descarga.url) {
                        descarga.reintentada = descarga.url;
                        reintento.restart();
                    }
                }
            }
        }
        Timer {
            id: reintento
            interval: 1000
            onTriggered: tarjeta.bajarArte()
        }
        ColorQuantizer {
            id: cuantizador
            source: tarjeta.artLocal
            depth: 3 // 8 colores
            rescaleSize: 64
        }

        // La posición de MPRIS no emite cambios sola: hay que pedírsela.
        Timer {
            running: root.active && root.player?.playbackState === MprisPlaybackState.Playing
            interval: Config.options.resources.updateInterval
            triggeredOnStart: true
            repeat: true
            onTriggered: root.player.positionChanged()
        }

        ColumnLayout {
            id: columna
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                ClippingRectangle {
                    implicitWidth: 112
                    implicitHeight: 112
                    radius: 14
                    color: tarjeta.canal

                    MaterialSymbol { // reserva mientras no hay carátula
                        anchors.centerIn: parent
                        text: "music_note"
                        iconSize: 40
                        color: tarjeta.textoSuave
                    }
                    StyledImage {
                        anchors.fill: parent
                        source: tarjeta.artLocal
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(224, 224)
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.player ? (StringUtils.cleanMusicTitle(root.player.trackTitle) || "Sin título") : "Sin multimedia"
                        font.pixelSize: 18
                        font.weight: Font.Bold
                        color: tarjeta.texto
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text !== ""
                        elide: Text.ElideRight
                        text: root.player?.trackArtist ?? ""
                        font.pixelSize: 14
                        color: tarjeta.textoSuave
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text !== ""
                        elide: Text.ElideRight
                        text: root.player?.trackAlbum ?? ""
                        font.pixelSize: 14
                        color: tarjeta.textoSuave
                    }
                    RowLayout {
                        visible: root.player?.volumeSupported ?? false
                        Layout.topMargin: 10
                        spacing: 7

                        MaterialSymbol {
                            text: volumen.value > 0 ? "volume_up" : "volume_off"
                            iconSize: 18
                            color: tarjeta.textoSuave
                        }
                        StyledSlider {
                            id: volumen
                            Layout.fillWidth: false
                            Layout.preferredWidth: 78
                            trackWidth: 5
                            handleHeight: 16
                            handleWidth: hovered || pressed ? 3 : 0 // el tirador solo sale al ir a usarlo
                            handleMargins: 0
                            stopIndicatorValues: []
                            highlightColor: tarjeta.acento
                            handleColor: tarjeta.acento
                            trackColor: tarjeta.canal
                            value: root.player?.volume ?? 0
                            onMoved: if (root.player)
                                root.player.volume = value
                        }
                    }
                }
            }

            // ── posición ─────────────────────────────────────────────────
            RowLayout {
                visible: root.player?.lengthSupported ?? false
                Layout.fillWidth: true
                Layout.topMargin: 10
                spacing: 8

                StyledText {
                    text: StringUtils.friendlyTimeForSeconds(root.player?.position ?? 0)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: tarjeta.textoSuave
                }
                StyledSlider {
                    Layout.fillWidth: true
                    enabled: root.player?.canSeek ?? false
                    trackWidth: 5
                    handleHeight: 16
                    handleWidth: hovered || pressed ? 3 : 0 // el tirador solo sale al ir a usarlo
                    handleMargins: 0
                    stopIndicatorValues: []
                    highlightColor: tarjeta.acento
                    handleColor: tarjeta.acento
                    trackColor: tarjeta.canal
                    tooltipContent: StringUtils.friendlyTimeForSeconds(value * tarjeta.duracion)
                    value: tarjeta.duracion > 0 ? root.player.position / tarjeta.duracion : 0
                    onMoved: if (root.player)
                        root.player.position = value * tarjeta.duracion
                }
                StyledText {
                    text: StringUtils.friendlyTimeForSeconds(tarjeta.duracion)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: tarjeta.textoSuave
                }
            }

            // ── controles ────────────────────────────────────────────────
            RowLayout {
                visible: root.player !== null
                Layout.fillWidth: true
                Layout.topMargin: 8
                Layout.leftMargin: -5 // el icono es más estrecho que su botón
                Layout.rightMargin: -5
                spacing: 0

                BotonMedia {
                    icono: "shuffle"
                    enabled: (root.player?.shuffleSupported ?? false) && (root.player?.canControl ?? false)
                    tinta: (root.player?.shuffle ?? false) ? tarjeta.acento : tarjeta.textoSuave
                    onClicked: root.player.shuffle = !root.player.shuffle
                }
                Item {
                    Layout.fillWidth: true
                }
                BotonMedia {
                    icono: "skip_previous"
                    tamano: Appearance.font.pixelSize.huge
                    enabled: root.player?.canGoPrevious ?? false
                    tinta: tarjeta.texto
                    onClicked: root.player.previous()
                }
                Item {
                    Layout.fillWidth: true
                }
                BotonMedia {
                    icono: (root.player?.isPlaying ?? false) ? "pause" : "play_arrow"
                    tamano: Appearance.font.pixelSize.huge
                    lado: 44
                    enabled: root.player?.canTogglePlaying ?? false
                    tinta: tarjeta.fondo
                    colBackground: tarjeta.acento
                    colBackgroundHover: tarjeta.texto
                    colRipple: ColorUtils.applyAlpha(tarjeta.fondo, 0.3)
                    onClicked: root.player.togglePlaying()
                }
                Item {
                    Layout.fillWidth: true
                }
                BotonMedia {
                    icono: "skip_next"
                    tamano: Appearance.font.pixelSize.huge
                    enabled: root.player?.canGoNext ?? false
                    tinta: tarjeta.texto
                    onClicked: root.player.next()
                }
                Item {
                    Layout.fillWidth: true
                }
                BotonMedia {
                    readonly property var modo: root.player?.loopState ?? MprisLoopState.None
                    icono: modo === MprisLoopState.Track ? "repeat_one" : "repeat"
                    enabled: (root.player?.loopSupported ?? false) && (root.player?.canControl ?? false)
                    tinta: modo === MprisLoopState.None ? tarjeta.textoSuave : tarjeta.acento
                    // None -> Playlist -> Track -> None
                    onClicked: root.player.loopState = modo === MprisLoopState.None ? MprisLoopState.Playlist : modo === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
                }
            }
        }
    }
}
