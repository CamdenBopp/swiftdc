// Probe 6, main file: script-mode globals are not lazy (Decl.cpp
// isLazilyInitializedGlobal returns !isTopLevelGlobal()): `main` stores
// their initial values and every file reads them directly.
var topCounter = seed(10)
let topName = seed(3) &* 2
topCounter = topCounter &+ helper()
setOpt(Int32(truncatingIfNeeded: topCounter))
print(topCounter, topName, readLazy(), getOpt())
