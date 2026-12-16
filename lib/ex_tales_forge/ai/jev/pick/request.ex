defmodule TalesForge.AI.Jev.Pick.Request do
  @moduledoc """
  The Jev request of one pick (`TalesForge.AI.Jev.Pick`) and the answers of
  its reply. One request holds one or more questions
  (`TalesForge.AI.Jev.Pick.Question`), and Jev answers all of them in one
  call (#977). The eval (#974) posts the same request with its own key and
  cache.
  """

  require Logger

  alias TalesForge.AI.Jev.Pick.Question

  @typedoc "The text, the Jev questions, and the value of each label of each question."
  @type t :: %{
          state: String.t(),
          questions: keyword(),
          labels: %{atom() => %{atom() => String.t()}}
        }

  @doc """
  The request for `text` and `questions`. With no questions, or a question
  with too many options, it is `:none`, and no call is made.
  """
  @spec new(String.t(), keyword(Question.t()), keyword()) :: {:ok, t()} | :none
  def new(text, questions, opts) do
    with {:ok, jev, labels} <- Question.labelled(questions, opts[:purpose]),
         do: {:ok, %{state: text, questions: jev, labels: labels}}
  end

  @doc """
  The answers of the Jev reply `result` to a request with `labels`: the
  value of the option picked for each question, or nil for `none`. A failed
  call is `:none`.
  """
  @spec picked({:ok, map()} | {:error, term()}, %{atom() => %{atom() => String.t()}}) ::
          {:ok, %{atom() => String.t() | nil}} | :none
  def picked({:ok, reply}, labels),
    do: {:ok, Question.answers(labels, reply)}

  def picked({:error, reason}, _labels) do
    Logger.warning("jev pick failed reason=#{inspect(reason)}")
    :none
  end
end
