import QtQuick 2.12

// Gives up on requests that never come back. A request sent down a pulled USB cable can hang for
// minutes (the request's own timeout can't be relied on), and nothing else is polled until it ends.
Item {
    id: dog
    property var pending: []
    function watch(x, ms, expired) { pending.push({ x: x, at: Date.now() + ms, expired: expired }) }
    Timer {
        interval: 500; repeat: true; running: true
        onTriggered: {
            var l = dog.pending, now = Date.now()
            dog.pending = []
            for (var i = 0; i < l.length; i++) {
                if (l[i].x.readyState === 4) continue
                if (now < l[i].at) dog.pending.push(l[i])
                else l[i].expired()
            }
        }
    }
}
