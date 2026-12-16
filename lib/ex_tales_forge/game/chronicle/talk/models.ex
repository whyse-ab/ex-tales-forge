defmodule TalesForge.Game.Chronicle.Talk.Adapter do
  @moduledoc """
  The behaviour of a `TalesForge.Game.Chronicle.Talk` adapter (the model
  adapter, the test stub). `read/3` is the Jev call: words in, one command
  out. `speak/3` is the LLM call: prose out. The call-type rule keeps them
  apart: the LLM gives no structured output.
  """

  @doc "Picks the command in `commands` that `text` asks for, or `:none`."
  @callback read(text :: String.t(), commands :: [String.t()], opts :: keyword()) ::
              {:ok, String.t()} | :none

  @doc "Writes prose for the `system` and `user` prompts."
  @callback speak(system :: String.t(), user :: String.t(), opts :: keyword()) ::
              {:ok, String.t()} | {:error, term()}
end

defmodule TalesForge.Game.Chronicle.Talk.Models do
  @moduledoc """
  The model adapter of `TalesForge.Game.Chronicle.Talk`: Jev reads the words
  (`TalesForge.AI.Jev.pick/3`) and the LLM writes the prose
  (`TalesForge.AI.LLM.Prose.complete/3`).
  """

  @behaviour TalesForge.Game.Chronicle.Talk.Adapter

  alias TalesForge.Game.Chronicle.Talk.Read

  @question "The player typed this text in a text adventure. Which game command does the text ask for? " <>
              "If the player says words to a person (a greeting, a question, a remark, a reply such as hmm or ok), pick the say option. " <>
              "Pick none only when the player makes a gesture (such as a nod, a wave or a sigh) or does an action that has no command."

  # Jev sees the option texts (`Read.options/1`). The reply is mapped back
  # to the catalogue line.
  @impl true
  def read(text, commands, opts) do
    {texts, options} = Read.options(commands)

    with {:ok, option} <-
           TalesForge.AI.Jev.pick(text, texts,
             question: @question,
             purpose: "chronicle_read",
             session_id: opts[:session_id]
           ),
         do: {:ok, Read.line(options, option)}
  end

  @doc "The question of `read/3` to Jev. The eval (#974) asks the same question."
  @spec question() :: String.t()
  def question, do: @question

  @impl true
  def speak(system, user, opts), do: TalesForge.AI.LLM.Prose.complete(system, user, opts)
end
