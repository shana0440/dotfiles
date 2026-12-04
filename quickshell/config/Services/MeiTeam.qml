pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    property var jobs: []
    property var workers: []
    property var columns: []
    property var tags: []
    property var models: []
    property string error: ""
    property date checkedAt: new Date(0)
    property var problems: []
    property int pending: 0
    readonly property bool loading: pending > 0
    readonly property bool loaded: checkedAt.getTime() > 0

    function refresh() {
        if (loading) return
        problems = []
        pending = 5
        jobList.run(["job", "list"])
        workerList.run(["worker", "list"])
        columnList.run(["board", "columns"])
        tagList.run(["board", "tags"])
        modelList.run(["model", "list"])
    }

    function settle(problem) {
        if (problem && !problems.includes(problem)) problems = problems.concat([problem])
        pending--
        if (pending > 0) return
        error = problems.join("\n")
        checkedAt = new Date()
    }

    function job(listing) {
        const settings = listing.settings ?? {}
        return {
            name: listing.name,
            workers: listing.workers,
            model: settings.model ?? "",
            takesFrom: settings.takes_from ?? [],
            requiresTags: settings.requires_tags ?? [],
            error: listing.error ?? ""
        }
    }

    function worker(listing) {
        return {
            name: listing.name,
            job: listing.job,
            paused: listing.paused,
            state: listing.holds ? "busy" : listing.paused ? "paused" : "idle",
            card: listing.holds ? { id: listing.holds.id, title: listing.holds.title } : null
        }
    }

    MeiCommand {
        id: jobList
        onReplied: reply => {
            root.jobs = reply.map(root.job)
            root.settle("")
        }
        onRefused: error => root.settle(error)
    }

    MeiCommand {
        id: workerList
        onReplied: reply => {
            root.workers = reply.map(root.worker)
            root.settle("")
        }
        onRefused: error => root.settle(error)
    }

    MeiCommand {
        id: columnList
        onReplied: reply => {
            root.columns = reply.filter(column => column.workersTakeFrom).map(column => column.name)
            root.settle("")
        }
        onRefused: error => root.settle(error)
    }

    MeiCommand {
        id: tagList
        onReplied: reply => {
            root.tags = reply
            root.settle("")
        }
        onRefused: error => root.settle(error)
    }

    MeiCommand {
        id: modelList
        onReplied: reply => {
            root.models = reply
            root.settle("")
        }
        onRefused: error => root.settle(error)
    }
}
