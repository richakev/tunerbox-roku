' Run off-device with: node tests/run-home-loading.js (requires brs 0.45).
' Mock only SceneGraph drawing and task creation; exercise the real loading/merge/selection code.
sub main()
    _brs_.mockFunction("render")
    _brs_.mockFunction("drawRows")
    _brs_.mockFunction("drawInfo")
    _brs_.mockFunction("CreateObject", fakeTask)
    testProgressive()
    testCompatibility()
    testRefreshFailure()
    testStaleResults()
    testSelection()
    testScores()
    testTileReuse()
    print "PASS: Home progressive loading"
end sub

sub setupHome()
    m.top = { baseUrl: "http://server", recent: "7,8", visible: true, vodOn: true }
    m.homeBaseUrl = m.top.baseUrl
    m.homeData = invalid
    m.state = "loading"
    m.sportsPending = false
    m.seq = 0
    m.navSeq = 0
    m.tasks = []
    m.NAV = [{ t: "nav", id: "tv" }, { t: "nav", id: "guide" }]
    m.rows = buildRows(invalid)
    m.r = 0
    m.cols = {}
    m.left = {}
    m.top0 = 0
end sub

function fakeTask(kind as String, name as String) as Object
    return { observeField: sub(field as String, callback as String)
    end sub }
end function

function response(data as Dynamic, ctx as Object, ok = true as Boolean) as Object
    return {
        value: { ok: ok, data: data, ctx: ctx }
        getData: function() as Object
            return m.value
        end function
    }
end function

function fastHome(pending = true as Boolean) as Object
    return {
        sports_pending: pending
        rows: ["fav", "teams", "sports", "recent"]
        favorites: [{ number: "7", now: { title: "Game", start: 100, stop: 200 }, game: invalid }]
        recent: [{ number: "8", now: { title: "Other game", start: 110, stop: 210 }, game: invalid }]
        teams: []
        sports: []
    }
end function

function sportsData(score = "1-0" as String) as Object
    return {
        teams: [{ title: "My team", start: 100, stop: 200 }]
        sports: [{ title: "First game", start: 100, stop: 200 }, { title: "Second game", start: 100, stop: 200 }]
        games_by_channel: { "7": { score: score, detail: "Live" }, "8": { score: "2-0" } }
    }
end function

sub check(value as Boolean, label as String)
    if not value then
        print "FAIL: " + label
        ' A runtime error makes the interpreter/runner exit unsuccessfully.
        fail = invalid
        fail.assertion()
    end if
end sub

sub completeHome()
    load()
    onLoaded(response(fastHome(), m.tasks.Peek().apiCtx))
    onSportsLoaded(response(sportsData(), m.tasks.Peek().apiCtx))
end sub

sub testProgressive()
    setupHome()
    load()
    check(m.tasks.Peek().apiPath = "/api/home?recent=7,8&include_sports=false", "fast request")
    onLoaded(response(fastHome(), m.tasks.Peek().apiCtx))
    check(m.rows.Count() = 3, "non-sports rows visible before sports")
    check(m.rows[1].id = "fav" and m.rows[2].id = "recent", "fast row order")
    check(m.r = 1, "initial selection")
    check(m.tasks.Peek().apiPath = "/api/home/sports", "sports requested only after Home")
    moveTo(2, 0)
    onSportsLoaded(response(sportsData(), m.tasks.Peek().apiCtx))
    check(m.rows.Count() = 5, "sports added")
    check(m.rows[m.r].id = "recent", "sports insertion preserves active row")
    check(m.homeData.favorites[0].game.score = "1-0", "favorites scores merged")
    check(m.homeData.recent[0].game.score = "2-0", "recent scores merged")
end sub

sub testCompatibility()
    setupHome()
    load()
    d = fastHome()
    d.Delete("sports_pending")
    d.teams = sportsData().teams
    d.sports = sportsData().sports
    d.favorites[0].game = { score: "Old server score" }
    onLoaded(response(d, m.tasks.Peek().apiCtx))
    check(m.tasks.Count() = 1, "old server: no unsupported sports request")
    check(m.rows.Count() = 5, "old server: complete rows retained")
    check(m.homeData.favorites[0].game.score = "Old server score", "old server: score retained")
    load()
    onLoaded(response(fastHome(false), m.tasks.Peek().apiCtx))
    check(m.tasks.Count() = 2, "pending false: no sports request")
    check(m.rows.Count() = 3 and m.homeData.favorites[0].game = invalid, "pending false clears prior sports")
end sub

sub testRefreshFailure()
    setupHome()
    completeHome()
    load()
    onLoaded(response(fastHome(), m.tasks.Peek().apiCtx))
    check(m.rows.Count() = 5, "refresh retains sports rows")
    check(m.homeData.favorites[0].game.score = "1-0", "refresh retains same-program scores")
    onSportsLoaded(response(invalid, m.tasks.Peek().apiCtx, false))
    check(m.rows.Count() = 5 and not m.sportsPending, "sports failure keeps visible data")
    check(m.top.request.type = "toast", "sports failure is reported")
    check(m.homeData.recent[0].game.score = "2-0", "sports failure keeps scores")
    load()
    onLoaded(response(fastHome(), m.tasks.Peek().apiCtx))
    onSportsLoaded(response({ teams: [], sports: [] }, m.tasks.Peek().apiCtx))
    check(m.rows.Count() = 5, "malformed sports reply keeps data")
    load()
    onLoaded(response(invalid, m.tasks.Peek().apiCtx, false))
    check(m.rows.Count() = 5 and m.state = "ok", "Home refresh failure keeps data")
    load()
    d = fastHome()
    d.favorites[0].now = { title: "Next show", start: 200, stop: 300 }
    onLoaded(response(d, m.tasks.Peek().apiCtx))
    check(m.homeData.favorites[0].game = invalid, "never retain score on a changed programme")
    check(m.homeData.recent[0].game.score = "2-0", "unchanged programme retains score")
    onSportsLoaded(response({ teams: [], sports: [], games_by_channel: {} }, m.tasks.Peek().apiCtx))
    check(m.rows.Count() = 3 and m.homeData.recent[0].game = invalid, "successful empty sports clears stale data")
    setupHome()
    load()
    onLoaded(response(invalid, m.tasks.Peek().apiCtx, false))
    check(m.state = "error" and m.tasks.Count() = 1, "initial Home failure does not start sports")
    load()
    onLoaded(response(fastHome(), m.tasks.Peek().apiCtx))
    onSportsLoaded(response(invalid, m.tasks.Peek().apiCtx, false))
    check(m.state = "ok" and m.rows.Count() = 3, "initial sports failure keeps fast Home")
end sub

sub testStaleResults()
    setupHome()
    load()
    homeCtx = m.tasks.Peek().apiCtx
    onLoaded(response(fastHome(), homeCtx))
    sportsCtx = m.tasks.Peek().apiCtx
    load()
    currentCtx = m.tasks.Peek().apiCtx
    onSportsLoaded(response(sportsData("STALE"), sportsCtx))
    onLoaded(response(fastHome(false), homeCtx))
    check(m.homeData.sports.Count() = 0, "superseded generation ignored")
    onLoaded(response(invalid, currentCtx, false))
    onSportsLoaded(response(sportsData("STALE"), sportsCtx))
    check(m.homeData.sports.Count() = 0, "old sports cannot resurrect after refresh error")
    load()
    onLoaded(response(fastHome(), m.tasks.Peek().apiCtx))
    sportsCtx = m.tasks.Peek().apiCtx
    m.top.visible = false
    onSportsLoaded(response(sportsData(), sportsCtx))
    check(m.homeData.sports.Count() = 0, "hidden Home ignores sports")
    m.top.visible = true
    m.top.baseUrl = "http://different-server"
    onSportsLoaded(response(sportsData(), sportsCtx))
    check(m.homeData.sports.Count() = 0, "changed server ignores sports")
    load()
    check(m.homeData = invalid and m.rows.Count() = 1, "server change clears old cache")
end sub

sub testSelection()
    setupHome()
    load()
    moveTo(0, 1)
    onLoaded(response(fastHome(), m.tasks.Peek().apiCtx))
    check(m.r = 0 and colOf(m.rows[0]) = 1, "initial response respects navigation while loading")
    onSportsLoaded(response(sportsData(), m.tasks.Peek().apiCtx))
    moveTo(3, 1)
    m.top0 = 2
    m.left.sports = 1
    load()
    d = fastHome()
    d.rows = ["recent", "sports", "teams", "fav"]
    onLoaded(response(d, m.tasks.Peek().apiCtx))
    check(m.rows[m.r].id = "sports" and colOf(m.rows[m.r]) = 1, "refresh preserves sports selection")
    check(m.rows[m.top0].id = "teams" and m.left.sports = 1, "viewport and horizontal offset retained")
    fresh = sportsData()
    fresh.sports = [fresh.sports[1], fresh.sports[0]]
    onSportsLoaded(response(fresh, m.tasks.Peek().apiCtx))
    check(curItem().p.title = "Second game" and colOf(m.rows[m.r]) = 0, "sports reorder preserves selected game")
end sub

' a tile that already shows the same thing isn't drawn again
sub testTileReuse()
    _brs_.mockFunction("tone", function(s as String) as Integer
        return 0
    end function)
    _brs_.mockFunction("thm", function(c as String) as String
        return c
    end function)
    homeColors()
    m.TH = 160
    m.bad = {}
    n = { sig: "" }
    for each f in tileFields()
        n[f] = { visible: false, uri: "", font: { size: 0 } }
    end for
    it = { t: "rec", id: "5", title: "Film", subtitle: "S", art: true, position: 200.0, duration: 1000.0 }
    m.RESUME_MIN = 30
    drawTile(n, it, 0, 0, 200, false, false)
    check(n.title.text = "Film" and n.bar.width = 40, "tile drawn")
    n.title.text = "untouched"
    drawTile(n, it, 0, 0, 200, false, false)
    check(n.title.text = "untouched", "same again: nodes left alone")
    drawTile(n, it, 0, 0, 200, false, true)
    check(n.title.text = "Film" and n.ring.visible, "highlight moved onto it: drawn")
    it.position = 500.0
    drawTile(n, it, 0, 0, 200, false, true)
    check(n.bar.width = 100, "progress moved: drawn")
    m.bad[n.pic.uri] = true
    drawTile(n, it, 0, 0, 200, false, true)
    check(not n.pic.visible, "picture failed: drawn without it")
    n.title.text = "old colours"
    homeColors()
    drawTile(n, it, 0, 0, 200, false, true)
    check(n.title.text = "Film", "colours changed: drawn")
    hideTile(n)
    check(not n.bg.visible, "hidden")
    drawTile(n, it, 0, 0, 200, false, true)
    check(n.bg.visible, "shown again after being hidden")
end sub

sub testScores()
    setupHome()
    completeHome()
    _brs_.resetMockFunction("CreateObject")
    _brs_.mockFunction("pctOf").mockReturnValue(0)
    ' brs enforces return types more strictly than Roku's numeric coercion.
    m.rows[1].items[0].now.start = 100.0
    m.rows[1].items[0].now.stop = 200.0
    v = tileView(m.rows[1].items[0])
    check(Instr(1, v.subt, "1-0") > 0 and Instr(1, v.subt, "Live") > 0, "channel tile displays merged score")
    game = {
        t: "game"
        p: {
            event: { teams: [{ logo: "home-logo.png" }, { logo: "away-logo.png" }] }
            heading: "Football"
            start: 100.0
            stop: 200.0
            is_live: 1.0
        }
    }
    v = tileView(game)
    check(v.logo1 = "home-logo.png" and v.logo2 = "away-logo.png", "sports tile exposes both team logos")
end sub
