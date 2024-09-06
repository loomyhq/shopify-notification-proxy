defmodule NotificationProxy.Shopify do
  @moduledoc "Verifies Shopify webhook signatures and reads payouts from the Admin GraphQL API."

  @api_version "2026-07"
  @payouts_query """
  { shopifyPaymentsAccount { payouts(first: 10, reverse: true) { nodes { id status net { amount } } } } }
  """

  @doc "Checks the HMAC-SHA256 signature Shopify sends with every webhook against the raw request body."
  @spec valid_signature?(binary, binary) :: boolean
  def valid_signature?(body, signature) do
    secret = Application.fetch_env!(:notification_proxy, :shopify_secret_key)
    digest = Base.encode64(:crypto.mac(:hmac, :sha256, secret, body))
    Plug.Crypto.secure_compare(digest, signature)
  end

  @doc "Returns the most recent payouts that have been paid out, newest first."
  @spec paid_payouts :: {:ok, [%{id: String.t(), amount: String.t()}]} | {:error, term}
  def paid_payouts do
    shop = Application.fetch_env!(:notification_proxy, :shopify_shop)
    token = Application.fetch_env!(:notification_proxy, :shopify_api_token)
    url = "https://#{shop}.myshopify.com/admin/api/#{@api_version}/graphql.json"
    # Never follow a redirect: it would turn the POST into a GET and carry the token elsewhere.
    request = [
      headers: [{"x-shopify-access-token", token}],
      json: %{query: @payouts_query},
      redirect: false
    ]

    case Req.post(url, request) do
      {:ok, %{status: 200, body: body}} -> parse(body)
      {:ok, response} -> {:error, {response.status, response.body}}
      {:error, %Req.TransportError{reason: reason}} -> {:error, reason}
      # Other Req errors can quote the request, so keep the token out of the logs.
      {:error, exception} -> {:error, exception.__struct__}
    end
  end

  defp parse(%{"data" => %{"shopifyPaymentsAccount" => %{"payouts" => %{"nodes" => nodes}}}}) do
    paid =
      for %{"status" => "PAID", "id" => id, "net" => %{"amount" => amount}} <- nodes,
          do: %{id: id, amount: amount}

    {:ok, paid}
  end

  defp parse(body) do
    {:error, body}
  end
end
