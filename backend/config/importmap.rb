# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"

pin "workbench_view"

pin "retro_ui/rails/controllers/tabs_controller", to: "retro_ui/rails/controllers/tabs_controller.js"

# @highlightjs/cdn-assets 11.11.1, es/core.min.js and es/languages/ruby.min.js
pin "highlight-core", preload: false
pin "highlight-ruby", preload: false
