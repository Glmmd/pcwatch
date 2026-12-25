import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Shown on pages that need the encrypted channel when it is missing or failing.
Card {
    property var link
    signal scanRequested()
    visible: !link.paired || (!link.ok && link.problem !== "")
    title: link.paired ? "Not connected" : "Scan the QR code again"
    PLabel {
        width: parent.width; wrapMode: Text.Wrap; color: Skin.sub
        text: link.paired ? link.problem
              : "Controls need a new, encrypted pairing. Update the agent on the PC, choose \"Pair a phone\" from its tray icon and scan the code."
    }
    PButton { small: true; text: "Scan QR"; onClicked: scanRequested() }
}
