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
- The diagnosis hero uses the primary container and its paired foreground. Tool forms and evidence use lower-emphasis neutral surfaces, which keeps dense data readable. Panel padding and the hero’s shape are product decisions.
- Keep the same navigation destinations across window sizes. The desktop rail and compact bottom bar remain standard Material controls with shared tonal roles.
- Preserve selectable read-only diagnostic text and the existing keyboard, focus, and screen-reader behavior. Check both compact and expanded routes after component changes.
