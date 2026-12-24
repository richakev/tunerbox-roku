' Run off-device with: node tests/run-guide-nodes.js (requires brs 0.45).
' The guide's grid reuses its nodes: scrolling and redrawing make no new ones once the rows have been drawn,
' the reused nodes show the right channels and shows, and what a redraw doesn't need is hidden.
sub main()
    _brs_.mockFunction("CreateObject", fakeCreate)
    _brs_.mockFunction("mkLabel", fakeLabel)
    _brs_.mockFunction("thm", function(c as String) as String
        return c
    end function)
    _brs_.mockFunction("plainText", function(s as Dynamic) as String
        return anyStr(s)
    end function)
    _brs_.mockFunction("fmtClock", function(t as Integer) as String
        return t.ToStr()
    end function)
    _brs_.mockFunction("nowEpoch", function() as Integer
        return 5000
    end function)
    _brs_.mockFunction("drawPicker")
    _brs_.mockFunction("applyFocus")
    m.made = 0
    setupGuide(20)
    testScrollMakesNothing()
    testContent()
    testFewerChannels()
    testRecMarks()
    testLayers()
    if m.failed = invalid then
        print "PASS: guide node reuse"
    else
        print "FAILED: guide node reuse"
    end if
end sub

' ---------------------------------------------------------------- fakes
function fakeNode(kind as String) as Object
    m.made = m.made + 1
    return {
        kind: kind
        visible: true
        text: ""
        uri: ""
        height: 0
        kids: []
        appendChild: sub(c as Object)
            m.kids.Push(c)
        end sub
        createChild: function(k as String) as Object
            c = fakeNode(k)
            m.kids.Push(c)
            return c
        end function
        getChildCount: function() as Integer
            return m.kids.Count()
        end function
        removeChildrenIndex: sub(n as Integer, at as Integer)
            m.kids = []
        end sub
    }
end function

function fakeCreate(a as String, kind = "" as String) as Object
    return fakeNode(kind)
end function

function fakeLabel(x, y, w, h, text as String, size, bold as Boolean, color as String) as Object
    l = fakeNode("Label")
    l.translation = [x, y]
    l.width = w
    l.height = h
    l.text = text
    l.color = color
    return l
end function

' ---------------------------------------------------------------- setup
sub setupGuide(nch as Integer)
    m.top = { visible: true }
    m.rowsGroup = fakeNode("Group")
    m.HDR_H = 50
    m.CH_W = 400
    m.WIN = 7200
    m.CH_X = 20
    m.TIME_X = 420
    m.PPM = 12.0
    m.HDR_Y = 400
    m.ROWS_Y = 454
    m.ROW_H = 80
    m.NROWS = 6
    m.genre = ""
    m.favSet = { "3": true }
    m.recMarks = {}
    m.winStart = 3600
    m.rowTop = 0
    m.row = 0
    m.nowLine = invalid
    m.chs = []
    m.view = []
    for i = 0 to nch - 1
        progs = []
        ' every 30 minutes a show, so each row has 4 cells in the 2 hours shown
        for k = 0 to 5
            progs.Push({ start: 3600 + k * 1800, stop: 3600 + (k + 1) * 1800, title: "Show " + i.ToStr() + "-" + k.ToStr(), cat: "", teams: "" })
        end for
        m.chs.Push({ numStr: (i + 1).ToStr(), name: "Ch " + (i + 1).ToStr(), logo: "http://logo/" + (i + 1).ToStr(), programs: progs })
        m.view.Push(i)
    end for
    guideNodesInit()
end sub

' ---------------------------------------------------------------- tests
sub testScrollMakesNothing()
    redraw()
    after = m.made
    check(m.rowPool.Count(), 6, "a node set per row")
    check(m.cellRects.Count(), 24, "4 show boxes a row")
    for top = 1 to 14
        m.rowTop = top
        redraw()
    end for
    check(m.made, after, "scrolling made no new nodes")
    m.winStart = m.winStart + 1800
    redraw()
    check(m.made, after, "moving the hours made no new nodes")
end sub

sub testContent()
    m.winStart = 3600
    m.rowTop = 2
    redraw()
    n = m.rowPool[0]
    check(n.num.text, "3", "first row shows the third channel")
    check(n.chName.text, "Ch 3", "its name")
    check(n.logo.uri, "http://logo/3", "its logo")
    check(n.star.uri, "pkg:/images/star_on.png", "a favorite's star")
    check(m.rowPool[1].star.uri, "pkg:/images/star_off.png", "not a favorite")
    check(n.grp.translation[1], m.ROWS_Y, "row at the top of the grid")
    check(m.rowPool[3].grp.translation[1], m.ROWS_Y + 3 * m.ROW_H, "fourth row lower down")
    check(n.logo.loadHeight, m.ROW_H - 23, "logo decoded at the size shown")
    c = m.rowCells[0][0]
    check(c.lbl.text, "Show 2-0", "first show of that row")
    check(c.lbl.visible, true, "its title shown")
    check(c.rect.color, c.base, "box colour")
    check(m.chanNodes.Count(), 6, "focus can find every row")
end sub

sub testFewerChannels()
    full = m.made
    m.view = [0, 1]
    m.rowTop = 0
    redraw()
    check(m.made, full, "fewer channels made no new nodes")
    check(m.rowPool[1].grp.visible, true, "second row shown")
    check(m.rowPool[2].grp.visible, false, "third row hidden")
    check(m.rowPool[5].grp.visible, false, "last row hidden")
    shownRects = 0
    for each r in m.cellRects
        if r.visible then shownRects = shownRects + 1
    end for
    check(shownRects, 8, "only the 2 rows' boxes shown")
    check(m.nowBar.height, 2 * m.ROW_H, "now line as tall as the rows shown")
    ' and back to all of them
    m.view = []
    for i = 0 to 19
        m.view.Push(i)
    end for
    redraw()
    check(m.rowPool[5].grp.visible, true, "rows shown again")
    shownRects = 0
    for each r in m.cellRects
        if r.visible then shownRects = shownRects + 1
    end for
    check(shownRects, 24, "every box shown again")
end sub

sub testRecMarks()
    m.rowTop = 0
    m.recMarks = { "1": [[3600, 5400, "recording"]], "2": [[5400, 7200, "scheduled"]] }
    redraw()
    check(m.markLbls.Count(), 1, "one REC tag")
    check(m.markLbls[0].visible, true, "REC tag shown")
    check(m.markRects.Count(), 2, "tag box and dot")
    c = m.rowCells[0][0]
    check(c.lbl.translation[0], 420 + 1 + 12 + 72, "title moved past the REC tag")
    m.recMarks = {}
    redraw()
    check(m.markLbls[0].visible, false, "REC tag hidden when the recording is gone")
    check(m.markRects[0].visible, false, "tag box hidden")
    check(m.markRects[1].visible, false, "dot hidden")
    check(m.rowCells[0][0].lbl.translation[0], 420 + 1 + 12, "title back in place")
end sub

sub testLayers()
    kids = m.rowsGroup.kids
    check(kids.Count(), 6, "header, channels, boxes, marks, text and the now line")
    check(kids[2].kids.Count(), m.cellRects.Count(), "boxes in their own layer")
    check(kids[4].kids.Count(), m.cellLbls.Count() + m.markLbls.Count(), "titles above the boxes")
    check(kids[5].kind, "Rectangle", "now line on top")
end sub

sub check(got as Dynamic, want as Dynamic, what as String)
    if got = want then return
    m.failed = true
    print "FAIL: " + what + ": got " + anyStr(got) + ", want " + anyStr(want)
end sub
