' Run off-device with: node tests/run-dvr.js (requires brs 0.45).
' Favorite teams' games popping up over live TV, and the banner's scoreline (components/MainAlerts.brs).
' The registry, the scene's nodes and playing a game are mocked; the rest is the real code.
sub main()
    _brs_.mockFunction("regRead", fakeRegRead)
    _brs_.mockFunction("regWrite", fakeRegWrite)
    _brs_.mockFunction("homeGame", fakeHomeGame)
    _brs_.mockFunction("numv", looseNumv)
    m.reg = {}
    testBuildsPopups()
    testShowsOnceOverLiveTv()
    testNotWhenWatchingIt()
    testOkWatchesBackDismisses()
    testScoreLine()
    print "PASS: Favorite team alerts"
end sub

function fakeRegRead(key as String, fallback = "" as String) as String
    if m.reg[key] <> invalid then return m.reg[key]
    return fallback
end function

sub fakeRegWrite(key as String, value as String)
    m.reg[key] = value
end sub

sub fakeHomeGame(p as Dynamic)
    m.played = p
end sub

function looseNumv(v as Dynamic)
    if v = invalid then return 0
    if GetInterface(v, "ifString") <> invalid then return Val(v)
    return v
end function

sub check(value as Boolean, label as String)
    if not value then
        print "FAIL: " + label
        fail = invalid
        fail.assertion()
    end if
end sub

sub setupScene()
    m.reg = {}
    m.alerts = []
    m.alertShown = invalid
    m.alertUpTicks = 0
    m.closeAlerts = true
    m.alertCard = { visible: false }
    m.alertKind = { text: "" }
    m.alertTitle = { text: "" }
    m.alertSub = { text: "" }
    m.alertWhen = { text: "" }
    m.alertUpTimer = { control: "" }
    m.menu = { visible: false }
    m.dlg = invalid
    m.mode = "live"
    m.mv = invalid
    m.inStandby = false
    m.extern = invalid
    m.channels = [{ numStr: "5" }, { numStr: "7" }]
    m.playIdx = 0
    m.played = invalid
end sub

' a favorite team's game on channel 7, starting in `inSecs`
function game(id as String, inSecs as Integer, close as Boolean) as Object
    t = nowEpoch()
    return { title: "NBA Basketball", heading: "NBA", start: t + inSecs, stop: t + inSecs + 9000,
        ch: { number: 7, name: "ESPN", label: "ESPN" },
        event: { id: id, name: "Celtics at Knicks", fav: ["Boston Celtics"], score: "54-56", detail: "Q3 4:12", close: close, ot: false,
            teams: [{ name: "Celtics", score: "54" }, { name: "Knicks", score: "56" }] } }
end function

function reply(data as Object) as Object
    return { ok: true, data: data, ctx: {} }
end function

sub testBuildsPopups()
    setupScene()
    m.mode = "guide"        ' nothing pops up yet: only the list
    alertsGot(reply([game("nba:1", 30, true), game("nba:2", 7200, false)]))
    check(m.alerts.Count() = 3, "a pop-up per game, and one for the close game")
    check(m.alerts[0].kind = "Boston Celtics" and m.alerts[0].where = "7 ESPN", "the team and the channel")
    check(m.alerts[1].key = "close:nba:1" and m.alerts[1].title = "Celtics 54 - 56 Knicks", "close game: the score: " + m.alerts[1].title)
    m.closeAlerts = false
    alertsGot(reply([game("nba:1", 30, true)]))
    check(m.alerts.Count() = 1, "close-game pop-ups off in Setup")
    alertsGot({ ok: false, data: invalid, ctx: {} })
    check(m.alerts.Count() = 1, "a failed request keeps the last list")
end sub

sub testShowsOnceOverLiveTv()
    setupScene()
    m.closeAlerts = false
    alertsGot(reply([game("nba:1", 30, false), game("nba:2", 7200, false)]))
    check(m.alertShown <> invalid and m.alertShown.key = "game:nba:1", "the one starting within a minute pops up")
    check(m.alertCard.visible, "the card is up")
    check(Instr(1, m.alertWhen.text, "Starts at") = 1, "when: " + m.alertWhen.text)
    alertHide()
    alertsCheck()
    check(m.alertShown = invalid, "not twice (the one in two hours isn't due)")
    check(Instr(1, m.reg.alerted, "game:nba:1") > 0, "remembered across launches")
    setupScene()
    m.mode = "home"
    alertsGot(reply([game("nba:3", -600, false)]))
    check(m.alertShown = invalid, "not over Home")
end sub

sub testNotWhenWatchingIt()
    setupScene()
    m.playIdx = 1           ' channel 7 is on
    alertsGot(reply([game("nba:4", -60, false)]))
    check(m.alertShown = invalid, "already watching it: no pop-up")
    check(Instr(1, m.reg.alerted, "game:nba:4") > 0, "and it doesn't pop up later either")
end sub

sub testOkWatchesBackDismisses()
    setupScene()
    alertsGot(reply([game("nba:5", 45, false)]))
    check(alertKey("OK"), "OK is taken")
    check(m.played <> invalid and m.played.start <= nowEpoch(), "OK plays the game, as on now")
    check(not m.alertCard.visible, "and the card goes")
    setupScene()
    alertsGot(reply([game("nba:6", 45, false)]))
    check(alertKey("back") and m.alertShown = invalid and m.played = invalid, "Back dismisses it")
    check(not alertKey("up"), "other keys work as usual")
end sub

sub testScoreLine()
    g = { state: "in", detail: "Q3 4:12", teams: [{ abbr: "BOS", score: "54" }, { abbr: "NYK", score: "56" }] }
    check(scoreLine(g) = "BOS 54 - 56 NYK" + dotSep() + "Q3 4:12", "scoreline: " + scoreLine(g))
    g.state = "pre"
    check(scoreLine(g) = "", "no score before it starts")
    check(scoreLine(invalid) = "", "no game: no score")
end sub
