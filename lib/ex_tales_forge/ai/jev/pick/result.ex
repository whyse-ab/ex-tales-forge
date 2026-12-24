defmodule TalesForge.AI.Jev.Pick.Result do
  @moduledoc """
  Same single Jev pick call as `TalesForge.AI.Jev.Pick.pick/3`, preserving
  `{:error, reason}` when the call fails so callers can record the fallback
  reason without making a second call (#1238, decision 0116).
  """

  require Logger

  alias TalesForge.AI.Jev.Pick
  alias TalesForge.AI.Jev.Pick.Question
  alias TalesForge.AI.Jev.Pick.Request

  @model "jev-1.13.0"
  @timeout_ms 15_000

  @doc "Runs one Jev pick call and returns `{:ok, answers}`, `{:error, reason}`, or `:none`."
  @spec pick(String.t(), keyword(Question.t()), keyword()) ::
          {:ok, %{atom() => String.t() | nil}} | {:error, term()} | :none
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

      Pick.record(opts, System.monotonic_time(:millisecond) - started, result)
      decode(result, request.labels)
    end
  end

  defp decode({:ok, reply}, labels), do: Request.picked({:ok, reply}, labels)

  defp decode({:error, reason}, _labels) do
    Logger.warning("jev pick failed reason=#{inspect(reason)}")
    {:error, reason}
  end
end
