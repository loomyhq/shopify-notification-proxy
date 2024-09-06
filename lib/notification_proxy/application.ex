defmodule NotificationProxy.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    port = Application.fetch_env!(:notification_proxy, :port)

    children = [
      # Task supervisor to handle posting to Slack.
      {Task.Supervisor, name: NotificationProxy.TaskSupervisor},
      NotificationProxy.Payouts,
      {Bandit, plug: NotificationProxy.Router, ip: {0, 0, 0, 0, 0, 0, 0, 0}, port: port}
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: NotificationProxy.Supervisor)
  end
end
