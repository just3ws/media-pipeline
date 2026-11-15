# Be sure to restart your server when you modify this file.

# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = "1.0"

# Add additional assets to the asset load path.
# Rails.application.config.assets.paths << Emoji.images_path
if Rails.env.development? || Rails.env.test?
  pghero_assets = File.join(Gem::Specification.find_by_name("pghero").full_gem_path, "app/assets/images")
  Rails.application.config.assets.paths << pghero_assets unless Rails.application.config.assets.paths.include?(pghero_assets)
end
