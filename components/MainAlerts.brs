' ============================================================ favorite teams' games, part of MainScene
' As the web TV (35-reminders.js): a favorite team's game (Setup > Settings > Sports > favorite teams) pops up
' over live TV a minute before it starts, or when it's already on, without anyone setting a reminder. One
' turning close late on, or going to overtime, pops up again (unless Setup turned that off). OK watches it, as
' picking the game on Home does (its channel, else the best event feed); Back dismisses it. Each pops up
' once per Roku (remembered across launches), and not when it's already what's on.
'
' GET /api/sports/alerts is in every pasiegel TunerBox from v1.8.0: the Sports screen's rows for those
' games ([] with no favorite teams). The close-game setting (sports_close_alerts) is from v1.10.0; an older
' TunerBox doesn't say, and those pop-ups stay on.

' from applySettings (launch, and each time the settings are read again): the first look straight away
sub alertsStart()
    if m.alertTimer.control = "start" then return
    m.alertTicks = 0
    m.alertTimer.control = "start"
    alertsLoad()
end sub

sub onAlertTimer()
    m.alertTicks = m.alertTicks + 1
    ' TunerBox works them out again every two minutes at most: no point asking more often
    if m.alertTicks mod 2 = 0 then alertsLoad() else alertsCheck()
end sub

sub alertsLoad()
    if m.base = "" then return
    dvrApi("alerts", "/api/sports/alerts", "", invalid, {})
end sub

' the games as pop-ups: { key, p (the Sports row), kind, title, sub, where, whenText, start, stop }
sub alertsGot(r as Object)
    if not r.ok or Type(r.data) <> "roArray" then return     ' keep the last ones
    t = nowEpoch()
    out = []
    for each p in r.data
        e = invalid
        if Type(p) = "roAssociativeArray" then e = p.event
        if Type(e) = "roAssociativeArray" then
            out.Push(gameAlert(p, e))
            if m.closeAlerts and (truthy(e.close) or truthy(e.ot)) then out.Push(closeAlert(p, e, t))
        end if
    end for
    m.alerts = out
    alertsCheck()
end sub

function gameAlert(p as Object, e as Object) as Object
    fav = []
    if Type(e.fav) = "roArray" then
        for each f in e.fav
            fav.Push(anyStr(f))
        end for
    end if
    kind = "Your team"
    if fav.Count() > 0 then kind = fav.Join(" & ")
    subt = []
    for each x in [anyStr(p.heading), anyStr(e.score), anyStr(e.detail)]
        if x <> "" then subt.Push(x)
    end for
    title = anyStr(e.name)
    if title = "" then title = anyStr(p.title)
    return { key: "game:" + anyStr(e.id), p: p, kind: kind, title: title, subt: subt.Join(dotSep()), where: alertWhere(p), whenText: "", start: epochOf(p.start), stop: epochOf(p.stop) }
end function

' "Pittsburgh 56 - 54 Oklahoma", with the clock: once when it turns close, once more for overtime
function closeAlert(p as Object, e as Object, t as Integer) as Object
    a = gameAlert(p, e)
    if truthy(e.ot) then
        a.key = "ot:" + anyStr(e.id)
        a.kind = "Overtime"
    else
        a.key = "close:" + anyStr(e.id)
        a.kind = "Close game"
    end if
    tm = invalid
    if Type(e.teams) = "roArray" then tm = e.teams
    if tm <> invalid and tm.Count() = 2 and Type(tm[0]) = "roAssociativeArray" and Type(tm[1]) = "roAssociativeArray" then
        a.title = anyStr(tm[0].name) + " " + anyStr(tm[0].score) + " - " + anyStr(tm[1].score) + " " + anyStr(tm[1].name)
    end if
    w = []
    for each x in [anyStr(e.detail), anyStr(p.heading)]
        if x <> "" then w.Push(x)
    end for
    a.whenText = w.Join(dotSep())
    a.subt = ""
    if a.start > t then a.start = t
    if a.stop < t + 600 then a.stop = t + 600
    return a
end function

function alertWhere(p as Object) as String
    if Type(p.ch) = "roAssociativeArray" then
        nm = anyStr(p.ch.label)
        if nm = "" then nm = anyStr(p.ch.name)
        return (anyStr(p.ch.number) + " " + nm).Trim()
    end if
    if Type(p.feed) = "roAssociativeArray" then return anyStr(p.feed.name)
    return ""
end function

' the keys already popped up, newest last (kept across launches, the last 100)
function alertSeenList() as Object
    out = []
    for each k in regRead("alerted", "").Split(",")
        if k <> "" then out.Push(k)
    end for
    return out
end function

sub alertMarkSeen(key as String)
    lst = alertSeenList()
    lst.Push(key)
    while lst.Count() > 100
        lst.Shift()
    end while
    regWrite("alerted", lst.Join(","))
end sub

' one that's due, over live TV only (not over the guide, a menu, On Demand, a recording or multiview)
sub alertsCheck()
    if m.alertShown <> invalid or m.mode <> "live" or m.mv <> invalid or m.inStandby or m.dlg <> invalid or m.menu.visible then return
    seen = {}
    for each k in alertSeenList()
        seen[k] = true
    end for
    t = nowEpoch()
    for each a in m.alerts
        if seen[a.key] = invalid and a.start - 60 <= t and t < a.stop then
            alertMarkSeen(a.key)
            seen[a.key] = true
            if not alertWatching(a.p) then
                alertShow(a)
                return
            end if
        end if
    end for
end sub

' already on it: no pop-up
function alertWatching(p as Object) as Boolean
    if m.extern <> invalid then
        return Type(p.feed) = "roAssociativeArray" and anyStr(m.extern.key) <> "" and anyStr(m.extern.key) = anyStr(p.feed.key)
    end if
    if m.playIdx < 0 or m.playIdx >= m.channels.Count() then return false
    return Type(p.ch) = "roAssociativeArray" and anyStr(p.ch.number) = m.channels[m.playIdx].numStr
end function

sub alertShow(a as Object)
    t = nowEpoch()
    w = a.whenText
    if w = "" then
        if a.start > t then
            w = "Starts at " + fmtClock(a.start)
        else if a.start > t - 120 then
            w = "Starting now"
        else
            w = "On now" + dotSep() + "started " + fmtClock(a.start)
        end if
    end if
    if a.where <> "" then w = w + dotSep() + a.where
    m.alertKind.text = plainText(a.kind)
    m.alertTitle.text = plainText(a.title)
    m.alertSub.text = plainText(a.subt)
    m.alertWhen.text = plainText(w)
    m.alertShown = a
    m.alertUpTicks = 0
    m.alertCard.visible = true
    m.alertUpTimer.control = "start"
end sub

sub alertHide()
    m.alertUpTimer.control = "stop"
    m.alertCard.visible = false
    m.alertShown = invalid
end sub

' up for 150 s at most, and only while live TV is on screen; then the next one that's due
sub onAlertUpTimer()
    m.alertUpTicks = m.alertUpTicks + 1
    if m.alertShown = invalid then
        m.alertUpTimer.control = "stop"
    else if m.alertUpTicks >= 150 or m.mode <> "live" or m.mv <> invalid then
        alertHide()
        alertsCheck()
    end if
end sub

' while a card is up: OK watches the game, Back dismisses it; other keys work as usual
function alertKey(key as String) as Boolean
    a = m.alertShown
    if a = invalid then return false
    if key = "OK" then
        alertHide()
        p = {}
        p.Append(a.p)
        t = nowEpoch()
        if epochOf(p.start) > t then p.start = t      ' counts as on now: watch it, don't offer to record it
        homeGame(p)
        return true
    else if key = "back" then
        alertHide()
        alertsCheck()
        return true
    end if
    return false
end function

' ------------------------------------------------------------ a game's scoreline (the live banner, MainScene bannerScoreGot)
' "BOS 54 - 56 NYK · Q3 4:12" ("" before it starts, or when the scoreboard can't say)
function scoreLine(g as Dynamic) as String
    if Type(g) <> "roAssociativeArray" or anyStr(g.state) = "pre" then return ""
    tm = g.teams
    if Type(tm) <> "roArray" or tm.Count() <> 2 or Type(tm[0]) <> "roAssociativeArray" or Type(tm[1]) <> "roAssociativeArray" then return ""
    a = anyStr(tm[0].abbr)
    if a = "" then a = anyStr(tm[0].short)
    b = anyStr(tm[1].abbr)
    if b = "" then b = anyStr(tm[1].short)
    if anyStr(tm[0].score) = "" or anyStr(tm[1].score) = "" then return ""
    out = a + " " + anyStr(tm[0].score) + " - " + anyStr(tm[1].score) + " " + b
    if anyStr(g.detail) <> "" then out = out + dotSep() + anyStr(g.detail)
    return out
end function
