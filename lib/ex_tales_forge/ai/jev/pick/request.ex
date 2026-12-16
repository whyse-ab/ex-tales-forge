defmodule TalesForge.AI.Jev.Pick.Request do
  @moduledoc """
  The Jev request of one pick (`TalesForge.AI.Jev.Pick`) and the option of
  its reply. The eval (#974) posts the same request with its own key and
  cache.
  """

  require Logger

  @max_options 254
  @none "A gesture (such as a nod, a wave or a sigh) or an action that has no command."

  @typedoc "The text, the `pick` question and the option of each label."
  @type t :: %{state: String.t(), questions: keyword(), labels: %{atom() => String.t()}}

  @doc """
  The request for `text` and `options`: one `pick` question (`opts[:question]`)
  with a label for each option and `none`. With no options or more than
  #{@max_options} options it is `:none`, and no call is made.
  """
  @spec new(String.t(), [String.t()], keyword()) :: {:ok, t()} | :none
  def new(_text, [], _opts), do: :none

  # A Jev choice takes at most 255 options, `none` included (#964).
  def new(_text, options, opts) when length(options) > @max_options do
    Logger.error("jev pick skipped purpose=#{opts[:purpose]} options=#{length(options)}")
    :none
  end

  def new(text, options, opts) do
    labels = options |> Enum.with_index(1) |> Map.new(fn {option, i} -> {:"o#{i}", option} end)
    question = {opts[:question], Map.put(labels, :none, @none)}
    {:ok, %{state: text, questions: [pick: question], labels: labels}}
  end

  @doc "The option of the Jev reply `result` to a request with `labels`, or `:none`."
  @spec picked({:ok, map()} | {:error, term()}, %{atom() => String.t()}) ::
          {:ok, String.t()} | :none
  def picked({:ok, %{pick: label}}, labels) when is_map_key(labels, label),
    do: {:ok, Map.fetch!(labels, label)}

  def picked({:ok, _reply}, _labels), do: :none

  def picked({:error, reason}, _labels) do
    Logger.warning("jev pick failed reason=#{inspect(reason)}")
    :none
  end
end
