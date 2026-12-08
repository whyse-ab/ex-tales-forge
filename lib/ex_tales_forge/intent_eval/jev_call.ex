defmodule TalesForge.IntentEval.JevCall do
  @moduledoc """
  One Jev call of the eval reader: the post options from the eval options, the
  cache, and what the eval reports of the call.
  """

  alias TalesForge.IntentEval.JevRequest

  @jev_model "jev-1.13.0"
  @default_timeout_ms 4_000

  @doc """
  Posts `request` (or reads it from the cache dir in `jev_opts`). Returns
  `{:ok, reply, meta}`, `meta` holding `cached`, `latency_ms` (the wait for the
  reply or the cache read) and `input_tokens`; or `{:error, reason}`.
  """
  @spec post(%{state: map(), questions: keyword()}, keyword()) ::
          {:ok, map(), map()} | {:error, term()}
  def post(request, jev_opts) do
    cache_dir = Keyword.get(jev_opts, :cache_dir)

    case :timer.tc(
           fn -> JevRequest.cached_post(request, post_opts(jev_opts), cache_dir) end,
           :millisecond
         ) do
      {ms, {:ok, reply, cached?}} ->
        {:ok, reply,
         %{cached: cached?, latency_ms: ms, input_tokens: get_in(reply, [:usage, :input_tokens])}}

      {_ms, error} ->
        error
    end
  end

  defp post_opts(jev_opts) do
    [
      model: Keyword.get(jev_opts, :model, @jev_model),
      max_retries: Keyword.get(jev_opts, :max_retries, 0),
      receive_timeout: Keyword.get(jev_opts, :timeout_ms, @default_timeout_ms)
    ]
    |> maybe_key(Keyword.get(jev_opts, :api_key))
  end

  defp maybe_key(opts, key) when is_binary(key) and key != "",
    do: Keyword.put(opts, :api_key, key)

  defp maybe_key(opts, _key), do: opts
end
