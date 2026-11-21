---
id: MP-007
title: Add optional lossless-video field audio conditioning pass
status: To Do
assignee: []
created_date: '2026-11-21T03:09:00Z'
labels:
  - audio
  - dsp
  - ffmpeg
dependencies: []
priority: medium
type: enhancement
ordinal: 15000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Field recordings (such as Ramblin' & Amblin' walking and train clips) are currently uploaded with raw audio, leaving wind rumble, mic-bump clicks, jitters, and sudden volume spikes untreated. Add an opt-in, lossless-video-copy (-c:v copy) FFmpeg audio conditioning pass on a derived upload copy (leaving the original source untouched) after A/B auditioning the filter chain.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Prototype and A/B audition a lossless-video FFmpeg audio chain (highpass, adeclick, dynamic smoothing/compression, and EBU R128 loudnorm) on a real field recording before wiring it into the pipeline.
- [ ] #2 Run conditioning on a derived upload copy only; preserve the original source file untouched and verify video stream is copied losslessly.
- [ ] #3 Scope activation per target or anomaly detection with explicit opt-in configuration, preserving dehum forensic routing for 60 Hz EMI / clock-drift cases.
- [ ] #4 Add focused service specs and pass bin/mp-lint and full RSpec.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 Test suite passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
