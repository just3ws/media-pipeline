---
type: Groma Project
title: Media Pipeline Architecture
groma:
  profile: architecture
description: Operator-curated media intake and publication system with a Rails runtime and browser cockpit.
---

The Rails application owns asset state, queue execution, editorial gates, and publication workflows. Its runtime map is maintained in docs/architecture/system-map.md, with the detailed asset lifecycle in docs/workflow-map.md. Graphify structurally indexes Ruby classes and calls; review of routes, YAML schedules, process configuration, and external effects is still needed to describe runtime behavior. Groma's selected official scanner covers the browser JavaScript source only. The official Groma scanner language list does not currently include Ruby, so the Groma component map must not imply Rails source coverage. See https://github.com/MrLesk/groma.md#which-languages-does-it-support.
