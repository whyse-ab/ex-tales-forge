defmodule TalesForge.Game.Ledger.Talk.Adapter do
  @moduledoc """
  The behaviour of a `TalesForge.Game.Ledger.Talk` adapter (the model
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

defmodule TalesForge.Game.Ledger.Talk do
  @moduledoc """
  Words on top of the fact ledger (`TalesForge.Game.Ledger`), decision 0025
  (facts first, prose after). The live game plays goods through it (#920).

  Players and NPCs use the same path: words, then Jev, then a typed command,
  then the engine. Input that starts with `/` is a slash command and goes
  straight to the engine. The LLM writes prose only: the narration from the
  resolved facts and what the character perceives, and the lines of an NPC.
  No code reads items, coins or outcomes from the prose.

  An NPC prompt holds the NPC's allowed moves: the real stock and prices. Jev
  reads the NPC's line into a typed offer (`/offer <item>`) and the engine
  checks it. When the engine refuses, the NPC speaks again and corrects
  itself in character. Nothing moves.

  The adapter (`TalesForge.Game.Ledger.Talk.Adapter`) comes from
  `config :ex_tales_forge, :ledger_talk, ...` (default
  `TalesForge.Game.Ledger.Talk.Models`). The live game calls it: free text
  and slash commands from `TalesForge.Game.Sessions.submit_message/3` and the
  play page, and NPC offers from the turn when the player speaks to a seller
  (decision 0026).
  """

  alias TalesForge.Game.Ledger
  alias TalesForge.Game.Ledger.Allowed
  alias TalesForge.Game.Ledger.Facts

  @tries 2

  @narrator "You are the narrator of a fantasy tale. Narrate in two or three sentences, " <>
              "in the second person, what the character does and perceives. " <>
              "Use only the facts below. Add no items, coins or outcomes."

  @typedoc "What the engine resolved for one line, and the prose on top of it."
  @type said :: %{
          command: String.t() | nil,
          outcome: term(),
          facts: [Ledger.row()],
          narration: map() | nil,
          prose: String.t() | nil
        }

  @doc """
  Plays one line of player text for `actor`. Slash input goes straight to the
  engine. Other text goes to Jev, which picks a command or none (speech).
  The LLM narrates the resolved facts. `narration` is the narrator input.
  """
  @spec player(Ecto.UUID.t(), String.t(), String.t()) :: said()
  def player(session_id, actor, "/" <> _ = input),
    do: session_id |> resolve(actor, input) |> narrate()

  def player(session_id, actor, text), do: session_id |> read(actor, text) |> narrate()

  @doc """
  The NPC `npc` speaks to `to`. Its prompt holds its stock and prices. Jev
  reads its line and the engine checks the offer. On a refusal the NPC
  speaks again, at most #{@tries} times in total, and corrects itself in
  character. When every line is refused, the reply has no line.
  """
  @spec npc(Ecto.UUID.t(), String.t(), String.t()) :: %{
          line: String.t() | nil,
          command: String.t() | nil,
          outcome: term(),
          facts: [Ledger.row()]
        }
  def npc(session_id, npc, to) do
    rows = Ledger.load(session_id)
    line(session_id, npc, {npc_prompt(rows, npc, to), @tries})
  end

  defp line(session_id, npc, {{system, user}, tries}) do
    with {:ok, line} <- adapter().speak(system, user, session_id: session_id) do
      said = session_id |> read(npc, line) |> Map.take([:command, :outcome, :facts])

      case said.outcome do
        {:refused, reason} when tries > 1 ->
          line(session_id, npc, {{system, correction(user, line, reason)}, tries - 1})

        {:refused, _reason} ->
          Map.put(said, :line, nil)

        _accepted_or_speech ->
          Map.put(said, :line, line)
      end
    else
      {:error, _reason} -> %{line: nil, command: nil, outcome: :speech, facts: []}
    end
  end

  # The one path for player and NPC words: Jev picks a command, the engine checks it.
  # Two-step rule (#922): game code offers `/accept` and `/decline` to Jev
  # only while an offer to `actor` is open (`Allowed.commands/2`). Jev reads
  # "Yes." as one of them. With no open offer, "Yes." is just talk.
  defp read(session_id, actor, text) do
    rows = Ledger.load(session_id)

    case adapter().read(text, Allowed.commands(rows, actor), session_id: session_id) do
      {:ok, command} -> resolve(session_id, actor, command)
      :none -> %{session_id: session_id, actor: actor, command: nil, outcome: :speech, facts: []}
    end
  end

  # `/ask` is answered by the NPC in a turn (#899): the command goes back
  # unresolved, and the turn puts the hook in the NPC's context.
  defp resolve(_session_id, _actor, "/ask" <> _ = command),
    do: %{command: command, outcome: :ask, facts: [], narration: nil, prose: nil}

  defp resolve(session_id, actor, command) do
    {outcome, facts} = Ledger.run(session_id, {:resolve, actor, command})
    %{session_id: session_id, actor: actor, command: command, outcome: outcome, facts: facts}
  end

  defp narrate(%{outcome: :ask} = said), do: said

  defp narrate(%{command: nil} = said),
    do: said |> Map.merge(%{narration: nil, prose: nil}) |> Map.drop([:session_id, :actor])

  defp narrate(%{session_id: session_id, actor: actor} = said) do
    rows = Ledger.load(session_id)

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

  defp npc_prompt(rows, npc, to) do
    wares = Enum.map_join(Facts.wares(rows, npc), "\n", &"- #{&1.item}: #{&1.copper} copper")

    system = """
    You are #{Facts.name(rows, npc)}, an innkeeper in a fantasy tale. Speak one or two \
    lines in character, in plain prose. You can offer only these goods, at these prices:
    #{if wares == "", do: "- nothing", else: wares}
    """

    {system, "#{Facts.name(rows, to)} stands at your counter."}
  end

  defp correction(user, line, reason) do
    user <>
      "\n\nYou said: \"#{line}\". That is not possible: #{reason}. " <>
      "Correct yourself in character."
  end

  defp adapter,
    do: Application.get_env(:ex_tales_forge, :ledger_talk, TalesForge.Game.Ledger.Talk.Models)
end

defmodule TalesForge.Game.Ledger.Talk.Models do
  @moduledoc """
  The model adapter of `TalesForge.Game.Ledger.Talk`: Jev reads the words
  (`TalesForge.AI.Jev.pick/3`) and the LLM writes the prose
  (`TalesForge.AI.LLM.Prose.complete/3`).
  """

  @behaviour TalesForge.Game.Ledger.Talk.Adapter

  @question "Which game command does this text ask for? Pick none for talk that asks for " <>
              "no command."

  @impl true
  def read(text, commands, opts),
    do:
      TalesForge.AI.Jev.pick(text, commands,
        question: @question,
        purpose: "ledger_read",
        session_id: opts[:session_id]
      )

  @impl true
  def speak(system, user, opts), do: TalesForge.AI.LLM.Prose.complete(system, user, opts)
end
