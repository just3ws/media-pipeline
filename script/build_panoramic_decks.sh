#!/bin/sh
set -eu

for deck in foundations deeper-concepts advanced-modernization; do
  source="docs/panoramic-view-${deck}.md"
  output="docs/panoramic-view-${deck}.pptx"
  awk '/^## Speaker notes$/{exit} {print}' "$source" \
    | sed -E 's/^## Slide [0-9]+: /## /' \
    | pandoc --from=markdown --to=pptx --slide-level=2 --output="$output"
done

ruby script/theme_panoramic_decks.rb \
  docs/panoramic-view-foundations.pptx \
  docs/panoramic-view-deeper-concepts.pptx \
  docs/panoramic-view-advanced-modernization.pptx
