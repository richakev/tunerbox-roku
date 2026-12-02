' Run off-device with: node tests/run-dvr.js (requires brs 0.45).
' The Recordings screen's rows (HomeView with screen "recs", built from GET /api/recordings) and the
' Recordings shortcut on Home. Drawing is mocked; the row building is the real code.
sub main()
    m.RESUME_MIN = 30
    ' brs is stricter than a Roku about return types (an Integer or Double where Float is declared): numv
    ' without one
    _brs_.mockFunction("numv", looseNumv)
    m.NAV = [{ t: "nav", id: "tv" }, { t: "nav", id: "ondemand" }, { t: "nav", id: "recordings" }]
    m.RNAV = [{ t: "nav", id: "tv" }, { t: "nav", id: "series" }]
    testHomeShortcut()
    testRows()
    print "PASS: Recordings screen"
end sub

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

function ids(rows as Object) as String
    out = ""
    for each r in rows
        out = out + r.id + "|"
    end for
    return out
end function

function navIds(rows as Object) as String
    out = ""
    for each it in rows[0].items
        out = out + it.id + "|"
    end for
    return out
end function

sub testHomeShortcut()
    m.shown = "home"
    m.top = { vodOn: true, dvrOn: true }
    check(navIds(buildRows(invalid)) = "tv|ondemand|recordings|", "Home: Recordings while the DVR is on")
    m.top.dvrOn = false
    check(navIds(buildRows(invalid)) = "tv|ondemand|", "Home: no Recordings while the DVR is off")
    m.shown = "recs"
    check(navIds(buildRows(invalid)) = "tv|series|", "Recordings: its own top bar")
end sub

function rec(id as Integer, title as String, status as String, extra as Object) as Object
    r = { id: id, number: 7, channel_name: "News 7", title: title, start: 1000 + id, stop: 2000 + id, status: status, file: "", position: 0, watched: 0, image: "", error: "" }
    r.Append(extra)
    return r
end function

sub testRows()
    m.shown = "recs"
    m.top = { vodOn: true, dvrOn: true, baseUrl: "http://tb" }
    ' as /api/recordings sends them: recording, scheduled (soonest first), then the rest newest first
    list = [
        rec(1, "Live Game", "recording", { file: "/r/1.ts" }),
        rec(2, "Evening Show", "scheduled", {}),
        rec(3, "Evening Show", "done", { file: "/r/3.ts", position: 300, duration: 1800, image: "http://img" }),
        rec(4, "Evening Show", "done", { file: "/r/4.ts", watched: 1 }),
        rec(5, "A Movie", "cancelled", { file: "/r/5.ts" }),
        rec(6, "Nothing Kept", "cancelled", {}),
        rec(7, "Broken", "failed", { error: "No stream mapped" })
    ]
    rows = buildRows({ recs: list })
    check(ids(rows) = "nav|rnow|rcont|rnew|rs:evening show|rother|rcoming|rfailed|", "rows: " + ids(rows))
    check(rows[1].items[0].t = "sched", "recording now: a sched tile (RECORDING badge)")
    check(rows[2].items.Count() = 1 and rows[2].items[0].id = 3, "continue watching: the part-watched one")
    check(rows[3].items.Count() = 3, "recently recorded: done and stopped ones with a file")
    check(rows[4].label = "Evening Show (2)", "a row per show: " + rows[4].label)
    check(rows[5].items.Count() = 1 and rows[5].items[0].id = 5, "other recordings: the single ones")
    check(rows[7].items[0].t = "failed", "didn't record: failed tiles")
    check(rows[2].items[0].art = true and rows[5].items[0].art = false, "art: from the recording's image")
    v = tileView(rows[7].items[0])
    check(v.badge = "FAILED" and v.dim, "failed tile: FAILED, dimmed")
    v = tileView(rows[1].items[0])
    check(v.badge = "RECORDING", "recording tile: RECORDING")
    check(ids(buildRows({ recs: [] })) = "nav|", "nothing recorded: only the top bar")
end sub
