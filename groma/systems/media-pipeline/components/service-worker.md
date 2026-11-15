---
type: C4 Component
title: Unconfigured PWA Service Worker
status: stable
groma:
  id: service-worker
  parent: media-pipeline
  code:
    - scanner: javascript
      file: app/views/pwa/service-worker.js
description: PWA service-worker template with only commented push-notification examples.
---

This checked-in service-worker template contains commented example handlers for web push and notification clicks. It does not currently register a push handler or deliver notifications, so the repository should not describe Web Push as an active capability.
