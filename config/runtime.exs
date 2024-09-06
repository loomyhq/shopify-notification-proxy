import Config

if config_env() != :test do
  config :notification_proxy,
    port: String.to_integer(System.get_env("PORT", "4000")),
    slack_hook: System.fetch_env!("SLACK_HOOK"),
    shopify_shop: System.fetch_env!("SHOPIFY_SHOP"),
    shopify_api_token: System.fetch_env!("SHOPIFY_API_TOKEN"),
    shopify_secret_key: System.fetch_env!("SHOPIFY_SECRET_KEY")
end
