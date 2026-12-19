# RetroUI Rails integration

The Rails application uses the actual `retroui-rails` ViewComponents, pinned in
the Gemfile and lockfile. The Tailwind build and watch tasks generate
`generated.css` from the installed gem's theme and scan its component directory
for utility classes. There is no vendored widget implementation or independent
palette.

Project-specific layout and graph geometry remain in application.css.
The workbench's dynamic editor clones inert HTML templates rendered by
RetroUI components; JavaScript only supplies values and behavior.

To refresh the styles after updating the gem, run `bin/rails tailwindcss:build`.
Production asset precompilation performs the same generation automatically.

See backend/vendor/retro_ui/LICENSE and NOTICE.md for attribution.
