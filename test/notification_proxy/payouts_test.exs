defmodule NotificationProxy.PayoutsTest do
  use ExUnit.Case, async: true

  alias NotificationProxy.Payouts

  test "announces payouts that were paid out since the previous poll" do
    poller = start_supervised!(Payouts)

    shopify_returns([payout("1", "PAID", "10.0"), payout("2", "SCHEDULED", "20.0")])
    poll(poller)
    refute_received {:slack, _}

    shopify_returns([
      payout("3", "PAID", "30.5"),
      payout("2", "PAID", "20.0"),
      payout("1", "PAID", "10.0")
    ])

    poll(poller)
    assert_received {:slack, "Shopify payout €30.5. Centjes rapen! 🥳💸\nNog onderweg: €0"}
    assert_received {:slack, "Shopify payout €20.0. Centjes rapen! 🥳💸\nNog onderweg: €0"}
    refute_received {:slack, _}

    poll(poller)
    refute_received {:slack, _}
  end

  test "reports the balance plus the payouts that have not been deposited yet" do
    poller = start_supervised!(Payouts)

    shopify_returns([payout("1", "PAID", "10.0")])
    poll(poller)

    shopify_returns(
      [
        payout("6", "SCHEDULED", "15.25"),
        payout("5", "IN_TRANSIT", "20.0"),
        payout("4", "FAILED", "99.0"),
        payout("3", "CANCELED", "99.0"),
        payout("2", "PAID", "30.5"),
        payout("1", "PAID", "10.0")
      ],
      balance: ["700.0"]
    )

    poll(poller)
    assert_received {:slack, "Shopify payout €30.5. Centjes rapen! 🥳💸\nNog onderweg: €735.25"}
  end

  test "remembers payouts that have dropped out of the most recent ten" do
    poller = start_supervised!(Payouts)

    shopify_returns([payout("1", "PAID", "10.0")])
    poll(poller)

    shopify_returns([])
    poll(poller)

    shopify_returns([payout("1", "PAID", "10.0")])
    poll(poller)
    refute_received {:slack, _}
  end

  @tag :capture_log
  test "seeds on the first poll that succeeds when Shopify is down at boot" do
    poller = start_supervised!(Payouts)

    Req.Test.stub(NotificationProxy.HTTP, &Req.Test.transport_error(&1, :econnrefused))
    poll(poller)

    shopify_returns([payout("1", "PAID", "10.0")])
    poll(poller)
    refute_received {:slack, _}
  end

  @tag :capture_log
  test "keeps what it has seen when Shopify cannot be reached" do
    poller = start_supervised!(Payouts)

    shopify_returns([payout("1", "PAID", "10.0")])
    poll(poller)

    Req.Test.stub(NotificationProxy.HTTP, &Req.Test.transport_error(&1, :econnrefused))
    poll(poller)

    shopify_returns([payout("2", "PAID", "20.0"), payout("1", "PAID", "10.0")])
    poll(poller)
    assert_received {:slack, "Shopify payout €20.0. Centjes rapen! 🥳💸\nNog onderweg: €0"}
    refute_received {:slack, _}
  end

  @tag :capture_log
  test "retries a payout whose announcement failed" do
    poller = start_supervised!(Payouts)

    shopify_returns([payout("1", "PAID", "10.0")])
    poll(poller)

    shopify_returns([payout("2", "PAID", "20.0"), payout("1", "PAID", "10.0")],
      slack_status: 500
    )

    poll(poller)
    assert_received {:slack, "Shopify payout €20.0. Centjes rapen! 🥳💸\nNog onderweg: €0"}

    shopify_returns([payout("2", "PAID", "20.0"), payout("1", "PAID", "10.0")])
    poll(poller)
    assert_received {:slack, "Shopify payout €20.0. Centjes rapen! 🥳💸\nNog onderweg: €0"}

    poll(poller)
    refute_received {:slack, _}
  end

  defp poll(poller) do
    send(poller, :poll)
    :sys.get_state(poller)
  end

  defp payout(id, status, amount),
    do: %{"id" => id, "status" => status, "net" => %{"amount" => amount}}

  defp shopify_returns(nodes, opts \\ []) do
    test = self()
    slack_status = Keyword.get(opts, :slack_status, 200)
    balance = for amount <- Keyword.get(opts, :balance, []), do: %{"amount" => amount}

    Req.Test.stub(NotificationProxy.HTTP, fn
      %{host: "test-shop.myshopify.com", request_path: "/admin/api/2026-07/graphql.json"} = conn ->
        assert Plug.Conn.get_req_header(conn, "x-shopify-access-token") == ["test-token"]

        Req.Test.json(conn, %{
          "data" => %{
            "shopifyPaymentsAccount" => %{"balance" => balance, "payouts" => %{"nodes" => nodes}}
          }
        })

      %{host: "hooks.slack.com"} = conn ->
        send(test, {:slack, conn.body_params["text"]})
        conn |> Plug.Conn.put_status(slack_status) |> Req.Test.text("ok")
    end)
  end
end
