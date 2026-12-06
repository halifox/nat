# Material 3 Expressive in NAT Toolbox

- [Google Material buttons](https://m3.material.io/components/buttons/overview)
- [Google Material motion](https://m3.material.io/styles/motion/overview/how-it-works)
- [Flutter Material component guidance](https://docs.flutter.dev/ui/widgets/material)
- [Flutter community component library](https://pub.dev/packages/material_3_expressive)
- [Community design skill and reference index](https://github.com/abhixv/google-m3-expressive-design-skill/tree/main/skills/m3-expressive)

## Applying the design

- The primary action uses the Expressive button library. Reserve its large size for the diagnostic start action. Secondary and destructive operations keep their own emphasis and semantics.
- Task progress uses the Expressive wavy indicator and a semantic label. Results continue to use explicit text for success, partial completion, and failure.
- The theme uses the device’s dynamic primary seed when available and a violet fallback. Both standard Material and Expressive components use the resulting light or dark color scheme.
- The diagnosis landing emphasizes the primary action with an open heading and a tertiary icon badge. Tool forms and evidence use lower-emphasis neutral surfaces. Panel padding and the badge placement are product decisions.
- Keep the same navigation destinations across window sizes. The desktop rail and compact bottom bar remain standard Material controls with shared tonal roles.
- Preserve selectable read-only diagnostic text and the existing keyboard, focus, and screen-reader behavior. Check both compact and expanded routes after component changes.

## Workspace layout

The compact layout puts the task first and its supporting content immediately below. On expanded windows, diagnosis, STUN, TURN, protocol work, sampling and pairing place the form beside the result or evidence. Report details put the readable summary beside evidence and export. The panes keep their widgets mounted when the window changes size.

The tool directory uses a search field and connected list items grouped by task, with one or two sections per row depending on available width. Its list items retain native focus and pointer feedback. The desktop navigation rail spans the workspace height, while compact windows reserve a bottom navigation bar for the main destinations.
