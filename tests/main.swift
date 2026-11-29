func check(_ c: Bool, _ msg: String) { if !c { print("FAIL:", msg); fatalError() } }

// shelves
check(Policy.allowed(.shown, expanded: false), "shown always visible")
check(!Policy.allowed(.hidden, expanded: false), "hidden off when collapsed")
check(Policy.allowed(.hidden, expanded: true), "hidden on when dot clicked")
check(!Policy.allowed(.always, expanded: true), "always hidden stays off")

// first run: everything found starts on Shown
check(Policy.initialTier == .shown, "first run -> shown")

// new apps start on Shown, own app never managed
let t = Policy.assign(tracked: ["a", "new", "me"], known: ["a": .hidden], exclude: ["me"])
check(t == ["a": .hidden, "new": .shown], "new app -> shown, known kept, self excluded")

// switch list editing keeps everything else
let arr: [Any] = [["bundle": ["_0": "a"]], ["isAllowed": true, "location": ["bundle": ["_0": "a"]]],
                  ["adhocBinary": ["_0": "x"]], ["isAllowed": true],
                  ["bundle": ["_0": "b"]], ["isAllowed": false]]
let r = Tracked.setting(["a": false, "b": false, "zzz": true], in: arr)
check(r.changed == ["a"], "only a changes")
check(Tracked.states(in: r.array).map(\.allowed) == [false, false], "states after write")
check((r.array[1] as! [String: Any])["location"] != nil, "other fields kept")
check((r.array[3] as! [String: Any])["isAllowed"] as? Bool == true, "non-bundle key untouched")
print("all tests passed")
