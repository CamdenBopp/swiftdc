// A protocol of another module for existcomp.swift's `antP`. The module is
// named AAKit so its protocol sorts first in a composition with one of
// ExistComp's: `any Ant & P` keeps Ant's table at +0x20 and P's at +0x28,
// and Ant's descriptor is not in the client image.
public protocol Ant { func ant() -> Int }
