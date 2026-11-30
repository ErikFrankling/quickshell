import ".."
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// Following a repo's Actions without a terminal. What is followed sits on top;
// below it, pick a repo (one he pushed to last, or typed), then all of its
// workflows or just one, and it lands on the rail (CI.qml).
ColumnLayout {
    id: root
    spacing: Theme.pad

    property var repos: []
    property string repo: ""
    property var workflows: []

    function pick(r) {
        root.repo = r;
        root.workflows = [];
        flows.running = true;
    }

    Repeater {
        model: CI.subs
        RowLayout {
            id: row
            required property var modelData
            Layout.fillWidth: true
            spacing: 6

            Entry {
                glyph: row.modelData.building > 0 ? "" : "●"
                tint: row.modelData.building > 0 ? Theme.warn
                    : row.modelData.conclusion === "success" ? Theme.good
                    : ["", "cancelled", "skipped"].includes(row.modelData.conclusion) ? Theme.dim
                    : Theme.bad
                label: CI.label(row.modelData)
                value: row.modelData.building > 0 ? row.modelData.building + " running"
                    : row.modelData.workflow ? row.modelData.repo.split("/")[1] : ""
                onClicked: Qt.openUrlExternally(row.modelData.url)
            }
            Btn {
                glyph: "✕"
                onClicked: CI.dismiss(row.modelData)
            }
        }
    }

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
                const m = text.trim().match(/^(?:https:\/\/github\.com\/)?([\w.-]+\/[\w.-]+)/);
                if (m)
                    root.pick(m[1]);
                text = "";
            }

            Text {
                visible: !input.text
                anchors.verticalCenter: parent.verticalCenter
                text: "owner/repo, Enter"
                color: Theme.dim
                font.pixelSize: 13
            }
        }
    }

    // A repo picked: follow all of it, or one workflow. Otherwise the repos.
    RowLayout {
        visible: root.repo !== ""
        Layout.fillWidth: true
        Btn {
            glyph: "←"
            onClicked: root.repo = ""
        }
        Text {
            text: root.repo
            color: Theme.dim
            font.pixelSize: 12
            Layout.fillWidth: true
        }
    }

    Repeater {
        model: root.repo ? [""].concat(root.workflows) : root.repos
        Entry {
            required property string modelData
            glyph: root.repo ? (modelData ? "" : "") : ""
            label: root.repo ? (modelData || "All workflows") : modelData
            onClicked: {
                if (!root.repo)
                    return root.pick(modelData);
                CI.watch(root.repo, modelData);
                root.repo = "";
            }
        }
    }

    // Every repo he can push to, org ones included, most recently pushed first.
    Process {
        running: true
        command: ["gh", "api", "user/repos?sort=pushed&per_page=6", "-q", ".[].full_name"]
        stdout: StdioCollector {
            onStreamFinished: root.repos = text.trim().split("\n").filter(Boolean)
        }
    }

    Process {
        id: flows
        command: ["gh", "workflow", "list", "-R", root.repo, "--json", "name", "-q", ".[].name"]
        stdout: StdioCollector {
            onStreamFinished: root.workflows = text.trim().split("\n").filter(Boolean)
        }
    }
}
