sub main()
    m.failed = false
    testSurf()
    testSurfBack()
    testTimes()
    testParts()
    testTrim()
    testKeep()
    testSurfBanner()
    if not m.failed then print "PASS: tuning"
end sub

sub setup()
    tuneInit()
    m.keepTimer = { control: "" }
    m.saved = {}
    m.writes = 0
    m.mv = invalid
    m.banners = []
    m.surfTimer = { control: "" }
    m.retryTimer = { control: "start" }
    m.video = { state: "playing", control: "", content: invalid, mute: false }
    m.hud = { muted: false, shown: m.banners, callFunc: sub(name as String, info as Object)
        m.shown.Push(name + " " + info.idx.ToStr() + " " + info.surfing.ToStr())
    end sub }
    m.extern = invalid
    m.mode = "live"
    m.alt = 0
    m.altNum = ""
    m.lastIdx = -1
    m.curIdx = 0
    m.playIdx = 0
    m.plays = []
    m.numIdx = invalid
    m.channels = []
    for i = 1 to 60
        m.channels.Push({ numStr: i.ToStr(), name: "Ch " + i.ToStr(), url: "u" + i.ToStr(), programs: invalid })
    end for
end sub

sub testSurf()
    setup()
    for i = 1 to 5
        changeChannel(1)
    end for
    check(m.plays.Count(), 0, "nothing tuned while pressing")
    check(m.curIdx, 5, "banner's channel follows the presses")
    check(m.retryTimer.control, "stop", "old channel's retry stopped")
    surfSettle()
    check(m.plays.Join(","), "5", "one stream for five presses")
    check(recentNums(), "6", "only that channel remembered")
    check(m.lastIdx, 0, "last channel is the one that was on")
    surfSettle()
    check(m.plays.Count(), 1, "settling twice tunes once")
    goLast()
    check(m.curIdx, 0, "last goes back to it")
    changeChannel(-1)
    surfSettle()
    check(m.curIdx, 59, "down from the first wraps to the last")
    ' something else tunes before the presses stopped: the surf is dropped
    changeChannel(1)
    playChannelFeed(7, 0)
    check(m.surfing, false, "another tune ends the surf")
    n = m.plays.Count()
    surfSettle()
    check(m.plays.Count(), n, "and its timer does nothing")
end sub

sub testSurfBack()
    setup()
    changeChannel(1)
    changeChannel(-1)
    surfSettle()
    check(m.plays.Count(), 0, "up then down leaves the stream alone")
    m.video.state = "error"
    changeChannel(1)
    changeChannel(-1)
    surfSettle()
    check(m.plays.Count(), 1, "unless it had failed")
end sub

sub testTimes()
    setup()
    changeChannel(1)
    surfSettle()
    check(m.tune.done, false, "tune under way")
    playChannelFeed(1, 0)
    playChannelFeed(1, 1)
    check(m.tune.tries, 2, "retries belong to the same tune")
    tunePlaying()
    tunePlaying()
    check(m.tunes.Count(), 1, "counted once")
    check(m.tunes[0].alt, 1, "on the feed that worked")
    check(tuneLines().Count(), 1, "one tune: no average yet")
    for i = 2 to 30
        playChannelFeed(i, 0)
        tunePlaying()
    end for
    check(m.tunes.Count(), 20, "the last 20 kept")
    check(tuneLines().Count(), 2, "average line")
end sub

sub testParts()
    setup()
    g = {}
    for i = 1 to 60
        g[i.ToStr()] = [{ start: 100, stop: 200 + i }]
    end for
    sender = { result: invalid }
    m.top = sender
    sendGuide({ ok: true, guide: g, count: 60, full: true })
    fin = m.top.result
    check(fin.more = invalid, true, "last batch isn't marked more")
    check(fin.guide.Count(), 10, "60 channels: 25, 25, 10")
    check(fin.reach, 260, "reach is the whole guide's")
    check(fin.full, true, "full kept")
    ' an exact multiple still ends with channels in the last batch
    for i = 51 to 60
        g.Delete(i.ToStr())
    end for
    sendGuide({ ok: true, guide: g, count: 50, full: true })
    check(m.top.result.guide.Count(), 25, "50 channels: 25, 25")
    sendGuide({ ok: true, guideOnly: true, guide: invalid })
    check(m.top.result.guide = invalid, true, "no saved guide: said so")

    m.guide = { guideData: invalid, guidePart: false, callFunc: sub(name as String)
        m.done = name
    end sub }
    m.epgCount = 0
    check(applyGuide({ "1": [{ start: 1, stop: 2 }], "999": [] }, true), 1, "first batch")
    check(m.guide.done = invalid, true, "no redraw yet")
    check(m.epgCount, 0, "not counted yet")
    check(applyGuide({ "2": [{ start: 1, stop: 2 }] }, false), 2, "both batches counted")
    check(m.guide.done, "guideDone", "redrawn at the end")
    check(m.channels[0].programs = invalid, true, "the scene keeps no copy of the listings")
    check(m.guide.guideData["1"].Count(), 1, "the guide view gets them")
    check(applyGuide({ "3": [] }, false), 1, "the next guide counts afresh")
end sub

sub testTrim()
    chs = [{ programs: [{ start: 0, stop: 10 }, { start: 10, stop: 20 }, { start: 20, stop: 30 }, { start: 30, stop: 40 }] }, { programs: invalid }]
    trimListings(chs, 10, 30)
    check(chs[0].programs.Count(), 2, "ended and far shows dropped")
    check(chs[0].programs[0].start, 10, "the rest kept")
end sub

' the channel to come back to is saved once, when the picture is up
sub testKeep()
    setup()
    m.saved["recent"] = "9,2,3"
    playChannelFeed(1, 0)
    commitChannel(1)
    commitChannel(4)
    check(m.writes, 0, "nothing written while tuning")
    check(recentNums(), "5,2,9,3", "Recent channels right at once, both channels in it")
    tunePlaying()
    check(m.writes, 1, "one write once it plays")
    keepSave()
    check(m.writes, 1, "and not again")
    check(m.saved["last"] + " " + m.saved["lastUrl"] + " " + m.saved["lastName"], "5 u5 Ch 5", "what's saved")
    n = 0
    for each k in m.keys
        if k = "lastUrl" or k = "lastName" then n = n + 1
    end for
    check(n, 2, "names keep their capitals")
end sub

' the banner is filled in again (picture, score) when the presses stop
sub testSurfBanner()
    setup()
    changeChannel(1)
    changeChannel(1)
    check(m.banners.Count(), 0, "not while surfing")
    surfSettle()
    check(m.banners.Join(","), "refreshBanner 2 false", "once, for the channel it stopped on")
end sub

' ------------------------------------------------------------ stand-ins for the rest of the scene
sub mvForget()
end sub

sub tsStart(u as String)
    m.plays.Push(m.curIdx.ToStr())
end sub

sub placesSoon()
end sub

sub showBanner()
end sub

sub leaveHome()
end sub

function bannerInfo(idx as Integer) as Object
    return { idx: idx, surfing: m.surfing }
end function

function regRead(key as String, fallback = "" as String) as String
    if m.saved.DoesExist(key) then return m.saved[key]
    return fallback
end function

sub regWriteAll(values as Object)
    m.writes = m.writes + 1
    m.keys = values.Keys()
    m.saved.Append(values)
end sub

sub playChannel(idx as Integer)
    playChannelFeed(idx, 0)
end sub

function streamUrl(ch as Object) as String
    return ch.url
end function

function withAlt(u as String, alt as Integer) as String
    return u
end function

function streamFmt(u as String) as String
    return "ts"
end function

function isCompat() as Boolean
    return false
end function

function onOff(b as Boolean) as String
    return "Off"
end function

function bufferSecs() as Integer
    return 0
end function

function plural(n as Integer, word as String) as String
    return n.ToStr() + " " + word
end function

sub check(got as Dynamic, want as Dynamic, what as String)
    if got = want then return
    m.failed = true
    print "FAIL: " + what + ": got " + anyStr(got) + ", want " + anyStr(want)
end sub

sub Sleep(ms as Integer)
end sub
