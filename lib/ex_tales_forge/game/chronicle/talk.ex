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

defmodule TalesForge.Game.Chronicle.Talk do
  @moduledoc """
  Words on top of the chronicle (`TalesForge.Game.Chronicle`), decision 0025
  (facts first, prose after). The live game plays goods through it (#920).

  Players and NPCs use the same path: words, then Jev, then a typed command,
  then the engine. Input that starts with `/` is a slash command and goes
  straight to the engine, and so does input that starts with `'` (the
  shortcut for `/say`). When Jev picks a `/say to <person>` line, the code
  adds the speaker's own words, unchanged (#964). The commands and their
  grammar are the modules of
  `TalesForge.Game.Chronicle.Commands`, and Jev's catalogue is generated from them
  (`Allowed.commands/3`). A known verb with a missing or unclear argument
  gives `outcome: {:clarify, reason}` in `said`: the engine books nothing and
  uses no tick, and the LLM voices the question in character from the
  player's words, the help of the verb and the missing argument (`prose`). The LLM writes prose only: the narration from the
  resolved facts and what the character perceives, and the lines of an NPC.
  No code reads items, coins or outcomes from the prose.

  An NPC prompt holds the NPC's allowed moves: the real stock and prices. Jev
  reads the NPC's line into a typed offer (`/offer <item>`) and the engine
  checks it. When the engine refuses, the NPC speaks again and corrects
  itself in character. Nothing moves.

  The adapter (`TalesForge.Game.Chronicle.Talk.Adapter`) comes from
  `config :ex_tales_forge, :chronicle_talk, ...` (default
  `TalesForge.Game.Chronicle.Talk.Models`). The live game calls it: free text
  and slash commands from `TalesForge.Game.Sessions.submit_message/3` and the
  play page, and NPC offers from the turn when the player speaks to a seller
  (decision 0026).
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk.Question

  @narrator "You are the narrator of a fantasy tale. Narrate in two or three sentences, " <>
              "in the second person, what the character does and perceives. " <>
              "Use only the facts below. Add no items, coins or outcomes."

  @typedoc "What the engine resolved for one line, and the prose on top of it."
  @type said :: %{
          command: String.t() | nil,
          outcome: term(),
          facts: [Chronicle.row()],
          narration: map() | nil,
          prose: String.t() | nil
        }

  @doc """
  Plays one line of player text for `actor`. Slash input goes straight to the
  engine. Other text goes to Jev, which picks a command or none (speech).
  The LLM narrates the resolved facts. `narration` is the narrator input.
  """
  @spec player(Ecto.UUID.t(), String.t(), String.t()) :: said()
  def player(session_id, actor, <<lead, _::binary>> = input) when lead in [?/, ?'],
    do: session_id |> resolve(actor, input) |> narrate()

  def player(session_id, actor, text), do: session_id |> read(actor, text) |> narrate()

  # The one path for player and NPC words: Jev picks a command, the engine checks it.
  # Two-step rule (#922): game code offers `/accept` and `/decline` to Jev
  # only while an offer to `actor` is open (`Allowed.commands/2`). Jev reads
  # "Yes." as one of them. With no open offer, "Yes." is just talk.
  defp read(session_id, actor, text) do
    rows = Chronicle.load(session_id)

    case adapter().read(text, Allowed.commands(rows, actor), session_id: session_id) do
      {:ok, command} -> resolve(session_id, actor, Commands.Say.with_words(command, text))
      :none -> %{session_id: session_id, actor: actor, command: nil, outcome: :speech, facts: []}
    end
  end

  defp resolve(session_id, actor, command) do
    {outcome, facts} = Chronicle.run(session_id, {:resolve, actor, command})
    %{session_id: session_id, actor: actor, command: command, outcome: outcome, facts: facts}
  end

  # `/ask` is answered by the NPC in a turn (#899): the command goes back
  # unresolved. `/say` books its fact, and the listener answers in a turn
  # (#964). A known verb with a missing or unclear argument (#937): the
  # engine books nothing, and the LLM asks the question in character.
  defp narrate(%{outcome: {kind, _}} = said) when kind in [:ask, :said, :clarify],
    do: Question.finish(said, adapter())

  defp narrate(%{command: nil} = said),
    do: said |> Map.merge(%{narration: nil, prose: nil}) |> Map.drop([:session_id, :actor])

  defp narrate(%{session_id: session_id, actor: actor} = said) do
    rows = Chronicle.load(session_id)

    narration = %{
      actor: Facts.name(rows, actor),
      outcome: said.outcome,
      facts: said.facts,
      perceives: Facts.perceives(rows, actor)
    }

    prose =
      case adapter().speak(@narrator, narration_text(narration), session_id: session_id) do
        {:ok, prose} -> prose
        {:error, _reason} -> nil
      end

    said |> Map.merge(%{narration: narration, prose: prose}) |> Map.drop([:session_id, :actor])
  end

  defp narration_text(narration) do
    """
    Character: #{narration.actor}
    Engine outcome: #{outcome_text(narration.outcome)}
    New facts:
    #{Enum.map_join(narration.facts, "\n", &"- #{&1.kind}: #{Jason.encode!(&1.payload)}")}
    The character sees items: #{Enum.join(narration.perceives.items, ", ")}
    The character sees people: #{Enum.join(narration.perceives.people, ", ")}
    """
  end

  defp outcome_text({_status, text}), do: text

  defp adapter,
    do:
      Application.get_env(:ex_tales_forge, :chronicle_talk, TalesForge.Game.Chronicle.Talk.Models)
end

defmodule TalesForge.Game.Chronicle.Talk.Models do
  @moduledoc """
  The model adapter of `TalesForge.Game.Chronicle.Talk`: Jev reads the words
  (`TalesForge.AI.Jev.pick/3`) and the LLM writes the prose
  (`TalesForge.AI.LLM.Prose.complete/3`).
  """

  @behaviour TalesForge.Game.Chronicle.Talk.Adapter

  @question "Which game command does this text ask for? Pick none for talk that asks for " <>
              "no command."

  @impl true
  def read(text, commands, opts),
    do:
      TalesForge.AI.Jev.pick(text, commands,
        question: @question,
        purpose: "chronicle_read",
        session_id: opts[:session_id]
      )

  @doc "The question of `read/3` to Jev. The eval (#974) asks the same question."
  @spec question() :: String.t()
  def question, do: @question

  @impl true
  def speak(system, user, opts), do: TalesForge.AI.LLM.Prose.complete(system, user, opts)
end
