defmodule TalesForge.AICalls.JevError do
  @moduledoc """
  The `ai_calls.meta` of a failed Jev call: `%{"error" => text}`, where the
  text is the HTTP status and the first 200 characters of the body
  (`"status 401: {...}"`), or the exception's message. Never headers, and an
  `Authorization` value, a `Bearer` token or the configured key that a server
  echoes back is cut out before it is stored.
  """

  @limit 200

  @doc ~S"""
  The meta for a Jev `error`.

      iex> TalesForge.AICalls.JevError.meta(%Jev.Error{status: 401, body: %{"detail" => "bad key"}})
      %{"error" => ~s(status 401: {"detail":"bad key"})}
  """
  @spec meta(term()) :: %{String.t() => String.t()}
  def meta(error), do: %{"error" => error |> text() |> redact() |> String.slice(0, @limit)}

  defp text(%Jev.Error{status: status, body: body}), do: "status #{status}: #{body_text(body)}"
  defp text(%{__exception__: true} = e), do: "#{inspect(e.__struct__)}: #{Exception.message(e)}"
  defp text(%{reason: reason}), do: "reason: #{inspect(reason)}"
  defp text(other), do: inspect(other, limit: 20, printable_limit: @limit)

  defp body_text(nil), do: ""
  defp body_text(body) when is_binary(body), do: body
  defp body_text(body), do: JSON.encode!(body)

  defp redact(text) do
    text
    |> String.replace(~r/authorization["']?\s*[:=]\s*["']?[^"',}\s]*(\s+[^"',}\s]+)?/i, "[auth]")
    |> String.replace(~r/bearer\s+[^"',}\s]+/i, "[auth]")
    |> cut_keys()
  end

  defp cut_keys(text) do
    for key <- keys(), byte_size(key) >= 8, reduce: text do
      acc -> String.replace(acc, key, "[key]")
    end
  end

  defp keys do
    [
      Application.get_env(:jev, :endpoints, [])[:intent][:api_key],
      Application.get_env(:jev, :api_key)
    ]
    |> Enum.filter(&is_binary/1)
  end
end
