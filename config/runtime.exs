import Config

if config_env() != :test do
  log_level = EnvGuard.optional("LOG_LEVEL", {:enum, ["debug", "info", "error"]}, "debug")
  config :logger, level: String.to_existing_atom(log_level)

  config :notification_proxy,
    port: EnvGuard.optional("PORT", :integer, 4000, min: 1, max: 65_535),
    slack_hook: EnvGuard.required("SLACK_HOOK", :string, allow_empty?: false),
    shopify_shop: EnvGuard.required("SHOPIFY_SHOP", :string, allow_empty?: false),
    shopify_api_token: EnvGuard.required("SHOPIFY_API_TOKEN", :string, allow_empty?: false),
    shopify_secret_key: EnvGuard.required("SHOPIFY_SECRET_KEY", :string, allow_empty?: false)
end
