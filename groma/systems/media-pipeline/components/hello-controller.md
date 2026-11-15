---
type: C4 Component
title: Auto-loaded Hello Sample Controller
status: stable
groma:
  id: hello-controller
  parent: media-pipeline
  code:
    - scanner: javascript
      file: app/javascript/controllers/hello_controller.js
description: Rails-generated demo controller; available to Stimulus but not referenced by current application markup.
---

The Stimulus loader discovers this controller by filename and it writes “Hello World!” into its attached element. Repository search found no current application markup using the hello controller, so it appears to be an unused Rails scaffold rather than a cockpit feature.
