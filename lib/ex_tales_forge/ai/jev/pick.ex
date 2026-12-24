defmodule TalesForge.AI.Jev.Pick do
  @moduledoc """
  One Jev call that reads a text and answers one or more questions about it:
  for each question, the option that the text asks for, or none
  (unstructured to structured, the call-type rule). The questions and their
  options come from the caller, so this module holds no game meaning
  (decision 0017). Each call writes one `ai_calls` row (call_type `jev`).
  """

  alias TalesForge.AI.Calls
  alias TalesForge.AI.Jev.Pick.Question
  alias TalesForge.AI.Jev.Pick.Request

  @model "jev-1.13.0"
  @timeout_ms 15_000

  @doc """
  Answers each of `questions` for `text` in one call: `{:ok, answers}` with
  the value of the picked option of each question, or nil for none. It is
  `:none` when there are no questions or the call fails. A question with
  more than 254 options makes no call and replies `:none`.
  Options: `:purpose` (the ai_calls purpose), `:session_id` and
  `:receive_timeout` (milliseconds, default #{@timeout_ms}).
  """
  @spec pick(String.t(), keyword(Question.t()), keyword()) ::
          {:ok, %{atom() => String.t() | nil}} | :none
  def pick(text, questions, opts) do
    with {:ok, request} <- Request.new(text, questions, opts) do
      started = System.monotonic_time(:millisecond)

      result =
        Jev.HTTP.post(request.state, request.questions,
          endpoint: :intent,
          model: @model,
          max_retries: 0,
          receive_timeout: Keyword.get(opts, :receive_timeout, @timeout_ms)
        )

      record(opts, System.monotonic_time(:millisecond) - started, result)
      Request.picked(result, request.labels)
    end
  end

  @doc false
  @spec record(keyword(), integer(), {:ok, map()} | {:error, term()}) :: term()
  def record(opts, latency_ms, result) do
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
