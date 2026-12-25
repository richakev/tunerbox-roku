' Run off-device with: node tests/run-aired.js (requires brs 0.45).
' "First aired ..." on the guide's line under the title (source/utils.brs: airedText, subLineAired).
sub main()
    noon = 1796385600       ' 2026-12-04 12:00 UTC: the same calendar day in every US time zone
    check(airedText("2025-10-22", noon), "First aired Oct 22, 2025", "a rerun")
    check(airedText("2015-02-05", noon), "First aired Feb 5, 2015", "day without a leading zero")
    check(airedText("2026-12-04", noon), "", "a premiere: NEW says so")
    check(airedText("", noon), "", "not known")
    check(airedText("2026-13-01", noon), "", "not a date")
    check(airedText("20251022", noon), "", "not YYYY-MM-DD")
    p = { ep: "S11E32", subtitle: "Helen Mirren", teams: "", start: noon, aired: "2026-10-22" }
    check(subLineAired(p), "First aired Oct 22, 2026" + dotSep() + "S11E32" + dotSep() + "Helen Mirren", "date before the episode line")
    p.subtitle = "A very long episode subtitle that would otherwise hide the original air date"
    check(Left(subLineAired(p), 24), "First aired Oct 22, 2026", "date visible before a long subtitle")
    p.subtitle = "Helen Mirren"
    p.aired = invalid
    check(subLineAired(p), "S11E32" + dotSep() + "Helen Mirren", "not asked for yet: as before")
    q = { ep: "", subtitle: "", teams: "", start: noon, aired: "2025-01-02" }
    check(subLineAired(q), "First aired Jan 2, 2025", "nothing else on the line")
    testStatus(noon)
    testAirRequests()
    testDetails()
    if m.failed = invalid then
        print "PASS: first aired"
    else
        print "FAILED: first aired"
    end if
end sub

sub testStatus(noon as Integer)
    p = { ep: "S01E02", subtitle: "", teams: "", cat: "Series", start: noon, isNew: true, infoDone: true }
    check(subLineAired(p), "New" + dotSep() + "S01E02", "new, no date")
    p.aired = "2026-12-04"
    check(subLineAired(p), "New" + dotSep() + "S01E02", "a premiere: the date is today's")
    p.isNew = false
    check(subLineAired(p), "First aired Dec 4, 2026" + dotSep() + "S01E02", "second showing the same day")
    p.aired = ""
    check(subLineAired(p, true), "S01E02", "date not asked for yet: nothing claimed")
    p.airDone = true
    check(subLineAired(p, true), "Previously aired" + dotSep() + "S01E02", "a repeat without a date")
    check(subLineAired(p, false), "Original air date not listed" + dotSep() + "S01E02", "listings that flag nothing")
    p.infoDone = false
    check(subLineAired(p, true), "S01E02", "flags not known: nothing claimed")
    f = { ep: "", subtitle: "1999", teams: "", cat: "Movie", start: noon, infoDone: true, airDone: true }
    check(subLineAired(f, true), "1999", "a film")
    g = { ep: "", subtitle: "", teams: "Texas at Texas A&M", cat: "Sports", start: noon, isLive: true, infoDone: true }
    check(subLineAired(g), "Live" + dotSep() + "Texas at Texas A&M", "a live game")
end sub

' details from /api/guide: a failed request is asked again, a good one fills in the flags and description
sub testDetails()
    p = { start: 1000, stop: 2000 }
    later = { start: 2000, stop: 3000 }
    ch = { numStr: "2", programs: [p, later] }
    m.chs = [ch]
    m.top = { visible: false }
    m.guide = m.top
    m.descTimer = { control: "" }
    m.wholeNum = CreateObject("roRegex", "^\d+$", "")
    wantDesc(0, ch, p)
    check(m.descTimer.control, "start", "details scheduled")
    onDescTimer()
    wantDesc(0, ch, p)
    check(m.descTimer.control, "stop", "details asked for once")
    ctx = { idx: 0, num: "2", start: 1000, stop: 22600 }
    gotGuideDesc({ ok: false, data: invalid, ctx: ctx })
    onDescReply()
    wantDesc(0, ch, later)
    check(m.descTimer.control, "start", "failed details asked for again")
    onDescTimer()
    rows = [{ start: 1000, descr: "About it", is_new: 1, is_live: 0 }, { start: 2000, descr: invalid, is_new: 0, is_live: 0 }]
    data = {}
    data["2"] = rows
    gotGuideDesc({ ok: true, data: data, ctx: ctx })
    onDescReply()
    check(p.desc, "About it", "description stored")
    if not truthy(p.isNew) or truthy(later.isNew) or not truthy(later.infoDone) or not truthy(ch.flagsNew) then check("wrong", "right", "flags stored")
    ' answered without this show: known to have no details, not left blank
    gone = { start: 3000, stop: 4000 }
    away = { start: 90000, stop: 91000 }
    ch.programs = [gone, away]
    gotGuideDesc({ ok: true, data: data, ctx: ctx })
    onDescReply()
    if not truthy(gone.infoDone) then check("blank", "said so", "show missing from the answer")
    if truthy(away.infoDone) then check("marked", "left", "a show that wasn't asked about")
    testKeepTasks()
end sub

sub testKeepTasks()
    tasks = []
    for i = 1 to 10
        tasks.Push({ n: i, state: "run" })
    end for
    check(keepTasks(tasks).Count().ToStr(), "10", "requests still waiting are kept")
    tasks[4].state = "stop"
    tasks[6].state = "done"
    left = keepTasks(tasks)
    check(left.Count().ToStr(), "8", "finished ones make room")
    check(left[4].n.ToStr(), "6", "only the finished ones")
    for i = 11 to 40
        tasks.Push({ n: i, state: "run" })
    end for
    check(keepTasks(tasks).Count().ToStr(), "23", "never without limit")
end sub

sub testAirRequests()
    p = { start: 1234 }
    ch = { numStr: "2", programs: [p] }
    m.chs = [ch]
    m.top = { artBase: "http://server", visible: false }
    m.airTimer = { control: "" }
    m.wholeNum = CreateObject("roRegex", "^\d+$", "")
    wantAired(0, ch, p)
    check(m.airTimer.control, "start", "date lookup scheduled")
    onAirTimer()
    check(anyStr(p.airPending), "", "pending is not a date")
    check(m.top.airRequest.num, "2", "request channel")
    wantAired(0, ch, p)
    check(m.airTimer.control, "stop", "no duplicate in-flight request")

    m.top.airReply = { idx: 0, start: 1234, aired: "" }
    onAirReply()
    wantAired(0, ch, p)
    check(m.airTimer.control, "start", "unknown date is retried on later focus")
    onAirTimer()
    m.guide = m.top
    gotGuideAir({ ok: false, data: invalid, ctx: { idx: 0, num: "2", start: 1234 } })
    onAirReply()
    wantAired(0, ch, p)
    check(m.airTimer.control, "start", "failed request can be retried")
    onAirTimer()
    gotGuideAir({ ok: true, data: { aired: "2025-10-22" }, ctx: { idx: 0, num: "2", start: 1234 } })
    onAirReply()
    check(p.aired, "2025-10-22", "date stored on the program")
    wantAired(0, ch, p)
    check(m.airTimer.control, "stop", "known date is not requested again")
end sub

' The guide is hidden during these request lifecycle tests.
sub updateInfo(c as Object)
end sub

sub check(got as String, want as String, what as String)
    if got <> want then
        print "FAIL: "; what; ": got '"; got; "', want '"; want; "'"
        m.failed = true
    end if
end sub
