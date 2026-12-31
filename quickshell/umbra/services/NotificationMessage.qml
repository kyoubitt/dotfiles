import QtQuick
import Quickshell.Services.Notifications

// One message of Notifications. A file of its own for the same reason as NiriLine.
QtObject {
    id: message
    property int notificationId
    property double time
    property Notification notification: null        // while the app still holds on to it
    property var said: ({})                         // what it said, once the app has let go
    property bool popup: false
    property bool gone: false
    property bool isTransient: !!notification?.hints.transient
    readonly property string appName: notification?.appName ?? said.appName ?? ""
    readonly property string appIcon: notification?.appIcon ?? said.appIcon ?? ""
    readonly property string summary: notification?.summary ?? said.summary ?? ""
    readonly property string body: notification?.body ?? said.body ?? ""
    readonly property string image: notification?.image ?? said.image ?? ""
    readonly property string urgency: notification ? ["Low", "Normal", "Critical"][notification.urgency] ?? "Normal" : said.urgency ?? "Normal"
    readonly property var actions: (notification?.actions ?? []).map(a => ({ identifier: a.identifier, text: a.text }))
    // a picture that lives inside the message goes with it
    function words(): var { return { notificationId, actions, appIcon, appName, body, image: /^image:\/\/(?!icon\/)/.test(image) ? "" : image, summary, time, urgency } }

    readonly property Timer timer: Timer { onTriggered: message.isTransient ? Notifications.discardNotification(message.notificationId) : Notifications.timeoutNotification(message.notificationId) }
    readonly property Connections closing: Connections {
        target: message.notification
        function onClosed(): void {
            if (message.gone) return
            message.said = message.words(); message.isTransient = false; message.notification = null
            Notifications.timeoutNotification(message.notificationId); Notifications.save()
        }
    }
}
