# Pin npm packages by running ./bin/importmap

pin "application"
pin "otel_browser"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin "Chart.bundle", to: "Chart.bundle.js"
pin "chartkick", to: "chartkick.js"
pin_all_from "app/javascript/controllers", under: "controllers"
pin "ahoy.js" # @0.4.5
pin "ahoy", to: "ahoy.js.js" # @0.4.5
