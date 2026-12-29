# Shell services benchmark

The baseline is commit `1c9bdd27`. Both versions run with synthetic data in
temporary directories. Run from a QuickShell desktop with a session bus,
Python 3 and PyGObject for the legacy worker, and libical for the current build.

```bash
cargo build --manifest-path ambxst-daemon/Cargo.toml --locked --release --bin ambxst-services
baseline=$(mktemp -d)
git archive 1c9bdd27 scripts modules/services | tar -x -C "$baseline"
timeout 120 python3 -B scripts/benchmark-backend.py "$baseline"
```

The script alternates the two versions and reports the median of five runs.
It starts separate test instances without replacing the running shell or
registering another notification server. Test inputs include 100 weekly events,
500 session logs, a 1 KiB partial download and 50 notifications with 4 KiB bodies.
The state and history tests extract the service save functions and wait for
completion after each write. They measure 200 writes after five warm-ups.

## Local measurements

| Operation | Baseline | Rust |
| --- | ---: | ---: |
| Start calendar and load first month | 26.144 ms | 6.887 ms |
| Save event | 0.763 ms | 0.104 ms |
| Read cached month | 1.824 ms | 0.916 ms |
| Start activity tracking | 72.464 ms | 2.017 ms |
| First task event to status | 122.657 ms | 46.463 ms |
| File creation to progress event | 151.326 ms | 101.847 ms |
| File rename to completion event | 21.895 ms | 0.328 ms |
| Save shell state | 1.660 ms | 0.120 ms |
| Update notification history | 1.430 ms | 0.405 ms |
| Combined worker PSS | 31.124 MiB | 6.739 MiB |

The calendar pays the Rust process startup cost. Activity tracking reuses that
process. The baseline launches a second Python interpreter. Agent event batching
changed from 120 to 45 ms and progress batching from 150 to 100 ms. These timings
include those delays and IPC. The rename test runs immediately after the progress
report and includes the previous watcher's event delivery delay.

PSS is proportional set size from Linux `/proc` after the calendar and download
workload. It covers the two old Python workers or the one Rust worker. QuickShell,
the existing daemon and GPU memory are outside this measurement.

## Live desktop check

On the same machine, both revisions were started with a non-fullscreen foreground
window. After a seven-second warm-up, each was sampled once for 18 seconds.
The two Python workers used 27.46 MiB PSS combined and the Rust worker used
7.34 MiB. QuickShell CPU averaged 8.77% and 6.88% of one core respectively.
An earlier unmatched sample showed the opposite CPU trend. Treat the live
CPU numbers as observations only, since animations and foreground activity vary.
