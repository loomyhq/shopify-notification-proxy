defmodule NotificationProxy.Payouts do
  @moduledoc """
  Polls Shopify every hour and announces every newly paid-out payout on Slack.

  The first poll runs at boot and only records the payouts that already exist, so a restart never
  re-announces them. A payout whose announcement fails is retried on the next poll.
  """
  use GenServer
  require Logger

  alias NotificationProxy.{Shopify, Slack}

  @interval :timer.hours(1)

  def start_link(_opts) do
    # The state is nil to signal that no checks have happened yet, and we don't
    # want to notify on all payouts at the first run.
    GenServer.start_link(__MODULE__, nil)
  end

  @impl true
  def init(seen) do
    # The test configuration delays the application's own poller so it never calls out.
    schedule_poll(Application.get_env(:notification_proxy, :first_poll_delay, 0))
    {:ok, seen}
  end

  @impl true
  def handle_info(:poll, seen) do
    schedule_poll(@interval)

    case Shopify.payouts() do
      {:ok, paid, outstanding} ->
        {:noreply, remember(seen, paid, outstanding)}

      {:error, reason} ->
        Logger.error("Fetching Shopify payouts failed: #{inspect(reason)}")
        {:noreply, seen}
    end
  end

  # Schedule the next poll for new payouts.
  defp schedule_poll(delay) do
    Process.send_after(self(), :poll, delay)
  end

  # The first successful poll only records what already exists, so nothing old is announced.
  @spec remember(MapSet.t() | nil, [%{id: String.t(), amount: String.t()}], String.t()) ::
          MapSet.t()
  defp remember(nil, payouts, _outstanding) do
    MapSet.new(payouts, & &1.id)
  end

  # Remember the old payouts we saw (in memory).
  defp remember(seen, payouts, outstanding) do
    new = Enum.reject(payouts, &(&1.id in seen))
    announced = Enum.filter(new, &(announce(&1, outstanding) == :ok))
    MapSet.union(seen, MapSet.new(announced, & &1.id))
  end

  # Announce the new payout on Slack, with the total Shopify has not deposited yet.
  @spec announce(%{id: String.t(), amount: String.t()}, String.t()) :: :ok | :error
  defp announce(payout, outstanding) do
    Slack.post(
      "Shopify payout €#{payout.amount}. Centjes rapen! 🥳💸\nNog onderweg: €#{outstanding}"
    )
  end
end
