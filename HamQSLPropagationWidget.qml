import QtQuick
import Quickshell
import qs.Common
import qs.Modules.Plugins
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets

PluginComponent {
    id: root

    readonly property string endpoint: "https://www.hamqsl.com/solarxml.php"
    property int refreshIntervalMinutes: Math.max(60, pluginData.refreshIntervalMinutes || 60)
    property string displayMode: pluginData.displayMode || "summary"
    property string bandGroup: pluginData.bandGroup || "30m-20m"
    property string timeMode: pluginData.timeMode || "auto"
    property bool showUpdatedTime: pluginData.showUpdatedTime !== false
    property bool loading: true
    property string lastError: ""
    property string fetchedAt: ""
    property var solarData: ({
    })
    property var hfDay: []
    property var hfNight: []
    property var vhfConditions: []
    property string activeTime: {
        if (timeMode === "day" || timeMode === "night")
            return timeMode;

        const hour = new Date().getHours();
        return hour >= 7 && hour < 19 ? "day" : "night";
    }

    function fetchPropagationData() {
        loading = true;
        lastError = "";
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return ;

            loading = false;
            if (xhr.status !== 200) {
                lastError = "HTTP " + xhr.status;
                console.warn("[HamQSLPropagation] fetch failed:", lastError);
                return ;
            }
            try {
                applyParsedData(parseXmlResponse(xhr));
                fetchedAt = new Date().toLocaleTimeString();
            } catch (e) {
                lastError = "Parse error";
                console.warn("[HamQSLPropagation] parse failed:", e);
            }
        };
        xhr.open("GET", endpoint);
        xhr.send();
    }

    function parseXmlResponse(xhr) {
        const text = xhr.responseText || "";
        if (text.length > 0)
            return parseXmlText(text);

        const doc = xhr.responseXML;
        if (doc && doc.getElementsByTagName("solardata").length > 0)
            return parseXmlDocument(doc);

        return {
            "data": {
            },
            "bands": [],
            "vhf": []
        };
    }

    function parseXmlDocument(doc) {
        const solardata = doc.getElementsByTagName("solardata")[0];
        const data = {
        };
        const fields = ["updated", "solarflux", "aindex", "kindex", "kindexnt", "xray", "sunspots", "heliumline", "protonflux", "electonflux", "aurora", "normalization", "latdegree", "solarwind", "magneticfield", "geomagfield", "signalnoise", "fof2", "muffactor", "muf"];
        for (let i = 0; i < fields.length; i++) data[fields[i]] = textOf(solardata, fields[i])
        const bands = [];
        const bandNodes = solardata.getElementsByTagName("band");
        for (let b = 0; b < bandNodes.length; b++) {
            bands.push({
                "name": bandNodes[b].getAttribute("name") || "",
                "time": bandNodes[b].getAttribute("time") || "",
                "condition": cleanText(nodeText(bandNodes[b]))
            });
        }
        const vhf = [];
        const vhfNodes = solardata.getElementsByTagName("phenomenon");
        for (let v = 0; v < vhfNodes.length; v++) {
            vhf.push({
                "name": vhfNodes[v].getAttribute("name") || "",
                "location": vhfNodes[v].getAttribute("location") || "",
                "condition": cleanText(nodeText(vhfNodes[v]))
            });
        }
        return {
            "data": data,
            "bands": bands,
            "vhf": vhf
        };
    }

    function parseXmlText(text) {
        const data = {
        };
        const fields = ["updated", "solarflux", "aindex", "kindex", "kindexnt", "xray", "sunspots", "heliumline", "protonflux", "electonflux", "aurora", "normalization", "latdegree", "solarwind", "magneticfield", "geomagfield", "signalnoise", "fof2", "muffactor", "muf"];
        for (let i = 0; i < fields.length; i++) data[fields[i]] = tagValue(text, fields[i])
        const bands = [];
        const bandRe = /<band\s+name="([^"]*)"\s+time="([^"]*)">\s*([^<]*)\s*<\/band>/g;
        let match = bandRe.exec(text);
        while (match) {
            bands.push({
                "name": cleanText(match[1]),
                "time": cleanText(match[2]),
                "condition": cleanText(match[3])
            });
            match = bandRe.exec(text);
        }
        const vhf = [];
        const vhfRe = /<phenomenon\s+name="([^"]*)"\s+location="([^"]*)">\s*([^<]*)\s*<\/phenomenon>/g;
        match = vhfRe.exec(text);
        while (match) {
            vhf.push({
                "name": cleanText(match[1]),
                "location": cleanText(match[2]),
                "condition": cleanText(match[3])
            });
            match = vhfRe.exec(text);
        }
        return {
            "data": data,
            "bands": bands,
            "vhf": vhf
        };
    }

    function applyParsedData(parsed) {
        solarData = parsed.data || {
        };
        hfDay = (parsed.bands || []).filter(function(item) {
            return item.time === "day";
        });
        hfNight = (parsed.bands || []).filter(function(item) {
            return item.time === "night";
        });
        vhfConditions = parsed.vhf || [];
    }

    function textOf(parent, tagName) {
        const nodes = parent.getElementsByTagName(tagName);
        if (!nodes || nodes.length === 0)
            return "";

        return cleanText(nodeText(nodes[0]));
    }

    function nodeText(node) {
        if (!node)
            return "";

        if (node.textContent !== undefined)
            return node.textContent || "";

        if (node.firstChild && node.firstChild.nodeValue !== undefined)
            return node.firstChild.nodeValue || "";

        return "";
    }

    function tagValue(text, tagName) {
        const re = new RegExp("<" + tagName + "[^>]*>\\s*([^<]*)\\s*<\\/" + tagName + ">");
        const match = re.exec(text);
        return match ? cleanText(match[1]) : "";
    }

    function cleanText(value) {
        return String(value || "").replace(/^\s+|\s+$/g, "");
    }

    function conditionFor(group, time) {
        const list = time === "night" ? hfNight : hfDay;
        for (let i = 0; i < list.length; i++) {
            if (list[i].name === group)
                return list[i].condition || "NoRpt";

        }
        return "NoRpt";
    }

    function qualityColor(condition) {
        const normalized = String(condition || "").toLowerCase();
        if (normalized.indexOf("good") >= 0 || normalized.indexOf("open") >= 0)
            return Theme.success;

        if (normalized.indexOf("fair") >= 0)
            return Theme.primary;

        if (normalized.indexOf("poor") >= 0 || normalized.indexOf("closed") >= 0)
            return Theme.error;

        return Theme.surfaceVariantText;
    }

    function formatBandLabel(group) {
        return group.replace("-", "/");
    }

    function compactText() {
        if (loading && !solarData.updated)
            return "...";

        if (lastError)
            return "HamQSL " + lastError;

        const condition = conditionFor(bandGroup, activeTime);
        if (displayMode === "icon")
            return "";

        if (displayMode === "minimal")
            return condition;

        if (displayMode === "solar")
            return "SFI " + valueOrDash(solarData.solarflux) + " K" + valueOrDash(solarData.kindex) + " A" + valueOrDash(solarData.aindex);

        if (displayMode === "band")
            return formatBandLabel(bandGroup) + " " + condition;

        return "SFI " + valueOrDash(solarData.solarflux) + " K" + valueOrDash(solarData.kindex) + " " + condition;
    }

    function valueOrDash(value) {
        const str = cleanText(value);
        return str.length > 0 ? str : "--";
    }

    layerNamespacePlugin: "hamqsl-propagation"
    onRefreshIntervalMinutesChanged: {
        refreshTimer.restart();
    }
    onBandGroupChanged: {
        if (!root.loading)
            root.fetchPropagationData();

    }

    Timer {
        id: refreshTimer

        interval: root.refreshIntervalMinutes * 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchPropagationData()
    }

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            DIcon {
                name: root.lastError ? "cloud_off" : "wb_sunny"
                size: root.iconSize
                color: root.lastError ? Theme.error : root.qualityColor(root.conditionFor(root.bandGroup, root.activeTime))
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                text: root.compactText()
                visible: root.displayMode !== "icon"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceText
                anchors.verticalCenter: parent.verticalCenter
            }

        }

    }

    verticalBarPill: Component {
        Column {
            spacing: 2

            DIcon {
                name: root.lastError ? "cloud_off" : "wb_sunny"
                size: root.iconSize
                color: root.lastError ? Theme.error : root.qualityColor(root.conditionFor(root.bandGroup, root.activeTime))
                anchors.horizontalCenter: parent.horizontalCenter
            }

            StyledText {
                text: "SFI"
                visible: root.displayMode !== "icon"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
                anchors.horizontalCenter: parent.horizontalCenter
            }

            StyledText {
                text: root.valueOrDash(root.solarData.solarflux)
                visible: root.displayMode !== "icon"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceText
                anchors.horizontalCenter: parent.horizontalCenter
            }

        }

    }

    component MetricTile: Rectangle {
        property string label: ""
        property string value: ""
        property color accent: Theme.primary

        width: (parent.width - Theme.spacingS * 2) / 3
        height: 46
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh

        Column {
            anchors.fill: parent
            anchors.leftMargin: Theme.spacingS
            anchors.rightMargin: Theme.spacingS
            anchors.topMargin: Math.max(0, Theme.spacingS - 3)
            anchors.bottomMargin: Theme.spacingS + 3
            spacing: 1

            StyledText {
                width: parent.width
                text: label
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
                elide: Text.ElideRight
            }

            StyledText {
                width: parent.width
                text: value
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.Medium
                color: accent
                elide: Text.ElideRight
            }

        }

    }

    component ConditionRow: Row {
        property string title: ""
        property string dayCondition: ""
        property string nightCondition: ""

        width: parent.width
        spacing: Theme.spacingM

        StyledText {
            width: parent.width - dayText.width - nightText.width - Theme.spacingM * 2
            text: title
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceText
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
        }

        StyledText {
            id: dayText

            width: 56
            text: dayCondition
            font.pixelSize: Theme.fontSizeSmall
            color: root.qualityColor(dayCondition)
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
        }

        StyledText {
            id: nightText

            width: 56
            text: nightCondition
            font.pixelSize: Theme.fontSizeSmall
            color: root.qualityColor(nightCondition)
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
        }

    }

    popoutContent: Component {
        Flickable {
            implicitWidth: 360
            implicitHeight: 420
            width: implicitWidth
            height: implicitHeight
            clip: true
            contentWidth: width
            contentHeight: contentColumn.implicitHeight + Theme.spacingM * 2

            Column {
                id: contentColumn

                x: Theme.spacingM
                y: Theme.spacingM
                width: parent.width - Theme.spacingM * 2
                spacing: Theme.spacingS

                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    DIcon {
                        name: root.lastError ? "cloud_off" : "wb_sunny"
                        size: Theme.iconSize
                        color: root.lastError ? Theme.error : Theme.primary
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Column {
                        width: parent.width - refreshButton.width - Theme.iconSize - Theme.spacingS * 2
                        spacing: 2
                        anchors.verticalCenter: parent.verticalCenter

                        StyledText {
                            width: parent.width
                            text: "HamQSL Propagation"
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.Bold
                            color: Theme.surfaceText
                            elide: Text.ElideRight
                        }

                        StyledText {
                            width: parent.width
                            text: root.lastError ? root.lastError : ("Updated " + root.valueOrDash(root.solarData.updated))
                            font.pixelSize: Theme.fontSizeSmall
                            color: root.lastError ? Theme.error : Theme.surfaceVariantText
                            elide: Text.ElideRight
                        }

                    }

                    Rectangle {
                        id: refreshButton

                        width: 30
                        height: 30
                        radius: Theme.cornerRadius
                        color: refreshMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                        anchors.verticalCenter: parent.verticalCenter

                        DIcon {
                            name: "refresh"
                            size: 18
                            color: Theme.primary
                            anchors.centerIn: parent
                        }

                        MouseArea {
                            id: refreshMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.fetchPropagationData()
                        }

                    }

                }

                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    MetricTile {
                        label: "Solar Flux"
                        value: root.valueOrDash(root.solarData.solarflux)
                    }

                    MetricTile {
                        label: "Sunspots"
                        value: root.valueOrDash(root.solarData.sunspots)
                    }

                    MetricTile {
                        label: "X-Ray"
                        value: root.valueOrDash(root.solarData.xray)
                    }

                }

                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    MetricTile {
                        label: "A / K Index"
                        value: root.valueOrDash(root.solarData.aindex) + " / " + root.valueOrDash(root.solarData.kindex)
                    }

                    MetricTile {
                        label: "Solar Wind"
                        value: root.valueOrDash(root.solarData.solarwind)
                    }

                    MetricTile {
                        label: "Bz"
                        value: root.valueOrDash(root.solarData.magneticfield)
                    }

                }

                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    MetricTile {
                        label: "Geomag"
                        value: root.valueOrDash(root.solarData.geomagfield)
                    }

                    MetricTile {
                        label: "Noise"
                        value: root.valueOrDash(root.solarData.signalnoise)
                    }

                    MetricTile {
                        label: "MUF"
                        value: root.valueOrDash(root.solarData.muf)
                    }

                }

                Column {
                    width: parent.width
                    spacing: 1

                    Row {
                        width: parent.width
                        spacing: Theme.spacingM

                        StyledText {
                            width: parent.width - 112 - Theme.spacingM * 2
                            text: "HF Bands"
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                            color: Theme.surfaceText
                        }

                        StyledText {
                            width: 56
                            text: "Day"
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                            horizontalAlignment: Text.AlignRight
                        }

                        StyledText {
                            width: 56
                            text: "Night"
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                            horizontalAlignment: Text.AlignRight
                        }

                    }

                    Repeater {
                        model: ["80m-40m", "30m-20m", "17m-15m", "12m-10m"]

                        ConditionRow {
                            required property string modelData

                            title: modelData
                            dayCondition: root.conditionFor(modelData, "day")
                            nightCondition: root.conditionFor(modelData, "night")
                        }

                    }

                }

                Column {
                    width: parent.width
                    spacing: 1
                    visible: root.vhfConditions.length > 0

                    StyledText {
                        width: parent.width
                        text: "VHF Conditions"
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.surfaceText
                    }

                    Repeater {
                        model: root.vhfConditions

                        Row {
                            required property var modelData

                            width: parent.width
                            spacing: Theme.spacingM

                            StyledText {
                                width: parent.width - conditionText.width - Theme.spacingM
                                text: modelData.name + " · " + modelData.location.replace(/_/g, " ")
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceText
                                elide: Text.ElideRight
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            StyledText {
                                id: conditionText

                                width: 108
                                text: modelData.condition
                                font.pixelSize: Theme.fontSizeSmall
                                color: root.qualityColor(modelData.condition)
                                horizontalAlignment: Text.AlignRight
                                anchors.verticalCenter: parent.verticalCenter
                            }

                        }

                    }

                }

                StyledText {
                    width: parent.width
                    visible: root.showUpdatedTime
                    text: root.fetchedAt ? ("Fetched " + root.fetchedAt + " from hamqsl.com") : "Data from hamqsl.com"
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                    horizontalAlignment: Text.AlignHCenter
                }

            }

        }

    }

}
