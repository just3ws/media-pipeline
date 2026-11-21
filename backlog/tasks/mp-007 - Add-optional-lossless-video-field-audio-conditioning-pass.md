---
id: MP-007
title: Add optional lossless-video field audio conditioning pass
status: Done
assignee: []
created_date: '2026-11-21T03:09:00Z'
updated_date: '2026-11-21T03:23:00Z'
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
- [x] #1 Prototype and A/B audition a lossless-video FFmpeg audio chain (highpass, adeclick, dynamic smoothing/compression, and EBU R128 loudnorm) on a real field recording before wiring it into the pipeline.
- [x] #2 Run conditioning on a derived upload copy only; preserve the original source file untouched and verify video stream is copied losslessly.
- [x] #3 Scope activation per target or anomaly detection with explicit opt-in configuration, preserving dehum forensic routing for 60 Hz EMI / clock-drift cases.
- [x] #4 Add focused service specs and pass bin/mp-lint and full RSpec.
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [x] #2 Test suite passes with output captured in task notes or commit message
- [x] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-20: A/B/C auditioned on #467 (VID_20261120_064201.mp4): original -21.8 LUFS / -6.3 dBTP / 9.6 LU LRA -> Strategy C (broadcast_level: highpass=85, adeclick, dynaudnorm, loudnorm I=-14 TP=-1.5 LRA=9) -14.8 LUFS / -1.2 dBTP / 4.4 LU LRA. Operator selected Strategy C as default while retaining Strategy B (gentle_smooth) as an alternate preset. Implemented FieldAudioConditioningService and wired into PublishMediaAssetJob before YouTube upload on a derived lossless-video (-c:v copy) copy, leaving original files and identity hashes untouched, scoped to ramblin-amblin by default. Focused specs: 22 passed (field_audio_conditioning_service_spec + publish_media_asset_job_spec).
<!-- SECTION:NOTES:END -->
