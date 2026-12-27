' Search panel (mirrors the TunerBox web search): on-screen keyboard on the left (the same keys and look as
' Search On Demand), live results (matching channels, then matching upcoming programs) on the right. While
' nothing is typed, the right side lists the last 5 searches: one press runs it again.
' The scene does the matching (it owns the channel list) and handles watch / record.

sub init()
    themeInit()
    m.KX = 60
    m.KY = 222
    m.KW = 76
    m.KH = 66
    m.KGAP = 10
    m.ROW_X = 690
    m.ROW_Y = 222
    m.ROW_H = 70
    m.ROW_W = 1170
    m.NROWS = 11

    m.countLbl = m.top.findNode("countLbl")
    m.queryLbl = m.top.findNode("queryLbl")
    m.boxBorder = m.top.findNode("boxBorder")
    m.keysGroup = m.top.findNode("keysGroup")
    m.rowsGroup = m.top.findNode("rowsGroup")
    m.msgLbl = m.top.findNode("msgLbl")
    m.footLbl = m.top.findNode("footLbl")
    m.debounce = m.top.findNode("debounce")
    m.debounce.observeField("fire", "onDebounce")
    m.top.findNode("titleLbl").font.size = 52
    m.countLbl.font.size = 27
    m.queryLbl.font.size = 40
    m.msgLbl.font.size = 32
    m.footLbl.font.size = 27

    ' keyboard: { t: text shown, v: value, row, col, span }: the letters as Search On Demand's (kbRows), then
    ' Space / Delete / Clear
    m.keys = []
    rows = kbRows()
    for r = 0 to rows.Count() - 1
        for c = 0 to 6
            ch = Mid(rows[r], c + 1, 1)
            m.keys.Push({ t: ch, v: ch, row: r, col: c, span: 1 })
        end for
    end for
    m.LASTROW = rows.Count()
    m.keys.Push({ t: "Space", v: "space", row: m.LASTROW, col: 0, span: 3 })
    m.keys.Push({ t: "Delete", v: "del", row: m.LASTROW, col: 3, span: 2 })
    m.keys.Push({ t: "Clear", v: "clear", row: m.LASTROW, col: 5, span: 2 })
    m.recent = []
    m.rsel = 0
    m.wantResults = false

    m.q = ""
    m.items = []
    m.focus = "keys"
    m.krow = 0
    m.kcol = 0
    m.sel = 0
    m.top0 = 0
    searchNodesInit()
end sub

' The keys' and rows' nodes are made once and kept: a press repaints only what looks different (the key left and
' the key reached, the row left and the row reached). Making them all again each time was slow on older Rokus.
sub searchNodesInit()
    m.keyNodes = []
    for each k in m.keys
        x = m.KX + k.col * (m.KW + m.KGAP)
        y = m.KY + k.row * (m.KH + m.KGAP)
        w = k.span * m.KW + (k.span - 1) * m.KGAP
        n = { size: 32, look: "" }
        if k.span > 1 then n.size = 28
        n.bg = pvBox(m.keysGroup, x, y, w, m.KH, thm("0x16306AFF"), "")
        n.lbl = mkLabel(x, y, w, m.KH, k.t, n.size, false, thm("0xFFFFFFFF"))
        n.lbl.horizAlign = "center"
        m.keysGroup.appendChild(n.lbl)
        m.keyNodes.Push(n)
    end for

    m.resGroup = m.rowsGroup.createChild("Group")
    m.recGroup = m.rowsGroup.createChild("Group")
    m.resGroup.visible = false
    m.recGroup.visible = false
    m.resNodes = []         ' one per row shown (made as they're needed)
    m.recHead = mkLabel(m.ROW_X, m.ROW_Y, m.ROW_W, 40, "RECENT SEARCHES", 22, true, thm("0xA9BEE8FF"))
    m.recGroup.appendChild(m.recHead)
    m.recNodes = []
    m.openNo = 0            ' goes up when Search opens: everything is painted again (the theme may have changed)
    m.paintNo = 0           ' goes up with new results: the rows are
end sub

' ------------------------------------------------------------ open / close
sub openSearch()
    m.q = ""
    m.items = []
    m.recent = recentSearches("searchRecent")
    m.rsel = 0
    m.wantResults = false
    m.focus = "keys"
    m.krow = 0
    m.kcol = 0
    m.sel = 0
    m.top0 = 0
    m.openNo = m.openNo + 1
    m.top.visible = true
    m.top.setFocus(true)
    render()
end sub

sub closeSearch()
    m.debounce.control = "stop"
    m.top.visible = false
    m.top.setFocus(false)
end sub

sub onResults()
    r = m.top.results
    if r = invalid or r.items = invalid then return
    ' ignore stale results for an older query
    if r.query <> m.q then return
    m.items = r.items
    m.paintNo = m.paintNo + 1
    m.sel = 0
    m.top0 = 0
    ' a recent search picked: straight into its results
    if m.wantResults and m.items.Count() > 0 then m.focus = "results"
    m.wantResults = false
    if m.items.Count() = 0 and m.focus = "results" then m.focus = "keys"
    render()
end sub

' ------------------------------------------------------------ query editing
sub setQuery(q as String)
    m.q = q
    if q.Trim() = "" then
        m.debounce.control = "stop"
        m.items = []
        m.sel = 0
        m.top0 = 0
        m.top.query = ""
    else
        m.debounce.control = "stop"
        m.debounce.control = "start"
    end if
    render()
end sub

sub onDebounce()
    m.top.query = m.q
end sub

sub typeKey(v as String)
    if v = "space" then
        if m.q <> "" and Right(m.q, 1) <> " " then setQuery(m.q + " ")
    else if v = "del" then
        if Len(m.q) > 0 then setQuery(Left(m.q, Len(m.q) - 1))
    else if v = "clear" then
        if m.q <> "" then setQuery("")
    else
        if Len(m.q) < 40 then setQuery(m.q + v)
    end if
end sub

' ------------------------------------------------------------ keyboard navigation
function keyAt(row as Integer, col as Integer) as Integer
    last = -1
    for i = 0 to m.keys.Count() - 1
        k = m.keys[i]
        if k.row = row then
            last = i
            if col >= k.col and col < k.col + k.span then return i
        end if
    end for
    return last
end function

sub keyMove(dr as Integer, dc as Integer)
    ki = keyAt(m.krow, m.kcol)
    k = m.keys[ki]
    if dc > 0 then
        nc = k.col + k.span
        if keyAt(m.krow, nc) = ki or nc > 6 then
            ' off the right edge: into the results (nothing typed: the recent searches)
            if m.items.Count() > 0 then
                m.focus = "results"
                rememberQuery()
                render()
            else if m.q.Trim() = "" and m.recent.Count() > 0 then
                m.focus = "recent"
                render()
            end if
            return
        end if
        m.kcol = m.keys[keyAt(m.krow, nc)].col
    else if dc < 0 then
        if k.col = 0 then return
        m.kcol = m.keys[keyAt(m.krow, k.col - 1)].col
    else
        nr = m.krow + dr
        if nr < 0 or nr > m.LASTROW then return
        m.krow = nr
        m.kcol = m.keys[keyAt(nr, m.kcol)].col
    end if
    render()
end sub

sub moveSel(delta as Integer)
    if m.items.Count() = 0 then return
    n = m.sel + delta
    if n < 0 then n = 0
    if n > m.items.Count() - 1 then n = m.items.Count() - 1
    if n = m.sel then return
    m.sel = n
    render()
end sub

' ------------------------------------------------------------ drawing
sub render()
    if m.q = "" then
        m.queryLbl.text = "A channel, show, movie or team"
        m.queryLbl.color = thm("0xA9BEE8FF")
    else
        m.queryLbl.text = m.q + "_"
        m.queryLbl.color = thm("0xFFFFFFFF")
    end if
    if m.focus = "keys" then
        m.boxBorder.blendColor = thm("0xFFC845FF")
    else
        m.boxBorder.blendColor = thm("0x4F86E8FF")
    end if
    drawKeys()
    drawRows()
    if m.focus = "results" then
        m.footLbl.text = "OK  Watch / Record / Open      Left  Keyboard      Rew/FF  Page      Back  Keyboard"
    else if m.focus = "recent" then
        m.footLbl.text = "OK  Search again      Up/Down  Recent searches      Left  Keyboard      Back  Keyboard"
    else if m.q.Trim() = "" and m.recent.Count() > 0 then
        m.footLbl.text = "OK  Type      Right  Recent searches      Replay  Delete      Back  Close"
    else
        m.footLbl.text = "OK  Type      Right  Results      Replay  Delete      Play  Results      Back  Close"
    end if
end sub

sub drawKeys()
    cur = keyAt(m.krow, m.kcol)
    for i = 0 to m.keyNodes.Count() - 1
        n = m.keyNodes[i]
        sel = (i = cur and m.focus = "keys")
        look = lookOf(i, sel)
        if n.look <> look then
            n.look = look
            if sel then
                n.bg.blendColor = thm("0xFFC845FF")
                n.lbl.color = thm("0x111111FF")
            else
                n.bg.blendColor = thm("0x16306AFF")
                n.lbl.color = thm("0xFFFFFFFF")
            end if
            setBold(n.lbl, sel, n.size)
        end if
    end for
end sub

' what a node set shows: the same as last time means there's nothing to repaint
function lookOf(i as Integer, sel as Boolean) as String
    s = m.openNo.ToStr() + ":" + i.ToStr()
    if sel then s = s + ":sel"
    return s
end function

sub setBold(lbl as Object, bold as Boolean, size as Integer)
    if bold then lbl.font = "font:MediumBoldSystemFont" else lbl.font = "font:MediumSystemFont"
    lbl.font.size = size
end sub

function whenText(t as Integer) as String
    if t <= nowEpoch() then return "Now"
    if fmtDay(t) = fmtDay(nowEpoch()) then return fmtClock(t)
    return Left(localDT(t).GetWeekday(), 3) + " " + fmtClock(t)
end function

sub drawRows()
    n = m.items.Count()
    blank = (m.q.Trim() = "")
    m.resGroup.visible = (n > 0 and not blank)
    m.recGroup.visible = (blank and m.recent.Count() > 0)
    if blank then
        m.countLbl.text = ""
        if m.recent.Count() = 0 then
            m.msgLbl.text = "Type a channel name, show title or movie"
        else
            m.msgLbl.text = ""
            drawRecent()
        end if
        return
    end if
    if n = 0 then
        m.countLbl.text = ""
        if m.top.query = m.q then
            m.msgLbl.text = "No matches for " + Chr(34) + m.q.Trim() + Chr(34)
        else
            m.msgLbl.text = "Searching..."
        end if
        return
    end if
    m.msgLbl.text = ""
    if n = 1 then
        m.countLbl.text = "1 result"
    else
        m.countLbl.text = n.ToStr() + " results"
    end if

    if m.sel > n - 1 then m.sel = n - 1
    if m.sel < 0 then m.sel = 0
    if m.sel < m.top0 then m.top0 = m.sel
    if m.sel >= m.top0 + m.NROWS then m.top0 = m.sel - m.NROWS + 1

    for r = 0 to m.NROWS - 1
        i = m.top0 + r
        if i < n then
            sel = (i = m.sel and m.focus = "results")
            row = resRow(r)
            row.grp.visible = true
            look = lookOf(i, sel) + ":" + m.paintNo.ToStr()
            if row.look <> look then
                row.look = look
                drawRow(row, m.items[i], sel)
            end if
        else if r < m.resNodes.Count() then
            m.resNodes[r].grp.visible = false
        end if
    end for
end sub

' nothing typed yet: the last searches, as Search On Demand lists them
sub drawRecent()
    m.recHead.color = thm("0xA9BEE8FF")
    for i = 0 to m.recent.Count() - 1
        if i >= m.recNodes.Count() then
            y = m.ROW_Y + 54 + i * 76
            nd = { look: "" }
            nd.bg = pvBox(m.recGroup, m.ROW_X, y, m.ROW_W, 66, thm("0x16306AFF"), "")
            nd.lbl = mkLabel(m.ROW_X + 24, y, m.ROW_W - 48, 66, "", 30, false, thm("0xFFFFFFFF"))
            m.recGroup.appendChild(nd.lbl)
            m.recNodes.Push(nd)
        end if
        n = m.recNodes[i]
        sel = (m.focus = "recent" and m.rsel = i)
        ' the words too: the list changes when a search is remembered
        look = lookOf(i, sel) + ":" + anyStr(m.recent[i])
        if n.look <> look then
            n.look = look
            if sel then
                n.bg.blendColor = thm("0xFFC845FF")
                n.lbl.color = thm("0x111111FF")
            else
                n.bg.blendColor = thm("0x16306AFF")
                n.lbl.color = thm("0xFFFFFFFF")
            end if
            setBold(n.lbl, sel, 30)
            n.lbl.text = plainText(anyStr(m.recent[i]))
        end if
        n.bg.visible = true
        n.lbl.visible = true
    end for
    for i = m.recent.Count() to m.recNodes.Count() - 1
        m.recNodes[i].bg.visible = false
        m.recNodes[i].lbl.visible = false
    end for
end sub

function sv(v as Dynamic) as String
    if v = invalid then return ""
    t = Type(v)
    if t = "String" or t = "roString" then return v
    return ""
end function

function feedBadge(f as Object) as Object
    if f.status = "ok" then return { t: "LIVE", c: thm("0xE0243CFF") }
    if f.ended = true then return { t: "ENDED", c: thm("0x4A5568FF") }
    if f.slot = true then return { t: "EMPTY", c: thm("0x4A5568FF") }
    if f.status = "dead" then return { t: "OFF AIR", c: thm("0x4A5568FF") }
    if f.kind = "ppv" then return { t: "PPV", c: thm("0x7A3FB5FF") }
    return { t: "EVENT", c: thm("0x3B5B96FF") }
end function

' result row r's nodes (made the first time a row that far down is shown), in a group that sits at the row
function resRow(r as Integer) as Object
    h = m.ROW_H - 6
    while m.resNodes.Count() <= r
        n = { look: "" }
        n.grp = m.resGroup.createChild("Group")
        n.grp.translation = [m.ROW_X, m.ROW_Y + m.resNodes.Count() * m.ROW_H]
        n.bg = pvBox(n.grp, 0, 0, m.ROW_W, h, thm("0xFFC845FF"), "")
        n.badgeBg = pvBox(n.grp, 24, 14, 60, h - 28, thm("0x2F5FC0FF"), "")
        n.badge = mkLabel(24, 16, 60, h - 32, "", 22, false, thm("0xFFFFFFFF"))
        n.badge.horizAlign = "center"
        n.num = mkLabel(0, 0, 130, h, "", 32, true, thm("0xFFC845FF"))
        n.title = mkLabel(0, 0, 0, h, "", 32, false, thm("0xFFFFFFFF"))
        n.subt = mkLabel(0, 0, 0, h, "", 26, false, thm("0xA9BEE8FF"))
        n.right = mkLabel(m.ROW_W - 424, 0, 400, h, "", 26, false, thm("0xAFC8F5FF"))
        n.right.horizAlign = "right"
        for each k in ["badge", "num", "title", "subt", "right"]
            n.grp.appendChild(n[k])
        end for
        m.resNodes.Push(n)
    end while
    return m.resNodes[r]
end function

sub drawRow(row as Object, it as Object, selected as Boolean)
    row.bg.visible = selected
    if selected then
        row.bg.blendColor = thm("0xFFC845FF")
        tc = thm("0x111111FF")
        nc = thm("0x111111FF")
        rc = thm("0x222222FF")
        sc = thm("0x34415FFF")
        bb = thm("0x2052B8FF")
    else
        tc = thm("0xFFFFFFFF")
        nc = thm("0xFFC845FF")
        rc = thm("0xAFC8F5FF")
        sc = thm("0xA9BEE8FF")
        bb = thm("0x2F5FC0FF")
    end if
    ' x inside the row's group
    tx = 24
    rightX = m.ROW_W - 424
    right = sv(it.right)

    if it.k = "ch" then
        badge = "CH"
        bg = bb
    else if it.k = "feed" then
        b = feedBadge(it.f)
        badge = b.t
        bg = b.c
    else if it.k = "vod" then
        badge = it.badge
        bg = thm("0x7A3FB5FF")
        if badge <> "MOVIE" then bg = thm("0x006B6BFF")
    else
        badge = whenText(it.start)
        bg = thm("0x3B4F78FF")
        if badge = "Now" then
            badge = "ON NOW"
            bg = thm("0x1B6B2FFF")
        end if
        right = it.num + " " + sv(it.name)
    end if
    bw = Len(badge) * 13 + 28
    if bw < 60 then bw = 60
    row.badgeBg.width = bw
    row.badgeBg.blendColor = bg
    row.badge.width = bw
    row.badge.color = thm("0xFFFFFFFF")
    row.badge.text = plainText(badge)
    tx = tx + bw + 20

    row.num.visible = (it.k = "ch")
    if it.k = "ch" then
        row.num.translation = [tx, 0]
        row.num.color = nc
        row.num.text = plainText(it.num)
        tx = tx + 140
        title = sv(it.name)
    else
        title = sv(it.title)
    end if
    maxW = rightX - 20 - tx
    if right = "" then maxW = m.ROW_W - 24 - tx
    tl = row.title
    tl.translation = [tx, 0]
    tl.color = tc
    tl.width = 0
    tl.text = plainText(title)
    ' the title's own width, measured once per result
    tw = it.tw
    if tw = invalid then
        tw = tl.boundingRect().width
        if tw <= 0 then tw = Len(title) * 16 else it.tw = tw
    end if
    if tw > maxW then
        tl.width = maxW
        tw = maxW
    end if
    subt = sv(it.sub)
    showSub = false
    if subt <> "" then
        sx = tx + tw + 12
        sw = tx + maxW - sx
        if sw > 60 then
            row.subt.translation = [sx, 0]
            row.subt.width = sw
            row.subt.color = sc
            row.subt.text = plainText(Chr(183) + " " + subt)
            showSub = true
        end if
    end if
    row.subt.visible = showSub
    row.right.visible = (right <> "")
    if right <> "" then
        row.right.color = rc
        row.right.text = plainText(right)
    end if
end sub

' what's typed is remembered for next time once it found something you looked at: going into its results,
' opening one, or closing Search with results showing (not every half-typed word)
sub rememberQuery()
    if m.q.Trim() = "" or m.items.Count() = 0 then return
    addRecentSearch(m.q, "searchRecent")
    m.recent = recentSearches("searchRecent")
end sub

' ------------------------------------------------------------ keys
sub activate()
    if m.sel < 0 or m.sel >= m.items.Count() then return
    it = m.items[m.sel]
    rememberQuery()
    if it.k = "ch" then
        m.top.request = { type: "channel", num: it.num, name: sv(it.name) }
    else if it.k = "feed" then
        m.top.request = { type: "feed", f: it.f }
    else if it.k = "vod" then
        m.top.request = { type: "vod", v: it.v }
    else
        m.top.request = { type: "program", num: it.num, name: sv(it.name), prog: { title: sv(it.title), start: it.start, stop: it.stop } }
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if not m.top.visible then return false

    if Left(key, 4) = "Lit_" then
        c = LCase(Mid(key, 5))
        if c = " " then
            typeKey("space")
        else if Len(c) = 1 then
            typeKey(c)
        end if
        return true
    end if

    if key = "back" then
        if m.focus = "results" or m.focus = "recent" then
            m.focus = "keys"
            render()
        else
            rememberQuery()
            m.top.request = { type: "close" }
        end if
    else if key = "backspace" or key = "replay" then
        typeKey("del")
    else if key = "options" then
        m.top.request = { type: "close" }
    else if m.focus = "keys" then
        if key = "left" then
            keyMove(0, -1)
        else if key = "right" then
            keyMove(0, 1)
        else if key = "up" then
            keyMove(-1, 0)
        else if key = "down" then
            keyMove(1, 0)
        else if key = "OK" then
            typeKey(m.keys[keyAt(m.krow, m.kcol)].v)
        else if key = "play" then
            if m.items.Count() > 0 then
                m.focus = "results"
                rememberQuery()
                render()
            end if
        else
            return false
        end if
    else if m.focus = "recent" then
        if key = "left" then
            m.focus = "keys"
            render()
        else if key = "up" and m.rsel > 0 then
            m.rsel = m.rsel - 1
            render()
        else if key = "down" and m.rsel < m.recent.Count() - 1 then
            m.rsel = m.rsel + 1
            render()
        else if key = "OK" or key = "play" then
            ' run it again: its results come in like typing it, and the highlight goes to them
            m.wantResults = true
            m.focus = "keys"
            setQuery(anyStr(m.recent[m.rsel]))
        end if
    else
        if key = "left" then
            m.focus = "keys"
            render()
        else if key = "up" then
            moveSel(-1)
        else if key = "down" then
            moveSel(1)
        else if key = "rewind" then
            moveSel(0 - m.NROWS)
        else if key = "fastforward" then
            moveSel(m.NROWS)
        else if key = "OK" or key = "play" then
            activate()
        else
            return false
        end if
    end if
    return true
end function
