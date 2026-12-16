defmodule TalesForge.AI.Jev.Pick do
  @moduledoc """
  One Jev call that reads a text and picks the option that the text asks for,
  or none (unstructured to structured, the call-type rule). The options and
  the question come from the caller, so this module holds no game meaning
  (decision 0017). Each call writes one `ai_calls` row (call_type `jev`).
  """

  alias TalesForge.AI.Calls
  alias TalesForge.AI.Jev.Pick.Request

  @model "jev-1.13.0"
  @timeout_ms 15_000

  @doc """
  Picks the option in `options` that `text` asks for. Replies `{:ok, option}`,
  or `:none` when no option fits, there are no options or the call fails.
  More than 254 options make no call and reply `:none`.
  Options: `:question` (the instruction to Jev), `:purpose` (the ai_calls
  purpose) and `:session_id`.
  """
  @spec pick(String.t(), [String.t()], keyword()) :: {:ok, String.t()} | :none
  def pick(text, options, opts) do
    with {:ok, request} <- Request.new(text, options, opts) do
      started = System.monotonic_time(:millisecond)

      result =
        Jev.HTTP.post(request.state, request.questions,
          endpoint: :intent,
          model: @model,
          max_retries: 0,
          receive_timeout: @timeout_ms
        )

      record(opts, System.monotonic_time(:millisecond) - started, result)
      Request.picked(result, request.labels)
    end
  end

  defp record(opts, latency_ms, result) do
    {status, reply} =
      case result do
        {:ok, reply} -> {"ok", reply}
        {:error, _} -> {"error", %{}}
      end

    input = get_in(reply, [:usage, :input_tokens]) || 0

    Calls.record(%{
      purpose: opts[:purpose],
      call_type: "jev",
      model: Map.get(reply, :model) || @model,
      status: status,
      latency_ms: latency_ms,
      game_session_id: opts[:session_id],
      usage: %{input_tokens: input, output_tokens: 0, cost_ticks: round(input * 0.042) * 10_000}
    })
  end
end
