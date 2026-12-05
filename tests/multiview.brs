sub main()
    _brs_.mockFunction("CreateObject", fakeNode)
    _brs_.mockFunction("nowEpoch", testClock)
    ' brs does not perform Roku's numeric return coercion or implement roByteArray.FromAsciiString.
    _brs_.mockFunction("numv", looseNumv)
    _brs_.mockFunction("urlEncode", testEncode)
    _brs_.mockFunction("mvStreamUrl", testUrl)
    _brs_.mockFunction("mvCanAdd", noRoom)
    _brs_.mockFunction("mvRender")
    _brs_.mockFunction("mvHint", captureHint)
    _brs_.mockFunction("showToast", captureToast)
    _brs_.mockFunction("mvSaveVod")
    _brs_.mockFunction("mvSound")
    _brs_.mockFunction("mvApi", captureApi)
    _brs_.mockFunction("vodClientId", testClient)
    _brs_.mockFunction("setPreviewSize")
    testRecovery()
    testRetryLimit()
    testNonRetryable()
    testStaleStatus()
    print "PASS: Multiview signal recovery"
end sub

sub setupMv()
    m.clock = 1000
    m.mvStreamSeq = 1
    m.mvRecoverAfter = 0
    m.mvSaved = m.clock
    m.mode = "guide"
    m.base = "http://server"
    m.mv = { tiles: [mvNewTile(1, "7", "", 0, "Channel 7"), mvNewTile(2, "8", "", 0, "Channel 8")], order: [2, 1], focus: 2, sound: 2, streamSound: 2, layout: "pip", retries: 0, why: {}, room: "" }
    m.video = { state: "playing", control: "play" }
    m.placesTimer = {}
    m.retryTimer = {}
    m.mvPoll = {}
    m.mvVis = {}
    m.menu = { visible: false }
    m.hud = { muted: true, callFunc: sub(name as String)
    end sub }
    m.top = { setFocus: sub(value as Boolean)
    end sub }
    m.toasts = []
    m.hints = []
    m.requests = []
end sub

function fakeNode(kind as String, name as String) as Object
    return {}
end function

function testClock() as Integer
    return m.clock
end function

function looseNumv(value as Dynamic)
    if value = invalid then return 0
    if GetInterface(value, "ifString") <> invalid then return Val(value)
    return value
end function

function testEncode(value as String) as String
    return value
end function

function testUrl() as String
    return "http://server/api/mv/stream"
end function

function testClient() as String
    return "roku-test"
end function

function noRoom() as Boolean
    return false
end function

sub captureHint(text as String)
    m.hints.Push(text)
end sub

sub captureToast(text as String)
    m.toasts.Push(text)
end sub

sub captureApi(tag as String, path as String, body as Dynamic, ctx as Object)
    m.requests.Push({ tag: tag, path: path, ctx: ctx })
end sub

sub check(value as Boolean, label as String)
    if not value then
        print "FAIL: " + label
        fail = invalid
        fail.assertion()
    end if
end sub

function status(tiles as Object) as Object
    return { ok: true, data: { tiles: tiles }, ctx: { streamSeq: m.mvStreamSeq, polledAt: m.clock } }
end function

function failedPictures() as Object
    return [{ slot: 1, ok: false, why: "No Signal" }, { slot: 2, ok: false, why: "No Signal" }]
end function

sub testRecovery()
    setupMv()
    mvStatusDone(status(failedPictures()))
    check(m.mvStreamSeq = 2, "two failed pictures trigger one stream restart")
    check(mvTile(1).signalRetries = 1 and mvTile(2).signalRetries = 1, "each failed picture counts its retry")
    check(m.video.content.live and m.video.control = "play", "restarts live playback")
    check(m.mv.order[0] = 2 and m.mv.focus = 2 and m.mv.layout = "pip", "preserves order, focus and layout")
    check(m.video.mute and m.mode = "guide", "preserves mute and open guide")
    check(m.mv.why["1"] = "No Signal" and m.hints.Count() = 1, "surfaces failure while reconnecting")
    mvStatusDone(status(failedPictures()))
    check(m.mvStreamSeq = 2, "cooldown prevents repeated restarts")
    m.clock = 1014
    earlyHealthy = status([{ slot: 1, ok: true }, { slot: 2, ok: true }])
    mvStatusDone(earlyHealthy)
    check(mvTile(1).signalRetries = 1, "early healthy status cannot reset retry budget")
    m.clock = 1015
    mvStatusDone(earlyHealthy)
    check(mvTile(1).signalRetries = 1, "delayed pre-cooldown status cannot reset retry budget")
    mvStatusDone(status([{ slot: 1, ok: true }, { slot: 2, ok: true }]))
    check(mvTile(1).signalRetries = 0 and mvTile(2).signalRetries = 0, "confirmed recovery resets budget")
    m.mode = "live"
    mvStatusDone(status([{ slot: 1, ok: false, why: "No Signal" }, { slot: 2, ok: true }]))
    check(m.mvStreamSeq = 3 and mvTile(2).signalRetries = 0, "later outage recovers without charging healthy picture")
end sub

sub testRetryLimit()
    setupMv()
    for i = 1 to 3
        mvStatusDone(status([{ slot: 1, ok: false, why: "No Signal" }]))
        check(m.mvStreamSeq = i + 1, "retry " + i.ToStr())
        mvVideoState("playing")
        m.clock = m.clock + 15
    end for
    mvStatusDone(status([{ slot: 1, ok: false, why: "No Signal" }]))
    mvStatusDone(status([{ slot: 1, ok: false, why: "No Signal" }]))
    check(m.mvStreamSeq = 4 and mvTile(1).signalRetries = 3, "playing composite does not reset failed tile budget")
    check(m.toasts.Count() = 1, "exhaustion reported once without restarting forever")
    mvStatusDone(status([{ slot: 1, ok: true }]))
    check(not mvTile(1).signalWarned and mvTile(1).signalRetries = 0, "healthy picture clears exhaustion")
end sub

sub testNonRetryable()
    setupMv()
    for each why in ["All connections in use", "Stopped from Setup " + Chr(8250) + " Tuners", "Not live right now", "The end"]
        mvStatusDone(status([{ slot: 1, ok: false, why: why }]))
        check(m.mvStreamSeq = 1 and m.mv.why["1"] = why, "does not retry " + why)
    end for
    mvTile(1).vod = "movie"
    mvStatusDone(status([{ slot: 1, ok: false, why: "No Signal", pos: 123, duration: 300 }]))
    check(m.mvStreamSeq = 1 and mvTile(1).pos = 123, "On Demand is not restarted or rewound")
    mvTile(1).vod = ""
    m.video.state = "buffering"
    mvStatusDone(status(failedPictures()))
    check(m.mvStreamSeq = 1, "whole-player recovery owns buffering and errors")
end sub

sub testStaleStatus()
    setupMv()
    onMvPoll()
    check(m.requests[0].ctx.streamSeq = 1, "poll records stream generation")
    old = status(failedPictures())
    mvStartStream()
    m.clock = m.clock + 15
    mvStatusDone(old)
    check(m.mvStreamSeq = 2 and m.mv.why.Count() = 0, "old stream response cannot mark or restart new pictures")
    bad = status(failedPictures())
    bad.ok = false
    mvStatusDone(bad)
    check(m.mvStreamSeq = 2, "network error is not a signal failure")
    m.mv = invalid
    mvStatusDone(status(failedPictures()))
    check(m.mv = invalid and m.mvStreamSeq = 2, "late status cannot revive closed multiview")
end sub
