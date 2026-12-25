' ============================================================ channel surfing, tune times, low memory
' Used by MainScene.brs. Nothing here needs anything from TunerBox: it works with every version.

sub tuneInit()
    ' surfing: Up/Down show each channel's banner at once; the stream starts once the presses stop
    m.surfing = false
    m.surfFrom = -1
    m.surfClock = invalid
    m.surfTimer = CreateObject("roSGNode", "Timer")
    m.surfTimer.repeat = false
    m.surfTimer.duration = 0.3
    m.surfTimer.observeField("fire", "surfSettle")
    m.tune = invalid        ' the channel starting now: { num, alt, clock, waited, tries, done, ms }
    m.tunes = []            ' the last 20 that started: { num, alt, ms }
    m.memAt = 0
    ' the channel to start on next launch and Recent channels, not yet saved: { last, lastUrl, lastName, recent }
    m.keep = invalid
    m.keepTimer = CreateObject("roSGNode", "Timer")
    m.keepTimer.repeat = false
    m.keepTimer.duration = 3
    m.keepTimer.observeField("fire", "keepSave")
end sub

' ------------------------------------------------------------ the channel to come back to, and Recent channels
' Saved in one write, once the picture is up (tunePlaying) or 3 s later: writing to storage holds the screen up.
sub rememberChannel(idx as Integer)
    ch = m.channels[idx]
    ' quoted: a bare key would be made lower case, and saved names are case-sensitive
    m.keep = { "last": ch.numStr, "lastUrl": ch.url, "lastName": ch.name, "recent": withRecent(ch.numStr) }
    m.keepTimer.control = "stop"
    m.keepTimer.control = "start"
end sub

sub keepSave()
    if m.keep = invalid then return
    m.keepTimer.control = "stop"
    regWriteAll(m.keep)
    m.keep = invalid
end sub

' channels this Roku tuned to, newest first, comma-separated (Home > Recent channels)
function recentNums() as String
    if m.keep <> invalid then return m.keep.recent
    return regRead("recent", "")
end function

' that list with this channel moved to the front (12 at most)
function withRecent(num as String) as String
    if num = "" then return recentNums()
    out = [num]
    for each n in recentNums().Split(",")
        if n <> "" and n <> num and out.Count() < 12 then out.Push(n)
    end for
    return out.Join(",")
end function

' ------------------------------------------------------------ listings
' The guide view holds the only copy of the listings; these ask it about one channel.
' what's on at `t`, and the show after it: { now, nxt }, each invalid when there's none
function showsAt(idx as Integer, t as Integer) as Object
    r = m.guide.callFunc("showsAt", { idx: idx, t: t })
    if r = invalid then return { now: invalid, nxt: invalid }
    return r
end function

function showNow(idx as Integer) as Dynamic
    return showsAt(idx, nowEpoch()).now
end function

' ------------------------------------------------------------ surfing
sub changeChannel(delta as Integer)
    n = m.channels.Count()
    if n = 0 then return
    if not m.surfing then
        m.surfing = true
        m.surfFrom = m.curIdx
    end if
    m.surfClock = CreateObject("roTimespan")
    m.curIdx = (m.curIdx + delta + n) mod n
    m.retryTimer.control = "stop"       ' the channel being left isn't worth another try
    showBanner()
    m.surfTimer.control = "stop"
    m.surfTimer.control = "start"
end sub

' the surfing is over: the channel it stopped on becomes the current one ("last channel" is the one that was
' being watched, not one passed on the way, and only this one goes into Recent channels). Doesn't tune.
sub surfDone()
    if not m.surfing then return
    m.surfing = false
    m.surfTimer.control = "stop"
    idx = m.curIdx
    m.curIdx = m.surfFrom
    commitChannel(idx)
end sub

' the presses stopped, or another key needs the channel now: tune it
sub surfSettle()
    if not m.surfing then return
    surfDone()
    st = m.video.state
    ' back where it started, and still playing: leave it alone
    if m.extern = invalid and m.playIdx = m.curIdx and (st = "playing" or st = "buffering" or st = "paused") then
        m.surfClock = invalid
        surfBanner()
        return
    end if
    playChannel(m.curIdx)
    surfBanner()
end sub

' the banner still up from the last press: now with the show's picture and the score, left out while surfing
sub surfBanner()
    if m.mode = "live" and m.mv = invalid then m.hud.callFunc("refreshBanner", bannerInfo(m.curIdx))
end sub

' ------------------------------------------------------------ how long channels take to start
' from the key press to the picture, retries and backup feeds included
sub tuneBegin(num as String, alt as Integer)
    t = m.tune
    if t <> invalid and t.num = num and not t.done then
        t.tries = t.tries + 1
        t.alt = alt
    else
        waited = 0
        clock = m.surfClock
        if clock = invalid then
            clock = CreateObject("roTimespan")
        else
            waited = clock.TotalMilliseconds()
        end if
        m.tune = { num: num, alt: alt, clock: clock, waited: waited, tries: 0, done: false, ms: 0 }
    end if
    m.surfClock = invalid
end sub

sub tunePlaying()
    keepSave()
    t = m.tune
    if t = invalid or t.done then return
    t.done = true
    t.ms = t.clock.TotalMilliseconds()
    m.tunes.Push({ num: t.num, alt: t.alt, ms: t.ms })
    if m.tunes.Count() > 20 then m.tunes.Shift()
    print "[TunerBox] tune: channel " + t.num + ", " + tuneFeed(t.alt) + ": " + tuneText(t) + ", 720p " + onOff(isCompat()) + ", stream cache " + bufferSecs().ToStr() + " s"
end sub

function tuneFeed(alt as Integer) as String
    if alt > 0 then return "backup feed " + alt.ToStr()
    return "main feed"
end function

function tuneText(t as Object) as String
    s = "picture in " + t.ms.ToStr() + " ms"
    if t.waited > 0 then s = s + " (" + t.waited.ToStr() + " ms of it waiting for more presses)"
    if t.tries > 0 then s = s + ", " + plural(t.tries, "more attempt")
    return s
end function

' for Stream stats
function tuneLines() as Object
    out = []
    if m.tune <> invalid and m.tune.done then out.Push("This channel: " + tuneText(m.tune))
    n = m.tunes.Count()
    if n > 1 then
        total = 0
        slow = m.tunes[0]
        for each t in m.tunes
            total = total + t.ms
            if t.ms > slow.ms then slow = t
        end for
        out.Push("Last " + n.ToStr() + " tunes: average " + Int(total / n).ToStr() + " ms, slowest " + slow.ms.ToStr() + " ms (channel " + slow.num + ", " + tuneFeed(slow.alt) + ")")
    end if
    return out
end function

' ------------------------------------------------------------ low memory (main.brs passes the Roku's warnings on)
' Lets go of what can be fetched again: hidden screens' pictures and lists, and listings that are over or
' more than 12 hours ahead (the next guide refresh brings those back).
sub onMemLow()
    t = nowEpoch()
    if t - m.memAt < 60 then return
    m.memAt = t
    m.od.callFunc("freeMemory")
    m.home.callFunc("freeMemory")
    if m.sgKeep <> invalid and m.sgKeep.state <> "run" then m.sgKeep = invalid
    if m.mode <> "guide" then
        tFrom = t - 3600
        tTo = t + 12 * 3600
        m.guide.callFunc("trimGuide", { tFrom: tFrom, tTo: tTo })
        m.cuFrom = 0            ' earlier (catch-up) listings are asked for again when they're needed
    end if
    print "[memory] low: freed hidden screens' pictures and lists, mode " + m.mode
end sub
