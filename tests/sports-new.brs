' NEW on a Sports & Events row that hasn't started, as TunerBox's web guide tags it (spUpTag)
sub Main()
    m.tagFails = 0
    want(upNew({ kind: "game" }), true, "a game")
    want(upNew({ kind: "live", is_live: 0 }), true, "live sport")
    want(upNew({ kind: "on", is_live: 1 }), true, "is_live")
    want(upNew({ kind: "on", is_new: 1 }), true, "a first run")
    want(upNew({ kind: "on", is_new: 0 }), false, "not new")
    want(upNew({ kind: "replay", is_new: 1 }), false, "a re-air")
    want(upNew({ kind: "show", is_new: 1 }), false, "a show")
    want(upNew({ title: "an older server: no kind or is_new" }), false, "older server")
    want(upNew({ kind: "on", is_new: "1" }), true, "is_new as text")
    if m.tagFails > 0 then
        print "FAILED: "; m.tagFails
        stop
    end if
    print "sports NEW: all passed"
end sub

sub want(got as Boolean, expect as Boolean, what as String)
    if got <> expect then
        print "FAIL "; what; ": got "; got
        m.tagFails = m.tagFails + 1
    end if
end sub
