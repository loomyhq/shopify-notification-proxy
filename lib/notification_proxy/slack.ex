defmodule NotificationProxy.Slack do
  @moduledoc "Posts messages to a Slack incoming webhook."
  require Logger

  @spec post(String.t()) :: :ok | :error
  def post(text) do
    hook = Application.fetch_env!(:notification_proxy, :slack_hook)

    case Req.post(hook, json: %{text: escape(text)}, redirect: false) do
      {:ok, %{status: 200}} ->
        :ok

      {:ok, %{status: status, body: body}} ->
        fail(text, "HTTP #{status} #{inspect(body)}")

      {:error, %Req.TransportError{} = error} ->
        fail(text, Exception.message(error))

      # Other Req errors can quote the request, so keep the hook URL out of the logs.
      {:error, error} ->
        fail(text, inspect(error.__struct__))
    end
  end

  defp fail(text, reason) do
    Logger.error("Posting #{inspect(text)} to Slack failed: #{reason}")
    :error
  end

  # Slack parses the text as markup, so a customer's name must not be able to mention or link.
  defp escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end
end
