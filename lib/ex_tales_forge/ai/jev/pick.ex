defmodule TalesForge.AI.Jev.Pick do
  @moduledoc """
  One Jev call that reads a text and answers one or more questions about it:
  for each question, the option that the text asks for, or none
  (unstructured to structured, the call-type rule). The questions and their
  options come from the caller, so this module holds no game meaning
  (decision 0017). Each call writes one `ai_calls` row (call_type `jev`).
  """

  alias TalesForge.AI.Jev.Pick.Question
  alias TalesForge.AI.Jev.Pick.Result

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
    case Result.pick(text, questions, opts) do
      {:error, _reason} -> :none
      answers -> answers
    end
  end
end
