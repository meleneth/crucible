# Vendored RetroUI Rails theme subset

Upstream: https://github.com/meleneth/retroui-rails/tree/d9ab51ba6ed8a38333f12e498a2566dc45e860b4

- theme.css is copied unchanged from app/assets/stylesheets/retro_ui/rails/theme.css.
- widgets.css adapts upstream component BASE_CLASSES, variants and button sizes to the host's cw selectors. No independent palette or button/card/control style is maintained in the workbench.
- The host uses Tailwind CSS (already in the Rails scaffold). No ViewComponent gem, JavaScript dependency or CDN is required for this theme-only integration. Interactive behavior remains Rails/Hotwire and the existing workbench JavaScript. This is a pinned vendored subset, not a live dependency on the upstream ViewComponent engine.
- The graph renderer's application-specific shape and layout CSS uses the same palette tokens. Update the pinned files when upgrading RetroUI Rails.

See backend/vendor/retro_ui/LICENSE and NOTICE.md for attribution.
