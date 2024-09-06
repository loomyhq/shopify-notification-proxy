import Config

config :logger, level: :info

if config_env() == :test do
  config :logger, level: :warning

  config :notification_proxy,
    port: 0,
    first_poll_delay: :timer.hours(1),
    slack_hook: "https://hooks.slack.com/services/test",
    shopify_shop: "test-shop",
    shopify_api_token: "test-token",
    shopify_secret_key: "test-secret"

  # Route every outgoing request to the stub each test registers with Req.Test.
  config :req, default_options: [plug: {Req.Test, NotificationProxy.HTTP}]
end
