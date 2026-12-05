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
    testAirRequests()
    if m.failed = invalid then
        print "PASS: first aired"
    else
        print "FAILED: first aired"
    end if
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
