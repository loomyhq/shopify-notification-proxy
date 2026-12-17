defmodule NotificationProxy.Shopify do
  @moduledoc "Verifies Shopify webhook signatures and reads payouts from the Admin GraphQL API."

  @api_version "2026-07"
  @payouts_query """
  { shopifyPaymentsAccount { balance { amount } payouts(first: 10, reverse: true) { nodes { id status net { amount } } } } }
  """

  @doc "Checks the HMAC-SHA256 signature Shopify sends with every webhook against the raw request body."
  @spec valid_signature?(binary, binary) :: boolean
  def valid_signature?(body, signature) do
    secret = Application.fetch_env!(:notification_proxy, :shopify_secret_key)
    digest = Base.encode64(:crypto.mac(:hmac, :sha256, secret, body))
    Plug.Crypto.secure_compare(digest, signature)
  end

  @doc """
  Returns the paid-out payouts among the ten most recent, newest first, and the total of those not yet deposited.

  ## Examples

      iex> NotificationProxy.Shopify.payouts()
      {:ok, [%{id: "gid://shopify/ShopifyPaymentsPayout/2", amount: "30.5"}], "35.25"}
  """
  @spec payouts :: {:ok, [%{id: String.t(), amount: String.t()}], String.t()} | {:error, term}
  def payouts do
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

  @spec parse(term) :: {:ok, [%{id: String.t(), amount: String.t()}], String.t()} | {:error, term}
  defp parse(%{
         "data" => %{
           "shopifyPaymentsAccount" => %{"balance" => balance, "payouts" => %{"nodes" => nodes}}
         }
       }) do
    paid =
      for %{"status" => "PAID", "id" => id, "net" => %{"amount" => amount}} <- nodes,
          do: %{id: id, amount: amount}

    # The balance holds the money no payout includes yet, so add the payouts on their way to the bank.
    # IN_TRANSIT is deprecated, but a payout Shopify still reports that way has not arrived either.
    on_the_way =
      for %{"status" => status, "net" => net} <- nodes,
          status in ["SCHEDULED", "IN_TRANSIT"],
          do: net

    outstanding =
      for %{"amount" => amount} <- balance ++ on_the_way, reduce: Decimal.new(0) do
        total -> Decimal.add(total, amount)
      end

    {:ok, paid, Decimal.to_string(outstanding, :normal)}
  end

  defp parse(body) do
    {:error, body}
  end
end
