import QtQuick
import qs.modules.bars.core

Item {
    id: root
    anchors.fill: parent

    property bool previewMode: false
    property real surfaceOpacity: 1.0
    property string type: ""
    property string metric: type !== "" ? type : "cpu"

    property real minWidth: 100
    property real minHeight: 70
    property real maxWidth: 600
    property real maxHeight: 400
    property real minAspect: 0.6
    property real maxAspect: 3.0
    property bool isRound: false

    property bool compactMode: root.height < (100) || root.width < (140)
    readonly property real cardRadius: root.compactMode ? (Math.max(0, LockTheme.clampedBorderRadius - 2)) : (LockTheme.clampedBorderRadius)

    SubscriptionGate {
        target: LockStats
        wanted: root.visible && !root.previewMode
    }

    readonly property real rawValue: {
        if (root.metric === "ram") return isNaN(LockStats.ramPercent) ? 0.0 : LockStats.ramPercent / 100.0;
        if (root.metric === "temp") return isNaN(LockStats.temp) ? 0.0 : Math.max(0.0, Math.min(1.0, LockStats.temp / 100.0));
        if (root.metric === "disk") return isNaN(LockStats.diskPercent) ? 0.0 : LockStats.diskPercent / 100.0;
        return isNaN(LockStats.cpu) ? 0.0 : LockStats.cpu / 100.0;
    }

    property real animValue: rawValue
    Behavior on animValue { enabled: root.visible && !root.previewMode; NumberAnimation { duration: 800; easing.type: Easing.OutQuint } }

    readonly property real rawAux: {
        if (root.metric === "ram") return isNaN(LockStats.ramGb) ? 0.0 : LockStats.ramGb;
        if (root.metric === "temp") return isNaN(LockStats.temp) ? 0.0 : LockStats.temp;
        return 0.0;
    }

    property real animAux: rawAux
    Behavior on animAux { enabled: root.visible && !root.previewMode; NumberAnimation { duration: 800; easing.type: Easing.OutQuint } }

    readonly property color metricColor: {
        if (root.metric === "ram") return Qt.lighter(LockTheme.mauve, 1.15);
        if (root.metric === "temp") return LockTheme.mauve;
        if (root.metric === "disk") return Qt.darker(LockTheme.mauve, 1.15);
        return Qt.lighter(LockTheme.mauve, 1.35);
    }

    readonly property string metricIcon: {
        if (root.metric === "ram") return String.fromCodePoint(0xF035C);
        if (root.metric === "temp") return String.fromCodePoint(0xF050F);
        if (root.metric === "disk") return String.fromCodePoint(0xF02CA);
        return String.fromCodePoint(0xF035B);
    }

    readonly property string metricTitle: {
        if (root.metric === "ram") return "RAM";
        if (root.metric === "temp") return "Temp";
        if (root.metric === "disk") return LockStats.diskTotalGb > 0 ? LockStats.formatGb(LockStats.diskTotalGb) : "";
        return "CPU";
    }

    readonly property string metricSubText: root.metric === "disk" ? (LockStats.diskGb > 0 ? LockStats.formatGb(LockStats.diskGb) : "...") : ""

    readonly property string metricValueText: {
        if (root.metric === "ram") return root.animAux.toFixed(1) + "G";
        if (root.metric === "temp") return Math.round(root.animAux) + "°";
        return Math.round(root.animValue * 100) + "%";
    }

    SystemUsageCard {
        anchors.fill: parent
        surfaceOpacity: root.surfaceOpacity
        value: root.animValue
        colorBase: LockTheme.surface0
        colorFill: root.metricColor
        icon: root.metricIcon
        title: root.metricTitle
        subText: root.metricSubText
        valueText: root.metricValueText
        isLive: root.visible && !root.previewMode
        compact: root.compactMode
        scaleFunc: Scaler.s
    }
}
