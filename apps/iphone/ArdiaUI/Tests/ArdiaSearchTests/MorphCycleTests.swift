import Testing
@testable import ArdiaSearch

struct MorphCycleTests {
  @Test func `a close during the open folds from wherever the morph is and lands once`() throws {
    var cycle = MorphCycle()
    cycle.open()
    let closing = cycle.close()
    let landing = try #require(closing)
    #expect(cycle.phase == .closing)
    let second = cycle.close()
    #expect(second == nil)
    let landed = cycle.land(landing)
    #expect(landed)
    #expect(cycle.phase == .anchored)
    let again = cycle.land(landing)
    #expect(!again)
  }

  @Test func `reopening mid-fold cancels the stale hand back`() throws {
    var cycle = MorphCycle()
    cycle.open()
    let closing = cycle.close()
    let first = try #require(closing)
    let reopened = cycle.reopen()
    #expect(reopened)
    let staleLanded = cycle.land(first)
    #expect(!staleLanded)
    #expect(cycle.isOpen)
    let reclosing = cycle.close()
    let second = try #require(reclosing)
    let staleAgain = cycle.land(first)
    #expect(!staleAgain)
    let landed = cycle.land(second)
    #expect(landed)
  }

  @Test func `reopen only answers a fold in flight`() {
    var cycle = MorphCycle()
    let anchored = cycle.reopen()
    #expect(!anchored)
    cycle.open()
    let open = cycle.reopen()
    #expect(!open)
    #expect(cycle.isOpen)
  }

  @Test func `leaving blocks a close, a reopen and a second leave`() throws {
    var cycle = MorphCycle()
    let early = cycle.leave()
    #expect(early == nil)
    cycle.open()
    let leaving = cycle.leave()
    let landing = try #require(leaving)
    let close = cycle.close()
    #expect(close == nil)
    let reopen = cycle.reopen()
    #expect(!reopen)
    let leave = cycle.leave()
    #expect(leave == nil)
    let landed = cycle.land(landing)
    #expect(landed)
  }
}
