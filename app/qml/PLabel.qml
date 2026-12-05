import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Label that follows the active style's font (monospaced in the Cyber style).
Label {
    id: l
    property string baseFamily: ""
    function apply() { font.family = Skin.fontFamily !== "" ? Skin.fontFamily : baseFamily }
    Component.onCompleted: { baseFamily = font.family; apply() }
    Connections { target: Skin; onFontFamilyChanged: l.apply() }
}
