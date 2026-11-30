import ".."
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// Subscribing to a CI run without a terminal. Paste a run URL or type
// owner/repo, or click one of the repos he pushed to last, and its newest run
// lands on the rail (CI.qml). Below that, what is watched now.
ColumnLayout {
    id: root
    spacing: Theme.pad

    property var repos: []

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 32
        radius: Theme.radiusS
        color: Theme.bgAlt
        border.width: input.activeFocus ? 1 : 0
        border.color: Theme.accent

        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.fg
            font.pixelSize: 13
            focus: true
            onAccepted: {
                CI.watch(text);
                text = "";
            }

            Text {
                visible: !input.text
                anchors.verticalCenter: parent.verticalCenter
                text: "run URL or owner/repo, Enter"
                color: Theme.dim
                font.pixelSize: 13
            }
        }
    }

    Repeater {
        model: CI.runs
        RowLayout {
            id: run
            required property var modelData
            readonly property bool done: modelData.status === "completed"
            Layout.fillWidth: true
            spacing: 6

            Entry {
                glyph: run.done ? "●" : ""
                tint: !run.done ? Theme.warn
                    : run.modelData.conclusion === "success" ? Theme.good
                    : ["cancelled", "skipped"].includes(run.modelData.conclusion) ? Theme.dim
                    : Theme.bad
                label: run.modelData.title
                value: run.modelData.repo.split("/")[1]
                onClicked: Qt.openUrlExternally(run.modelData.url)
            }
            Btn {
                glyph: "✕"
                onClicked: CI.dismiss(run.modelData)
            }
        }
    }

    Text {
        text: "Newest run of"
        color: Theme.dim
        font.pixelSize: 12
    }

    Repeater {
        model: root.repos
        Entry {
            required property string modelData
            glyph: ""
            label: modelData
            onClicked: CI.watch(modelData)
        }
    }

    // Every repo he can push to, org ones included, most recently pushed first.
    // One request, each time the page opens.
    Process {
        running: true
        command: ["gh", "api", "user/repos?sort=pushed&per_page=6", "-q", ".[].full_name"]
        stdout: StdioCollector {
            onStreamFinished: root.repos = text.trim().split("\n").filter(Boolean)
        }
    }
}
