// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails";
import "otel_browser";
import ahoy from "ahoy";
import "controllers";
import "Chart.bundle";
import "chartkick";

window.ahoy = ahoy;
ahoy.configure({ trackVisits: false });
window.__otelWrapAhoy?.(ahoy);
