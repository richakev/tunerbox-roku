' ============================================================ DVR, part of MainScene (as MainMultiview / MainTimeshift)
' - Record (guide R or OK > Record, More > Record this show, Search, Sports): a dialog that says what the DVR has
'   for the show (recording now, set to record, recorded) and what can be done: record it or the series, stop,
'   cancel, resume, play the recording, the series' settings.
' - Series settings: keep the newest N recordings, delete watched ones after N days (TunerBox asks how many that
'   deletes at once, and this asks before doing it), stop recording new episodes.
' - The Recordings screen: HomeView with screen "recs" (rows built there from GET /api/recordings).
' - REC marks in the guide (from GET /api/recordings, which every TunerBox has).
' - "All connections in use": when a live channel won't start, GET /api/busy says whether the playlist's
'   connections are all taken and by what, and offers to watch that instead (as the web TV).
' - Playback errors go to TunerBox's log (POST /api/clientlog), so a Roku's trouble shows up in tunerbox.log.
'
' Compatibility with pasiegel's TunerBox: /api/recordings, /api/rules (GET, DELETE), /api/busy and
' /api/clientlog are in v1.8.0 and later. GET /api/recordings/for-program, POST /api/rules/{id} and
' GET /api/rules/{id}/retention are only in richakev's fork (and pasiegel's testing): without for-program the
' dialog works from /api/recordings + /api/rules (LoadTask "recinfo"); without retention (a rule with no
' keep_last field) the series settings only offer to stop the series.

' ------------------------------------------------------------ calls
sub dvrApi(tag as String, path as String, method as String, body as Dynamic, ctx as Object)
    t = CreateObject("roSGNode", "LoadTask")
    t.mode = "api"
    t.baseUrl = m.base
    t.apiPath = path
    t.apiMethod = method
    if body <> invalid then t.apiBody = FormatJson(body)
    t.apiTag = tag
    t.apiCtx = ctx
    t.observeField("result", "onDvrApi")
    dvrKeep(t)
    t.control = "RUN"
end sub

sub dvrKeep(t as Object)
    m.dvrTasks.Push(t)
    if m.dvrTasks.Count() > 8 then m.dvrTasks.Shift()
end sub

sub onDvrApi(event as Object)
    r = event.getData()
    if r = invalid or r.ctx = invalid then return
    tag = r.tag
    if tag = "act" then
        dvrActDone(r)
    else if tag = "marks" then
        dvrGotMarks(r)
    else if tag = "busy" then
        busyGot(r)
    else if tag = "rules" then
        dvrGotRules(r)
    else if tag = "retprev" then
        dvrGotPreview(r)
    else if tag = "alerts" then
        alertsGot(r)        ' MainAlerts.brs
    else if tag = "bscore" then
        bannerScoreGot(r)   ' the score in the banner (MainScene.brs)
    end if
end sub

' something changed on the DVR: the guide's marks and the Home / Recordings rows
sub dvrChanged()
    dvrMarks()
    if m.mode = "home" then m.home.callFunc("reload")
end sub

' ------------------------------------------------------------ the Record dialog
' the guide's callers (OK > Record, R, the bar's Record)
sub dvrRecord(chIdx as Integer, prog as Dynamic)
    if chIdx < 0 or chIdx >= m.channels.Count() then return
    recordShow(m.channels[chIdx].numStr, prog)
end sub

' p: a show { start, stop, title, and maybe cat / category, subtitle, ep } on channel num
sub recordShow(num as String, p as Dynamic)
    if p = invalid then
        showToast("Nothing to record in this slot")
        return
    end if
    if not m.dvrOn then
        showToast("Recordings are off. Turn them on in TunerBox Setup > Settings > DVR.")
        return
    end if
    startAt = epochOf(p.start)
    stopAt = epochOf(p.stop)
    name = ""
    idx = chIndexByNum(num)
    if idx >= 0 then name = m.channels[idx].name
    m.rdSeq = m.rdSeq + 1
    m.rdReq = { num: num, name: name, p: p, start: startAt, stop: stopAt, title: anyStr(p.title), seq: m.rdSeq, mode: m.mode }
    t = CreateObject("roSGNode", "LoadTask")
    t.mode = "recinfo"
    t.baseUrl = m.base
    t.recNumber = num
    t.recStart = startAt.ToStr()
    t.recStop = stopAt.ToStr()
    t.recTitle = anyStr(p.title)
    t.apiCtx = { seq: m.rdSeq }
    t.observeField("result", "onRecInfo")
    dvrKeep(t)
    t.control = "RUN"
end sub

sub onRecInfo(event as Object)
    r = event.getData()
    req = m.rdReq
    if r = invalid or req = invalid or r.ctx = invalid or r.ctx.seq <> req.seq then return
    if m.mode <> req.mode then return     ' moved on to another screen since
    req.info = invalid
    if r.ok then req.info = r.info
    req.exact = (r.exact = true)
    showRecordDialog(req)
end sub

function isMovie(p as Object) as Boolean
    cat = LCase(anyStr(p.cat) + " " + anyStr(p.category) + " " + anyStr(p.genre))
    return Instr(1, cat, "movie") > 0 or Instr(1, cat, "film") > 0
end function

function fmtSize(b as Float) as String
    if b >= 1000000000.0 then return fmt1(b / 1000000000.0) + " GB"
    mb = Int(b / 1000000.0 + 0.5)
    if mb < 1 then mb = 1
    return mb.ToStr() + " MB"
end function

function fmtMins(secs as Float) as String
    n = Int(secs / 60 + 0.5)
    if n < 0 then n = 0
    if n >= 60 then return (n \ 60).ToStr() + " h " + (n mod 60).ToStr() + " min"
    return n.ToStr() + " min"
end function

function plural(n as Integer, word as String) as String
    if n = 1 then return "1 " + word
    return n.ToStr() + " " + word + "s"
end function

' the lines the dialog shows about a recording and the series rule that covers it (as the web's dvrStatusText)
function dvrStatusLines(rec as Dynamic, rule as Dynamic) as Object
    out = []
    tnow = nowEpoch()
    dot = dotSep()
    if rec <> invalid then
        st = anyStr(rec.status)
        rs = epochOf(rec.rec_start)
        rt = epochOf(rec.rec_stop)
        if rs = 0 then rs = epochOf(rec.start)     ' an older TunerBox's list has no padded times
        if rt = 0 then rt = epochOf(rec.stop)
        err = anyStr(rec.error)
        if st = "recording" then
            ln = "RECORDING NOW"
            if Left(err, 18) = "No connection free" then ln = ln + " (waiting for a connection)"
            out.Push(ln + dot + "until " + fmtClock(rt) + ", " + fmtMins(rt - tnow) + " left")
            more = []
            if numv(rec.size) > 0 then more.Push(fmtSize(numv(rec.size)) + " so far")
            if anyStr(rec.playlist) <> "" then more.Push("from " + anyStr(rec.playlist))
            if more.Count() > 0 then out.Push(more.Join(dot))
            if err <> "" then out.Push(err)
        else if st = "scheduled" then
            ln = "Set to record" + dot + fmtDay(rs) + " " + fmtClock(rs) + dashSep() + fmtClock(rt)
            if anyStr(rec.rec_start) <> "" then ln = ln + " (" + fmtMins(epochOf(rec.start) - rs) + " early, " + fmtMins(rt - epochOf(rec.stop)) + " late)"
            out.Push(ln)
            if anyStr(rec.conflict) <> "" then out.Push("CONFLICT: " + anyStr(rec.conflict))
        else
            ln = "Recorded"
            if st = "cancelled" then ln = ln + " (stopped early)"
            if numv(rec.size) > 0 then ln = ln + dot + fmtSize(numv(rec.size))
            if truthy(rec.watched) then
                ln = ln + dot + "watched"
            else if numv(rec.position) > 60 then
                ln = ln + dot + "stopped at " + fmtDur(numv(rec.position))
            end if
            out.Push(ln)
            if err <> "" then out.Push(err)
        end if
    end if
    if rule <> invalid then out.Push(ruleLine(rule))
    return out
end function

' "Series recording · channel 7 · new episodes only · keeps the newest 5 · deletes watched after 3 days"
function ruleLine(rule as Object) as String
    parts = ["Series recording"]
    if anyStr(rule.number) = "" then parts.Push("any channel") else parts.Push("channel " + anyStr(rule.number))
    if truthy(rule.new_only) then parts.Push("new episodes only")
    keep = Int(numv(rule.keep_last))
    days = Int(numv(rule.watched_days))
    if keep > 0 then parts.Push("keeps the newest " + keep.ToStr())
    if days > 0 then parts.Push("deletes watched after " + plural(days, "day"))
    return parts.Join(dotSep())
end function

sub showRecordDialog(req as Object)
    p = req.p
    rec = invalid
    rule = invalid
    if Type(req.info) = "roAssociativeArray" then
        if Type(req.info.recording) = "roAssociativeArray" then rec = req.info.recording
        if Type(req.info.rule) = "roAssociativeArray" then rule = req.info.rule
    end if
    st = ""
    if rec <> invalid then st = anyStr(rec.status)
    ended = (req.stop > 0 and req.stop <= nowEpoch())
    movie = isMovie(p)
    msg = [fmtDay(req.start) + "  " + fmtClock(req.start) + dashSep() + fmtClock(req.stop), (req.num + " " + req.name).Trim()]
    sb = anyStr(p.subtitle)
    if sb = "" then sb = anyStr(p.ep)
    if sb <> "" then msg.Push(sb)
    msg.Append(dvrStatusLines(rec, rule))

    buttons = []
    actions = []
    if rec <> invalid and (st = "done" or st = "cancelled") and anyStr(rec.file) <> "" then
        at = numv(rec.position)
        if at > 60 and not truthy(rec.watched) then
            buttons.Push("Resume the recording from " + fmtDur(at))
        else
            buttons.Push("Play the recording")
        end if
        actions.Push("play")
    end if
    if ended then
        ' already aired: nothing to record
    else if st = "recording" then
        buttons.Push("Stop recording (keep what's recorded)")
        actions.Push("stoprec")
    else if st = "scheduled" then
        buttons.Push("Cancel this recording")
        actions.Push("cancelrec")
    else if st = "cancelled" then
        ' stopped earlier while it's still on: TunerBox adds the rest to the same file. Only one that has
        ' for-program does; an older one can't record a show again once it was stopped.
        if req.exact then
            buttons.Push("Resume recording (adds to what's recorded)")
            actions.Push("resume")
        end if
    else if st <> "done" then
        if movie then buttons.Push("Record this movie") else buttons.Push("Record this episode")
        actions.Push("rec")
    end if
    if rule <> invalid then
        buttons.Push("Series settings")
        actions.Push("series")
    else if not ended and not movie then
        buttons.Push("Record series (this channel)")
        actions.Push("recser")
        buttons.Push("Record series (new episodes, any channel)")
        actions.Push("recnew")
    end if
    if buttons.Count() = 0 then
        if ended then showToast("This show has ended: there's nothing to record") else showToast("Nothing to record")
        return
    end if
    buttons.Push("Close")
    actions.Push("close")
    req.rec = rec
    req.rule = rule
    m.rdDlg = req
    showDialog("rdlg", "Record: " + req.title, msg, buttons, actions)
end sub

sub recordAction(action as String, req as Object)
    title = req.title
    body = { number: Int(Val(req.num, 10)), start: req.start }
    if action = "play" then
        dvrPlay(req.rec)
    else if action = "rec" or action = "resume" then
        ok = "Recording scheduled: " + title
        if action = "resume" then ok = "Recording resumed: " + title
        dvrApi("act", "/api/recordings", "", body, { kind: "rec", title: title, ok: ok, fail: "Couldn't record " + title })
    else if action = "recser" or action = "recnew" then
        body.series = true
        if action = "recnew" then
            body.new_only = true
            body.any_channel = true
        end if
        dvrApi("act", "/api/recordings", "", body, { kind: "rec", title: title, ok: "Series recording set: " + title, fail: "Couldn't set the series recording" })
    else if action = "stoprec" then
        dvrApi("act", "/api/recordings/" + anyStr(req.rec.id), "DELETE", invalid, { kind: "stop", ok: "Recording stopped: " + title, fail: "Couldn't stop the recording" })
    else if action = "cancelrec" then
        dvrApi("act", "/api/recordings/" + anyStr(req.rec.id), "DELETE", invalid, { kind: "stop", ok: "Recording cancelled: " + title, fail: "Couldn't cancel the recording" })
    else if action = "series" then
        seriesDialog(req.rule)
    end if
end sub

' what a change on the DVR came back with
sub dvrActDone(r as Object)
    c = r.ctx
    if not r.ok then
        msg = c.fail
        if r.detail <> invalid then msg = msg + ": " + r.detail
        showToast(msg)
        return
    end if
    msg = c.ok
    d = r.data
    if c.kind = "rec" and Type(d) = "roAssociativeArray" then
        cl = d.conflicts
        if Type(cl) = "roArray" and cl.Count() > 0 then
            msg = msg + ". "
            if cl.Count() > 1 then msg = msg + cl.Count().ToStr() + " recordings won't get a connection. "
            msg = msg + anyStr(cl[0])
        end if
    else if c.kind = "ret" and Type(d) = "roAssociativeArray" then
        n = Int(numv(d.deleted))
        if n > 0 then msg = msg + " (" + plural(n, "recording") + " deleted)"
    end if
    showToast(msg)
    dvrChanged()
    ' series settings: back to them, with the new values
    if c.kind = "ret" and Type(d) = "roAssociativeArray" and m.dlg = invalid then seriesDialog(d)
end sub

' play a recording from a dialog (over the guide, Search or Sports: those close first)
sub dvrPlay(rec as Dynamic)
    if Type(rec) <> "roAssociativeArray" then return
    at = numv(rec.position)
    if truthy(rec.watched) or at <= 60 then at = 0
    if m.mode = "guide" then closeGuide()
    if m.mode = "search" then closeSearch()
    if m.mode = "sports" then closeSports()
    playRecording(rec, at)
end sub

' ------------------------------------------------------------ series settings
function keepChoices() as Object
    return [0, 1, 2, 3, 5, 10, 20]
end function

function daysChoices() as Object
    return [0, 1, 2, 3, 7, 14, 30]
end function

function keepLabel(n as Integer) as String
    if n <= 0 then return "All recordings"
    return "The newest " + n.ToStr()
end function

function daysLabel(n as Integer) as String
    if n <= 0 then return "Never"
    return "After " + plural(n, "day")
end function

sub seriesDialog(rule as Dynamic)
    if Type(rule) <> "roAssociativeArray" then return
    m.serRule = rule
    keep = Int(numv(rule.keep_last))
    days = Int(numv(rule.watched_days))
    where = "Records on any channel"
    if anyStr(rule.number) <> "" then where = "Records on channel " + anyStr(rule.number)
    if truthy(rule.new_only) then where = where + ", new episodes only"
    msg = [where]
    buttons = []
    actions = []
    if rule.DoesExist("keep_last") then
        if keep > 0 then msg.Push("Keeps the newest " + plural(keep, "recording")) else msg.Push("Keeps every recording")
        if days > 0 then msg.Push("Deletes watched recordings after " + plural(days, "day")) else msg.Push("Watched recordings stay until you delete them")
        buttons.Push("Keep: " + keepLabel(keep))
        actions.Push("keep")
        buttons.Push("Delete watched: " + daysLabel(days))
        actions.Push("days")
    else
        msg.Push("Update TunerBox to choose how many recordings a series keeps.")
    end if
    buttons.Push("Stop recording new episodes")
    actions.Push("delrule")
    buttons.Push("Close")
    actions.Push("close")
    showDialog("rser", anyStr(rule.title), msg, buttons, actions)
end sub

sub seriesAction(action as String, rule as Object)
    if action = "keep" then
        buttons = []
        actions = []
        for each n in keepChoices()
            buttons.Push(keepLabel(n))
            actions.Push("v" + n.ToStr())
        end for
        buttons.Push("Back")
        actions.Push("back")
        m.serField = "keep_last"
        showDialog("rval", "Keep how many recordings of " + anyStr(rule.title) + "?", ["Older ones are deleted, the oldest watched ones first."], buttons, actions)
    else if action = "days" then
        buttons = []
        actions = []
        for each n in daysChoices()
            buttons.Push(daysLabel(n))
            actions.Push("v" + n.ToStr())
        end for
        buttons.Push("Back")
        actions.Push("back")
        m.serField = "watched_days"
        showDialog("rval", "Delete watched recordings of " + anyStr(rule.title) + "?", ["A recording played in the last hour is never deleted."], buttons, actions)
    else if action = "delrule" then
        dvrApi("act", "/api/rules/" + anyStr(rule.id), "DELETE", invalid, { kind: "rule", ok: "Series recording cancelled: " + anyStr(rule.title), fail: "Couldn't cancel the series recording" })
    end if
end sub

' a new value picked: ask TunerBox how many recordings it would delete straight away, and ask before that
sub seriesValue(action as String, rule as Object)
    if action = "back" then
        seriesDialog(rule)
        return
    end if
    if Left(action, 1) <> "v" then return
    n = Int(Val(Mid(action, 2)))
    m.retReq = { rule: rule, field: m.serField, n: n }
    dvrApi("retprev", "/api/rules/" + anyStr(rule.id) + "/retention?" + m.serField + "=" + n.ToStr(), "", invalid, { id: anyStr(rule.id) })
end sub

sub dvrGotPreview(r as Object)
    req = m.retReq
    if req = invalid or anyStr(req.rule.id) <> r.ctx.id then return
    n = 0
    if r.ok and Type(r.data) = "roAssociativeArray" then n = Int(numv(r.data.deleted))
    if n > 0 then
        showDialog("rconf", "Delete " + plural(n, "recording") + "?", ["With this setting, " + plural(n, "recording") + " of " + anyStr(req.rule.title) + " would be deleted now."], ["Delete and save", "Cancel"], ["save", "cancel"])
        return
    end if
    m.retReq = invalid
    seriesSave(req)
end sub

sub seriesSave(req as Object)
    body = {}
    body[req.field] = req.n
    dvrApi("act", "/api/rules/" + anyStr(req.rule.id), "", body, { kind: "ret", ok: "Series settings saved: " + anyStr(req.rule.title), fail: "Couldn't save the series settings" })
end sub

' every series recording (Recordings > Series recordings), or one of them by id (a recording's dialog)
sub dvrSeriesList()
    dvrApi("rules", "/api/rules", "", invalid, { want: "list", id: "" })
end sub

sub dvrSeriesById(id as String)
    dvrApi("rules", "/api/rules", "", invalid, { want: "id", id: id })
end sub

sub dvrGotRules(r as Object)
    if not r.ok or Type(r.data) <> "roArray" then
        showToast("Couldn't load the series recordings")
        return
    end if
    if r.ctx.want = "id" then
        for each u in r.data
            if Type(u) = "roAssociativeArray" and anyStr(u.id) = r.ctx.id then
                seriesDialog(u)
                return
            end if
        end for
        showToast("That series recording has been cancelled")
        return
    end if
    if r.data.Count() = 0 then
        showToast("No series recordings yet. Press Record on a show and pick Record series.")
        return
    end if
    buttons = []
    actions = []
    m.serList = []
    for each u in r.data
        if Type(u) = "roAssociativeArray" and m.serList.Count() < 30 then
            where = "any channel"
            if anyStr(u.number) <> "" then where = "channel " + anyStr(u.number)
            buttons.Push(anyStr(u.title) + " (" + where + ")")
            actions.Push("s" + m.serList.Count().ToStr())
            m.serList.Push(u)
        end if
    end for
    buttons.Push("Close")
    actions.Push("close")
    showDialog("rlist", "Series recordings", ["Pick one to change how many recordings it keeps, or to stop it."], buttons, actions)
end sub

' the dialog buttons of everything above (from onDlgButton); true when the kind was one of these
function dvrDialog(kind as String, action as String) as Boolean
    if kind = "rdlg" then
        req = m.rdDlg
        m.rdDlg = invalid
        if req <> invalid and action <> "close" then recordAction(action, req)
    else if kind = "rser" then
        if m.serRule <> invalid and action <> "close" then seriesAction(action, m.serRule)
    else if kind = "rval" then
        if m.serRule <> invalid then seriesValue(action, m.serRule)
    else if kind = "rconf" then
        req = m.retReq
        m.retReq = invalid
        if req <> invalid and action = "save" then seriesSave(req)
    else if kind = "rlist" then
        lst = m.serList
        m.serList = []
        if lst <> invalid and Left(action, 1) = "s" then
            i = Int(Val(Mid(action, 2)))
            if i >= 0 and i < lst.Count() then seriesDialog(lst[i])
        end if
    else if kind = "busy" then
        busyAction(action)
    else if kind = "rfail" then
        it = m.homeReq
        m.homeReq = invalid
        if it <> invalid and action = "remove" then
            homeApi("hchange", "/api/recordings/" + anyStr(it.id) + "?delete=1", "DELETE", invalid, { ok: "Removed from the list", fail: "Couldn't reach TunerBox" })
        end if
    else
        return false
    end if
    return true
end function

' a recording that didn't record (Recordings > Didn't record)
sub homeFailedDialog(it as Object)
    startAt = epochOf(it.start)
    msg = [anyStr(it.number) + " " + anyStr(it.channel_name), fmtDay(startAt) + "  " + fmtClock(startAt) + dashSep() + fmtClock(epochOf(it.stop))]
    err = anyStr(it.error)
    if err = "" then err = "The recording didn't start."
    msg.Push(err)
    m.homeReq = it
    showDialog("rfail", anyStr(it.title), msg, ["Remove from the list", "Close"], ["remove", "close"])
end sub

' ------------------------------------------------------------ the Recordings screen (HomeView, screen "recs")
sub openRecordings()
    if not m.dvrOn then
        showToast("Recordings are off. Turn them on in TunerBox Setup > Settings > DVR.")
        return
    end if
    fromHome = (m.mode = "home" and m.home.screen <> "recs")
    openHomeScreen("recs")
    if m.mode = "home" then m.recsFromHome = fromHome
end sub

' ------------------------------------------------------------ REC marks in the guide
sub dvrMarks()
    if not m.dvrOn then return
    dvrApi("marks", "/api/recordings", "", invalid, {})
end sub

' { "<channel>": [[start, stop, "recording" | "scheduled"], ...] } for the guide
sub dvrGotMarks(r as Object)
    if not r.ok or Type(r.data) <> "roArray" then return
    marks = {}
    for each x in r.data
        if Type(x) = "roAssociativeArray" then
            st = anyStr(x.status)
            if st = "recording" or st = "scheduled" then
                k = anyStr(x.number)
                if marks[k] = invalid then marks[k] = []
                marks[k].Push([epochOf(x.start), epochOf(x.stop), st])
            end if
        end if
    end for
    m.guide.recMarks = marks
end sub

' ------------------------------------------------------------ all connections in use
' what /api/busy should ask about for the live stream that wouldn't start ("" when it isn't TunerBox's)
function busyQuery() as String
    if m.mv <> invalid or m.vod <> invalid or m.rec <> invalid then return ""
    if m.extern <> invalid then
        if anyStr(m.extern.key) <> "" then return "key=" + urlEncode(anyStr(m.extern.key))
        u = anyStr(m.extern.url)
        pre = m.base + "/api/stream/"
        if Left(u, Len(pre)) = pre then
            n = Mid(u, Len(pre) + 1)
            q = Instr(1, n, "?")
            if q > 0 then n = Left(n, q - 1)
            if m.digitsRe.IsMatch(n) then return "number=" + n
        end if
        return ""
    end if
    if m.playIdx < 0 or m.playIdx >= m.channels.Count() then return ""
    ch = m.channels[m.playIdx]
    if Left(ch.url, Len(m.base)) <> m.base or not m.digitsRe.IsMatch(ch.numStr) then return ""
    return "number=" + ch.numStr
end function

' the stream failed: ask TunerBox once whether it's because every connection is in use (true: wait for that
' answer, which then retries as usual or says what's using them)
function busyAsk() as Boolean
    if m.mode <> "live" then return false
    q = busyQuery()
    if q = "" or q = m.busyFor then return false
    m.busyFor = q
    m.busyWait = q
    path = "/api/busy?" + q + "&client=" + urlEncode(vodClientId())
    if isCompat() then path = path + "&mode=roku720"
    dvrApi("busy", path, "", invalid, { q: q })
    return true
end function

sub busyGot(r as Object)
    q = r.ctx.q
    if m.busyWait <> q then return
    m.busyWait = ""
    if m.surfing = true or busyQuery() <> q or m.video.state = "playing" then return
    full = invalid
    if r.ok and Type(r.data) = "roAssociativeArray" then full = r.data.full
    if Type(full) <> "roArray" or full.Count() = 0 or m.mode <> "live" or m.dlg <> invalid then
        liveFailed()        ' not the connections: retries and backup feeds as usual
        return
    end if
    m.busyFor = ""
    m.tune = invalid
    m.retryTimer.control = "stop"
    m.video.control = "stop"
    showBusy(full)
end sub

sub showBusy(full as Object)
    f = full[0]
    lim = Int(numv(f.limit))
    using = []
    for each x in full
        if Type(x) = "roAssociativeArray" and Type(x.using) = "roArray" then using.Append(x.using)
    end for
    they = "they're all"
    if lim = 1 then they = "it's"
    msg = [anyStr(f.source) + " allows " + plural(lim, "connection") + " at a time, and " + they + " being used."]
    what = []
    buttons = []
    actions = []
    m.busyOpts = []
    for each u in using
        title = anyStr(u.title)
        isRec = false
        names = []
        if Type(u.viewers) = "roArray" then
            for each v in u.viewers
                if Type(v) = "roAssociativeArray" then
                    if anyStr(v.kind) = "dvr" then isRec = true
                    names.Push(anyStr(v.name))
                end if
            end for
        end if
        if isRec then what.Push("recording " + title) else what.Push(title)
        opt = invalid
        if anyStr(u.number) <> "" and chIndexByNum(anyStr(u.number)) >= 0 then
            opt = { num: anyStr(u.number) }
        else if anyStr(u.feed) <> "" then
            opt = { feed: anyStr(u.feed), title: title }
        end if
        if opt <> invalid and buttons.Count() < 5 then
            lbl = "Watch " + title + " instead"
            if names.Count() > 0 then lbl = lbl + " (" + names.Join(", ") + ")"
            buttons.Push(lbl)
            actions.Push("u" + m.busyOpts.Count().ToStr())
            m.busyOpts.Push(opt)
        end if
    end for
    if what.Count() > 0 then msg.Push("In use: " + what.Join(", "))
    msg.Push("Channels that are already on can be watched on this TV too.")
    buttons.Push("OK")
    actions.Push("ok")
    showDialog("busy", "All connections in use", msg, buttons, actions)
end sub

sub busyAction(action as String)
    opts = m.busyOpts
    m.busyOpts = []
    if Left(action, 1) <> "u" or opts = invalid then
        showToast("All connections in use")
        return
    end if
    i = Int(Val(Mid(action, 2)))
    if i < 0 or i >= opts.Count() then return
    o = opts[i]
    if anyStr(o.num) <> "" then
        tuneTo(chIndexByNum(o.num))
    else
        playExternal({ num: "EVENT", name: o.title, title: o.title, url: m.base + "/api/feed/stream?key=" + urlEncode(o.feed), key: o.feed })
        showBanner()
    end if
end sub

' ------------------------------------------------------------ playback errors in TunerBox's log
sub clientLog(msg as String)
    if m.base = "" then return
    t = nowEpoch()
    last = m.logSent[msg]
    if last <> invalid and t - last < 300 then return     ' the same trouble once every 5 minutes
    if m.logSent.Count() > 40 then m.logSent = {}
    m.logSent[msg] = t
    if m.logUa = invalid then
        di = CreateObject("roDeviceInfo")
        os = di.GetOSVersion()
        m.logUa = "Roku " + di.GetModel() + " OS " + anyStr(os.major) + "." + anyStr(os.minor) + " TunerBox TV " + CreateObject("roAppInfo").GetVersion()
    end if
    dvrApi("log", "/api/clientlog", "", { msg: Left(msg, 480), ua: m.logUa }, {})
end sub

' the video player gave up on a stream: what it was and why
sub logVideoError()
    v = m.video
    what = "channel"
    if m.rec <> invalid then
        what = "recording " + anyStr(m.rec.id)
    else if m.vod <> invalid then
        what = "On Demand"
    else if m.mv <> invalid then
        what = "multiview"
    else if m.extern <> invalid then
        what = "stream " + anyStr(m.extern.num) + " " + anyStr(m.extern.name)
    else if m.playIdx >= 0 and m.playIdx < m.channels.Count() then
        what = "channel " + m.channels[m.playIdx].numStr + " " + m.channels[m.playIdx].name
    end if
    msg = "Roku can't play " + what.Trim() + ": " + anyStr(v.errorMsg) + " (code " + anyStr(v.errorCode) + ")"
    if anyStr(v.errorStr) <> "" then msg = msg + " " + anyStr(v.errorStr)
    clientLog(msg)
end sub
