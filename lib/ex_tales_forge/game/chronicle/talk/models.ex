defmodule TalesForge.Game.Chronicle.Talk.Adapter do
  @moduledoc """
  The behaviour of a `TalesForge.Game.Chronicle.Talk` adapter (the model
  adapter, the test stub). `read/3` is the Jev call: words in, one command
  out. `speak/3` is the LLM call: prose out. The call-type rule keeps them
  apart: the LLM gives no structured output.
  """

  alias TalesForge.Game.Chronicle.Allowed

  @doc """
  The slot answers for `text`, read against `menu` (`Allowed.commands/3`):
  `%{verb: verb, person: person, ...}`, or `:none`.
  """
  @callback read(text :: String.t(), menu :: Allowed.menu(), opts :: keyword()) ::
              {:ok, map()} | :none

  @doc """
  The name in `names` that the text tells the player character: a person
  gives their own name, or someone names a person (#1023). `:none` when
  the text tells no name of `names`.
  """
  @callback introduced(text :: String.t(), names :: [String.t()], opts :: keyword()) ::
              {:ok, String.t()} | :none

  @callback request(text :: String.t(), opts :: keyword()) :: {:ok, String.t()} | :none

  @doc "Writes prose for the `system` and `user` prompts."
  @callback speak(system :: String.t(), user :: String.t(), opts :: keyword()) ::
              {:ok, String.t()} | {:error, term()}
end

defmodule TalesForge.Game.Chronicle.Talk.Models do
  @moduledoc """
  The model adapter of `TalesForge.Game.Chronicle.Talk`: Jev answers the slot
  questions in one call (`TalesForge.AI.Jev.pick/3`), Elixir builds the
  `Command` from the answers (`TalesForge.Game.Chronicle.Talk.Read`), and the LLM writes the
  prose (`TalesForge.AI.LLM.Prose.complete/3`).
  """

  @behaviour TalesForge.Game.Chronicle.Talk.Adapter

  alias TalesForge.Game.Chronicle.Talk.Read

  @impl true
  def read(text, menu, opts) do
    with {:ok, answers} <-
           TalesForge.AI.Jev.pick(text, Read.questions(menu),
             purpose: "chronicle_read",
             session_id: opts[:session_id]
           ),
         do: {:ok, answers}
  end

  @impl true
  defdelegate request(text, opts), to: TalesForge.Game.Chronicle.Talk.Request, as: :jev

  @impl true
  defdelegate introduced(text, names, opts),
    to: TalesForge.Game.Chronicle.Talk.Introduced,
    as: :read

  @impl true
  def speak(system, user, opts), do: TalesForge.AI.LLM.Prose.complete(system, user, opts)
end
