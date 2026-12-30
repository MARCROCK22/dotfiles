import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * BotonMedia — botón redondo de MediaPopup. Si el reproductor no admite la
 * acción queda atenuado en vez de desaparecer, para que nada se mueva de sitio.
 */
RippleButton {
    id: root

    property string icono
    property color tinta: Appearance.m3colors.m3onSurface
    property real lado: 30
    property real tamano: Appearance.font.pixelSize.larger

    implicitWidth: root.lado
    implicitHeight: root.lado
    buttonRadius: root.lado / 2
    opacity: root.enabled ? 1 : 0.4

    contentItem: MaterialSymbol {
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        fill: 1
        text: root.icono
        iconSize: root.tamano
        color: root.tinta
    }
}
