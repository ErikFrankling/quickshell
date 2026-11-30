pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// GitHub Actions runs he asked to be told about. Each one is a disc on the rail:
// a yellow spinner while it builds, then a green or red dot that stays until he
// right-clicks it away.
//
//   erikshell ipc call ci watch https://github.com/owner/repo/actions/runs/123
//   erikshell ipc call ci watch owner/repo      the newest run of that repo
//
// Through the `gh` he is already signed into. GitHub has no push channel for a
// desktop, so this polls, but only runs still building, every 30 s, one
// `gh run view` (two API calls) each: about 240 requests an hour per build
// against the 5000 an authenticated token gets, and nothing at all once
// everything has finished.
Singleton {
    id: root

    // { repo, id, title, url, status, conclusion }
    property var runs: []
    readonly property bool building: runs.some(r => r.status !== "completed")

    function watch(target: string) {
        const m = target.trim().match(/^(?:https:\/\/github\.com\/)?([\w.-]+\/[\w.-]+)(?:\/actions\/runs\/(\d+))?/);
        if (!m)
            return;
        if (m[2])
            root.add(m[1], m[2]);
        else {
            latest.repo = m[1];
            latest.running = true;
        }
    }

    function add(repo, id) {
        if (root.runs.some(r => r.repo === repo && r.id === id))
            return;
        root.set(root.runs.concat([{ repo, id, title: repo, url: `https://github.com/${repo}/actions/runs/${id}`, status: "queued", conclusion: "" }]));
        poll.running = true;
    }

    function dismiss(run) {
        root.set(root.runs.filter(r => r !== run));
    }

    // Copy and reassign, never mutate (see Pins), and keep the list on disk so
    // a shell restart mid-build does not forget it.
    function set(list) {
        root.runs = list;
        store.setText(JSON.stringify(list));
    }

    IpcHandler {
        target: "ci"
        function watch(target: string): void { root.watch(target); }
    }

    Process {
        id: latest
        property string repo
        command: ["gh", "run", "list", "-R", repo, "-L", "1", "--json", "databaseId", "-q", ".[0].databaseId"]
        stdout: StdioCollector {
            onStreamFinished: if (text.trim()) root.add(latest.repo, text.trim())
        }
    }

    // One line of JSON per unfinished run. Repo and id go in as arguments, not
    // spliced into the script, since they arrive over IPC.
    Process {
        id: poll
        command: ["sh", "-c", 'while [ $# -gt 0 ]; do gh run view "$2" -R "$1" --json databaseId,status,conclusion,displayTitle,url -q ". + {repo: \\"$1\\"}" || true; shift 2; done', "sh"]
            .concat(root.runs.filter(r => r.status !== "completed").reduce((a, r) => a.concat([r.repo, String(r.id)]), []))
        stdout: SplitParser {
            onRead: line => {
                let s;
                try {
                    s = JSON.parse(line);
                } catch (e) {
                    return;
                }
                const id = String(s.databaseId);
                const old = root.runs.find(r => r.repo === s.repo && r.id === id);
                if (!old)
                    return;
                if (old.status !== "completed" && s.status === "completed")
                    Quickshell.execDetached(["notify-send", "-a", "erikshell",
                        `CI ${s.conclusion}: ${s.repo}`, s.displayTitle]);
                root.set(root.runs.map(r => r === old
                    ? { repo: s.repo, id, title: s.displayTitle, url: s.url, status: s.status, conclusion: s.conclusion }
                    : r));
            }
        }
    }

    Timer {
        interval: 30000
        repeat: true
        running: root.building
        onTriggered: poll.running = true
    }

    FileView {
        id: store
        path: Quickshell.statePath("ci.json")
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                root.runs = JSON.parse(text());
            } catch (e) {}
            poll.running = root.building;
        }
    }
}
