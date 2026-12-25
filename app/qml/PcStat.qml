import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// One figure of the Home PC widget, drawn as large as its cell allows: name above the value, or beside it when low.
Item {
    id: st
    property string name: ""
    property string value: ""
    property color tint: Skin.accent
    readonly property bool side: height < units.gu(4.6)
    PLabel { id: n; text: st.name; color: st.tint; font.weight: Font.Bold; font.capitalization: Font.AllUppercase
        font.pixelSize: Math.max(units.gu(1), Math.min(st.height * (st.side ? 0.45 : 0.24), st.width * 0.15))
        y: st.side ? (st.height - height) / 2 : Math.max(0, (st.height - height - v.height) / 2) }
    PLabel { id: v; text: st.value; color: Skin.text; font.weight: Font.DemiBold
        x: st.side ? n.width + units.gu(0.5) : 0; y: st.side ? 0 : n.y + n.height
        width: st.width - x; height: st.side ? st.height : st.height * 0.62
        verticalAlignment: st.side ? Text.AlignVCenter : Text.AlignTop
        fontSizeMode: Text.Fit; minimumPixelSize: units.gu(1); font.pixelSize: units.gu(9) }
}
