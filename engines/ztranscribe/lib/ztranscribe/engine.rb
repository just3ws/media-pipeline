# frozen_string_literal: true

module Ztranscribe
  class Engine < ::Rails::Engine
    isolate_namespace Ztranscribe

    initializer "ztranscribe.assets" do |app|
      if app.config.respond_to?(:assets) && app.config.assets.respond_to?(:paths)
        app.config.assets.paths << root.join("app/assets/stylesheets")
      end
    end
  end
end
