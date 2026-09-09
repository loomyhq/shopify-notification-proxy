defmodule NotificationProxy.Router do
  @moduledoc "Receives Shopify order webhooks and announces them on Slack."
  use Plug.Router
  require Logger

  alias NotificationProxy.{Shopify, Slack}

  plug :match
  plug :dispatch

  get "/api/health" do
    version = to_string(Application.spec(:notification_proxy, :vsn))

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, JSON.encode!(%{status: "ok", version: version}))
  end

  post "/api/shopify" do
    case read_body(conn, length: 1_000_000) do
      {:ok, body, conn} ->
        handle_webhook(conn, body)

      # Close the connection, or Bandit would still read the rest of the body to keep it alive.
      {:more, _partial, conn} ->
        conn
        |> put_resp_header("connection", "close")
        |> send_resp(413, "payload too large")
    end
  end

  match _ do
    send_resp(conn, 404, "not found")
  end

  defp handle_webhook(conn, body) do
    IO.puts("Request: #{inspect(body, limit: :infinity)}")

    signature =
      conn
      |> get_req_header("x-shopify-hmac-sha256")
      |> List.first("")

    with true <- Shopify.valid_signature?(body, signature),
         {:ok, %{} = order} <- JSON.decode(body) do
      # Answer Shopify right away; it retries webhooks that take longer than five seconds.
      Task.Supervisor.start_child(NotificationProxy.TaskSupervisor, fn ->
        Slack.post(order_message(order))
      end)

      send_resp(conn, 200, "ok")
    else
      false ->
        Logger.warning("Rejected a webhook whose signature does not match SHOPIFY_SECRET_KEY")
        send_resp(conn, 401, "unauthorized")

      _ ->
        send_resp(conn, 400, "bad request")
    end
  end

  defp order_message(order) do
    customer = order["customer"]
    total = get_in(order, ["current_subtotal_price_set", "shop_money", "amount"])
    codes = Enum.map_join(order["discount_codes"] || [], ", ", & &1["code"])

    "#{customer["first_name"]} #{customer["last_name"]} heeft een bestelling geplaatst voor €#{total} 🥳" <>
      if(codes == "", do: "", else: " Kortingscodes: #{codes}")
  end
end
