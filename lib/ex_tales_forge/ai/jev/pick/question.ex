defmodule TalesForge.AI.Jev.Pick.Question do
  @moduledoc """
  The questions of one Jev pick (`TalesForge.AI.Jev.Pick.Request`), with a
  label for each option (#977). A Jev choice takes at most 255 options,
  `none` included (#964).
  """

  require Logger

  @max_options 254

  @typedoc """
  One question: the instruction to Jev, the options as `{value, label text}`
  and the label text of `none`.
  """
  @type t :: %{question: String.t(), options: [{String.t(), String.t()}], none: String.t()}

  @doc """
  The Jev questions of `questions` and the value of each label of each
  question. With no questions, or a question with more than #{@max_options}
  options, it is `:none` (logged with `purpose`).
  """
  @spec labelled(keyword(t()), String.t() | nil) ::
          {:ok, keyword(), %{atom() => %{atom() => String.t()}}} | :none
  def labelled([], _purpose), do: :none

  def labelled(questions, purpose) do
    case Enum.find(questions, &too_many?/1) do
      nil ->
        built = for {key, q} <- questions, do: {key, label(q)}
        {:ok, for({key, {jev, _values}} <- built, do: {key, jev}), Map.new(built, &values/1)}

      {key, q} ->
        Logger.error(
          "jev pick skipped purpose=#{purpose} question=#{key} options=#{length(q.options)}"
        )

        :none
    end
  end

  @doc "The value of the label that the Jev `reply` picked for each question of `labels`, or nil."
  @spec answers(%{atom() => %{atom() => String.t()}}, map()) :: %{atom() => String.t() | nil}
  def answers(labels, reply),
    do: Map.new(labels, fn {key, values} -> {key, values[reply[key]]} end)

  defp too_many?({_key, q}), do: length(q.options) > @max_options

  defp values({key, {_jev, values}}), do: {key, values}

  defp label(q) do
    labels = Enum.with_index(q.options, 1)
    texts = Map.new(labels, fn {{_value, text}, i} -> {:"o#{i}", text} end)

    {{q.question, Map.put(texts, :none, q.none)},
     Map.new(labels, fn {{value, _text}, i} -> {:"o#{i}", value} end)}
  end
end
