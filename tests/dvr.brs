' Run off-device with: node tests/run-dvr.js (requires brs 0.45).
' The Record dialog's choices and status lines, and which stream "All connections in use" asks about
' (components/MainDvr.brs). The scene's dialogs and toasts are mocked; the rest is the real code.
sub main()
    _brs_.mockFunction("showDialog", fakeDialog)
    _brs_.mockFunction("showToast", fakeToast)
    _brs_.mockFunction("chIndexByNum", fakeChIndex)
    ' brs is stricter than a Roku about return types (an Integer or Double where Float is declared): numv
    ' without one
    _brs_.mockFunction("numv", looseNumv)
    ' brs has no roByteArray.FromAsciiString (urlEncode): the characters these tests use
    _brs_.mockFunction("urlEncode", simpleEncode)
    m.dvrTasks = []
    testNoInfo()
    testOlderServerAnswer()
    testRecordingNow()
    testScheduledWithRule()
    testStoppedEarly()
    testRecorded()
    testMovieAndEnded()
    testSeriesDialog()
    testBusyQuery()
    print "PASS: DVR dialogs"
end sub

sub fakeDialog(kind as String, title as String, message as Object, buttons as Object, actions as Object)
    m.shown = { kind: kind, title: title, message: message, buttons: buttons, actions: actions }
end sub

sub fakeToast(text as String)
    m.toast = text
end sub

function fakeChIndex(num as String) as Integer
    if num = "7" then return 0
    return -1
end function

function simpleEncode(s as String) as String
    out = ""
    for i = 1 to Len(s)
        c = Mid(s, i, 1)
        if c = ":" then
            c = "%3A"
        else if c = "/" then
            c = "%2F"
        else if c = " " then
            c = "%20"
        end if
        out = out + c
    end for
    return out
end function

function looseNumv(v as Dynamic)
    if v = invalid then return 0
    if GetInterface(v, "ifString") <> invalid then return Val(v)
    if GetInterface(v, "ifBoolean") <> invalid then return 0
    return v
end function

sub check(value as Boolean, label as String)
    if not value then
        print "FAIL: " + label
        fail = invalid
        fail.assertion()
    end if
end sub

function has(list as Object, v as String) as Boolean
    for each x in list
        if x = v then return true
    end for
    return false
end function

function joined(list as Object) as String
    out = ""
    for each x in list
        out = out + x + "|"
    end for
    return out
end function

' a show from now + a, lasting an hour
function req(a as Integer, info as Dynamic, exact as Boolean) as Object
    t = nowEpoch() + a
    return { num: "7", name: "News 7", p: { title: "Evening Show", start: t, stop: t + 3600, cat: "Talk" }, start: t, stop: t + 3600, title: "Evening Show", info: info, exact: exact }
end function

function dialogFor(r as Object) as Object
    m.shown = invalid
    m.toast = ""
    showRecordDialog(r)
    return m.shown
end function

' TunerBox couldn't say (no answer): record it or the series, as before
sub testNoInfo()
    d = dialogFor(req(600, invalid, false))
    check(d <> invalid and d.kind = "rdlg", "no info: a Record dialog")
    check(joined(d.actions) = "rec|recser|recnew|close|", "no info: record, both series choices, close: " + joined(d.actions))
    check(d.buttons[0] = "Record this episode", "no info: Record this episode")
end sub

' pasiegel v1.10.0 and older: LoadTask's fallback, { recording, rule } from /api/recordings + /api/rules,
' with no padded times or sizes
sub testOlderServerAnswer()
    r = req(600, invalid, false)
    r.info = { recording: { id: 4, status: "scheduled", start: r.start, stop: r.stop, conflict: "" }, rule: invalid }
    d = dialogFor(r)
    check(joined(d.actions) = "cancelrec|recser|recnew|close|", "older scheduled: cancel + series: " + joined(d.actions))
    check(Instr(1, joined(d.message), "Set to record") > 0, "older scheduled: says set to record")
    check(Instr(1, joined(d.message), "early") = 0, "older scheduled: no padding without rec_start")
end sub

sub testRecordingNow()
    r = req(-600, invalid, true)
    r.info = { recording: { id: 9, status: "recording", start: r.start, stop: r.stop, rec_start: r.start - 60, rec_stop: r.stop + 180, size: 1500000000, playlist: "Provider", error: "" }, rule: invalid }
    d = dialogFor(r)
    check(d.actions[0] = "stoprec", "recording: stop first")
    msg = joined(d.message)
    check(Instr(1, msg, "RECORDING NOW") > 0, "recording: status line")
    check(Instr(1, msg, "1.5 GB so far") > 0, "recording: size: " + msg)
    check(Instr(1, msg, "from Provider") > 0, "recording: playlist")
end sub

sub testScheduledWithRule()
    r = req(600, invalid, true)
    rule = { id: 3, title: "Evening Show", number: 7, new_only: 1, keep_last: 5, watched_days: 0 }
    r.info = { recording: { id: 4, status: "scheduled", start: r.start, stop: r.stop, rec_start: r.start - 60, rec_stop: r.stop + 180, conflict: "Provider has 1 connection" }, rule: rule }
    d = dialogFor(r)
    check(joined(d.actions) = "cancelrec|series|close|", "scheduled + rule: cancel, series settings: " + joined(d.actions))
    msg = joined(d.message)
    check(Instr(1, msg, "1 min early, 3 min late") > 0, "scheduled: padding: " + msg)
    check(Instr(1, msg, "CONFLICT: Provider has 1 connection") > 0, "scheduled: conflict")
    check(Instr(1, msg, "channel 7") > 0 and Instr(1, msg, "keeps the newest 5") > 0 and Instr(1, msg, "new episodes only") > 0, "rule line: " + msg)
end sub

' stopped while it's still on: resume only where TunerBox has for-program (it adds to the file)
sub testStoppedEarly()
    r = req(-600, invalid, true)
    r.info = { recording: { id: 5, status: "cancelled", file: "/r/a.ts", position: 0, start: r.start, stop: r.stop }, rule: invalid }
    d = dialogFor(r)
    check(joined(d.actions) = "play|resume|recser|recnew|close|", "stopped, new server: play + resume: " + joined(d.actions))
    r.exact = false
    d = dialogFor(r)
    check(joined(d.actions) = "play|recser|recnew|close|", "stopped, older server: no resume: " + joined(d.actions))
end sub

sub testRecorded()
    r = req(-7200, invalid, true)
    r.info = { recording: { id: 6, status: "done", file: "/r/b.ts", position: 600, watched: 0, start: r.start, stop: r.stop }, rule: invalid }
    d = dialogFor(r)
    check(joined(d.actions) = "play|close|", "recorded and ended: play only: " + joined(d.actions))
    check(d.buttons[0] = "Resume the recording from " + fmtDur(600), "recorded: resume label: " + d.buttons[0])
end sub

sub testMovieAndEnded()
    r = req(600, invalid, true)
    r.p.cat = "Movie / Drama"
    d = dialogFor(r)
    check(joined(d.actions) = "rec|close|", "movie: no series: " + joined(d.actions))
    check(d.buttons[0] = "Record this movie", "movie: label")
    r = req(-7200, invalid, true)
    d = dialogFor(r)
    check(d = invalid and Instr(1, m.toast, "has ended") > 0, "ended, nothing recorded: a toast, no dialog")
end sub

sub testSeriesDialog()
    m.shown = invalid
    seriesDialog({ id: 3, title: "Evening Show", number: invalid, new_only: 0, keep_last: 0, watched_days: 7 })
    check(joined(m.shown.actions) = "keep|days|delrule|close|", "series settings: " + joined(m.shown.actions))
    check(m.shown.buttons[1] = "Delete watched: After 7 days", "series: days label: " + m.shown.buttons[1])
    check(m.shown.message[0] = "Records on any channel", "series: any channel")
    ' an older TunerBox's rule (no keep_last): only stopping it
    seriesDialog({ id: 3, title: "Evening Show", number: 7, new_only: 0 })
    check(joined(m.shown.actions) = "delrule|close|", "older series: stop only: " + joined(m.shown.actions))
end sub

sub testBusyQuery()
    m.base = "http://tb:8080"
    m.digitsRe = CreateObject("roRegex", "^\d+$", "")
    m.mv = invalid
    m.vod = invalid
    m.rec = invalid
    m.extern = invalid
    m.channels = [{ numStr: "7", url: "http://tb:8080/api/stream/7" }, { numStr: "8", url: "http://other/x.ts" }]
    m.playIdx = 0
    check(busyQuery() = "number=7", "busy: a TunerBox channel")
    m.playIdx = 1
    check(busyQuery() = "", "busy: not TunerBox's stream")
    m.extern = { num: "EVENT", key: "src:1/ab c", url: "http://tb:8080/api/feed/stream?key=x" }
    check(busyQuery() = "key=src%3A1%2Fab%20c", "busy: an event feed: " + busyQuery())
    m.extern = { num: "12", url: "http://tb:8080/api/stream/12?client=r" }
    check(busyQuery() = "number=12", "busy: a channel streamed straight from TunerBox")
    m.extern = invalid
    m.rec = {}
    check(busyQuery() = "", "busy: not while a recording plays")
end sub
