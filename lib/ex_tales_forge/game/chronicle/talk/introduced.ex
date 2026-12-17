defmodule TalesForge.Game.Chronicle.Talk.Introduced do
  @moduledoc """
  The Jev call of `Talk.Models.introduced/3` (#1023): one question, "which
  name does the character hear?", with the names of the people that the
  character does not know yet as options
  (`TalesForge.Game.Chronicle.Introductions`).
  """

  @question "This is one turn of a fantasy tale, told to the player character. " <>
              "Which name does the character hear in it? A person says their own name, " <>
              "or someone says the name of a person."

  @doc "The name in `names` that `text` tells the character, or `:none`."
  @spec read(String.t(), [String.t()], keyword()) :: {:ok, String.t()} | :none
  def read(text, names, opts) do
    question = %{
      question: @question,
      options: Enum.map(names, &{&1, &1}),
      none: "No name: nobody says the name of a person."
    }

    case TalesForge.AI.Jev.pick(text, [person: question],
           purpose: "chronicle_names",
           session_id: opts[:session_id]
         ) do
      {:ok, %{person: name}} when is_binary(name) -> {:ok, name}
      _none -> :none
    end
  end
end
