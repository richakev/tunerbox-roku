' Run off-device with: node tests/run-search-nodes.js (requires brs 0.45).
' Search keeps its key and row nodes: a press makes no new ones and repaints only what looks different. Also the
' theme name each screen keeps (source/utils.brs themeRead).
sub main()
    testTheme()
    _brs_.mockFunction("mkLabel", function(x, y, w, h, text as String, size, bold as Boolean, color as String) as Object
        l = fakeNode("Label")
        l.translation = [x, y]
        l.width = w
        l.text = text
        l.color = color
        return l
    end function)
    _brs_.mockFunction("pvBox", function(g as Object, x as Integer, y as Integer, w as Integer, h as Integer, fill as String, edge as String) as Object
        p = fakeNode("Poster")
        p.width = w
        p.blendColor = fill
        g.appendChild(p)
        return p
    end function)
    _brs_.mockFunction("thm", function(c as String) as String
        return c
    end function)
    _brs_.mockFunction("plainText", function(s as Dynamic) as String
        return anyStr(s)
    end function)
    _brs_.mockFunction("recentSearches", function(list = "" as String) as Object
        return ["news", "nba"]
    end function)
    _brs_.mockFunction("addRecentSearch", sub(q as String, list = "" as String)
    end sub)
    ' each repaint sets the font once
    _brs_.mockFunction("setBold", sub(lbl as Object, bold as Boolean, size as Integer)
        m.painted = m.painted + 1
        lbl.bold = bold
    end sub)
    m.made = 0
    m.painted = 0
    m.top = fakeNode("SearchView")
    m.top.query = ""
    m.top.setFocus = sub(on as Boolean)
    end sub
    m.top.findNode = function(id as String) as Object
        n = fakeNode(id)
        n.font = { size: 0 }
        n.observeField = sub(a as String, b as String)
        end sub
        return n
    end function
    init()
    testKeys()
    testRecent()
    testResults()
    if m.failed = invalid then
        print "PASS: search node reuse"
    else
        print "FAILED: search node reuse"
    end if
end sub

function fakeNode(kind as String) as Object
    m.made = m.made + 1
    return {
        kind: kind
        visible: true
        text: ""
        width: 0
        kids: []
        appendChild: sub(c as Object)
            m.kids.Push(c)
        end sub
        createChild: function(k as String) as Object
            c = fakeNode(k)
            m.kids.Push(c)
            return c
        end function
        boundingRect: function() as Object
            return { width: Len(m.text) * 10 }
        end function
        hasField: function(f as String) as Boolean
            return false
        end function
        getChildCount: function() as Integer
            return 0
        end function
        subtype: function() as String
            return "Group"
        end function
        blendColor: "0xFFFFFFFF"
    }
end function

sub testTheme()
    m.global = {
        theme: "retro"
        watching: ""
        hasField: function(f as String) as Boolean
            return true
        end function
        observeFieldScoped: sub(f as String, handler as String)
            m.watching = f + ">" + handler
        end sub
    }
    check(themeName(), "retro", "no copy kept: asks the global node")
    themeRead()
    m.global.theme = "classic"
    check(themeName(), "retro", "kept, not asked for each time")
    themeRead()
    check(themeName(), "classic", "changed theme read again")
    themeInit()
    check(m.global.watching, "theme>themeRead", "watches for a change, Classic Blue too")
end sub

function litKeys() as String
    out = ""
    for i = 0 to m.keyNodes.Count() - 1
        if m.keyNodes[i].lbl.bold = true then out = out + m.keys[i].t
    end for
    return out
end function

sub testKeys()
    openSearch()
    made = m.made
    check(litKeys(), "a", "opens on the first key")
    m.painted = 0
    onKeyEvent("right", true)
    check(litKeys(), "b", "one key right")
    check(m.painted, 2, "only two keys repainted")
    onKeyEvent("down", true)
    check(litKeys(), "i", "one key down")
    check(m.made, made, "no new nodes")
end sub

sub testRecent()
    check(m.recGroup.visible, true, "recent searches listed")
    check(m.resGroup.visible, false, "no results yet")
    m.focus = "recent"
    render()
    check(litKeys(), "", "no key lit while in the list")
    check(m.recNodes[0].lbl.bold, true, "first recent search lit")
    made = m.made
    onKeyEvent("down", true)
    check(m.recNodes[0].lbl.bold, false, "left the first")
    check(m.recNodes[1].lbl.bold, true, "on the second")
    check(m.recNodes[1].lbl.text, "nba", "its words")
    check(m.made, made, "no new nodes")
    m.focus = "keys"
end sub

sub answer(q as String, n as Integer)
    items = [{ k: "ch", num: "5", name: "Sports 5", title: "", sub: "", right: "HD", start: 0, stop: 0 }]
    for i = 1 to n - 1
        items.Push({ k: "vod", badge: "MOVIE", title: q + " " + i.ToStr(), sub: "2020", right: "" })
    end for
    m.top.query = q
    m.top.results = { query: q, items: items }
    onResults()
end sub

function litRow() as Integer
    at = -1
    for r = 0 to m.resNodes.Count() - 1
        if m.resNodes[r].bg.visible then at = r
    end for
    return at
end function

sub testResults()
    setQuery("film")
    check(m.recGroup.visible, false, "recent searches put away")
    m.painted = 0
    answer("film", 30)
    check(m.painted, 0, "results don't repaint the keys")
    check(m.resNodes.Count(), 11, "a node set per row")
    check(litRow(), -1, "no row lit yet")
    first = m.resNodes[0]
    check(first.badge.text + " " + first.num.text + " " + first.title.text + " " + first.right.text, "CH 5 Sports 5 HD", "a channel's row")
    check(m.resNodes[1].num.visible, false, "a film has no number")
    check(m.resNodes[1].right.visible, false, "nor anything on the right")
    check(m.resNodes[1].subt.text, Chr(183) + " 2020", "its year")
    made = m.made
    onKeyEvent("play", true)
    check(litRow(), 0, "first row lit")
    ' marked: a repaint would put the text back
    for each n in m.resNodes
        n.title.text = "same"
    end for
    onKeyEvent("down", true)
    check(litRow(), 1, "second row lit")
    check(m.resNodes[0].title.text, "Sports 5", "the row left is repainted")
    check(m.resNodes[1].title.text, "film 1", "and the one reached")
    check(m.resNodes[2].title.text, "same", "not the others")
    onKeyEvent("fastforward", true)
    check(m.resNodes[10].title.text, "film 12", "a page on")
    check(m.resNodes[0].num.visible, false, "the channel's number gone from the row reused")
    check(litRow(), 10, "last row lit")
    check(m.made, made, "scrolling made no new nodes")
    answer("film", 3)
    check(m.resNodes[2].grp.visible, true, "third row shown")
    check(m.resNodes[3].grp.visible, false, "rows past the end hidden")
    check(m.resNodes[0].title.text, "Sports 5", "new results painted")
    setQuery("")
    check(m.resGroup.visible, false, "cleared: results put away")
    check(m.recGroup.visible, true, "and the recent searches back")
end sub

sub check(got as Dynamic, want as Dynamic, what as String)
    if got = want then return
    m.failed = true
    print "FAIL: " + what + ": got " + anyStr(got) + ", want " + anyStr(want)
end sub
