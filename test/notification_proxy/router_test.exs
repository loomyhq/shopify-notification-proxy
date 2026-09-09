defmodule NotificationProxy.RouterTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import Plug.Conn
  import Plug.Test

  alias NotificationProxy.Router

  @order %{
    "customer" => %{"first_name" => "Jan", "last_name" => "Janssens"},
    "current_subtotal_price_set" => %{"shop_money" => %{"amount" => "49.95"}},
    "discount_codes" => [%{"code" => "WELKOM10"}, %{"code" => "GRATIS"}]
  }

  setup do
    test = self()

    Req.Test.stub(NotificationProxy.HTTP, fn conn ->
      send(test, {:slack, conn.host, conn.body_params})
      Req.Test.text(conn, "ok")
    end)

    :ok
  end

  test "announces a signed order on Slack" do
    assert post_webhook(@order).status == 200

    assert_receive {:slack, "hooks.slack.com",
                    %{
                      "text" =>
                        "Jan Janssens heeft een bestelling geplaatst voor €49.95 🥳 Kortingscodes: WELKOM10, GRATIS"
                    }}
  end

  test "leaves out the discount codes when there are none" do
    assert post_webhook(Map.delete(@order, "discount_codes")).status == 200

    assert_receive {:slack, _,
                    %{"text" => "Jan Janssens heeft een bestelling geplaatst voor €49.95 🥳"}}
  end

  test "escapes Slack markup in customer supplied text" do
    assert post_webhook(put_in(@order, ["customer", "first_name"], "<!channel> & co")).status ==
             200

    assert_receive {:slack, _, %{"text" => "&lt;!channel&gt; &amp; co Janssens heeft" <> _}}
  end

  test "survives an order without a customer" do
    assert post_webhook(Map.put(@order, "customer", nil)).status == 200
    assert_receive {:slack, _, %{"text" => "  heeft een bestelling geplaatst voor €49.95" <> _}}
  end

  test "rejects requests that are not signed by Shopify" do
    body = JSON.encode!(@order)

    log =
      capture_log(fn ->
        assert post_webhook(body, nil).status == 401
        assert post_webhook(body, "bogus").status == 401
        assert post_webhook(body <> " ", sign(body)).status == 401
      end)

    assert log =~ "SHOPIFY_SECRET_KEY"
    refute_receive {:slack, _, _}
  end

  test "rejects a signed body that is not a JSON object" do
    assert post_webhook("[]", sign("[]")).status == 400
    assert post_webhook("{", sign("{")).status == 400
    refute_receive {:slack, _, _}
  end

  test "rejects a body over one megabyte before looking at it" do
    assert post_webhook(String.duplicate("a", 1_000_001), nil).status == 413
  end

  test "answers 200 with the version on the health check" do
    conn = Router.call(conn(:get, "/api/health"), Router.init([]))

    assert conn.status == 200
    version = Mix.Project.config()[:version]
    assert JSON.decode!(conn.resp_body) == %{"status" => "ok", "version" => version}
  end

  test "answers 404 on any other route" do
    assert Router.call(conn(:get, "/"), Router.init([])).status == 404
  end

  defp post_webhook(order) when is_map(order) do
    body = JSON.encode!(order)
    post_webhook(body, sign(body))
  end

  defp post_webhook(body, signature) do
    conn = conn(:post, "/api/shopify", body)
    conn = if signature, do: put_req_header(conn, "x-shopify-hmac-sha256", signature), else: conn
    Router.call(conn, Router.init([]))
  end

  defp sign(body) do
    Base.encode64(:crypto.mac(:hmac, :sha256, "test-secret", body))
  end
end
