# Panoramic View calibration snapshots

These snapshots separate operational observations from synthetic control
runs. They are point-in-time evidence, not SLO policies or predictions.

## Operational cohort: November 2, 2026

Read-only query at **2026-11-02 19:46 UTC**:

```sh
./bin/mp panoramic calibrate media-publication \
  --flow media-publication.v1 --class operational
```

Sanitized result summary:

| Measure | Result |
|---|---:|
| Operational runs | 1 |
| Operational journeys | 1 |
| Run outcome | 1 running |
| Completed end-to-end path-duration samples | 0 |
| Numeric checkpoint or path SLO targets | None |
| External Alert receiver | Not configured |

The incomplete journey may already contribute checkpoint-level observations,
but one in-progress journey is not a representative completed population from
which to derive reliable operating ranges or percentile-based SLOs. Keep the
control cohort separate from these operational observations.

The CLI's canonical aggregate read returned `unauthorized` for this snapshot,
with zero canonical aggregate rows available. Those zeros mean **unavailable
to this query**, not evidence that no canonical runs or journeys exist. This
snapshot must not be used to claim that the aggregate route or credentials are
healthy.

Re-run the read-only calibration query after more operational journeys finish.
Record the timestamp and summarized cohort state, then evaluate workload
coverage and sample sufficiency before proposing numeric objectives.
