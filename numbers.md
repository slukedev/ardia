# perfcore numbers

## Rust core, host benchmark

`cargo test --release -p ardia-mobile bench -- --ignored --nocapture` (crates/ardia-mobile/src/bench_tests.rs).
Apple Silicon host, release build, 20,000 visits over 6,000 URLs, 40 rounds, median (max).

| Measure | Before (24ae8b8602) | After |
| --- | --- | --- |
| First keystroke right after a visit | 11.39 ms (14.10) / 10.71 ms (13.03) | 0.55 ms (1.09) |
| First keystroke 30 ms after a visit | 11.47 ms (21.51) / 11.06 ms (12.14) | 0.20 ms (0.53), 0.23 to 0.25 ms over 3 runs |
| Next keystroke | 0.24 ms (0.32) | 0.23 to 0.28 ms |
| history_summary(400), search stage open | 6.48 ms / 6.31 ms | 2.24 to 2.48 ms |
| history_summary(5000), index rebuild only | 6.89 ms / 6.79 ms | 7.15 to 7.67 ms |

history_summary(5000) now counts every visit (not only the newest 20,000) and is off the typing path: it only runs
for a full index rebuild, which happens in the background. Its remaining cost is the per-row newest-title lookup
(about 2.8 ms of it); a covering index with the title was tried and was slower (9.0 ms).

## clippy pedantic (lib targets)

| Crate | Before | After |
| --- | --- | --- |
| ardia-omnibox | 149 | 0 |
| ardia-mobile | 0 | 0 |
| ardia-mobile-store | 0 | 0 |
| ardia-content-rules (path dep, out of scope) | 32 | 32 |
| ardia-sync-merge (path dep, out of scope) | 93 | 93 |
| ardia-mobile-sync (path dep, out of scope) | 100 | 100 |

`cargo clippy -p ardia-mobile -p ardia-mobile-store -p ardia-omnibox --no-deps -- -D warnings -W clippy::pedantic`
passes. Without `--no-deps` it still fails on the three out-of-scope path dependencies.

## App on the simulator (iPhone 17 Pro, iOS 27, Debug, arm64)

Real Rust core (not -ArdiaDemo, whose preview core never touches the Rust index), fresh install per variant on my
own device set, seeded with the same 20,000 synthetic visits over 6,000 URLs plus finishedOnboarding. Pages are
31 local test pages served from 127.0.0.1, opened through ardia://open and then navigated by tapping each page's
link (27 to 28 committed loads per variant). Typing taps the on-screen keyboard: "article" then 7 deletes, 6 times.
CPU from cpu.sh on the pid simctl launch returned; main thread from mainbusy.sh. One run per cell.

| State | Before (origin/iphone/native-uniffi) | After |
| --- | --- | --- |
| Page open, idle (10 s) | 0.1% | 0.0% |
| Navigating, a page load every 1.5 s (30 s) | 5.9% CPU | 6.8% CPU |
| Navigating, main thread (10 s) | 6% busy (301 of 5262) | 7% busy (357 of 5842) |
| Typing in search, a key every 250 ms (20 s) | 13.6% CPU | 17.5% CPU |
| Typing, main thread (8 s) | 14% busy (817 of 5840) | 16% busy (888 of 5870) |

Whole-app CPU on the simulator does not show the core win: the differences are within run-to-run noise for a
single run, and the main-thread samples are SwiftUI bodies in both builds (PageBar while navigating, SearchStage
and SearchRowView while typing), which belong to other PRs. The index rebuild this change removes already ran on
the core's background executor, about 11 ms per page load on the host, so it never showed as main-thread time.
What it bought is in the host benchmark above: the first keystroke after a page load no longer waits on a rebuild.

Screenshots: base-page.png, base-after-nav.png, base-typing.png, after-page.png, after-after-nav.png,
after-typing.png.
