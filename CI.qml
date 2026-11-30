pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The GitHub Actions of a repo, or one workflow in it, followed for good. Each
// one is a disc on the rail: a yellow spinner with a count while runs are going,
// and once none are, a dot in the colour of the newest finished run.
//
//   erikshell ipc call ci watch Abloatai/coding "Deploy platform dev"
//   erikshell ipc call ci watch owner/repo ""      every workflow
//
// Or from the GitHub tab behind the clock. Through the `gh` he is signed into.
// GitHub has no push channel for a desktop, so this polls: one `gh run list`
// per followed repo, every 20 s while something builds and every 60 s while
// nothing does. About 60 to 180 requests an hour each, of the 5000 a token gets.
Singleton {
    id: root

    // { repo, workflow, building, conclusion, url, title }
    property var subs: []
    readonly property bool busy: subs.some(s => s.building > 0)

    function watch(repo: string, workflow: string) {
        const m = repo.trim().match(/^(?:https:\/\/github\.com\/)?([\w.-]+\/[\w.-]+)/);
        if (!m || root.subs.some(s => s.repo === m[1] && s.workflow === workflow))
            return;
        root.set(root.subs.concat([{ repo: m[1], workflow, building: 0, conclusion: "", url: `https://github.com/${m[1]}/actions`, title: "" }]));
        poll.running = true;
    }

    function dismiss(sub) {
        root.set(root.subs.filter(s => s !== sub));
    }

    function label(sub) {
        return sub.workflow || sub.repo.split("/")[1];
    }

    // Copy and reassign, never mutate (see Pins). Only what to follow goes to
    // disk; the state is read fresh on the next poll.
    function set(list) {
        root.subs = list;
        store.setText(JSON.stringify(list.map(s => ({ repo: s.repo, workflow: s.workflow }))));
    }

    IpcHandler {
        target: "ci"
        function watch(repo: string, workflow: string): void { root.watch(repo, workflow); }
    }

    // One line per followed repo: repo, workflow, then the newest runs as JSON.
    // Names go in as arguments, not spliced into the script.
    Process {
        id: poll
        command: ["sh", "-c", 'while [ $# -gt 0 ]; do printf "%s\\t%s\\t" "$1" "$2"; gh run list -R "$1" ${2:+-w "$2"} -L 20 --json status,conclusion,url,displayTitle || echo; shift 2; done', "sh"]
            .concat(root.subs.reduce((a, s) => a.concat([s.repo, s.workflow]), []))
        stdout: SplitParser {
            onRead: line => {
                const [repo, workflow, json] = line.split("\t");
                let runs;
                try {
                    runs = JSON.parse(json);
                } catch (e) {
                    return;
                }
                const old = root.subs.find(s => s.repo === repo && s.workflow === workflow);
                if (!old)
                    return;
                const going = runs.filter(r => r.status !== "completed");
                const last = runs.find(r => r.status === "completed");
                const sub = {
                    repo, workflow,
                    building: going.length,
                    conclusion: last?.conclusion ?? "",
                    url: (going[0] ?? last)?.url ?? old.url,
                    title: (going[0] ?? last)?.displayTitle ?? ""
                };
                if (old.building > 0 && sub.building === 0)
                    Quickshell.execDetached(["notify-send", "-a", "erikshell",
                        `${root.label(sub)}: ${sub.conclusion}`, sub.title]);
                root.subs = root.subs.map(s => s === old ? sub : s);
            }
        }
    }

    Timer {
        interval: root.busy ? 20000 : 60000
        repeat: true
        running: root.subs.length > 0
        onTriggered: poll.running = true
    }

    FileView {
        id: store
        path: Quickshell.statePath("ci.json")
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                root.subs = JSON.parse(text()).map(s => ({ repo: s.repo, workflow: s.workflow, building: 0, conclusion: "", url: `https://github.com/${s.repo}/actions`, title: "" }));
            } catch (e) {}
            poll.running = true;
        }
    }
}
