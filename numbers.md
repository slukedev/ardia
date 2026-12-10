# perfweb numbers

Simulator: own set, iPhone, Debug builds of origin/iphone/native-uniffi (before) and iphone/polish-perf-web (after), both with the baseline mobile core from apps/baseline/mobile-core. Demo data only. CPU and main-thread samples use the pid from `simctl launch`.

## Memory (footprint, -ArdiaDeck many:40 -ArdiaSurface deck)

| | before | after |
| --- | --- | --- |
| deck settled | 29 MB | 29 MB |
| after 10 scrolls (round 2) | 37 MB | 32 MB |
| after scrolling back | 36 MB | 34 MB |
| after 6 scrolls (round 1) | 29 MB | 29 MB |
| browsing, page loaded | 30 to 31 MB | 31 MB |

The demo deck draws 40 synthetic pages; real web snapshots at full resolution were the C1 cost, and those are now 800 px wide and capped at 48 MB in memory, 64 MB on disk. The demo cannot show that cost at scale.

## Main thread busy (mainbusy.sh)

| | before | after |
| --- | --- | --- |
| Wikipedia page load, round 1 | 8% | 1% |
| Wikipedia page load, round 2, three runs | 1%, 1%, 1% | 1%, 1%, 1% |
| first pager swipe, round 1 (two swipes) | 20%, 21% | 17%, 12% |
| first pager swipe, round 2, three runs | 25%, 19%, 18% | 98% (48 samples, window cut short), 19%, 20% |

Page load: round 1 before showed PageBar body rebuilds from progress ticks; round 2 shows no difference, so treat the gain as likely but not proven. Pager swipe: no measurable change.

## Media (muted looping clip on a local page)

| | before | after |
| --- | --- | --- |
| CPU | 0% | 0.1% |
| main busy | 0% (0 of 4361) | 1% (1 of 4398) |

The demo clip did not make the old 1 Hz redraw show up in the simulator, so this is not a before/after proof of M3.

## Baseline flaws (audits/baseline.md)

See sheet-flaws-before.png and sheet-flaws-after.png: deck 300 ms and 1.8 s after leaving a tab, card open at 120 and 520 ms, swipe held mid-flight, swipe landed at 250 and 1050 ms.

- Deck card of the tab you just left: before a white skeleton card, after the page snapshot.
- Card open placeholder: before a white skeleton, after the page snapshot until the page draws.
- Tab swipe neighbour: before a gray skeleton, after the neighbour's snapshot (demo page drawing).
- Swipe landed at 250 ms: before a blank white page with a favicon, after the snapshot placeholder.
- Tabs button glyph: before a blank card, after a thumbnail of the page.
