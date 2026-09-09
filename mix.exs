defmodule NotificationProxy.MixProject do
  use Mix.Project

  def project do
    [
      app: :notification_proxy,
      version: "1.0.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      mod: {NotificationProxy.Application, []},
      extra_applications: [:logger, :crypto]
    ]
  end

  defp deps do
    [
      {:bandit, "~> 1.12"},
      {:env_guard, "~> 2.0"},
      {:plug, "~> 1.20"},
      {:req, "~> 0.7"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:mix_audit, "~> 2.1", only: [:dev, :test], runtime: false}
    ]
  end
end
