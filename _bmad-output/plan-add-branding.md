---
title: Add branding
status: built
route: oneshot
baseline_revision: 73b6044dd6de45e263bdade04056bb99687037f7
review: quick
review_source: pinned
lenses_ran: [quick]
---
<frozen-after-approval>

## Intent
Add branding: refine the slanted-pane icon (light, dark, tinted), show the mark on the home and launch screens, add brand colors. The name stays Collage. No watermark on exports.

</frozen-after-approval>

## Implementation Notes
- `scripts/brand.js` draws every picture, so that all forms stay the same.
- The home screen hides the navigation bar title; the header shows the name. The title stays set for the back button.
- The quick review ran inline, without a subagent.

## Verification
- `openspec validate --all --strict`
- The `ios` workflow: `theBrandIsInTheApp`, and the `home` screenshot checked by eye.

## Review Triage Log
- Contrast of the brand colors on the cards: false. Measured 3.95 to 8.94; icons need 3.
- The hidden navigation bar removes the bar from the editor: false. The setting applies to the home screen only. The screen tests use the editor's back button and will show it.
- App and screen tests have not run on this change: open until the next `ios` run.
